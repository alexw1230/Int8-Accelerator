# Int8 Accelerator

A 5-stage pipelined SIMD processor in SystemVerilog, built to speed up int8 matrix multiplication for neural networks. It includes an assembler, a cycle-accurate Python model, and tools for loading and running programs from a PC over UART.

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

## Results

Cycle counts for int8 matrix multiplication, from simulation:

| Matrix size | Without int8 instructions | With int8 instructions | Speedup |
|---|---|---|---|
| 16×16×16 | 1,536 | **423** | 3.6× |
| 32×32×32 | 12,241 | **3,440** | 3.6× |

At 100 MHz, the 32×32×32 multiply takes 34.4 µs, not counting the time to transfer the matrices. Both versions are hand-optimized assembly.

Resource usage on the Zynq-7020: 6,607 LUTs, 1,625 flip-flops, 28 DSPs, and 5.5 block RAMs.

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

Create the Vivado project and start a simulation from the Tcl Console:

```
source C:/path/to/repo/vivado/create_project.tcl
launch_simulation
```

## Project Structure

```
rtl/        Source RTL code
tb/         Testbenches
assembly/   Assembly programs, including the matrix multiplies
tools/      Assembler, Python model, and PC tools
vivado/     Project and build scripts, pin constraints
```

## Testing

There are 21 testbenches, covering the individual modules and the full system. Programs run on both the hardware and the Python model, and the registers, memory, and performance counters have to match exactly.