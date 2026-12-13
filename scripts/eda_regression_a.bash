#!/bin/bash
# Part A: ratio sweep (every sequence at all 8 clock ratios) with 4 seeds, plus the long and reset tests.
# Paste into run.bash on EDA Playground (Questa, UVM 1.2). Build once, then run each test and seed.
qrun -batch -access=rw+/. -uvmhome uvm-1.2 -timescale 1ns/1ns -mfcu design.sv testbench.sv \
     -voptargs="+acc=npr" +UVM_TESTNAME=test_smoke -do "run -all; exit" > build.log 2>&1 || { cat build.log; exit 1; }

ok=0; total=0
run_test() {   # test seed
  vsim -batch -lib qrun.out/work qrun_opt +UVM_TESTNAME=$1 -sv_seed $2 -do "run -all; exit" > run.log 2>&1
  res=$(grep -oE "(PASS|FAIL) test_[a-z_]+" run.log)
  scb=$(grep -oE "writes=.*mismatches=[0-9]+" run.log)
  cov=$(grep -oE "functional coverage = [0-9.]+%" run.log)
  err=$(grep -oE "Errors: [0-9]+" run.log | tail -1)
  echo "seed $2 | $res | $scb | $cov | $err"
  total=$((total + 1))
  case "$res" in PASS*) [ "$err" = "Errors: 0" ] && ok=$((ok + 1));; esac
  case "$res" in PASS*) ;; *) tail -15 run.log;; esac
}
for seed in 1 2 3 4; do run_test test_ratio_sweep $seed; done
for seed in 1 2 3; do run_test test_random_long $seed; done
for seed in 1 2 3; do run_test test_reset_midflight $seed; done
# the merged coverage report: coverage numbers of the last sweep run
vsim -batch -lib qrun.out/work qrun_opt +UVM_TESTNAME=test_ratio_sweep -sv_seed 1 -do "run -all; exit" 2>&1 | grep -E "\[COV\]|\[COVREP\]" | sed 's/^# //' | cut -c1-260
echo "passed $ok of $total runs"
