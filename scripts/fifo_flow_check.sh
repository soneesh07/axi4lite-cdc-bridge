#!/bin/sh
# Checks the FIFO overflow/underflow assertions (tb/uvm/sync_assertions.sv) in Verilator:
#   1. clean RTL + FIFO directed test        -> must pass, no assertion failure
#   2. fifo_read_empty mutant (same test)    -> the a_no_underflow assertion must fail
# NO_USAGE_CHECK is set because the directed test reads while empty on purpose.
cd "$(dirname "$0")/.."
mkdir -p build/vl
sh scripts/mutate.sh fifo_read_empty > /dev/null || exit 1
run() {  # name  rtl-dir
  rm -rf build/vl/obj_$1
  verilator --binary --timing --assert -Wno-fatal -Wno-lint -Wno-style -DNO_USAGE_CHECK \
    --top-module tb_async_fifo_directed -Mdir build/vl/obj_$1 \
    $2/sync_2ff.sv $2/reset_sync.sv $2/async_fifo.sv tb/uvm/sync_assertions.sv \
    tb/fifo/tb_async_fifo_directed.sv > build/vl/$1.build.log 2>&1 || { echo "build failed, see build/vl/$1.build.log"; exit 1; }
  ./build/vl/obj_$1/Vtb_async_fifo_directed 2>&1 | tee build/vl/$1.log
}
run clean rtl
grep -q '^PASS' build/vl/clean.log && ! grep -q 'Assertion failed' build/vl/clean.log || { echo "FLOW CHECK FAILED: clean RTL"; exit 1; }
run mutant build/mut/fifo_read_empty/rtl
grep -q 'a_no_underflow' build/vl/mutant.log || { echo "FLOW CHECK FAILED: mutant not caught"; exit 1; }
echo "FLOW CHECK PASSED (clean RTL clean, fifo_read_empty caught by a_no_underflow)"
