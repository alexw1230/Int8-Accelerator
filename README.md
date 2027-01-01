# Int8 Accelerator

A 5-stage pipelined SIMD processor in SystemVerilog, built to speed up int8 matrix multiplication for neural networks. It can run a small network that recognizes handwritten digits. The repo includes an assembler, a cycle-accurate Python model, and tools for loading and running programs from a PC over UART.

This project started in my Computer Architecture class and has grown since then. It is fully working in simulation. The Vivado build for a Zynq-7020 meets timing at 100 MHz, but it hasn't been tested on a physical board yet.

![Block diagram](img/block.png)

## Features

- 5-stage pipeline with full forwarding
- 32 general-purpose registers, 128 bits each
- Int8 dot product instructions that do 16 multiply-adds at once
- 2-bit branch predictor with 32 entries
- Block RAM instruction and data memories
- Performance counters for cycles, stalls, branches, and mispredicts
- UART link to a PC with CRC error checking

## How It Works

### The Problem

Every value in a matrix multiply is a long sum of products. With the original instructions, each instruction can only do 4 multiply-adds, because int8 values have to be widened to 16 bits first. That also doubles the memory they take up.

### The Int8 Instructions

A 128-bit register can hold 16 int8 values, or four 32-bit sums. The two custom instructions multiply 16 pairs of int8 values and add the products to four running sums, 4 products each:

| Instruction | What gets multiplied | Used for |
|---|---|---|
| `DP4S rd, rs1, rs2, rs3` | Each group of 4 values in `rs2` with the matching group in `rs3` | Dot products |
| `DP4SB rd, rs1, rs2, rs3, n` | Each group of 4 values in `rs2` with the same group `n` of `rs3` | Matrix multiplies |

`rs1` holds the running sums and `rd` gets the new ones. They are usually the same register. Each sum is 32 bits and saturates instead of overflowing.

Here is `DP4SB $8, $8, $20, $12, 1`, where group 1 of `$12` is `10 20 30 40`:

| Group | `$20` | Products with `10 20 30 40` | `$8` before | `$8` after |
|---|---|---|---|---|
| 0 | `1 2 3 4` | 10 + 40 + 90 + 160 = 300 | 100 | 400 |
| 1 | `5 6 7 8` | 50 + 120 + 210 + 320 = 700 | 200 | 900 |
| 2 | `-1 -2 -3 -4` | -10 - 40 - 90 - 160 = -300 | 300 | 0 |
| 3 | `0 0 0 10` | 0 + 0 + 0 + 400 = 400 | 400 | 800 |

### Matrix Multiply

To calculate C = A × B, one register holds 16 values from a row of A, and 16 registers hold a 16×16 block of B. Each group in a B register belongs to a different column, so one `DP4SB` works on four values of C at once:

```
DP4SB $8, $8, $20, $12, 1     # columns 0 to 3
DP4SB $9, $9, $21, $12, 1     # columns 4 to 7
DP4SB $10, $10, $22, $12, 1   # columns 8 to 11
DP4SB $11, $11, $23, $12, 1   # columns 12 to 15
```

16 of these do 256 multiply-adds. The original instructions would need 64. The block of B stays in registers while every row of A goes past it, so it only has to be loaded once.

### In the Pipeline

The 16 multiplies happen in Execute, and the products are added to the running sums in Memory. The next instruction only needs the sums when it gets to Memory, and by then they can be forwarded from Write Back. That's why a chain of these instructions never stalls, even when each one depends on the one before.

## Instruction Set

All instructions are 32 bits wide. Unless noted, they work on every lane of a register at once.

| Instruction | Description |
|---|---|
| **Int8** | |
| `DP4S` | Adds 16 int8 products to four 32-bit sums |
| `DP4SB` | Same, but all four sums use the same group of 4 values from the last register |
| **Multiply-add** | |
| `SIMALS`, `SIMAHS` | Multiply the low or high 16 bits of each word and add |
| `SIMSLS`, `SIMSHS` | Same, but subtract |
| `SLMALS`, `SLMAHS` | Multiply the low or high 32 bits of each 64-bit lane and add |
| `SLMSLS`, `SLMSHS` | Same, but subtract |
| `MLHU`, `MLHCU` | Unsigned 16-bit multiply, by a register or a constant |
| **Arithmetic and logic** | |
| `AU`, `SFWU` | Add and subtract 32-bit words |
| `AHS`, `SFHS` | Add and subtract 16-bit halfwords, with saturation |
| `ABSDB` | Absolute difference of bytes |
| `MAXWS`, `MINWS` | Signed maximum and minimum of words |
| `AND`, `OR`, `ROTW` | Bitwise and, bitwise or, rotate words right |
| `CNT1W`, `CNTLZ` | Count the ones or the leading zeros in each word |
| `ADDI` | Add a constant to the lowest word, for addresses and counters |
| **Moving data** | |
| `LD`, `ST` | Load or store a whole register |
| `LI` | Load a 16-bit constant into one part of a register |
| `BCW` | Copy the lowest word into all four |
| **Control** | |
| `BEQ`, `BNE`, `BLT`, `BGE` | Branch on the lowest word of two registers |
| `RDCNT` | Read a performance counter |
| `NOP`, `HALT` | Do nothing, stop the program |

The assembler also accepts `J`, `BGT`, and `BLE`, which turn into one of the branches above.

## Results

All cycle counts are from simulation, and times are at 100 MHz. They don't include sending data to and from the PC.

| | Result |
|---|---|
| **Int8 matrix multiply** | 3.6× faster than hand-optimized code without the int8 instructions |
| **Digit recognition** | 98.1% accuracy, 13 µs per digit |
| **Clock** | Meets timing at 100 MHz on a Zynq-7020 |
| **Size** | 12% of the LUTs and 13% of the DSPs |

### Matrix Multiplication

Cycles to multiply two int8 matrices, with three different programs:

| Matrix size | Simple loops | Hand-optimized | With int8 instructions | Speedup over hand-optimized |
|---|---|---|---|---|
| 16×16×16 | 4,716 | 1,536 | **423** (4.2 µs) | **3.6×** |
| 32×32×32 | 35,020 | 12,241 | **3,440** (34.4 µs) | **3.6×** |

Multiply-adds per cycle:

| Matrix size | Simple loops | Hand-optimized | With int8 instructions |
|---|---|---|---|
| 16×16×16 | 0.9 | 2.7 | **9.7** |
| 32×32×32 | 0.9 | 2.7 | **9.5** |

The most the hardware can do is 16 per cycle. The rest of the time goes to loads, stores, and loops.

### Digit Recognition

A small neural net (14×14 pixels, 48 hidden units, 10 outputs) runs entirely on the processor and has a 98.1% accuracy on 10,000 MNIST test digits. Converting it from floats to int8 costs less than 0.1% accuracy.

| Digits at once | Without int8 instructions | With int8 instructions | Speedup | Time per digit |
|---|---|---|---|---|
| 1 | 5,840 | **2,203** | 2.7× | 22.0 µs |
| 8 | 34,040 | **10,938** | 3.1× | 13.7 µs |
| 16 | 66,168 | **20,866** | 3.2× | 13.0 µs |

More digits at once are faster because the weights only have to be loaded into registers once for all of them.

Without the int8 instructions the weights take up twice the space and don't fit in the data memory, so that version was simulated with a larger one. Its cycle counts only include the two matrix multiplies.

### Pipeline Efficiency

From the performance counters, for the programs with int8 instructions:

| Program | Cycles | Instructions | Instructions per cycle | Stalls | Branches predicted correctly |
|---|---|---|---|---|---|
| 16×16×16 multiply | 423 | 416 | 0.983 | 0 | 15 of 18 |
| 32×32×32 multiply | 3,440 | 3,428 | 0.997 | 0 | 126 of 134 |
| 16 digits | 20,866 | 20,805 | 0.997 | 0 | 714 of 771 |

### FPGA Implementation

The full design, including the PC connection, after place and route in Vivado for a Zynq-7020:

| Resource | Used | Available | Share |
|---|---|---|---|
| LUTs | 6,607 | 53,200 | 12% |
| Flip-flops | 1,625 | 106,400 | 2% |
| DSPs | 28 | 220 | 13% |
| Block RAMs | 5.5 | 140 | 4% |

16 of the DSPs are for the int8 instructions, and the other 12 are shared by the original multiply instructions.

Timing is met at 100 MHz with 0.24 ns to spare. Before the PC connection was added, the processor by itself reached about 112 MHz. These are the longest paths in each stage from that build:

| Fetch | Decode | Execute | Memory |
|---|---|---|---|
| 8.5 ns | 8.6 ns | 8.9 ns | 8.9 ns |

The stages are almost equally long, so no single one holds back the clock.

## Design Decisions

The biggest change from the class version was splitting up the multiply. The multiply and the add used to happen in the same stage, which limited the clock to about 60 MHz. I moved the add into the Memory stage, and that was enough to reach 100 MHz without adding a sixth stage. The downside is that multiply results are ready one cycle later, so sometimes the next instruction has to wait for them.

I also made the original multiply instructions share their multipliers, which brought them down from 40 DSPs to 12. Even with 16 more for the int8 instructions, the whole processor uses fewer than the original did.

I only wanted to add branch prediction if it saved more time than it cost in clock speed. It saves 3% of the cycles in the int8 matrix multiply and 8% in simpler loops, and the clock barely changed, so I kept it.

The neural network didn't need any new hardware. The sums have to be scaled back down to int8 between layers, and I expected to need a new instruction for that. But ReLU already gets rid of the negative numbers, so dividing by a power of 2 is just a rotate and a mask, which the processor could already do.

## Getting Started

You'll need Python 3 and [Verilator](https://verilator.org) 5.020 or newer. Vivado is only needed to build for an FPGA.

Run all of the tests:

```
bash run_tests.sh
```

Run a 16×16×16 matrix multiply on the Python model:

```
python tools/matmul.py mm_int8 16 16 16
```

Recognize some digits and draw them in the terminal:

```
python tools/mlp.py 5 --show
```

The trained weights are in the repo. To train the network yourself, install numpy and run `python tools/train.py`.

Create the Vivado project and start a simulation from the Tcl Console:

```
source C:/path/to/repo/vivado/create_project.tcl
launch_simulation
```

## Project Structure

```
rtl/        Source RTL code
tb/         Testbenches
assembly/   Assembly programs, including the matrix multiplies and the neural network
tools/      Assembler, Python model, PC tools, and training script
mnist/      Trained weights and sample digits
vivado/     Project and build scripts, pin constraints
```

## Testing

There are 21 testbenches, covering the individual modules and the full system. Programs run on both the hardware and the Python model, and the registers, memory, and performance counters have to match exactly.