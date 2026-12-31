"""Tests for matmul.py and the matrix multiply programs, run with: python test_matmul.py"""
import isa
from matmul import PACK, multiply, pack, run, unpack

num_tests = num_errors = 0


def check(name, got, expected):
    global num_tests, num_errors
    num_tests += 1
    num_errors += got != expected
    print("PASS" if got == expected else "FAIL", name)
    if got != expected:
        print("    got", got)
        print("    exp", expected)


def matrix(rows, cols, value):
    return [[value(row, col) for col in range(cols)] for row in range(rows)]


# THE ANSWER

# a) normal: worked out by hand
check("multiply", multiply([[1, 2, 3], [4, 5, 6]], [[1, -1], [2, 0], [3, 1]]), [[14, 2], [32, 2]])

# PACKING, A holds 16 * row + k and B holds column - 8 * k, so every value says where it came from
A = matrix(3, 16, lambda row, k: 16 * row + k)
B = matrix(16, 32, lambda k, col: col - 8 * k)

# a) normal: the header, A is 3 * 8 lines and B is 8 * 8
simple, simple_c = pack("mm_simple", A, B)
tuned, tuned_c = pack("mm_tuned", A, B)
int8, int8_c = pack("mm_int8", A, B)
check("header simple", [simple[line] for line in range(8)], [3, 8, 8, 8, 32, 96, 8, 0])
check("header tuned", [tuned[line] for line in range(8)], [3, 2, 2, 8, 32, 96, 8, 0])
check("header int8", [int8[line] for line in range(8)], [3, 1, 2, 8, 11, 43, 8, 0])

# b) normal: A row 1, k 10 and 11 is 26 and 27 in every word
# simple: 8 lines a row, tuned: second block of k, 4 lines a row
A_LINE = 0x001B_001A_001B_001A_001B_001A_001B_001A
check("A simple", simple[8 + 1 * 8 + 5], A_LINE)
check("A tuned", tuned[8 + 1 * 12 + 1 * 4 + 1], A_LINE)

# int8: a line for each row, 16 to 31
check("A int8", int8[8 + 1], 0x1F1E_1D1C_1B1A_1918_1716_1514_1312_1110)

# c) normal: B k 10 and 11, columns 20 to 23, that is -60 to -57 low and -68 to -65 high
# simple: 8 lines for every 4 columns, tuned: second 16 columns, second block of k, second pair, second 4 columns
B_LINE = 0xFFBF_FFC7_FFBE_FFC6_FFBD_FFC5_FFBC_FFC4
check("B simple", simple[32 + 5 * 8 + 5], B_LINE)
check("B tuned", tuned[32 + 1 * 32 + 1 * 16 + 1 * 4 + 1], B_LINE)

# int8: k 8 to 11, columns 20 to 23, a column goes -44 -52 -60 -68. second 16 columns, third 4 k, second 4 columns
check("B int8", int8[11 + 1 * 16 + 2 * 4 + 1], 0xBFC7_CFD7_BEC6_CED6_BDC5_CDD5_BCC4_CCD4)

# d) normal: C row 1, column 6 is word 2 of the second line, 4 lines a row
check("unpack", unpack({50 + 4 + 1: isa.pack([5, 6, -7, 8], 32)}, 50, 2, 16)[1][4:8], [5, 6, -7, 8])

# THE PROGRAMS, on the reference model against the definition
SHAPES = {
    "one block": (16, 16, 16),
    "every loop": (5, 48, 48),
    "one row": (1, 16, 16),
    "padded": (7, 13, 9),  # k and columns are not a multiple of 16
    "one value": (1, 1, 1),
}
for program in PACK:
    # a) normal and edge: different sizes, values from -128 to 127 that do not repeat with the size of a block
    for name, (rows, inner, cols) in SHAPES.items():
        a = matrix(rows, inner, lambda row, k: (row * 89 + k * 37) % 256 - 128)
        b = matrix(inner, cols, lambda k, col: (k * 71 + col * 53 + 11) % 256 - 128)
        check(f"{program} {name}", run(program, a, b)[-1], multiply(a, b))

    # b) edge: the biggest sum there is, every product is -128 * -128
    a = b = matrix(16, 16, lambda row, col: -128)
    check(f"{program} biggest", run(program, a, b)[-1], matrix(16, 16, lambda row, col: 16 * 16384))

print("------------------------------------------------")
print(f"{num_tests} tests, {num_errors} errors -> {'FAILURES' if num_errors else 'ALL PASSED'}")
print("------------------------------------------------")
