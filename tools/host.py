"""Runs programs on the processor through its serial port.

python host.py mm_int8 16 16 16 --port COM5     matrix multiply on the board: rows, inner size, columns
python host.py mlp 96 --port COM5               recognizes digits, 96 is all there are in digits.json. --show draws them
python host.py loops.mem --port COM5            any program, starts with loops_data.mem if there is one

All of them check the results and the counters against isa.py, and the matrix and the digits also against the definition.

Without a board the same thing goes through the simulator:
python host.py mm_int8 16 16 16 --record              writes mm_int8_16x16x16_send.mem and _answer_exp.mem for mm_system_tb
python host.py mm_int8 16 16 16 --check ANSWER.txt    checks the mm_int8_16x16x16_answer.txt that mm_system_tb wrote
"""
import argparse
import struct
import sys
import time
from pathlib import Path

import isa
import matmul
import mlp
from ports import Recorder, Replay, SerialPort, message

CLK_HZ = 100_000_000
BAUD = 1_000_000  # both have to match board_params_pkg

# addresses, one is a 32 bit word, see host_bus_pkg
IMEM, DMEM, CONTROL, SIZES = 0x0000, 0x4000, 0x8000, 0x8006
MSG_WORDS = 512
DIGITS = 16  # that is how many fit at once


class BoardError(Exception):
    pass


class Board:
    def __init__(self, port):
        self.port, self.tag = port, 0
        sizes, = self.read(SIZES, 1)
        if sizes >> 16 != isa.DMEM_DEPTH:
            raise BoardError(f"the board has {sizes >> 16} lines of data memory, isa.py has {isa.DMEM_DEPTH}")

    # MESSAGES

    def exchange(self, write, address, count, data=b"", tries=None):
        """one message and its answer, sent again if anything about the answer is wrong"""
        self.tag = (self.tag + 1) % 128
        kind = write << 7 | self.tag
        request = message(0xA5, kind, struct.pack("<HH", address, count) + data)
        size = 4 if write else 4 + 4 * count
        for _ in range(tries or self.port.tries):
            answer = self.port.exchange(request, size)
            if answer == message(0x5A, kind, answer[2:-2]):
                return answer[2:-2]
        raise BoardError(f"no good answer to {'write' if write else 'read'} {count} words at {address:04X}")

    def write(self, address, words):
        for n in range(0, len(words), MSG_WORDS):
            part = words[n:n + MSG_WORDS]
            self.exchange(True, address + n, len(part), struct.pack(f"<{len(part)}I", *part))

    def read(self, address, count):
        words = []
        for n in range(0, count, MSG_WORDS):
            size = min(count - n, MSG_WORDS)
            words += struct.unpack(f"<{size}I", self.exchange(False, address + n, size))
        return words

    # PROGRAMS

    def load(self, program, data, lines):
        """program and the first lines of the data memory, data is {line: value}"""
        self.write(CONTROL, [0])  # the memories only listen while nothing runs
        self.write(IMEM, program)
        self.load_data(data, 0, lines)

    def load_data(self, data, first, lines):
        self.write(DMEM + 4 * first, [word for n in range(lines) for word in isa.lanes(data.get(first + n, 0), 32)])

    def starts(self):
        return self.read(CONTROL, 1)[0] >> 16

    def run(self, limit=10):
        """start and wait until it is done, returns (cycles, retired, stalls, branches, mispredicts)"""
        before = self.starts()
        for _ in range(self.port.tries):
            try:
                self.exchange(True, CONTROL, 1, struct.pack("<I", 1), tries=1)
                break
            except BoardError:
                # if only the answer got lost, starting again would run it twice
                if self.starts() != before:
                    break
        else:
            raise BoardError("the program does not start")
        self.port.program_started()
        end = time.monotonic() + limit
        while not (state := self.read(CONTROL, 6))[0] & 1:
            if time.monotonic() > end:
                self.write(CONTROL, [0])
                raise BoardError(f"the program was stopped, it was not done after {limit} s")
        return tuple(state[1:])

    def data(self, first, lines):
        """lines of the data memory as {line: value}"""
        words = self.read(DMEM + 4 * first, 4 * lines)
        return {first + n: isa.pack(words[4 * n:4 * n + 4], 32) for n in range(lines)}


# WHAT TO RUN, each one returns the counters, a list of what is wrong, and the seconds it took from the first message on

def run_matmul(port, program, rows, inner, cols):
    a, b = matmul.example(rows, inner, cols)
    words, before, _, _, expected, _ = matmul.run(program, a, b)
    c_start, stride = before[5], before[6]
    begin = time.perf_counter()
    board = Board(port)
    board.load([word for word, _, _ in words], before, c_start)
    counts = board.run()
    c = matmul.unpack(board.data(c_start, rows * stride), c_start, rows, cols)
    seconds = time.perf_counter() - begin
    wrong = [] if c == matmul.multiply(a, b) else ["C is WRONG"]
    return counts, wrong + check_counts(counts, expected), seconds


def run_digits(port, count):
    """16 at a time, the program and the weights are only sent once. The counters are added up, returns the guesses too"""
    layers, (images, _) = mlp.load_network(), mlp.load_digits(count)
    batches = [images[n:n + DIGITS] for n in range(0, count, DIGITS)]
    expected = [mlp.run(layers, batch) for batch in batches]
    begin = time.perf_counter()
    board, there, counts, got = Board(port), {}, [], []
    for batch, (words, before, _, _, _, _) in zip(batches, expected):
        if not there:
            board.load([word for word, _, _ in words], before, len(before))
        else:
            changed = [line for line in before if before[line] != there.get(line)]
            board.load_data(before, changed[0], changed[-1] - changed[0] + 1)
        there, sums = before, before[5]
        counts.append(board.run())
        got += mlp.unpack(board.data(sums, 4 * len(batch)), sums, len(batch), len(layers[-1][0][0]))
    seconds = time.perf_counter() - begin
    wrong = [] if got == mlp.scores(layers, images) else ["the scores are WRONG"]
    total = lambda runs: tuple(map(sum, zip(*runs)))
    return total(counts), wrong + check_counts(total(counts), total(run[4] for run in expected)), seconds, [mlp.guess(row) for row in got]


def run_program(port, path):
    program, data_file = isa.read_program(path), path.with_name(path.stem + "_data.mem")
    data = isa.read_data(data_file) if data_file.exists() else {}
    _, after, expected = isa.run(program, data)
    begin = time.perf_counter()
    board = Board(port)
    board.load(program + [isa.HALT], data, isa.DMEM_DEPTH)
    counts = board.run()
    got = board.data(0, isa.DMEM_DEPTH)
    seconds = time.perf_counter() - begin
    wrong = [f"line {n} is {isa.hex_groups(got[n])} and should be {isa.hex_groups(after.get(n, 0))}"
             for n in got if got[n] != after.get(n, 0)]
    return counts, wrong + check_counts(counts, expected), seconds


def check_counts(counts, expected):
    return [] if counts == expected else [f"the counters are {counts} and should be {expected}"]


def main():
    parser = argparse.ArgumentParser(description="Runs programs on the processor through its serial port")
    parser.add_argument("program", help=f"{', '.join(matmul.PACK)}, mlp, or a .mem file")
    parser.add_argument("size", type=int, nargs="*", help="rows, inner size and columns, or how many digits")
    how = parser.add_mutually_exclusive_group(required=True)
    how.add_argument("--port", help="serial port of the board, like COM5")
    how.add_argument("--record", action="store_true", help="write the files for mm_system_tb")
    how.add_argument("--check", metavar="ANSWER", help="the answer file from mm_system_tb")
    parser.add_argument("--baud", type=int, default=BAUD)
    parser.add_argument("--show", action="store_true", help="draw the digits")
    args = parser.parse_args()
    is_matmul, is_mlp = args.program in matmul.PACK, args.program == "mlp"
    if len(args.size) != (3 if is_matmul else 1 if is_mlp else 0):
        parser.error("a matrix program needs 3 sizes, mlp needs the number of digits, and other programs take no sizes")

    name = "_".join([Path(args.program).stem, "x".join(map(str, args.size))]) if args.size else Path(args.program).stem
    try:
        port = SerialPort(args.port, args.baud) if args.port else Replay(args.check) if args.check else Recorder(name)
        if is_mlp:
            counts, wrong, seconds, guesses = run_digits(port, *args.size)
        elif is_matmul:
            counts, wrong, seconds = run_matmul(port, args.program, *args.size)
        else:
            counts, wrong, seconds = run_program(port, Path(args.program))
    except BoardError as error:
        sys.exit(f"{name}: {error}")
    if args.record:
        port.save()
        print(f"{name}_send.mem and {name}_answer_exp.mem are ready for mm_system_tb")
        return
    if wrong:
        sys.exit("\n".join([f"{name}: WRONG", *wrong]))

    if is_mlp:
        mlp.report(*mlp.load_digits(*args.size), guesses, args.show)
    cycles, retired, stalls, branches, mispredicts = counts
    print(f"{name}: everything is right, {cycles} cycles = {1e6 * cycles / CLK_HZ:.2f} us at {CLK_HZ // 1_000_000} MHz")
    print(f"{retired} retired, {stalls} stalls, {branches} branches, {mispredicts} mispredicts")
    if is_matmul:
        macs = args.size[0] * args.size[1] * args.size[2]
        print(f"{macs / cycles:.2f} multiply-adds per cycle")
    if is_mlp:
        print(f"{cycles / args.size[0]:.0f} cycles for each digit")
    if args.port:
        print(f"{1000 * seconds:.0f} ms with sending and reading everything")


if __name__ == "__main__":
    main()