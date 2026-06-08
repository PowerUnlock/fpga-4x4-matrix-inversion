# FPGA-Based 4×4 Matrix Inversion Core Using Fixed-Point LDL Decomposition

This repository contains a SystemVerilog implementation of a high-throughput FPGA-based matrix inversion engine for real symmetric positive definite 4×4 matrices.

The design targets Intel Agilex FPGA devices and uses fixed-point arithmetic, deeply pipelined multiplication and division units, and a streaming architecture that produces one inverse matrix per clock cycle after pipeline fill.

## Main Features

- 4×4 real symmetric positive definite matrix inversion
- Fixed-point Q32.32 arithmetic
- 96-bit internal wide datapath
- LDL-based inversion architecture
- Fully pipelined streaming design
- One inverse matrix output per clock cycle after pipeline fill
- Custom DSP-free fixed-point multiplier
- Custom radix-4 SRT/CSA fixed-point divider
- Verified using Questa simulation
- Synthesized and fitted using Intel Quartus Prime Pro
- Achieved 408 MHz Fmax on Intel Agilex with 0 DSP blocks

## Final Achieved Result

Latest working design directory:

```text
/home/csplab/Desktop/RTL_assignments/400MHz1
