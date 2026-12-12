// Waveform scenarios for the README figures (one transfer, dumped to a VCD).
// Run with +SCEN=write|read|error +VCD=<file>; render with scripts/plot_waves.py
`timescale 1ns/1ps

module tb_axil_waves;
  parameter integer TM_PS    = 10000;   // master clock period
  parameter integer TS_PS    = 10000;   // slave clock period
  parameter integer PHASE_PS = 2500;    // slave clock start offset

  logic aclk = 0;                       // master clock
  logic s_clk = 0;
  logic arst_n = 1;
  always #(TM_PS / 2000.0) aclk = ~aclk;
  initial begin
    #(PHASE_PS / 1000.0);
    forever #(TS_PS / 2000.0) s_clk = ~s_clk;
  end

  logic        awvalid = 0, wvalid = 0, bready = 0, arvalid = 0, rready = 0;
  logic        awready, wready, bvalid, arready, rvalid;
  logic [31:0] awaddr = 0, wdata = 0, araddr = 0, rdata;
  logic [3:0]  wstrb = 0;
  logic [1:0]  bresp, rresp;

  axil_top dut (
    .m_clk(aclk), .s_clk(s_clk), .arst_n(arst_n),
    .m_awvalid(awvalid), .m_awready(awready), .m_awaddr(awaddr), .m_awprot(3'b000),
    .m_wvalid(wvalid), .m_wready(wready), .m_wdata(wdata), .m_wstrb(wstrb),
    .m_bvalid(bvalid), .m_bready(bready), .m_bresp(bresp),
    .m_arvalid(arvalid), .m_arready(arready), .m_araddr(araddr), .m_arprot(3'b000),
    .m_rvalid(rvalid), .m_rready(rready), .m_rdata(rdata), .m_rresp(rresp));

  localparam [1:0] OKAY = 2'b00, SLVERR = 2'b10;
  integer errors = 0, checks = 0, writes_ok = 0;

  task check(input logic [31:0] got, input logic [31:0] exp, input string what);
    checks++;
    if (got !== exp) begin
      errors++;
      $display("FAIL: %s: got %h, expected %h", what, got, exp);
    end
  endtask

  // aw_d / w_d / b_d = cycles to wait before AWVALID / WVALID / BREADY
  task automatic axi_write(input logic [31:0] addr, input logic [31:0] data,
                           input logic [3:0] strb, input logic [1:0] exp_resp,
                           input integer aw_d = 0, input integer w_d = 0,
                           input integer b_d = 0);
    @(negedge aclk);
    fork
      begin
        repeat (aw_d) @(negedge aclk);
        awaddr = addr; awvalid = 1;
        while (!awready) @(negedge aclk);
        @(negedge aclk); awvalid = 0;
      end
      begin
        repeat (w_d) @(negedge aclk);
        wdata = data; wstrb = strb; wvalid = 1;
        while (!wready) @(negedge aclk);
        @(negedge aclk); wvalid = 0;
      end
      begin
        while (!bvalid) @(negedge aclk);
        repeat (b_d) @(negedge aclk);
        bready = 1;
        check(bresp, exp_resp, $sformatf("BRESP @%h", addr));
        @(negedge aclk); bready = 0;
      end
    join
    if (exp_resp == OKAY) writes_ok++;
  endtask

  task automatic axi_read(input logic [31:0] addr, input logic [31:0] exp_data,
                          input logic [1:0] exp_resp, input integer r_d = 0);
    @(negedge aclk);
    araddr = addr; arvalid = 1;
    while (!arready) @(negedge aclk);
    @(negedge aclk); arvalid = 0;
    while (!rvalid) @(negedge aclk);
    repeat (r_d) @(negedge aclk);
    rready = 1;
    check(rdata, exp_data, $sformatf("RDATA @%h", addr));
    check(rresp, exp_resp, $sformatf("RRESP @%h", addr));
    @(negedge aclk); rready = 0;
  endtask

  task do_reset;
    arst_n = 0;
    awvalid = 0; wvalid = 0; bready = 0; arvalid = 0; rready = 0;
    writes_ok = 0;
    #(3.0 * (TM_PS + TS_PS) / 1000.0);
    check({awready, wready, arready, bvalid, rvalid}, 5'b00000, "outputs low in reset");
    arst_n = 1;
    wait (dut.m_rst_n && dut.s_rst_n);
    repeat (2) @(negedge aclk);
  endtask

  string scen = "write";
  string vcd  = "build/waves.vcd";

  initial begin
    void'($value$plusargs("SCEN=%s", scen));
    void'($value$plusargs("VCD=%s", vcd));
    #1;
    do_reset();
    $dumpfile(vcd);
    $dumpvars(0, tb_axil_waves);       // dumping starts after reset
    repeat (4) @(negedge aclk);
    if (scen == "write")      axi_write(32'h08, 32'hDEAD_BEEF, 4'hF, OKAY);
    else if (scen == "read")  axi_read (32'h10, 32'hA117_0001, OKAY);
    else if (scen == "error") axi_write(32'h10, 32'h0000_0001, 4'hF, SLVERR);
    else $display("FAIL: unknown scenario %s", scen);
    repeat (6) @(negedge aclk);
    if (errors == 0) $display("PASS: tb_axil_waves %s", scen);
    else             $display("FAIL: tb_axil_waves %s (%0d errors)", scen, errors);
    $finish;
  end

  initial begin
    #2000000;
    $display("FAIL: timeout");
    $finish;
  end
endmodule
