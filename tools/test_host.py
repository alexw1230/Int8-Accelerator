"""Tests for host.py and ports.py without a board, run with: python test_host.py"""
import os
import tempfile
from pathlib import Path

import asm
import host
import isa
from ports import Model, Recorder, Replay, message

num_tests = num_errors = 0


def check(name, got, expected):
    global num_tests, num_errors
    num_tests += 1
    num_errors += got != expected
    print("PASS" if got == expected else "FAIL", name)
    if got != expected:
        print("    got", got)
        print("    exp", expected)


def error(function, *args):
    """the message of the error it ends with"""
    try:
        function(*args)
    except host.BoardError as problem:
        return str(problem)


def flip(data, n):
    """one wrong bit in byte n"""
    return data[:n] + bytes([data[n] ^ 4]) + data[n + 1:]


class Bad(Model):
    """a model where things go wrong, faults is {number of the message: what happens to it}"""
    tries = 5

    def __init__(self, faults):
        super().__init__()
        self.faults, self.count = faults, 0

    def exchange(self, request, size):
        self.count += 1
        fault = self.faults.get(self.count)
        if fault == "request lost":
            return b""
        if fault == "request wrong":
            return super().exchange(flip(request, len(request) // 2), size)
        answer = super().exchange(request, size)
        if fault == "answer lost":
            return b""
        if fault == "answer wrong":
            return flip(answer, len(answer) // 2)
        if fault == "answer cut":
            return answer[:-1]
        if fault == "old answer":  # right in itself, but it belongs to an earlier message
            return message(0x5A, answer[1] ^ 1, answer[2:-2])
        return answer


FAULTS = ("request lost", "request wrong", "answer lost", "answer wrong", "answer cut", "old answer")
words = lambda source: [word for word, _, _ in asm.assemble(source)]

# MESSAGES

# a) normal: read 4 words at 4190 with tag 4, the bytes host_link answered in Vivado
check("message", message(0xA5, 0x04, bytes([0x90, 0x41, 0x04, 0x00])).hex(), "a504904104 00b8cc".replace(" ", ""))

# b) normal and edge: one word, the biggest message and one more, all come back
board = host.Board(Model())
for size in (1, 512, 513):
    values = [n * 0x01234567 & 0xFFFFFFFF for n in range(size)]
    board.write(host.DMEM + 8, values)
    check(f"{size} words", board.read(host.DMEM + 8, size), values)

# c) normal: lines, word 0 is the low one
board.load([isa.HALT], {1: 0x00000004_00000003_00000002_00000001}, 2)
check("lines", (board.read(host.DMEM + 4, 4), board.data(1, 1)), ([1, 2, 3, 4], {1: 0x00000004_00000003_00000002_00000001}))

# PROGRAMS

# a) normal: a matrix multiply, the counters are the ones from Vivado
check("mm_int8", host.run_matmul(Model(), "mm_int8", 16, 16, 16)[:2], ((423, 416, 0, 18, 3), []))

# b) edge: sizes that need padding
check("padded", host.run_matmul(Model(), "mm_tuned", 7, 13, 9)[1], [])

# c) normal and edge: digits, 16 and then 4 more, the weights are only sent once for 32 of them
check("digits", host.run_digits(Model(), 20)[1::2], ([], [7, 2, 1, 0, 4, 1, 4, 9, 5, 9, 0, 6, 9, 0, 1, 5, 9, 7, 3, 4]))
port = Recorder("digits")
counts, wrong, _, _ = host.run_digits(port, 32)
check("32 digits", (counts, wrong), ((2 * 20866, 2 * 20805, 0, 2 * 771, 2 * 57), []))
once, again, _ = "\n".join(port.sent).split("101 // wait until the program is done")
first, second = ([int(line.split()[-4]) for line in part.splitlines() if "words at 4" in line and "write" in line] for part in (once, again))
check("weights sent once", (sum(first), sum(second) <= 4 * 16 * 13), (4 * (32 + 672 + 208), True))

# d) normal: two programs after each other on the same board
board.load(words("LI $1, 0, 7\nST $1, 5($0)"), {}, 8)
first = board.run()
board.load(words("LD $1, 5($0)\nADDI $1, $1, 1\nST $1, 6($0)"), {5: 41}, 8)
second = board.run()
check("one after another", (first[1], second[1], board.data(5, 2), board.starts()), (3, 4, {5: 41, 6: 42}, 2))

# e) edge: a program that never ends is stopped, and the board still works
board.load(words("loop: J loop"), {}, 1)
check("never ends", (error(board.run, 0.01), board.port.running), ("the program was stopped, it was not done after 0.01 s", False))
board.load(words("NOP"), {}, 1)
check("after it", board.run()[1], 2)

# THINGS GOING WRONG

# a) edge: anything wrong with any one message, 8 of them in a small matrix multiply
clean = Bad({})
good = host.run_matmul(clean, "mm_int8", 1, 16, 16)[:2]
check("messages", clean.count, 8)
for fault in FAULTS:
    results = []
    for n in range(1, clean.count + 1):
        port = Bad({n: fault})
        results.append(host.run_matmul(port, "mm_int8", 1, 16, 16)[:2] == good and port.starts == 1)  # never started twice
    check(fault, results, [True] * clean.count)

# b) edge: the start gets lost and the next one too
start = 6
port = Bad({start: "request lost", start + 2: "request lost"})
check("start lost twice", (host.run_matmul(port, "mm_int8", 1, 16, 16)[:2] == good, port.starts), (True, 1))

# c) edge: nobody there
check("no board", error(host.Board, Bad({n: "request lost" for n in range(1, 99)})), "no good answer to read 1 words at 8006")

# d) edge: a wrong value in C and in the counters is noticed
port = Model()
port.start = lambda: (Model.start(port), port.words.__setitem__(4 * 40, port.words[4 * 40] ^ 1), setattr(port, "counters", (1, 2, 3, 4, 5)))
check("wrong results", host.run_matmul(port, "mm_int8", 16, 16, 16)[1],
      ["C is WRONG", "the counters are (1, 2, 3, 4, 5) and should be (423, 416, 0, 18, 3)"])

# FILES

os.chdir(tempfile.mkdtemp())
here = Path(host.__file__).parent
port = Recorder("test")
host.run_matmul(port, "mm_int8", 16, 16, 16)
port.save()
sent, answers = Path("test_send.mem").read_text().splitlines(), Path("test_answer_exp.mem").read_text().splitlines()

# a) normal: one answer for each message, and one wait for the program
check("recorded", (len(sent), len(answers), sent.count("101 // wait until the program is done")), (9, 8, 1))

# b) normal: mm_system_tb writes the same answers without the notes, one byte on a line
lines = [f"{int(byte, 16):02x}" if byte != "100" else byte for line in answers for byte in line.split("//")[0].split()]
Path("answer.txt").write_text("\n".join(lines) + "\n")
check("replayed", host.run_matmul(Replay("answer.txt"), "mm_int8", 16, 16, 16)[:2], ((423, 416, 0, 18, 3), []))

# c) edge: an answer with a wrong byte
lines[-10] = "00" if lines[-10] != "00" else "01"
Path("answer.txt").write_text("\n".join(lines) + "\n")
check("wrong byte", error(host.run_matmul, Replay("answer.txt"), "mm_int8", 16, 16, 16), "no good answer to read 256 words at 40A0")

# d) normal: any program, with everything in the data memory
Path("small.mem").write_text("".join(asm.mem_line(n, *entry) for n, entry in enumerate(asm.assemble("LD $1, 3($0)\nST $1, 1000($0)"))))
Path("small_data.mem").write_text("@003 0123_4567_89AB_CDEF_0123_4567_89AB_CDEF\n")
check("program", host.run_program(Model(), Path("small.mem"))[:2], ((7, 3, 0, 0, 0), []))

print("------------------------------------------------")
print(f"{num_tests} tests, {num_errors} errors -> {'FAILURES' if num_errors else 'ALL PASSED'}")
print("------------------------------------------------")