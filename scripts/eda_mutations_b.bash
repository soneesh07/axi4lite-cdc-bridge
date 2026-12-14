#!/bin/bash
# The last 2 of the 7 bug-injection results on Questa (EDA Playground). Paste as run.bash.
# Each broken copy of design.sv is built, and only the test that should catch it is run.
cp design.sv design.orig

run_mutant() {  # id test
  cp design.orig design.sv
  sed -i -f m.sed design.sv
  if [ "$(cat design.orig)" = "$(cat design.sv)" ]; then echo "$1: mutation did not apply"; return; fi
  qrun -batch -access=rw+/. -uvmhome uvm-1.2 -timescale 1ns/1ns -mfcu design.sv testbench.sv \
       -voptargs="+acc=npr" +UVM_TESTNAME=$2 -do "run -all; exit" > m.log 2>&1
  res=$(grep -oE "(PASS|FAIL) test_[a-z_]+" m.log)
  scb=$(grep -oE "writes=.*mismatches=[0-9]+" m.log)
  err=$(grep -oE "Errors: [0-9]+" m.log | tail -1)
  echo "$1 | $2 | $res | $scb | $err"
  grep -m2 -E "UVM_ERROR|Assertion|\*\* Error" m.log | cut -c1-150
}

cat > m.sed <<'EOS'
s|assign q = sync_ff2;|assign q = sync_ff1;|
EOS
run_mutant sync_one_flop test_smoke

cat > m.sed <<'EOS'
s|rdata  <= rd_in_map ? rd_value : 32'b0;|rdata  <= (aw_held \&\& w_held) ? wdata_q : (rd_in_map ? rd_value : 32'b0);|
EOS
run_mutant slave_rw_conflict test_overlap

cp design.orig design.sv
