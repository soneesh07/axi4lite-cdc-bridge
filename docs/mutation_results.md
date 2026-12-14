# Bug-injection results

14 deliberate bugs ("mutants") were put into the RTL one at a time, using
`scripts/mutations.tsv` and `scripts/mutate.sh`. The question for each: does
the verification catch it, and what catches it first?

`scripts/mutate.sh list` shows all mutants. `scripts/mutant_icarus.sh all` runs
the fast Icarus tests on every one (about 15 s in total).

## Results

UVM column: tests were run in this order and stopped at the first failure:
smoke, reg_rw, strobes, error_addr, back_to_back, backpressure,
reset_midflight, overlap, ratio_sweep, random_long. "None" means every test passed.
Icarus column: which of the fast Icarus tests fail (sync_blocks, fifo_directed,
fifo_bench = the FIFO ratio bench at 5:3, slave, bridge at equal clocks).

| Mutant | What is broken | UVM: first failing test | UVM: what noticed | Icarus tests |
|---|---|---|---|---|
| fifo_full_flag | FULL compare skips the pointer-bit inversion | smoke | 5 ms watchdog (design deadlocks) | fifo_directed, fifo_bench, bridge |
| fifo_read_empty | read pointer moves while FIFO is empty | **none** | | fifo_directed, fifo_bench |
| fifo_binary_sync | binary pointers cross the clock domains | smoke | SVA `a_gray_wptr`, `a_gray_rptr` | fifo_bench |
| sync_one_flop | one synchronizer flop instead of two | smoke | SVA `a_latency` | sync_blocks |
| slave_strobe_ignored | WSTRB ignored | strobes | scoreboard | slave, bridge |
| slave_ro_write_okay | read-only write returns OKAY | reg_rw | scoreboard | slave, bridge |
| slave_decode_wide | write decode accepts 0x40-0x7F | error_addr | scoreboard | slave, bridge |
| slave_b_before_w | write runs before W data arrives | reg_rw | SVA `a_b_after_aw_w`, monitor | slave, bridge |
| slave_w1c_wrong | W1C cleared by writing 0 | reg_rw | scoreboard | slave |
| slave_rvalid_drops | RVALID drops without RREADY | reg_rw | SVA `a_r_stable`, scoreboard | slave, bridge |
| bridge_aw_msb_lost | AWADDR bit 31 lost in AW FIFO | error_addr | scoreboard | **none** |
| bridge_bresp_okay | BRESP forced to OKAY | reg_rw | scoreboard | bridge |
| bridge_w_ignores_full | WREADY ignores FIFO full | back_to_back | 5 ms watchdog (response never arrives) | bridge |
| slave_rw_conflict | a read returns the pending write data while a write is in progress | **overlap** | scoreboard (23 data mismatches on Questa) | **none** |

Every mutant is caught by at least one test: 13 of 14 by the UVM environment,
12 of 14 by the fast Icarus tests, and 14 of 14 by the two together.

`slave_rw_conflict` was added together with overlapping reads and writes in the
UVM driver (2026-12-14). The older UVM tests never have a read and a write in flight at the
same time, so they cannot trigger it; the fast Icarus tests do not catch it either (see the
table). On Questa, `test_overlap` catches it (23 scoreboard mismatches, see below). It was
not re-run through the older UVM tests on Questa.

The UVM results were produced with Verilator 5.054 and the UVM 1.2 sources. Nine
rows (from `fifo_full_flag` down, except the three changed ones) were run with
the first version of the testbench; the three rows for `fifo_read_empty`,
`fifo_binary_sync` and `sync_one_flop` were rerun after the synchronizer checks
and `test_ratio_sweep` were added. The new checks only add detections.

## What the results show
- The scoreboard catches most functional bugs; two bugs (a FIFO full flag and a
  WREADY that ignores FULL) are detected only by the watchdog, which shows that a
  hang is detected but not why.
- The directed tests matter. `test_smoke` catches only bugs that stop everything,
  and `test_reg_rw` (full-strobe writes) cannot see the strobe bug.
- **A structural check catches what functional tests cannot.** Replacing the
  Gray pointers by binary ones passes every functional test, because RTL
  simulation has no metastability. It is caught by checking, on the signals that
  really cross (the synchronizer inputs, source clock), that at most one bit
  changes per clock. My first version of this check watched the internal Gray
  registers instead, and missed the bug; the first UVM version of the check
  sampled on the wrong clock and gave false failures. Both are described here
  because the mistake is easy to make. The one-flop synchronizer is caught the
  same way, by a latency assertion bound into every `sync_2ff`.
- Follow-up (Verilator 5.020, and Questa 2025.2 for the second item): the new bound assertions
  give two more detections. In the FIFO unit test, `a_no_underflow` fails at 833 ns on `fifo_read_empty`
  and the clean RTL passes (`make fifo_flow_check`). In the bridge test,
  `a_no_write_when_full` fails on `bridge_w_ignores_full` as soon as the bug is exercised;
  before, only a watchdog timeout noticed it. On Questa (`results/flow_check_questa_2026-12-13.log`)
  the same assertion reported 2 errors ("write attempted while the FIFO was full") on
  `test_back_to_back`; that run printed no PASS/FAIL result line, and the log does not show why
  the test did not finish normally. `fifo_read_empty` still escapes the UVM
  tests: the assertion is correct, but the bridge never reads an empty FIFO, so the bug
  is never triggered there. It is not observable at system level. On Questa, `test_random_long` with this mutant passes
  with 0 errors and the same transfer counts as the clean design (4729 writes, 5271 reads). The
  script's check that the mutation applied did not run (`cmp` is missing on EDA Playground), so
  that run alone does not prove the mutation was in place. The sed pattern was checked against
  the flat `design.sv` locally, and the script now uses a check that works there.
- `fifo_read_empty` escapes every UVM test, and no system-level check could see
  it: the bridge never reads a FIFO while it is empty, so the bug cannot be
  observed from outside the FIFO. The FIFO unit tests catch it.
- The Icarus bridge test misses `bridge_aw_msb_lost` (it never uses a high
  address bit on a write); the UVM random and error-address tests catch it.
- This still says nothing about real metastability or timing: that needs a CDC
  tool or static timing analysis.

## Questa
`scripts/eda_mutations.bash` and `scripts/eda_mutations_b.bash` repeat 7 of the mutants on Questa 2025.2
(EDA Playground, UVM 1.2). Run on 2026-12-14 with the overlap-capable testbench; each is caught
(log: `results/mutants_questa_2026-12-14.log`):

| Mutant | Test | Result |
|---|---|---|
| slave_strobe_ignored | test_strobes | FAIL, 15 scoreboard mismatches |
| slave_decode_wide | test_error_addr | FAIL, 3 scoreboard mismatches |
| slave_b_before_w | test_reg_rw | FAIL, 46 simulator errors (assertion "B before AW and W") |
| bridge_bresp_okay | test_reg_rw | FAIL, 12 scoreboard mismatches |
| fifo_binary_sync | test_smoke | test PASSES (0 mismatches); 4 simulator errors from the Gray-pointer assertions ("pointer crossing changed more than one bit") |
| sync_one_flop | test_smoke | test PASSES (0 mismatches); 18 simulator errors from the latency assertion ("synchronizer latency is not 2 clocks") |
| slave_rw_conflict | test_overlap | FAIL, 23 scoreboard mismatches |

`fifo_binary_sync` and `sync_one_flop` pass every functional check and are caught only by the
structural assertions, as the table above says. The log is in two parts because the first run
hit the EDA Playground time limit after `fifo_binary_sync`; `sync_one_flop` and
`slave_rw_conflict` were run separately (that second run is `eda_mutations_b.bash`).
