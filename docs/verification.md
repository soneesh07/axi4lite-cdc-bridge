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
`test_random_long`, `test_overlap` and `test_ratio_sweep`.

`test_overlap` runs `axil_overlap_seq`: reads and writes in flight together. A
transfer flagged `overlap_ok` may start while transfers of the other kind are in
flight, but only next to other flagged ones; everything else still waits for the
other kind to drain, as before. The sequence keeps the registers of the two kinds
apart (writes: CTRL, DATA, SCRATCH, GEN0-3, the read-only registers and unmapped
addresses; reads: ID, GEN4-8 and unmapped addresses), so each read returns the same
data whatever the timing and the scoreboard stays exact. COUNT, STATUS and W1C change
with every write or error, so they are read only after the mixed traffic has
drained. The monitor records which transfers really overlapped, and the
scoreboard prints their number.

`test_ratio_sweep` runs every directed sequence and every kind of random
traffic, plus a reset in the middle of traffic, at each of the 8 planned clock
ratios (1:1, 2:1, 1:2, 5:3, 3:5, 10:1, 1:10, near-equal drift) in one simulation.
The test changes the clock periods itself. Coverage therefore adds up over the
ratios, which gives one coverage report for the whole run.

## Coverage
Coverpoints: transfer kind, register, response, strobe pattern, AW/W order,
response wait (back-pressure), idle gap before a request, clock ratio.
Crosses: kind x register, kind x response, kind x wait, kind x register x
response (impossible combinations ignored), clock ratio x kind x gap, and
kind x overlap (a transfer of the other kind was in flight at the same time).

## Running it
`make eda` collects the files into `build/eda` for EDA Playground (UVM 1.2,
Siemens Questa). Pick a test with `+UVM_TESTNAME=<test>`, the clock periods with
`+TM_PS=<ps> +TS_PS=<ps>` and the random seed with `-sv_seed <n>`. The scripts
`scripts/eda_regression_a.bash`, `_a2.bash`, `_b.bash` and `_c.bash` run the tests over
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

- Driver with overlapping reads and writes, Questa 2025.2 (2026-12-14): 31 runs, all passed,
  64,487 scoreboard-checked transfers, 0 mismatches, 0 simulator errors
  (`test_ratio_sweep` seeds 1-4; `test_random_long` and `test_reset_midflight` seeds 1-3;
  `test_smoke`, `test_reg_rw`, `test_strobes`, `test_error_addr`, `test_back_to_back`,
  `test_backpressure` and `test_overlap` seeds 1-3). `test_overlap` seed 1: 150 of 171 checked
  transfers overlapped one of the other kind. `test_ratio_sweep` seed 1: 1,176 of 6,753, with
  100% of every coverpoint and cross (`cp_overlap`, `x_kind_overlap` included). The single-ratio
  tests reach 38-88% because the clock-ratio bins need the sweep; `test_random_long` and
  `test_reset_midflight` dropped from 86.54% to 81.67% because the new overlap bin is out of
  their reach. Logs: `results/uvm_regression_questa_2026-12-14_*.log` (part A was cut off by
  the EDA Playground time limit after 8 runs; reset seeds 2 and 3 and the coverage and
  overlap counts are in `_A2`). The bug `slave_rw_conflict` is caught by `test_overlap`
  (`mutation_results.md`).

## What this does not cover
- Overlapped reads and writes never use the same register in the same period, by
  design, so that the expected data is exact. A read and a write to the same
  register in flight together are not checked: their result depends on the timing
  inside the slave.
- RTL simulation does not model metastability or timing.
- Coverage counts only the bins defined here.
