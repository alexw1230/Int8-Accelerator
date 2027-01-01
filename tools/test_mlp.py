"""Tests for mlp.py and mlp.asm, run with: python test_mlp.py"""
import isa
from mlp import draw, guess, load_digits, load_network, pack, run, scores, unpack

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

# a) normal: worked out by hand, the sums are 11 and -5, half of that is 5 and 0, then 5 * 3 + 0 * 4
check("scores", scores([([[1, -1], [2, -1], [3, 0]], 1), ([[3], [4]], None)], [[2, 3, 1]]), [[15]])

# b) edge: half of 260 is over the limit of 127
check("scores limit", scores([([[130]], 1), ([[1]], None)], [[2]]), [[127]])

# PACKING, 2 images with 20 inputs, 20 hidden units and 3 outputs, every value says where it came from
W1 = matrix(20, 20, lambda i, o: o - 4 * i)
W2 = matrix(20, 3, lambda i, o: i + 32 * o)
data, sums = pack([(W1, 9), (W2, None)], matrix(2, 20, lambda image, i: 32 * image + i))

# a) normal: 2 descriptions, 2 x 2 blocks and 2 x 1 blocks of weights, 2 x 2 lines of images, 2 x 2 lines for the hidden units
check("first layer", [data[line] for line in range(7)], [2, 2, 2, 128, 32, 136, 132])
check("second layer", [data[16 + line] for line in range(7)], [2, 2, 1, 132, 96, 136, 0])
check("where the sums go", sums, 136)

# b) normal: shift by 9, the biggest sum is 128 * 512 - 1. Byte 0 rotates 9 to the right, byte 3 15 to the left
check("limit", data[7], 0x0000FFFF_0000FFFF_0000FFFF_0000FFFF)
check("rotates", [data[line] & 0xFF for line in range(8, 12)], [9, 1, 25, 17])
check("bytes to keep", [data[line] & 0xFFFFFFFF for line in range(12, 16)], [0x7F, 0x7F00, 0x7F0000, 0x7F000000])

# c) normal: image 1, inputs 16 to 19, the rest is padding
check("image", data[128 + 2 + 1], 0x33323130)

# d) normal: first layer, inputs 4 to 7 and outputs 4 to 7, one output is -12 -16 -20 -24
check("weights", data[32 + 4 + 1], 0xEBEF_F3F7_EAEE_F2F6_E9ED_F1F5_E8EC_F0F4)

# e) normal: the scaling leaves hidden units 0 4 8 12 in the first 4 bytes, output 2 of them is 64 68 72 76
check("weights in the order of the scaling", data[96] >> 64 & 0xFFFFFFFF, 0x4C484440)

# f) normal: 20 outputs, image 1 output 17 is word 1 behind the first 16 outputs of both images
check("unpack", unpack({50 + 2 * 4 + 4: isa.pack([5, -6, 7, 8], 32)}, 50, 2, 20)[1][16:20], [5, -6, 7, 8])

# THE PROGRAM, on the reference model against the definition

# a) edge: around 0, around every step, around the limit, and the biggest sums there are. Every input goes straight to one unit
identity = matrix(16, 16, lambda i, o: int(i == o))
SUMS = [0, 1, -1, 7, 8, 9, -8, 15, 16, 127, -128, 100, 63, 64, 65, -64]
check("scaling small", run([(identity, 3), (identity, None)], [SUMS])[-1], [[max(value, 0) // 8 for value in SUMS]])
TIMES = matrix(16, 16, lambda i, o: 8 * (i == o))
check("scaling to the limit", run([(TIMES, 2), (identity, None)], [SUMS])[-1], [[min(max(2 * value, 0), 127) for value in SUMS]])
all_low = matrix(208, 16, lambda i, o: -128)
check("biggest sums", run([(all_low, 15), (all_low[:16], None)], [[-128] * 208])[-1], [[16 * 104 * -128] * 16])

# b) normal and edge: different shapes, values from -128 to 127 that do not repeat with the size of a block
SHAPES = {
    "one layer": (1, [16, 10]),
    "two layers": (4, [48, 32, 10]),
    "four layers": (3, [40, 35, 50, 20, 33]),  # more than 16 outputs at the end, and nothing is a multiple of 16
    "one value": (1, [1, 1, 1]),
}
for name, (images, sizes) in SHAPES.items():
    layers = [(matrix(inputs, outputs, lambda i, o: (i * 71 + o * 53 + 11) % 256 - 128), 8) for inputs, outputs in zip(sizes, sizes[1:])]
    layers[-1] = (layers[-1][0], None)
    values = matrix(images, sizes[0], lambda image, i: (image * 89 + i * 37) % 256 - 128)
    check(name, run(layers, values)[-1], scores(layers, values))

# THE DIGITS

# a) normal: as many as fit, the exact scores and at least 90 of the 96 digits right
network, (digits, labels) = load_network(), load_digits(96)
right = 0
for first in range(0, 96, 16):
    batch = digits[first:first + 16]
    got = run(network, batch)[-1]
    check(f"digits {first} to {first + 15}", got, scores(network, batch))
    right += sum(guess(row) == label for row, label in zip(got, labels[first:]))
check(f"{right} of 96 digits right", right >= 90, True)

# b) normal: nothing ever waits for data
check("stalls", run(network, digits[:1])[4][2], 0)

# c) edge: one more does not fit
try:
    pack(network, digits[:17])
    message = "it did"
except SystemExit as error:
    message = str(error)
check("too many digits", message, "does not fit, it needs 1044 lines and the data memory has 1024")

# d) normal: 14 lines with 2 characters for each pixel, 127 is the darkest
check("draw", draw([127] * 2 + [0] * 194).splitlines()[0], "####" + " " * 24)

print("------------------------------------------------")
print(f"{num_tests} tests, {num_errors} errors -> {'FAILURES' if num_errors else 'ALL PASSED'}")
print("------------------------------------------------")