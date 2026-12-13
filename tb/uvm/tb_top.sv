// UVM testbench top. Options:
//   +UVM_TESTNAME=<test>  +TM_PS=<master period>  +TS_PS=<slave period>
`timescale 1ns/1ps

module tb_top;
  import uvm_pkg::*;
  import axil_pkg::*;

  int tm_ps = 10000;
  int ts_ps = 10000;
  logic aclk = 0;
  logic s_clk = 0;
  logic por_n = 1;

  axil_if vif (.aclk(aclk));
  wire arst_n = por_n && !vif.rst_req;

  axil_top dut (
    .m_clk(aclk), .s_clk(s_clk), .arst_n(arst_n),
    .m_awprot(3'b000), .m_arprot(3'b000),
    .m_awvalid(vif.awvalid),
    .m_awready(vif.awready),
    .m_awaddr(vif.awaddr),
    .m_wvalid(vif.wvalid),
    .m_wready(vif.wready),
    .m_wdata(vif.wdata),
    .m_wstrb(vif.wstrb),
    .m_bvalid(vif.bvalid),
    .m_bready(vif.bready),
    .m_bresp(vif.bresp),
    .m_arvalid(vif.arvalid),
    .m_arready(vif.arready),
    .m_araddr(vif.araddr),
    .m_rvalid(vif.rvalid),
    .m_rready(vif.rready),
    .m_rdata(vif.rdata),
    .m_rresp(vif.rresp));

  assign vif.rst_n = dut.m_rst_n;

  // assertions on the master side and on the slave side of the bridge
  axil_assertions sva_m (
    .aclk(aclk), .rst_n(dut.m_rst_n),
    .awvalid(vif.awvalid),
    .awready(vif.awready),
    .awaddr(vif.awaddr),
    .wvalid(vif.wvalid),
    .wready(vif.wready),
    .wdata(vif.wdata),
    .wstrb(vif.wstrb),
    .bvalid(vif.bvalid),
    .bready(vif.bready),
    .bresp(vif.bresp),
    .arvalid(vif.arvalid),
    .arready(vif.arready),
    .araddr(vif.araddr),
    .rvalid(vif.rvalid),
    .rready(vif.rready),
    .rdata(vif.rdata),
    .rresp(vif.rresp));

  axil_assertions sva_s (
    .aclk(s_clk), .rst_n(dut.s_rst_n),
    .awvalid(dut.s_awvalid),
    .awready(dut.s_awready),
    .awaddr(dut.s_awaddr),
    .wvalid(dut.s_wvalid),
    .wready(dut.s_wready),
    .wdata(dut.s_wdata),
    .wstrb(dut.s_wstrb),
    .bvalid(dut.s_bvalid),
    .bready(dut.s_bready),
    .bresp(dut.s_bresp),
    .arvalid(dut.s_arvalid),
    .arready(dut.s_arready),
    .araddr(dut.s_araddr),
    .rvalid(dut.s_rvalid),
    .rready(dut.s_rready),
    .rdata(dut.s_rdata),
    .rresp(dut.s_rresp));

  initial begin
    void'($value$plusargs("TM_PS=%d", tm_ps));
    void'($value$plusargs("TS_PS=%d", ts_ps));
    vif.tm_ps = tm_ps;
    vif.ts_ps = ts_ps;
    $display("clock periods: master %0d ps, slave %0d ps", tm_ps, ts_ps);
    fork
      forever begin #(vif.tm_ps / 2000.0); aclk = ~aclk; end
      begin
        #2.5;                      // phase offset
        forever begin #(vif.ts_ps / 2000.0); s_clk = ~s_clk; end
      end
      begin
        #1 por_n = 0;
        #($urandom_range(600, 400) * 1ns) por_n = 1;
      end
    join_none
  end

  initial begin
    uvm_config_db#(virtual axil_if)::set(null, "*", "vif", vif);
    run_test();
  end
endmodule
