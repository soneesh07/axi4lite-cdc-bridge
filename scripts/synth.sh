#!/bin/sh
# Yosys synthesis: generic gates, iCE40 and Xilinx 7-series. Reports go to docs/results/.
cd "$(dirname "$0")/.."
RTL="rtl/sync_2ff.sv rtl/reset_sync.sv rtl/async_fifo.sv rtl/axil_regfile_slave.sv rtl/axil_cdc_bridge.sv rtl/axil_top.sv"
mkdir -p docs/results build
set -e
yosys -q -l build/synth_generic.log -p "read_verilog -sv $RTL; hierarchy -check -top axil_top; synth -top axil_top; check -assert; tee -o docs/results/synth_generic.txt stat"
yosys -q -l build/synth_ice40.log -p "read_verilog -sv $RTL; hierarchy -check -top axil_top; synth_ice40 -top axil_top; check -assert; tee -o docs/results/synth_ice40.txt stat"
yosys -q -l build/synth_xc7.log -p "read_verilog -sv $RTL; hierarchy -check -top axil_top; synth_xilinx -family xc7 -top axil_top; check -assert; tee -o docs/results/synth_xc7.txt stat"
echo "generic gates : $(sed -n '/design hierarchy/,$p' docs/results/synth_generic.txt | grep 'Number of cells' | tr -s ' ')"
echo "latches       : $(grep -c 'DLATCH' docs/results/synth_generic.txt)"
echo "iCE40         : $(grep 'Number of cells' docs/results/synth_ice40.txt | tr -s ' ')"
echo "Xilinx 7      : $(grep 'Number of cells' docs/results/synth_xc7.txt | tail -1 | tr -s ' ')"
echo "synthesis finished, reports in docs/results/"
