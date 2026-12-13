#!/bin/sh
# Collect the files for EDA Playground into one flat folder: build/eda
set -e
cd "$(dirname "$0")/.."
out=build/eda
rm -rf $out
mkdir -p $out
cat rtl/sync_2ff.sv rtl/reset_sync.sv rtl/async_fifo.sv \
    rtl/axil_regfile_slave.sv rtl/axil_cdc_bridge.sv rtl/axil_top.sv > $out/design.sv
cp tb/uvm/* $out/
printf '`include "%s"\n' axil_if.sv axil_assertions.sv sync_assertions.sv axil_pkg.sv tb_top.sv > $out/testbench.sv
echo "files for EDA Playground are in $out"
