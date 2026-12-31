"""Checks a new board step by step and stops at the first thing that is wrong.

python bringup.py COM5 --loopback     only the USB serial adapter, with its TXD and RXD connected to each other
python bringup.py COM5                the board, from "is anybody there" up to the matrix multiplies

The programs are the ones of mm_core_tb.
"""
import argparse
import random
import sys
from pathlib import Path

import host
import isa
from ports import SerialPort

PROGRAMS = ("main bringup allinstr endbuf fwd nofwd hazards memory random loops random_br dots random_dot").split()
SIZES = [(16, 16, 16), (32, 32, 32)]
SHAPES = [(1, 1, 1), (7, 13, 9), (5, 48, 48), (16, 16, 16), (1, 16, 16)]  # for the long test


class CountingPort(SerialPort):
    """a serial port that knows how many messages had to be sent again"""
    messages = resent = 0
    previous = None

    def exchange(self, request, size):
        self.messages += 1
        self.resent += request == self.previous
        self.previous = request
        return super().exchange(request, size)


def loopback(port):
    data = bytes(range(256)) * 4
    got = port.exchange(data, len(data))
    if got != data:
        sys.exit(f"{len(got)} of {len(data)} bytes came back" + (", some are wrong" if len(got) == len(data) else ""))
    print("the adapter works, all 1024 bytes came back right")


def memory(board, rounds=5):
    """fill the whole data memory with random values and read it back"""
    board.load([isa.HALT], {}, 0)
    rand = random.Random(1)
    for _ in range(rounds):
        words = [rand.getrandbits(32) for _ in range(4 * isa.DMEM_DEPTH)]
        board.write(host.DMEM, words)
        wrong = sum(a != b for a, b in zip(words, board.read(host.DMEM, len(words))))
        if wrong:
            sys.exit(f"memory: {wrong} of {len(words)} words are WRONG")


def result(name, counts, wrong):
    if wrong:
        sys.exit("\n".join([f"{name}: WRONG", *wrong[:5]]))
    return counts[0]


def main():
    parser = argparse.ArgumentParser(description="Checks a new board step by step")
    parser.add_argument("port", help="like COM5")
    parser.add_argument("--loopback", action="store_true", help="only test the adapter")
    parser.add_argument("--programs", type=Path, default=Path(__file__).resolve().parent.parent / "tb/programs", help="folder with the .mem files")
    parser.add_argument("--baud", type=int, default=host.BAUD)
    parser.add_argument("--rounds", type=int, default=100, help="matrix multiplies in the long test")
    args = parser.parse_args()
    port = CountingPort(args.port, args.baud)
    if args.loopback:
        return loopback(port)

    try:
        board = host.Board(port)
        print("1. the board answers, and its memories have the right size")
        memory(board)
        print("2. the data memory works")

        print("3. programs")
        for name in PROGRAMS:
            path = args.programs / f"{name}.mem"
            if path.exists():
                print(f"   {name}: {result(name, *host.run_program(port, path)[:2])} cycles")
            else:
                print(f"   {name}: skipped, there is no {path}")

        print("4. matrix multiplies")
        for size in SIZES:
            name = "x".join(map(str, size))
            cycles = [result(f"{program} {name}", *host.run_matmul(port, program, *size)[:2])
                      for program in ("mm_simple", "mm_tuned", "mm_int8")]
            times = ", ".join(f"{1e6 * count / host.CLK_HZ:.2f} us" for count in cycles)
            print(f"   {name}: simple, tuned and int8 take {times}. int8 is {cycles[1] / cycles[2]:.2f} times faster than tuned")

        for n in range(args.rounds):
            size = SHAPES[n % len(SHAPES)]
            result(f"round {n} {size}", *host.run_matmul(port, "mm_int8", *size)[:2])
        print(f"5. {args.rounds} more matrix multiplies are right")
    except host.BoardError as error:
        sys.exit(f"{error}\nbroken messages so far: {port.resent} of {port.messages}")
    print(f"everything works, {port.resent} of {port.messages} messages had to be sent again")


if __name__ == "__main__":
    main()
