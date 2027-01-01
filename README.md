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

Each 128-bit register holds 16 int8 values, or four 32-bit sums. One instruction multiplies 16 pairs of int8 values and adds the products to four running sums:

```
DP4SB $8, $8, $20, $12, 1    # $8 += $20 * (group 1 of $12), four sums at once
```

A matrix multiply is mostly this instruction repeated. The running sum is forwarded straight from one multiply to the next, so the main loop never stalls.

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

Cycle counts for int8 matrix multiplication, from simulation:

| Matrix size | Without int8 instructions | With int8 instructions | Speedup |
|---|---|---|---|
| 16×16×16 | 1,536 | 423 | 3.6× |
| 32×32×32 | 12,241 | 3,440 | 3.6× |

At 100 MHz, the 32×32×32 multiply takes 34.4 µs, not counting the time to transfer the matrices. Both versions are hand-optimized assembly.

### Digit recognition

A small neural net (14×14 pixels, 48 hidden units, 10 outputs) runs entirely on the processor and has a 98.1% accuracy on 10,000 MNIST test digits. Converting it from floats to int8 costs less than 0.1% accuracy.

| Digits at once | Without int8 instructions | With int8 instructions | Speedup | Time per digit |
|---|---|---|---|---|
| 1 | 5,840 | 2,203 | 2.7× | 22.0 µs |
| 16 | 66,168 | 20,866 | 3.2× | 13.0 µs |

Without the int8 instructions the weights take up twice the space and don't fit in the data memory, so that version was simulated with a larger one. Its cycle counts only include the two matrix multiplies.

### Resource usage

On the Zynq-7020: 6,607 LUTs, 1,625 flip-flops, 28 DSPs, and 5.5 block RAMs.

## Design Decisions

- **Multiply split over two stages.** Doing the multiply and the add in one stage limited the original design to about 60 MHz. Multiplying in Execute and adding in Memory gets it to 100 MHz without making the pipeline longer.
- **Shared multipliers.** The original multiply instructions share 12 DSPs instead of using 40.
- **Branch prediction.** The predictor saves 3% of the cycles in the int8 matrix multiply and 8% in simpler loops, with almost no effect on the clock speed.
- **No extra hardware for the neural network.** The sums have to be scaled back to int8 between layers. After ReLU nothing is negative, so a rotate and a mask do the job of a division.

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