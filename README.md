# AXI4-Lite CDC bridge

![CI](https://github.com/soneesh07/axi4lite-cdc-bridge/actions/workflows/ci.yml/badge.svg)

An AXI4-Lite register slave in one clock domain, reached from a master in a
second, unrelated clock domain through a bridge made of five asynchronous FIFOs
(one per AXI channel). The FIFOs use Gray-coded pointers, 2-flop synchronizers
and per-domain reset synchronizers. The design is checked with self-checking
Verilog/SystemVerilog tests (Icarus, Verilator), a UVM environment with SVA and
functional coverage (Questa), a bug-injection study (14 bugs), and a Yosys
synthesis run.

## At a glance
| | |
|---|---|
| Clock ratios | 8 (1:1 with phase offset, 2:1, 1:2, 5:3, 3:5, 10:1, 1:10, 100:101) |
| UVM regression (Questa 2025.2) | 10 tests, 31 runs, 64,487 scoreboard-checked transfers, 0 mismatches |
| Functional coverage | 100% of every coverpoint and cross in `test_ratio_sweep` |
| SVA | 17 properties (10 protocol, 7 in the FIFOs and synchronizers) |
| Bug injection | 14 bugs, all caught by at least one test (13 by UVM, 12 by the fast Icarus tests) |
| Synthesis (Yosys, generic gates) | 4,309 cells, 0 latches; gate-level re-simulation passes |

```mermaid
flowchart LR
  subgraph MCLK["master domain (m_clk)"]
    M["AXI4-Lite master<br/>(testbench)"]
  end
  subgraph BRIDGE["axil_cdc_bridge"]
    direction TB
    F1["async FIFO: AW (35 bit)"]
    F2["async FIFO: W (36 bit)"]
    F3["async FIFO: AR (35 bit)"]
    F4["async FIFO: B (2 bit)"]
    F5["async FIFO: R (34 bit)"]
  end
  subgraph SCLK["slave domain (s_clk)"]
    S["axil_regfile_slave<br/>16 x 32-bit registers"]
  end
  M -- "AW" --> F1
  M -- "W" --> F2
  M -- "AR" --> F3
  F1 --> S
  F2 --> S
  F3 --> S
  S -- "B" --> F4
  S -- "R" --> F5
  F4 --> M
  F5 --> M
```

## Features
- Asynchronous FIFO, parameterized width and depth: Gray pointers, conservative
  FULL/EMPTY flags, first-word-fall-through read.
- `sync_2ff` and `reset_sync` (asynchronous assert, synchronous release),
  marked `ASYNC_REG`.
- AXI4-Lite slave: 16 x 32-bit registers, byte strobes, write-1-to-clear
  status, `SLVERR` for read-only and unmapped accesses, AW and W accepted in
  any order, full back-pressure on every channel.
- All five channels cross through their own FIFO, so each channel keeps its
  order.

## Register map
| Offset | Name | Access | Contents |
|---|---|---|---|
| 0x00 | CTRL | RW | |
| 0x04 | STATUS | RO | bit 0 = any error flag set |
| 0x08 | DATA | RW | |
| 0x0C | SCRATCH | RW | |
| 0x10 | ID | RO | 0xA1170001 |
| 0x14 | COUNT | RO | writes answered with OKAY |
| 0x18 | W1C | W1C | bit 0 = write error seen, bit 1 = read error seen |
| 0x1C-0x3C | GEN0-GEN8 | RW | |

Details and design choices: [docs/register_map.md](docs/register_map.md).

## Waveforms
These figures are rendered from real simulation VCD files by
`scripts/plot_waves.py` (`make waves`). Red dashed lines mark handshakes.

**Write, both clocks 10 ns.** The request crosses into the slave domain, and the
response crosses back.
![write](docs/waves/wave_write.png)

**Read of the ID register.**
![read](docs/waves/wave_read.png)

**Write to a read-only register returns SLVERR (BRESP = 0x2).**
![error](docs/waves/wave_error.png)

**Same write with a slow slave clock (s_clk 30 ns) and a slow master clock
(m_clk 30 ns).**
![slow slave](docs/waves/wave_write_slow_slave.png)
![slow master](docs/waves/wave_write_slow_master.png)

## How to run
Tested on Ubuntu 24.04 (WSL) with Icarus Verilog 12, Verilator 5.020 and
Yosys 0.33.

```sh
sudo apt install iverilog verilator yosys gtkwave make python3-matplotlib

make lint            # Verilator lint of every block
make sim_all         # unit tests, FIFO ratio sweep, slave test, bridge sweep (a few minutes)
make synth           # Yosys: generic gates, iCE40, Xilinx 7-series
make gate_sim        # simulate the synthesized netlist
make waves           # re-render the figures above
make mutants_icarus  # run the fast tests against 14 injected bugs (about 15 s)
make fifo_flow_check # Verilator: FIFO overflow/underflow assertions pass on clean RTL, catch fifo_read_empty
make eda             # collect the UVM files in build/eda for EDA Playground
```

The UVM environment needs a simulator with UVM and SVA support. It was run on
Siemens Questa 2025.2 through EDA Playground: paste `build/eda/design.sv` and
`testbench.sv`, upload the other files, choose UVM 1.2, and pass
`+UVM_TESTNAME=<test>` (optionally `+TM_PS=<ps> +TS_PS=<ps>` for the clock
periods). Tests: `test_smoke`, `test_reg_rw`, `test_strobes`, `test_error_addr`,
`test_back_to_back`, `test_backpressure`, `test_reset_midflight`,
`test_random_long`, `test_overlap`, `test_ratio_sweep` (every sequence at all 8 clock ratios).

## Results
All numbers are copied from the logs in [docs/results](docs/results).

| Check | Result |
|---|---|
| Async FIFO, 8 clock ratios (1:1 with phase offset, 2:1, 1:2, 5:3, 3:5, 10:1, 1:10, 100:101) | 100,000 words per ratio, 0 mismatches, 0 Gray-pointer violations |
| Slave directed test | 190 checks, 0 errors |
| Bridge test, 8 clock ratios | 201 checks per ratio, 0 errors |
| **UVM, Questa 2025.2, final regression (2026-12-14): 10 tests, 31 runs with seeds 1-3 (1-4 for `test_ratio_sweep`)** | **all pass, 64,487 scoreboard-checked transfers, 0 mismatches, 0 simulator errors** |
| UVM overlap, Questa: `test_overlap` seed 1 and `test_ratio_sweep` seed 1 | 150 of 171 and 1,176 of 6,753 transfers had a transfer of the other kind in flight; the sweep reached 100% of every coverpoint and cross |
| UVM `test_ratio_sweep` (all 8 clock ratios in one run), 4 seeds, Questa | 100% of every coverpoint and cross on each seed |
| UVM `test_random_long` (10,000 transfers) and `test_reset_midflight`, one clock ratio, 3 seeds | 81.67% of the defined coverage points (86.54% before the overlap coverage bins were added): the clock-ratio bins cannot be reached at a single ratio |
| Bug injection, 14 bugs | all 14 detected by at least one test (13 by UVM, 12 by the fast Icarus tests); see below |
| Synthesis (Yosys, generic gates) | 4309 cells, 1822 flip-flops, 0 latches |
| Synthesis (iCE40 / Xilinx 7-series) | 2238 / 1982 cells; iCE40 uses 5 block RAMs |
| Synthesized netlist, bridge test at 3 clock ratios | passes, same latency and stall counts as the RTL |

**UVM regression history** (earlier testbench versions, kept for traceability):

| Date | Testbench version | Result |
|---|---|---|
| 2026-12-11 | First version: 8 tests x 3 clock ratios (24 runs) | all pass, 37,005 scoreboard-checked transfers, 0 mismatches, 0 simulator errors |
| 2026-12-13 | Final testbench before the overlapping driver: 9 tests, 28 runs with seeds 1-3 (1-4 for `test_ratio_sweep`) | all pass, 58,489 scoreboard-checked transfers, 0 mismatches, 0 simulator errors |
| 2026-12-14 | Driver with overlapping reads and writes: 10 tests, 31 runs with seeds 1-3 (1-4 for `test_ratio_sweep`) | all pass, 64,487 scoreboard-checked transfers, 0 mismatches, 0 simulator errors (the final regression above) |

**Read latency through the bridge** (AR handshake to RVALID, in master clock cycles):

| m_clk period | s_clk period | checks | latency |
|---|---|---|---|
| 10 ns | 10 ns | 201 | 8 |
| 10 ns | 20 ns | 201 | 12 |
| 20 ns | 10 ns | 201 | 6 |
| 6 ns | 10 ns | 201 | 12 |
| 10 ns | 6 ns | 201 | 7 |
| 10 ns | 100 ns | 201 | 48 |
| 100 ns | 10 ns | 201 | 4 |
| 10.1 ns | 10 ns | 201 | 8 |

### Verification approach
- **Unit and sweep tests (Icarus):** self-checking, no waveform inspection needed.
- **UVM environment** (`tb/uvm`): constrained-random transactions, a driver that
  keeps several transfers in flight (reads and writes together in `test_overlap`), a passive monitor, a scoreboard with a
  register reference model, functional coverage, 10 SVA protocol properties
  checked on both sides of the bridge, and 7 more bound into the FIFOs and
  synchronizers (17 SVA properties in total: Gray pointer, 2-clock latency, no overflow or underflow, no write
  while full, no read while empty; the last 4 were added after the main Questa regression and
  checked in Verilator and in 3 Questa runs, see docs/verification.md). Reset is also applied while transfers are
  in flight.
- **Bug injection** ([docs/mutation_results.md](docs/mutation_results.md)): 14
  deliberate RTL bugs. All 14 were detected by at least one test: 13 by the UVM tests (mostly the scoreboard;
  two only by a watchdog timeout; two by the bound Gray-pointer and
  synchronizer-latency assertions; one, a read that returns write data while a
  write is in progress, only by the overlapping read/write test) and 12 by the
  fast Icarus tests. One escapes
  every UVM test: a FIFO read-while-empty bug that cannot be observed from
  outside the FIFO (the FIFO unit tests catch it, and so does the new `a_no_underflow`
  assertion when it runs in the FIFO unit test; no UVM stimulus ever reads an empty FIFO). Binary pointers instead of
  Gray pointers pass every functional test, since simulation has no
  metastability, and are caught only by the structural assertion.

### Known limitations
- RTL simulation has no metastability or timing. Binary pointers instead of
  Gray pointers pass every functional test and are caught only by a structural
  assertion. **No CDC tool and no static timing analysis was run**, so there is
  no Fmax figure and the constraints in [docs/cdc_notes.md](docs/cdc_notes.md)
  are described, not verified.
- UVM seeds: 3 seeds per test on Questa (4 for `test_ratio_sweep`). `test_smoke`, `test_reg_rw`,
  `test_strobes` and `test_error_addr` are mostly directed, so their transfer counts barely change with the seed.
- Coverage reaches 100% only in `test_ratio_sweep`; the single-ratio tests stop at 38-88% by design.
- Overlapping reads and writes in the UVM tests use different registers, so that
  the expected data is exact; a read and a write to the same register in flight
  together are not checked.
- UVM runs need a commercial simulator (Questa on EDA Playground was used), so
  CI cannot run them; the logs are in `docs/results/uvm_regression.log`.
- The slave handles one write and one read at a time; a read and a write to the
  same register in the same cycle return the old value.
- Resetting only one clock domain is not supported.
- Synthesis results are from Yosys only (no place and route, no standard-cell
  library).

## Repository layout
| Path | Contents |
|---|---|
| `rtl/` | `sync_2ff`, `reset_sync`, `async_fifo`, `axil_regfile_slave`, `axil_cdc_bridge`, `axil_top` |
| `tb/common`, `tb/fifo`, `tb/axil` | Icarus self-checking tests and the protocol checker |
| `tb/uvm/` | UVM environment, SVA, coverage |
| `scripts/` | synthesis, gate simulation, waveform rendering, bug injection |
| `docs/` | register map, CDC notes, verification, synthesis, mutation study, logs |

## References
- Arm, *AMBA AXI and ACE Protocol Specification* (AXI4-Lite).
- C. Cummings, *Simulation and Synthesis Techniques for Asynchronous FIFO
  Design*, SNUG 2002 (Gray-pointer FIFO technique).
- C. Cummings, *Clock Domain Crossing (CDC) Design & Verification Techniques
  Using SystemVerilog*, SNUG 2008.
- Accellera, *Universal Verification Methodology (UVM) 1.2*.

## License
MIT, see [LICENSE](LICENSE).
