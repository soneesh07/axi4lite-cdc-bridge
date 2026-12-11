# AXI4-Lite CDC bridge - build flow (Icarus + Verilator + Yosys)
RTL_SRCS := $(wildcard rtl/*.sv)
BUILD    := build

.PHONY: lint sim_blocks sim_fifo sim_slave sim_bridge sim_all synth clean

lint:
	verilator --lint-only -Wall -Wno-DECLFILENAME rtl/sync_2ff.sv --top-module sync_2ff
	verilator --lint-only -Wall -Wno-DECLFILENAME rtl/reset_sync.sv --top-module reset_sync
	@echo "lint OK"

sim_blocks:
	@mkdir -p $(BUILD)
	iverilog -g2012 -o $(BUILD)/blocks.vvp rtl/sync_2ff.sv rtl/reset_sync.sv tb/common/tb_sync_blocks.sv
	vvp $(BUILD)/blocks.vvp | tee $(BUILD)/blocks.log

sim_fifo sim_slave sim_bridge:
	@echo "$@: not implemented yet"

sim_all: sim_blocks

synth:
	@echo "synth: not implemented yet"

clean:
	rm -rf $(BUILD) obj_dir
