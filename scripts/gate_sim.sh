#!/bin/sh
# Simulate the synthesized (generic gate) netlist with the bridge testbench.
cd "$(dirname "$0")/.."
RTL="rtl/sync_2ff.sv rtl/reset_sync.sv rtl/async_fifo.sv rtl/axil_regfile_slave.sv rtl/axil_cdc_bridge.sv rtl/axil_top.sv"
mkdir -p build
yosys -q -p "read_verilog -sv $RTL; hierarchy -check -top axil_top; synth -top axil_top; write_verilog -noattr build/axil_top_net.v" 2>&1 | grep -v "Replacing memory"
for r in 10000:10000:2500 10000:30000:0 30000:10000:0; do
  tm=${r%%:*}; rest=${r#*:}; ts=${rest%%:*}; ph=${rest#*:}
  iverilog -g2012 -P tb_axil_bridge.TM_PS=$tm -P tb_axil_bridge.TS_PS=$ts -P tb_axil_bridge.PHASE_PS=$ph \
    -o build/gate.vvp build/axil_top_net.v tb/common/axil_checker.sv tb/axil/tb_axil_bridge.sv || exit 1
  vvp build/gate.vvp | grep -E "^RESULT|^PASS|^FAIL" | tee -a build/gate_sim.log
done
grep -q FAIL build/gate_sim.log && { echo "GATE SIM FAILED"; exit 1; }
echo "GATE SIM PASSED (3 ratios)"
