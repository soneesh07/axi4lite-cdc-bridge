#!/bin/sh
# Simulate single transfers, dump VCDs and render PNGs into docs/waves/ (needs iverilog + python3 + matplotlib)
cd "$(dirname "$0")/.."
mkdir -p build docs/waves
run() {  # name scenario kind tm ts phase title
  iverilog -g2012 -P tb_axil_waves.TM_PS=$4 -P tb_axil_waves.TS_PS=$5 -P tb_axil_waves.PHASE_PS=$6 \
    -o build/waves_$1.vvp rtl/*.sv tb/axil/tb_axil_waves.sv || exit 1
  vvp build/waves_$1.vvp +SCEN=$2 +VCD=build/waves_$1.vcd | grep -E "^PASS|^FAIL" || exit 1
  python3 scripts/plot_waves.py build/waves_$1.vcd docs/waves/$1.png $3 "$7" || exit 1
}
run wave_write           write write 10000 10000 2500 "Write, OKAY: both clocks 10 ns"
run wave_read            read  read  10000 10000 2500 "Read of the ID register: both clocks 10 ns"
run wave_error           error write 10000 10000 2500 "Write to a read-only register, SLVERR: both clocks 10 ns"
run wave_write_slow_slave  write write 10000 30000 0 "Write, OKAY: m_clk 10 ns, s_clk 30 ns (slave slower)"
run wave_write_slow_master write write 30000 10000 0 "Write, OKAY: m_clk 30 ns, s_clk 10 ns (master slower)"
echo "images are in docs/waves/"
