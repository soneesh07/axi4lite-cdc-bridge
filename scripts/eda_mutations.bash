#!/bin/bash
# Reproduce 4 bug-injection results on Questa (EDA Playground). Paste as run.bash.
# Each broken copy of design.sv is built and only the test that catches it is run.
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
s|if (wstrb_q\[b\])$|if (1)|
EOS
run_mutant slave_strobe_ignored test_strobes

cat > m.sed <<'EOS'
s|assign wr_in_map    = (awaddr_q\[ADDR_WIDTH-1:6\] == '0);|assign wr_in_map    = (awaddr_q[ADDR_WIDTH-1:7] == '0);|
EOS
run_mutant slave_decode_wide test_error_addr

cat > m.sed <<'EOS'
s|assign do_write     = aw_held \&\& w_held \&\& (!bvalid \|\| bready);|assign do_write     = aw_held \&\& (!bvalid \|\| bready);|
EOS
run_mutant slave_b_before_w test_reg_rw

cat > m.sed <<'EOS'
s|\.wdata(s_bresp), \.wfull(b_full),|.wdata(2'b00), .wfull(b_full),|
EOS
run_mutant bridge_bresp_okay test_reg_rw

cp design.orig design.sv
