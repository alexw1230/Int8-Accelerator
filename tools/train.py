"""Trains the digit network for mlp.py and turns it into int8.

python train.py         writes weights.json and digits.json into the mnist folder

Needs numpy. Downloads the MNIST digits into the mnist folder the first time, about 11 MB.

The network: 14x14 pixels, 48 hidden units with ReLU, 10 scores, the highest one is the answer.
Pixels are 0 to 127. The hidden units have a bias, which is done with 12 more inputs that are always 127:
they fill the row up to 208, and the processor doesn't need anything extra for it.
"""
import gzip
import json
import urllib.request
from pathlib import Path

import numpy as np

FOLDER = Path(__file__).resolve().parent.parent / "mnist"
URL = "https://raw.githubusercontent.com/fgnt/mnist/master/"
PIXELS, HIDDEN, SCORES = 14 * 14, 48, 10
BIAS_INPUTS = -PIXELS % 16
EPOCHS, BATCH, RATE = 60, 128, 0.002
SAMPLES = 96  # test images that go into the repo


# DATA

def read(name, header):
    path = FOLDER / name
    if not path.exists():
        print("downloading", name)
        urllib.request.urlretrieve(URL + name, path)
    return np.frombuffer(gzip.decompress(path.read_bytes()), np.uint8, offset=header)


def load(part):
    """the original 28x28 images, and what they show"""
    return read(f"{part}-images-idx3-ubyte.gz", 16).reshape(-1, 28, 28), read(f"{part}-labels-idx1-ubyte.gz", 8)


def shrink(images):
    """28x28 to rows of 14x14 pixels from 0 to 127"""
    return (images.reshape(-1, 14, 2, 14, 2).mean((2, 4)) / 2).astype(np.uint8).reshape(-1, PIXELS)


# TRAINING

def train(images, labels):
    """gradient descent with Adam, returns the weights of both layers and the bias of the hidden units

    every time an image is used it is moved by up to one pixel, so the network can't learn exact positions
    """
    rand = np.random.default_rng(0)
    moved = np.stack([shrink(np.roll(images, (down, right), (1, 2))) for down in (-1, 0, 1) for right in (-1, 0, 1)])
    answers = np.eye(SCORES, dtype=np.float32)[labels]
    params = [rand.normal(0, (2 / PIXELS) ** 0.5, (PIXELS, HIDDEN)).astype(np.float32), np.zeros(HIDDEN, np.float32),
              rand.normal(0, (2 / HIDDEN) ** 0.5, (HIDDEN, SCORES)).astype(np.float32)]
    means, squares = [0 * p for p in params], [0 * p for p in params]
    step, steps = 0, EPOCHS * -(-len(images) // BATCH)
    for epoch in range(EPOCHS):
        order = rand.permutation(len(images))
        for first in range(0, len(images), BATCH):
            pick = order[first:first + BATCH]
            x = moved[rand.integers(len(moved), size=len(pick)), pick] / np.float32(127)
            w1, bias, w2 = params
            # forward
            hidden = np.maximum(x @ w1 + bias, 0)
            scores = hidden @ w2
            chances = np.exp(scores - scores.max(1, keepdims=True))
            chances /= chances.sum(1, keepdims=True)
            # backward
            error2 = (chances - answers[pick]) / len(pick)
            error1 = error2 @ w2.T * (hidden > 0)
            grads = [x.T @ error1, error1.sum(0), hidden.T @ error2]
            # Adam, the steps get smaller towards the end
            step += 1
            rate = RATE * (1 + np.cos(np.pi * step / steps)) / 2
            for param, grad, mean, square in zip(params, grads, means, squares):
                mean += 0.1 * (grad - mean)
                square += 0.001 * (grad ** 2 - square)
                param -= rate * mean / (1 - 0.9 ** step) / (np.sqrt(square / (1 - 0.999 ** step)) + 1e-8)
        print(f"epoch {epoch + 1}: {100 * (chances.argmax(1) == labels[pick]).mean():.0f}% of the last batch right ", end="\r")
    print()
    return params


# INT8

def to_int8(weights):
    """the biggest weight becomes 127, returns the scale too"""
    scale = 127 / np.abs(weights).max()
    return np.rint(weights * scale).astype(np.int64), scale


def with_bias(images):
    return np.pad(images, ((0, 0), (0, BIAS_INPUTS)), constant_values=127)


def scale_down(sums, shift):
    """what the processor does between the layers: ReLU, divide by 2^shift, limit to 127"""
    return np.clip(sums >> shift, 0, 127)


def quantize(images, w1, bias, w2):
    """int8 weights, and the shift that loses the least, tried on the training images"""
    weights, scale = to_int8(w1)
    # each bias is spread over the 12 inputs, the sum of their weights is what counts
    total = np.rint(bias * scale).astype(np.int64)
    w1_int = np.vstack([weights, [(total + n) // BIAS_INPUTS for n in range(BIAS_INPUTS)]])
    w2_int, _ = to_int8(w2)
    sums = np.maximum(with_bias(images) @ w1_int, 0)
    loss = {shift: np.abs((scale_down(sums, shift) + 0.5) * 2 ** shift - sums).mean() for shift in range(16)}
    return w1_int, min(loss, key=loss.get), w2_int


def classify(images, w1, shift, w2):
    """with integers only, exactly like the processor"""
    return (scale_down(with_bias(images) @ w1, shift) @ w2).argmax(1)


def main():
    FOLDER.mkdir(exist_ok=True)
    images, labels = load("train")
    test_images, test_labels = load("t10k")
    w1, bias, w2 = train(images, labels)
    images, test_images = shrink(images).astype(np.int64), shrink(test_images).astype(np.int64)
    accuracy = 100 * ((np.maximum(test_images / 127 @ w1 + bias, 0) @ w2).argmax(1) == test_labels).mean()
    layers = quantize(images, w1, bias, w2)
    accuracy_int8 = 100 * (classify(test_images, *layers) == test_labels).mean()
    print(f"{len(test_labels)} test images: {accuracy:.2f}% right with floats, {accuracy_int8:.2f}% with int8")

    w1, shift, w2 = layers
    rows = lambda matrix: "[\n" + ",\n".join(json.dumps(row) for row in matrix.tolist()) + "]"
    (FOLDER / "weights.json").write_text(f'{{"shift": {shift},\n"w1": {rows(w1)},\n"w2": {rows(w2)}}}\n')
    digits = [[int(label), bytes(image.tolist()).hex()] for image, label in zip(test_images[:SAMPLES], test_labels)]
    (FOLDER / "digits.json").write_text("[\n" + ",\n".join(map(json.dumps, digits)) + "]\n")


if __name__ == "__main__":
    main()