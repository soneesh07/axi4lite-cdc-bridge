# AXI4-Lite CDC bridge - build flow (Icarus + Verilator + Yosys)
RTL_SRCS := $(wildcard rtl/*.sv)
BUILD    := build

.PHONY: lint sim_blocks sim_fifo sim_fifo_directed sim_fifo_sweep wave_fifo sim_slave sim_bridge sim_all synth gate_sim waves eda mutants_icarus fifo_flow_check clean

lint:
	verilator --lint-only -Wall -Wno-DECLFILENAME rtl/sync_2ff.sv --top-module sync_2ff
	verilator --lint-only -Wall -Wno-DECLFILENAME rtl/reset_sync.sv --top-module reset_sync
	verilator --lint-only -Wall -Wno-DECLFILENAME rtl/sync_2ff.sv rtl/async_fifo.sv --top-module async_fifo
	verilator --lint-only -Wall -Wno-DECLFILENAME rtl/axil_regfile_slave.sv --top-module axil_regfile_slave
	verilator --lint-only -Wall -Wno-DECLFILENAME $(RTL_SRCS) --top-module axil_top
	@echo "lint OK"

sim_blocks:
	@mkdir -p $(BUILD)
	iverilog -g2012 -o $(BUILD)/blocks.vvp rtl/sync_2ff.sv rtl/reset_sync.sv tb/common/tb_sync_blocks.sv
	vvp $(BUILD)/blocks.vvp | tee $(BUILD)/blocks.log
	@grep -q '^PASS' $(BUILD)/blocks.log && ! grep -q '^FAIL' $(BUILD)/blocks.log

FIFO_RATIOS := 1:1:1515000 2:1:0 1:2:0 5:3:0 3:5:0 10:1:0 1:10:0 100:101:0
FIFO_SRCS   := rtl/sync_2ff.sv rtl/reset_sync.sv rtl/async_fifo.sv

sim_fifo_directed:
	@mkdir -p $(BUILD)
	iverilog -g2012 -o $(BUILD)/fifo_dir.vvp $(FIFO_SRCS) tb/fifo/tb_async_fifo_directed.sv
	vvp $(BUILD)/fifo_dir.vvp | tee $(BUILD)/fifo_directed.log
	@grep -q '^PASS' $(BUILD)/fifo_directed.log && ! grep -q '^FAIL' $(BUILD)/fifo_directed.log

sim_fifo_sweep:
	@mkdir -p $(BUILD)
	@: > $(BUILD)/fifo_sweep.log
	@for r in $(FIFO_RATIOS); do \
	  fw=$${r%%:*}; rest=$${r#*:}; fr=$${rest%%:*}; ph=$${rest#*:}; \
	  iverilog -g2012 -Ptb_async_fifo.FW=$$fw -Ptb_async_fifo.FR=$$fr -Ptb_async_fifo.PHASE_PS=$$ph \
	    -o $(BUILD)/fifo_$${fw}_$${fr}.vvp $(FIFO_SRCS) tb/fifo/tb_async_fifo.sv || exit 1; \
	  vvp $(BUILD)/fifo_$${fw}_$${fr}.vvp | tee -a $(BUILD)/fifo_sweep.log | grep -E "^RESULT|FAIL"; \
	done; \
	if grep -q FAIL $(BUILD)/fifo_sweep.log || [ $$(grep -c "^PASS" $(BUILD)/fifo_sweep.log) -ne $(words $(FIFO_RATIOS)) ]; then echo "FIFO SWEEP FAILED"; exit 1; fi; \
	echo "FIFO SWEEP PASSED ($(words $(FIFO_RATIOS)) ratios)"

sim_fifo: sim_fifo_directed sim_fifo_sweep

# short run that dumps a VCD for waveform viewing
wave_fifo:
	@mkdir -p $(BUILD) docs/waves
	iverilog -g2012 -Ptb_async_fifo.FW=5 -Ptb_async_fifo.FR=3 -Ptb_async_fifo.NWORDS=300 -Ptb_async_fifo.DUMP=1 \
	  -o $(BUILD)/fifo_wave.vvp $(FIFO_SRCS) tb/fifo/tb_async_fifo.sv
	vvp $(BUILD)/fifo_wave.vvp | grep -E "^RESULT|PASS|FAIL"
	cp $(BUILD)/tb_async_fifo.vcd docs/waves/async_fifo_5to3.vcd

SLAVE_SRCS := rtl/axil_regfile_slave.sv tb/common/axil_checker.sv tb/axil/tb_axil_slave.sv

sim_slave:
	@mkdir -p $(BUILD)
	iverilog -g2012 -o $(BUILD)/slave.vvp $(SLAVE_SRCS)
	vvp $(BUILD)/slave.vvp | tee $(BUILD)/slave_directed.log
	@grep -q '^PASS' $(BUILD)/slave_directed.log && ! grep -q '^FAIL' $(BUILD)/slave_directed.log

# master period : slave period : slave phase (ps)
BRIDGE_RATIOS := 10000:10000:2500 10000:20000:0 20000:10000:0 6000:10000:0 10000:6000:0 \
                 10000:100000:0 100000:10000:0 10100:10000:0
BRIDGE_SRCS   := $(RTL_SRCS) tb/common/axil_checker.sv tb/axil/tb_axil_bridge.sv

sim_bridge:
	@mkdir -p $(BUILD)
	@: > $(BUILD)/bridge_sweep.log
	@for r in $(BRIDGE_RATIOS); do \
	  tm=$${r%%:*}; rest=$${r#*:}; ts=$${rest%%:*}; ph=$${rest#*:}; \
	  iverilog -g2012 -Ptb_axil_bridge.TM_PS=$$tm -Ptb_axil_bridge.TS_PS=$$ts -Ptb_axil_bridge.PHASE_PS=$$ph \
	    -o $(BUILD)/bridge_$${tm}_$${ts}.vvp $(BRIDGE_SRCS) || exit 1; \
	  vvp $(BUILD)/bridge_$${tm}_$${ts}.vvp | tee -a $(BUILD)/bridge_sweep.log | grep -E "^RESULT|FAIL"; \
	done; \
	if grep -q FAIL $(BUILD)/bridge_sweep.log || [ $$(grep -c "^PASS" $(BUILD)/bridge_sweep.log) -ne $(words $(BRIDGE_RATIOS)) ]; then echo "BRIDGE SWEEP FAILED"; exit 1; fi; \
	echo "BRIDGE SWEEP PASSED ($(words $(BRIDGE_RATIOS)) ratios)"

sim_all: sim_blocks sim_fifo sim_slave sim_bridge

synth:
	sh scripts/synth.sh

# simulate the synthesized netlist
gate_sim:
	@rm -f build/gate_sim.log
	sh scripts/gate_sim.sh

clean:
	rm -rf $(BUILD) obj_dir

# gather the UVM files for EDA Playground
eda:
	sh scripts/make_eda.sh

# run the fast tests against every injected bug
mutants_icarus:
	sh scripts/mutant_icarus.sh all

# FIFO overflow/underflow assertions in Verilator: clean RTL passes, fifo_read_empty is caught
fifo_flow_check:
	sh scripts/fifo_flow_check.sh

# render the README waveform figures (needs matplotlib)
waves:
	sh scripts/make_waves.sh
