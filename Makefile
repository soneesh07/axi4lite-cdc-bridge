# AXI4-Lite CDC bridge - build flow (Icarus + Verilator + Yosys)
RTL_SRCS := $(filter-out rtl/hello.sv,$(wildcard rtl/*.sv))
BUILD    := build

.PHONY: lint sim_hello sim_fifo sim_slave sim_bridge sim_all synth clean

lint:
	verilator --lint-only -Wall -Wno-DECLFILENAME rtl/hello.sv --top-module hello
	@echo "lint OK"

sim_hello:
	@mkdir -p $(BUILD)
	iverilog -g2012 -o $(BUILD)/hello.vvp rtl/hello.sv tb/hello_tb.sv
	vvp $(BUILD)/hello.vvp

sim_fifo sim_slave sim_bridge:
	@echo "$@: not implemented yet"

sim_all: sim_hello

synth:
	@echo "synth: not implemented yet"

clean:
	rm -rf $(BUILD) obj_dir
