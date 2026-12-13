#!/bin/sh
# usage: scripts/mutant_icarus.sh <id>|all
# Runs the fast Icarus tests (no UVM needed) against a broken copy of the RTL.
cd "$(dirname "$0")/.."
run_one() {
  id=$1
  sh scripts/mutate.sh $id > /dev/null || { echo "$id: could not apply"; return; }
  M=build/mut/$id/rtl
  mkdir -p build/mut/$id
  caught=""
  iverilog -g2012 -o build/mut/$id/blocks.vvp $M/sync_2ff.sv $M/reset_sync.sv tb/common/tb_sync_blocks.sv &&
    { vvp build/mut/$id/blocks.vvp | grep -q '^FAIL' && caught="$caught sync_blocks"; }
  iverilog -g2012 -o build/mut/$id/fifo.vvp $M/sync_2ff.sv $M/reset_sync.sv $M/async_fifo.sv tb/fifo/tb_async_fifo_directed.sv &&
    { vvp build/mut/$id/fifo.vvp | grep -q '^FAIL' && caught="$caught fifo_directed"; }
  iverilog -g2012 -Ptb_async_fifo.FW=5 -Ptb_async_fifo.FR=3 -Ptb_async_fifo.NWORDS=3000 -o build/mut/$id/fifosweep.vvp $M/sync_2ff.sv $M/reset_sync.sv $M/async_fifo.sv tb/fifo/tb_async_fifo.sv &&
    { vvp build/mut/$id/fifosweep.vvp | grep -q '^FAIL' && caught="$caught fifo_bench"; }
  iverilog -g2012 -o build/mut/$id/slave.vvp $M/axil_regfile_slave.sv tb/common/axil_checker.sv tb/axil/tb_axil_slave.sv &&
    { vvp build/mut/$id/slave.vvp | grep -q '^FAIL' && caught="$caught slave"; }
  iverilog -g2012 -o build/mut/$id/bridge.vvp $M/*.sv tb/common/axil_checker.sv tb/axil/tb_axil_bridge.sv &&
    { timeout 150 vvp build/mut/$id/bridge.vvp | grep -q '^PASS' || caught="$caught bridge"; }
  echo "$id | ${caught:-NOT CAUGHT}"
}
if [ "$1" = all ]; then
  for id in $(grep -v '^#' scripts/mutations.tsv | cut -f1); do run_one $id; done
else
  run_one "$1"
fi
