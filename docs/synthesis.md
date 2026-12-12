# Synthesis results (Yosys 0.33)

Run with `make synth`. Reports are in `results/synth_*.txt`. All numbers below
are copied from those reports. Top module: `axil_top` (bridge + register slave),
`FIFO_AW = 3` (8 entries per FIFO), 32-bit addresses.

Synthesis completed without errors; `check -assert` passed and no latches were
inferred (0 latch cells in the generic report).

## Generic gates (`synth`, hierarchy kept)
| Block | Cells | Notes |
|---|---|---|
| async_fifo, 35 bit (AW and AR, 2 instances) | 608 each | 280 enable flops hold the 8 x 35 bit memory |
| async_fifo, 36 bit (W) | 623 | |
| async_fifo, 34 bit (R) | 593 | |
| async_fifo, 2 bit (B) | 113 | |
| axil_regfile_slave | 1670 | 522 flops |
| axil_cdc_bridge (own logic) | 25 | ready/valid gating |
| sync_2ff (4 bit) | 8 flops | 10 instances, 2 per FIFO |
| reset_sync | 2 flops | 2 instances |
| **whole design** | **4309 cells** | 1822 flip-flops |

Here Yosys turns the FIFO memories into flip-flops plus read multiplexers, so
the FIFOs dominate the count. A real flow would use RAM macros.

## FPGA targets
| Target | Cells | What they are |
|---|---|---|
| iCE40 (`synth_ice40`) | 2238 | 1039 LUT4, 60 carry, 1134 flip-flops, **5 block RAMs** (one per FIFO) |
| Xilinx 7-series (`synth_xilinx`) | 1982 | 366 LUT2-6, 686 flip-flops (FDCE/FDPE), 25 RAM32M, 114 IBUF, 41 OBUF |

The Xilinx report also lists 693 `INV` cells. I did not investigate them. They
may come from mapping the active-low resets onto active-high clear pins, and a
vendor tool may handle this differently, so do not read much into that number.

## Synchronizers
`sync_2ff` and `reset_sync` keep the names `sync_ff1` and `sync_ff2` in the
netlist, and both carry `(* ASYNC_REG = "TRUE" *)`. Names and attribute are
what a constraint file or CDC tool can pick up.

## Simulation of the synthesized netlist
`make gate_sim` writes the generic gate netlist and runs `tb_axil_bridge` on it
at three clock ratios (1:1, 1:3, 3:1 periods). All pass, and the numbers at 1:1
equal the RTL run (read latency 8 cycles, 91 AW stalls, 173 AR stalls). See
`results/gate_sim.log`. The FPGA netlists were not simulated.

## Not done
- No timing analysis, so no Fmax figure. The FPGA reports are synthesis only,
  with no place and route.
- No standard-cell mapping (no cell library was available).
- No CDC tool was run. See `cdc_notes.md`.
