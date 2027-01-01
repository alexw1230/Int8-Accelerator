"""Recognizes handwritten digits with a neural network that runs on the processor.

python mlp.py 16              the first 16 digits from digits.json, 16 is the most that fits at once
python mlp.py 16 --show       draws them too
python mlp.py 16 --compare    the same network without the int8 instructions

Runs on the reference model and checks every score. Writes mlp_16.mem, _exp.mem, _data.mem and _data_exp.mem for mm_core_tb.
The network comes from train.py, mlp.asm works for any number of layers and says what it expects in the data memory.
"""
import argparse
import json
import sys
from pathlib import Path

import asm
import isa
import matmul

FOLDER = Path(__file__).resolve().parent.parent / "mnist"
PROGRAM = matmul.PROGRAMS / "mlp.asm"
SIDE = 14  # pixels of an image in each direction
DESCRIPTION = 16  # lines that describe a layer


# A network is a list of layers (weights, shift), weights[input][output]. The last layer has no shift, its sums are the answer

def load_network():
    network = json.loads((FOLDER / "weights.json").read_text())
    return [(network["w1"], network["shift"]), (network["w2"], None)]


def load_digits(count):
    """returns (images, what they show), behind the pixels are the inputs that are always 127"""
    digits = json.loads((FOLDER / "digits.json").read_text())
    if not 1 <= count <= len(digits):
        sys.exit(f"digits.json has {len(digits)} digits, {count} is not possible")
    images = [list(bytes.fromhex(pixels)) + [127] * (-SIDE * SIDE % 16) for _, pixels in digits[:count]]
    return images, [label for label, _ in digits[:count]]


def scores(layers, images):
    """the answer straight from the definition, does not use anything from the packing below"""
    values = images
    for weights, shift in layers:
        values = matmul.multiply(values, weights)
        if shift is not None:
            values = [[min(max(value, 0) >> shift, 127) for value in row] for row in values]
    return values


# PACKING

def round_up(size):
    return -(-size // 16) * 16


def pack(layers, images):
    """data memory for mlp.asm, returns ({line: value}, where the scores start)"""
    # weights, 16 inputs and 16 outputs at a time like mm_int8
    lines, blocks = [], []
    for number, (weights, _) in enumerate(layers):
        weights = matmul.pad(weights, round_up(len(weights)), round_up(len(weights[0])))
        if number > 0:  # the scaling puts output 4 * line + word of the layer before into byte 4 * word + line
            weights = [weights[first + 4 * (byte % 4) + byte // 4] for first in range(0, len(weights), 16) for byte in range(16)]
        in_blocks, out_blocks, _, b_lines = matmul.pack_int8([], weights)
        blocks.append((in_blocks, out_blocks, DESCRIPTION * len(layers) + len(lines)))
        lines += b_lines

    # images, then room for what goes into the other layers, then the sums
    a_starts = [DESCRIPTION * len(layers) + len(lines)]
    lines += matmul.pack_int8(matmul.pad(images, len(images), 16 * blocks[0][0]), [[0] * 16] * 16 * blocks[0][0])[2]
    for in_blocks, _, _ in blocks:
        a_starts.append(a_starts[-1] + in_blocks * len(images))
    sums = a_starts.pop()
    size = sums + 4 * len(images) * blocks[-1][1]
    if size > isa.DMEM_DEPTH:
        sys.exit(f"does not fit, it needs {size} lines and the data memory has {isa.DMEM_DEPTH}")

    descriptions = []
    for number, (_, shift) in enumerate(layers):
        in_blocks, out_blocks, b_start = blocks[number]
        scaling = [0] * 10
        if shift is not None:
            every_word = lambda value: isa.pack([value] * 4, 32)
            scaling = [a_starts[number + 1], every_word((128 << shift) - 1),
                       *(every_word((shift - 8 * line) % 32) for line in range(4)), *(every_word(127 << 8 * line) for line in range(4))]
        descriptions += [len(images), in_blocks, out_blocks, a_starts[number], b_start, sums, *scaling]
    return dict(enumerate(descriptions + lines)), sums


def unpack(data, sums, images, outputs):
    """the scores out of the data memory, 16 outputs of every image and then the next 16"""
    return [[isa.signed(data.get(sums + 4 * (output // 16 * images + image) + output % 16 // 4, 0) >> 32 * (output % 4), 32)
             for output in range(outputs)] for image in range(images)]


def run(layers, images):
    """assemble, pack, run on the reference model, returns (program, data before, registers, data after, counters, scores)"""
    words = asm.assemble(PROGRAM.read_text())
    before, sums = pack(layers, images)
    regs, after, counts = isa.run([word for word, _, _ in words], before)
    return words, before, regs, after, counts, unpack(after, sums, len(images), len(layers[-1][0][0]))


def guess(row):
    return row.index(max(row))


# WHAT IT LOOKS LIKE

def draw(image):
    rows = [image[first:first + SIDE] for first in range(0, SIDE * SIDE, SIDE)]
    return "\n".join("".join(2 * " .:*#"[pixel * 5 // 128] for pixel in row) for row in rows)


def report(images, labels, guesses, show):
    if show:
        for image, number in zip(images, guesses):
            print(draw(image), f"\nthis is a {number}\n")
    print("digits ", *labels)
    print("guesses", *guesses)
    print(f"{sum(a == b for a, b in zip(labels, guesses))} of {len(labels)} right")


def tuned_cycles(layers, images):
    """only the two matrix multiplies with mm_tuned, that is less than the whole network because nothing scales the sums
    the int16 weights need twice the space, so this gets a bigger data memory than the processor has
    """
    isa.DMEM_DEPTH *= 4
    layer = [[1] * len(layers[1][0])] * len(images)  # the time does not depend on the values
    cycles = [matmul.run("mm_tuned", a, weights)[4][0] for a, (weights, _) in zip((images, layer), layers)]
    isa.DMEM_DEPTH //= 4
    return sum(cycles)


def main():
    parser = argparse.ArgumentParser(description="Recognizes digits on the reference model of the processor")
    parser.add_argument("count", type=int, help="how many digits")
    parser.add_argument("--show", action="store_true", help="draw the digits")
    parser.add_argument("--compare", action="store_true", help="count the cycles without the int8 instructions")
    args = parser.parse_args()

    layers, (images, labels) = load_network(), load_digits(args.count)
    words, before, regs, after, counts, got = run(layers, images)
    if got != scores(layers, images):
        sys.exit("the scores are WRONG")
    matmul.save(f"mlp_{args.count}", words, before, regs, after)

    report(images, labels, [guess(row) for row in got], args.show)
    cycles, retired, stalls, branches, mispredicts = counts
    print(f"all scores are right, {cycles} cycles, {cycles / args.count:.0f} for each digit")
    print(f"{retired} retired, {stalls} stalls, {branches} branches, {mispredicts} mispredicts")
    if args.compare:
        tuned = tuned_cycles(layers, images)
        print(f"{tuned} cycles without the int8 instructions, {tuned / cycles:.2f} times as many")


if __name__ == "__main__":
    main()