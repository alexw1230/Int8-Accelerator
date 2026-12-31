"""The ways host.py can reach the processor. A port sends one message and returns the bytes that come back.

SerialPort   a real board
Recorder     no board, a model of it answers and everything is written down for mm_system_tb
Replay       no board, the answers are the ones mm_system_tb wrote down
"""
import binascii
import struct
from pathlib import Path

import isa


def message(first, kind, body=b""):
    """first byte, {write, tag}, body, crc, for both directions"""
    covered = bytes([kind]) + body
    return bytes([first]) + covered + binascii.crc_hqx(covered, 0xFFFF).to_bytes(2, "big")


class SerialPort:
    tries = 5

    def __init__(self, name, baud):
        import serial  # only needed with a board: pip install pyserial
        self.serial = serial.Serial(name, baud)

    def exchange(self, request, size):
        # the time on the wire and 0.1 s for the USB adapter, the board forgets half a message after 0.01 s
        self.serial.timeout = 0.1 + 10 * (len(request) + size) / self.serial.baudrate
        self.serial.reset_input_buffer()
        self.serial.write(request)
        return self.serial.read(size)

    def program_started(self):
        pass


class Model:
    """answers like host_link and host_ctrl, and runs programs on isa.py"""
    tries = 1

    def __init__(self):
        self.program = [isa.HALT] * 1024
        self.words = [0] * 4 * isa.DMEM_DEPTH
        self.starts = 0
        self.running = self.done = False
        self.counters = (0, 0, 0, 0, 0)

    def exchange(self, request, size):
        kind, address, count = struct.unpack_from("<BHH", request, 1)
        if request != message(0xA5, kind, request[2:-2]):
            return b""
        if not kind >> 7:
            return message(0x5A, kind, struct.pack(f"<{count}I", *(self.read(address + n) for n in range(count))))
        for n, value in enumerate(struct.unpack_from(f"<{count}I", request, 6)):
            self.write(address + n, value)
        return message(0x5A, kind)

    def read(self, address):
        if address >> 14 == 1:
            return self.words[address & 0x3FFF]
        status = self.starts << 16 | self.running << 1 | self.done
        return (status, *self.counters, isa.DMEM_DEPTH << 16 | len(self.program))[address & 7]

    def write(self, address, value):
        if address == 0x8000:
            self.running = self.done = False
            self.counters = (0, 0, 0, 0, 0)
            if value & 1:
                self.start()
        elif self.running:
            pass  # the memories belong to the program
        elif address >> 14 == 0:
            self.program[address] = value
        elif address >> 14 == 1:
            self.words[address & 0x3FFF] = value

    def start(self):
        self.starts += 1
        try:
            _, data, self.counters = isa.run(self.program, {n: isa.pack(self.words[4 * n:4 * n + 4], 32) for n in range(isa.DMEM_DEPTH)})
        except SystemExit:  # it never halts
            self.running = True
            return
        self.words = [word for n in range(isa.DMEM_DEPTH) for word in isa.lanes(data[n], 32)]
        self.done = True

    def program_started(self):
        pass


class Recorder(Model):
    def __init__(self, name):
        super().__init__()
        self.name, self.sent, self.answers = name, [], []

    def exchange(self, request, size):
        answer = super().exchange(request, size)
        kind, address, count = struct.unpack_from("<BHH", request, 1)
        note = f" 100 // {'write' if kind >> 7 else 'read'} {count} words at {address:04X}"
        self.sent.append(" ".join(f"{byte:03X}" for byte in request) + note)
        self.answers.append(" ".join(f"{byte:03X}" for byte in answer) + note)
        return answer

    def program_started(self):
        self.sent.append("101 // wait until the program is done")

    def save(self):
        Path(self.name + "_send.mem").write_text("\n".join(self.sent) + "\n")
        Path(self.name + "_answer_exp.mem").write_text("\n".join(self.answers) + "\n")


class Replay:
    tries = 1

    def __init__(self, path):
        self.answers = [bytes(int(byte, 16) for byte in answer.split()) for answer in Path(path).read_text().split("100\n")]

    def exchange(self, request, size):
        return self.answers.pop(0)

    def program_started(self):
        pass
