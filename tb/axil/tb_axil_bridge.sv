// End-to-end tests: master tasks -> CDC bridge -> register slave.
// Clock periods are parameters so the Makefile can sweep clock ratios.
`timescale 1ns/1ps

module tb_axil_bridge;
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

  // protocol checkers on both sides of the bridge
  axil_checker chk (.aresetn(dut.m_rst_n), .*);
  axil_checker chk_s (
    .aclk(s_clk), .aresetn(dut.s_rst_n),
    .awvalid(dut.s_awvalid), .awready(dut.s_awready), .awaddr(dut.s_awaddr),
    .wvalid(dut.s_wvalid), .wready(dut.s_wready), .wdata(dut.s_wdata), .wstrb(dut.s_wstrb),
    .bvalid(dut.s_bvalid), .bready(dut.s_bready), .bresp(dut.s_bresp),
    .arvalid(dut.s_arvalid), .arready(dut.s_arready), .araddr(dut.s_araddr),
    .rvalid(dut.s_rvalid), .rready(dut.s_rready), .rdata(dut.s_rdata), .rresp(dut.s_rresp));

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

  localparam integer N = 40;   // transfers in the pipelined tests

  // every 5th address is outside the map, so OKAY and SLVERR are mixed
  function automatic [31:0] pipe_addr(input integer k);
    return (k % 5 == 4) ? 32'h100 : 32'h1C + 4 * (k % 9);
  endfunction

  integer i, k, lat, aw_stalls, ar_stalls;
  logic [31:0] model [0:15];

  initial begin
    aw_stalls = 0; ar_stalls = 0;
    #1;
    do_reset();

    // 1. write and read back every RW register
    for (i = 0; i < 16; i++)
      if (!(i == 1 || i == 4 || i == 5 || i == 6))
        axi_write(i*4, 32'hB000_0000 + i, 4'hF, OKAY);
    for (i = 0; i < 16; i++)
      if (!(i == 1 || i == 4 || i == 5 || i == 6))
        axi_read(i*4, 32'hB000_0000 + i, OKAY);
    axi_read(32'h10, 32'hA117_0001, OKAY);

    // 2. strobes, AW/W ordering, slow B and R
    axi_write(32'h0C, 32'h1122_3344, 4'hF, OKAY, 0, 6, 0);
    axi_write(32'h0C, 32'hAABB_CCDD, 4'b0101, OKAY, 6, 0, 0);
    axi_read (32'h0C, 32'h11BB_33DD, OKAY, 12);
    axi_write(32'h08, 32'h0000_0077, 4'hF, OKAY, 0, 0, 12);
    axi_read (32'h08, 32'h0000_0077, OKAY);

    // 3. error responses cross the bridge
    axi_write(32'h10, 32'h0, 4'hF, SLVERR);
    axi_write(32'h40, 32'h0, 4'hF, SLVERR);
    axi_read (32'h40, 32'h0, SLVERR);
    axi_read (32'h18, 32'h3, OKAY);
    axi_read (32'h14, writes_ok, OKAY);

    // 4. read latency in master cycles
    @(negedge aclk);
    araddr = 32'h10; arvalid = 1; rready = 0;
    while (!arready) @(negedge aclk);
    @(negedge aclk); arvalid = 0;
    lat = 1;
    while (!rvalid) begin @(negedge aclk); lat++; end
    rready = 1; @(negedge aclk); rready = 0;

    // 5. pipelined writes: B not accepted at first, so the FIFOs fill up
    do_reset();
    for (i = 0; i < 16; i++) model[i] = 0;
    for (i = 0; i < N; i++)
      if (pipe_addr(i) < 32'h40) model[pipe_addr(i) >> 2] = 32'hC000_0000 + i;
    @(negedge aclk);
    fork
      for (int a = 0; a < N; a++) begin
        awaddr = pipe_addr(a); awvalid = 1;
        while (!awready) begin aw_stalls++; @(negedge aclk); end
        @(negedge aclk); awvalid = 0;
      end
      for (int d = 0; d < N; d++) begin
        wdata = 32'hC000_0000 + d; wstrb = 4'hF; wvalid = 1;
        while (!wready) @(negedge aclk);
        @(negedge aclk); wvalid = 0;
      end
      begin
        #(40.0 * (TM_PS + TS_PS) / 1000.0);
        @(negedge aclk); bready = 1;
        for (int n = 0; n < N; n++) begin
          while (!bvalid) @(negedge aclk);
          check(bresp, (n % 5 == 4) ? SLVERR : OKAY, $sformatf("pipelined BRESP %0d", n));
          @(negedge aclk);
        end
        bready = 0;
      end
    join
    check(aw_stalls > 0, 1, "AW saw backpressure");
    for (i = 7; i < 16; i++) axi_read(i*4, model[i], OKAY);

    // 6. pipelined reads with R blocked at first
    @(negedge aclk);
    fork
      for (int a = 0; a < N; a++) begin
        araddr = pipe_addr(a); arvalid = 1;
        while (!arready) begin ar_stalls++; @(negedge aclk); end
        @(negedge aclk); arvalid = 0;
      end
      begin
        #(80.0 * (TM_PS + TS_PS) / 1000.0);
        @(negedge aclk); rready = 1;
        for (int n = 0; n < N; n++) begin
          while (!rvalid) @(negedge aclk);
          k = pipe_addr(n) >> 2;
          check(rresp, (n % 5 == 4) ? SLVERR : OKAY, $sformatf("pipelined RRESP %0d", n));
          check(rdata, (n % 5 == 4) ? 32'h0 : model[k], $sformatf("pipelined RDATA %0d", n));
          @(negedge aclk);
        end
        rready = 0;
      end
    join
    check(ar_stalls > 0, 1, "AR saw backpressure");

    // 7. reset with transfers still inside the bridge
    @(negedge aclk);
    for (i = 0; i < 4; i++) begin
      awaddr = 32'h00; wdata = 32'hFFFF_FFFF; wstrb = 4'hF; awvalid = 1; wvalid = 1;
      araddr = 32'h10; arvalid = 1;
      @(negedge aclk);
    end
    do_reset();
    repeat (50) @(negedge aclk);
    check({bvalid, rvalid}, 2'b00, "no stale responses after reset");
    axi_read(32'h00, 32'h0, OKAY);
    axi_read(32'h14, 32'h0, OKAY);

    errors = errors + chk.errors + chk_s.errors;
    $display("RESULT Tm=%0dps Ts=%0dps | checks=%0d errors=%0d | read_latency=%0d m_clk cycles | aw_stalls=%0d ar_stalls=%0d",
             TM_PS, TS_PS, checks, errors, lat, aw_stalls, ar_stalls);
    if (errors == 0) $display("PASS: tb_axil_bridge");
    else             $display("FAIL: tb_axil_bridge (%0d errors)", errors);
    $finish;
  end

  // stop a hung handshake
  initial begin
    #2000000;
    $display("FAIL: timeout");
    $finish;
  end
endmodule
