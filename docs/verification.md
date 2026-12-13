# Verification

UVM environment in `tb/uvm/`: sequences, a driver that keeps several transfers
in flight, a passive monitor, a scoreboard with a register reference model,
functional coverage, and SVA:
- 10 protocol properties, instantiated on both sides of the bridge;
- `a_latency` (bound into every `sync_2ff`): the output is the input from two
  clocks ago;
- `a_gray_wptr` and `a_gray_rptr` (bound into every `async_fifo`): the pointer
  that crosses changes at most one bit per source clock;
- `a_no_overflow` and `a_no_underflow` (bound into every `async_fifo`, they look at the
  FIFO's own pointers): the write pointer does not move while the FIFO is full, the read
  pointer does not move while it is empty;
- `a_no_write_when_full` and `a_no_read_when_empty` (bound into every `async_fifo`, UVM
  only): whoever drives the FIFO, the bridge here, never writes while full or reads while
  empty. The FIFO unit tests do this on purpose and define `NO_USAGE_CHECK`.

That is 10 + 1 + 2 + 2 + 2 = 17 properties. The four FIFO flow properties were added
after the main Questa regression of 2026-12-13. They were checked in Verilator 5.020
(`make fifo_flow_check`, and the bridge test with all checkers bound) and then on Questa
2025.2 (`scripts/eda_flow_check.bash`, log `results/flow_check_questa_2026-12-13.log`):
`test_ratio_sweep`, `test_random_long` and `test_reset_midflight` pass with 0 errors, so the
new assertions do not fire on the clean design, including during reset. The other 25 Questa
runs of the main regression were made before these four assertions existed.

## Tests
`test_smoke`, `test_reg_rw`, `test_strobes`, `test_error_addr`,
`test_back_to_back`, `test_backpressure`, `test_reset_midflight`,
`test_random_long`, and `test_ratio_sweep`.

`test_ratio_sweep` runs every directed sequence and every kind of random
traffic, plus a reset in the middle of traffic, at each of the 8 planned clock
ratios (1:1, 2:1, 1:2, 5:3, 3:5, 10:1, 1:10, near-equal drift) in one simulation.
The test changes the clock periods itself. Coverage therefore adds up over the
ratios, which gives one coverage report for the whole run.

## Coverage
Coverpoints: transfer kind, register, response, strobe pattern, AW/W order,
response wait (back-pressure), idle gap before a request, clock ratio.
Crosses: kind x register, kind x response, kind x wait, kind x register x
response (impossible combinations ignored), and clock ratio x kind x gap.

## Running it
`make eda` collects the files into `build/eda` for EDA Playground (UVM 1.2,
Siemens Questa). Pick a test with `+UVM_TESTNAME=<test>`, the clock periods with
`+TM_PS=<ps> +TS_PS=<ps>` and the random seed with `-sv_seed <n>`. The scripts
`scripts/eda_regression_a.bash`, `_b.bash` and `_c.bash` run the tests over
several seeds; each is small enough for the time limit of one EDA Playground run.

## Results
- First testbench version, Questa 2025.2 (2026-12-11): 8 tests x 3 clock ratios,
  24 runs, all passed, 0 mismatches, 0 simulator errors
  (`results/uvm_regression.log`).
- Closing round (Verilator 5.054, UVM 1.2 sources): all tests pass with the new
  checks; `test_ratio_sweep` passes with 3 different seeds, with 0 mismatches,
  0 assertion failures and 100% of every coverpoint and cross (5,391 checked
  transfers for the default seed).
- Final testbench on Questa 2025.2 (2026-12-13): 28 runs (`test_ratio_sweep` seeds 1-4;
  `test_random_long`, `test_reset_midflight`, `test_smoke`, `test_reg_rw`, `test_strobes`,
  `test_error_addr`, `test_back_to_back`, `test_backpressure` seeds 1-3), all passed,
  58,489 scoreboard-checked transfers, 0 mismatches, 0 simulator errors. Coverage is 100% of
  every coverpoint and cross in `test_ratio_sweep` (merged report in
  `results/uvm_regression_questa_2026-12-13_A2.log`). The single-ratio tests reach 36-87%,
  because the clock-ratio bins need the sweep. Logs: `results/uvm_regression_questa_2026-12-13_*.log`.
- The first Questa run of the 3-ratio set was split into parts A, B, C (one per EDA Playground
  time limit). Part A was cut off after 9 runs; the missing `test_reset_midflight` seed 3 and the
  merged coverage were run separately (file `_A2`).

## What this does not cover
- The driver finishes all writes before starting reads (and the other way
  round), so overlapping reads and writes are not exercised by the UVM tests.
- RTL simulation does not model metastability or timing.
- Coverage counts only the bins defined here.
