"""Matrix multiply tool: packs two int8 matrices into the data memory and checks what the program made of them.

python matmul.py mm_tuned 16 16 16      C (16 x 16) = A (16 x 16) * B (16 x 16), rows, inner size, columns

The programs are in the assembly folder. Writes mm_tuned_16x16x16.mem, _exp.mem, _data.mem and _data_exp.mem for mm_core_tb.
The matrices are random but the same every time.

What the programs find in the data memory, one number per line:
0 rows of A    1 blocks of k    2 blocks of columns    3 where A starts    4 where B starts    5 where C starts
6 lines in a row of C    7 scratch
C comes out as int32, 4 columns in a line, row after row.
"""
import random
import sys
from pathlib import Path

import asm
import isa

HEADER = 8
PROGRAMS = Path(__file__).resolve().parent.parent / "assembly"


def multiply(a, b):
    """the answer straight from the definition, does not use anything from the packing below"""
    return [[sum(row[k] * b[k][col] for k in range(len(b))) for col in range(len(b[0]))] for row in a]


def example(rows, inner, cols):
    """two random matrices, the same ones every time"""
    rand = random.Random(1231)
    a = [[rand.randrange(-128, 128) for _ in range(inner)] for _ in range(rows)]
    b = [[rand.randrange(-128, 128) for _ in range(cols)] for _ in range(inner)]
    return a, b


def pad(matrix, rows, cols):
    """zeros added at the bottom and on the right"""
    return [row + [0] * (cols - len(row)) for row in matrix] + [[0] * cols for _ in range(rows - len(matrix))]


# PACKING
# the original instructions have no int8 multiply, so everything is widened to int16 for them
# SIMALS and SIMAHS do two values of k per word, so k always goes in pairs: the even one low and the odd one high

def a_pair(a, row, k):
    """two values from a row of A, in all 4 words"""
    return isa.pack([a[row][k], a[row][k + 1]] * 4, 16)


def b_pair(b, k, col):
    """two rows of B for 4 columns, a column in each word"""
    return isa.pack([b[k + half][col + word] for word in range(4) for half in range(2)], 16)


def pack_simple(a, b):
    """A row after row, B 4 columns after 4 columns"""
    rows, inner, cols = len(a), len(b), len(b[0])
    a_lines = [a_pair(a, row, k) for row in range(rows) for k in range(0, inner, 2)]
    b_lines = [b_pair(b, k, col) for col in range(0, cols, 4) for k in range(0, inner, 2)]
    return inner // 2, cols // 4, a_lines, b_lines


def pack_tuned(a, b):
    """blocks of 8 k and 16 columns, a block of B is the 16 lines that stay in registers"""
    rows, inner, cols = len(a), len(b), len(b[0])
    a_lines = [a_pair(a, row, block + k) for block in range(0, inner, 8) for row in range(rows) for k in range(0, 8, 2)]
    b_lines = [b_pair(b, block + k, first + col) for first in range(0, cols, 16) for block in range(0, inner, 8)
               for k in range(0, 8, 2) for col in range(0, 16, 4)]
    return inner // 8, cols // 16, a_lines, b_lines


def pack_int8(a, b):
    """for DP4SB, blocks of 16 k and 16 columns, a block of B is the 16 lines that stay in registers
    A is just its rows, a line of B has 4 k for 4 columns, a column in each word
    """
    rows, inner, cols = len(a), len(b), len(b[0])
    a_lines = [isa.pack(a[row][block:block + 16], 8) for block in range(0, inner, 16) for row in range(rows)]
    b_lines = [isa.pack([b[block + k + byte][first + col + word] for word in range(4) for byte in range(4)], 8)
               for first in range(0, cols, 16) for block in range(0, inner, 16)
               for k in range(0, 16, 4) for col in range(0, 16, 4)]
    return inner // 16, cols // 16, a_lines, b_lines


PACK = {"mm_simple": pack_simple, "mm_tuned": pack_tuned, "mm_int8": pack_int8}


def pack(program, a, b):
    """data memory for a program, returns ({line: value}, where C starts)"""
    inner, cols = -(-len(b) // 16) * 16, -(-len(b[0]) // 16) * 16  # up to the next multiple of 16
    k_blocks, col_blocks, a_lines, b_lines = PACK[program](pad(a, len(a), inner), pad(b, inner, cols))
    b_start = HEADER + len(a_lines)
    c_start = b_start + len(b_lines)
    size = c_start + len(a) * cols // 4
    if size > isa.DMEM_DEPTH:
        sys.exit(f"does not fit, it needs {size} lines and the data memory has {isa.DMEM_DEPTH}")
    header = [len(a), k_blocks, col_blocks, HEADER, b_start, c_start, cols // 4, 0]
    return dict(enumerate(header + a_lines + b_lines)), c_start


def unpack(data, c_start, rows, cols):
    """C out of the data memory, without the columns that were only padding"""
    stride = -(-cols // 16) * 4
    return [[isa.signed(data.get(c_start + row * stride + col // 4, 0) >> 32 * (col % 4), 32) for col in range(cols)]
            for row in range(rows)]


def run(program, a, b):
    """assemble, pack, run on the reference model, returns (program, data before, registers, data after, counters, C)"""
    words = asm.assemble((PROGRAMS / (program + ".asm")).read_text())
    before, c_start = pack(program, a, b)
    regs, after, counts = isa.run([word for word, _, _ in words], before)
    return words, before, regs, after, counts, unpack(after, c_start, len(a), len(b[0]))


def save(name, words, before, regs, after):
    """the 4 files mm_core_tb needs for a program"""
    Path(name + ".mem").write_text("".join(asm.mem_line(slot, *entry) for slot, entry in enumerate(words)))
    Path(name + "_exp.mem").write_text(isa.regs_text(regs))
    Path(name + "_data.mem").write_text(isa.data_text(before))
    Path(name + "_data_exp.mem").write_text(isa.data_text(after))


def main():
    if len(sys.argv) != 5 or sys.argv[1] not in PACK:
        sys.exit(f"usage: python matmul.py {'|'.join(PACK)} rows inner columns")
    program, (rows, inner, cols) = sys.argv[1], map(int, sys.argv[2:])
    a, b = example(rows, inner, cols)
    words, before, regs, after, counts, c = run(program, a, b)
    if c != multiply(a, b):
        sys.exit("C is WRONG")

    name = f"{program}_{rows}x{inner}x{cols}"
    save(name, words, before, regs, after)
    cycles, retired, stalls, branches, mispredicts = counts
    print(f"{name}: C is right, {cycles} cycles, {rows * inner * cols / cycles:.2f} multiply-adds per cycle")
    print(f"{retired} retired, {stalls} stalls, {branches} branches, {mispredicts} mispredicts")


if __name__ == "__main__":
    main()