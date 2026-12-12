# Bug-injection results

13 deliberate bugs ("mutants") were put into the RTL one at a time, using
`scripts/mutations.tsv` and `scripts/mutate.sh`. The question for each: does
the verification catch it, and what catches it first?

`scripts/mutate.sh list` shows all mutants. `scripts/mutant_icarus.sh all` runs
the fast Icarus tests on every one (about 10 s in total).

## Results

UVM column: tests were run in this order and stopped at the first failure:
smoke, reg_rw, strobes, error_addr, back_to_back, backpressure,
reset_midflight, random_long. "None" means all 8 passed.
Icarus column: which of the Phase 1-4 tests fail
(sync_blocks, fifo_directed, slave, bridge at equal clocks).

| Mutant | What is broken | UVM: first failing test | UVM: what noticed | Icarus tests |
|---|---|---|---|---|
| fifo_full_flag | FULL compare skips the pointer-bit inversion | smoke | 5 ms watchdog (design deadlocks) | fifo_directed, bridge |
| fifo_read_empty | read pointer moves while FIFO is empty | **none** | | fifo_directed |
| fifo_binary_sync | binary pointers cross the clock domains | **none** | | **none** |
| sync_one_flop | one synchronizer flop instead of two | **none** | | sync_blocks |
| slave_strobe_ignored | WSTRB ignored | strobes | scoreboard | slave, bridge |
| slave_ro_write_okay | read-only write returns OKAY | reg_rw | scoreboard | slave, bridge |
| slave_decode_wide | write decode accepts 0x40-0x7F | error_addr | scoreboard | slave, bridge |
| slave_b_before_w | write runs before W data arrives | reg_rw | SVA `a_b_after_aw_w`, monitor | slave, bridge |
| slave_w1c_wrong | W1C cleared by writing 0 | reg_rw | scoreboard | slave |
| slave_rvalid_drops | RVALID drops without RREADY | reg_rw | SVA `a_r_stable`, scoreboard | slave, bridge |
| bridge_aw_msb_lost | AWADDR bit 31 lost in AW FIFO | error_addr | scoreboard | **none** |
| bridge_bresp_okay | BRESP forced to OKAY | reg_rw | scoreboard | bridge |
| bridge_w_ignores_full | WREADY ignores FIFO full | back_to_back | 5 ms watchdog (response never arrives) | bridge |

UVM runs used Verilator 5.054 with UVM 1.2 sources, on the unmodified design
all 8 tests pass there. A subset was repeated on Questa, see below.

## What the results show
- 10 of 13 bugs were caught by the UVM environment, most of them by the
  scoreboard. Two were caught only by the watchdog, so a hang is detected, but
  the failure message does not say why.
- The directed tests matter. `test_smoke` caught only the deadlock, and
  `test_reg_rw` (full-strobe writes) cannot see the strobe bug.
- Three bugs were NOT caught by any UVM test:
  - `fifo_read_empty` is invisible at system level, because the bridge never
    reads the FIFO while it is empty. The FIFO unit test catches it.
  - `sync_one_flop` is caught only by the synchronizer unit test.
  - `fifo_binary_sync` is caught by nothing. RTL simulation has no
    metastability, so a binary pointer behaves like a Gray one. This needs a
    CDC review or a CDC tool.
- The Icarus bridge test misses `bridge_aw_msb_lost` (it never uses a high
  address bit on a write); the UVM random and error-address tests catch it.

## Questa
`scripts/eda_mutations.bash` repeats 4 of the mutants on Questa 2025.2
(EDA Playground, UVM 1.2). Run on 2026-12-12; each is caught by the test
expected from the table above:

| Mutant | Test | Result |
|---|---|---|
| slave_strobe_ignored | test_strobes | FAIL, 15 scoreboard mismatches |
| slave_decode_wide | test_error_addr | FAIL, 3 scoreboard mismatches |
| slave_b_before_w | test_reg_rw | FAIL, 46 simulator errors (assertion "B before AW and W") |
| bridge_bresp_okay | test_reg_rw | FAIL, 12 scoreboard mismatches |
