# Verification

UVM environment in `tb/uvm/`: sequences, driver, monitor, scoreboard with a
register reference model, functional coverage and 10 SVA properties (on both
sides of the bridge).

## Running it
`make eda` collects the files into `build/eda` for EDA Playground (UVM 1.2,
Siemens Questa). Pick a test with `+UVM_TESTNAME=<test>` and clock periods with
`+TM_PS=<ps> +TS_PS=<ps>`.

## Results
8 tests x 3 clock ratios (1:1, 1:3 and 3:1 periods), 24 runs: all passed with
0 scoreboard mismatches and 0 simulator errors. See
`results/uvm_regression.log`. `test_random_long` (10,000 transfers) and
`test_reset_midflight` each reached 100% of the defined coverage points.

## What this does not cover
- Coverage has no clock-ratio cross and no three-way kind/register/response cross.
- Each test was run with one seed.
- The driver finishes all writes before starting reads (and the other way
  round), so overlapping reads and writes are not exercised by the UVM tests.
- RTL simulation does not model metastability or timing.
