#!/bin/bash
# Questa check of the FIFO flow assertions (a_no_overflow, a_no_underflow,
# a_no_write_when_full, a_no_read_when_empty). Paste into run.bash on EDA Playground
# (Questa, UVM 1.2) with the files from `make eda`.
# Part 1: clean design, must PASS with Errors: 0 (the new assertions must not fire).
# Part 2: bridge_w_ignores_full mutant: the new assertion should fire.
# Part 3: fifo_read_empty mutant: expected to PASS (not observable from the bridge).
build() {  # test
  qrun -batch -access=rw+/. -uvmhome uvm-1.2 -timescale 1ns/1ns -mfcu design.sv testbench.sv \
       -voptargs="+acc=npr" +UVM_TESTNAME=$1 -do "run -all; exit" > run.log 2>&1
}
report() {  # label
  res=$(grep -oE "(PASS|FAIL) test_[a-z_]+" run.log)
  scb=$(grep -oE "writes=.*mismatches=[0-9]+" run.log)
  err=$(grep -oE "Errors: [0-9]+" run.log | tail -1)
  echo "$1 | $res | $scb | $err"
  grep -m3 -E "UVM_ERROR|Assertion|\*\* Error" run.log | cut -c1-150
}
cp design.sv design.orig
for t in test_ratio_sweep test_random_long test_reset_midflight; do
  build $t; report "clean $t"
done

cp design.orig design.sv
sed -i 's|assign m_wready = m_rst_n \&\& !w_full;|assign m_wready = m_rst_n;|' design.sv
[ "$(cat design.orig)" = "$(cat design.sv)" ] && echo "bridge_w_ignores_full: mutation did not apply"
build test_back_to_back; report "bridge_w_ignores_full test_back_to_back"

cp design.orig design.sv
sed -i 's|assign r_ok       = rinc \& ~rempty;|assign r_ok       = rinc;|' design.sv
[ "$(cat design.orig)" = "$(cat design.sv)" ] && echo "fifo_read_empty: mutation did not apply"
build test_random_long; report "fifo_read_empty test_random_long"
cp design.orig design.sv
