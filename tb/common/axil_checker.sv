// Passive AXI4-Lite protocol checker.
// Written as clocked checks because Icarus does not run concurrent SVA.
`timescale 1ns/1ps

module axil_checker (
  input logic        aclk, aresetn,
  input logic        awvalid, awready,
  input logic [31:0] awaddr,
  input logic        wvalid, wready,
  input logic [31:0] wdata,
  input logic [3:0]  wstrb,
  input logic        bvalid, bready,
  input logic [1:0]  bresp,
  input logic        arvalid, arready,
  input logic [31:0] araddr,
  input logic        rvalid, rready,
  input logic [31:0] rdata,
  input logic [1:0]  rresp
);
  integer errors = 0;
  integer n_aw = 0, n_w = 0, n_b = 0, n_ar = 0, n_r = 0;

  // values from the previous clock edge
  logic aw_wait = 0, w_wait = 0, b_wait = 0, ar_wait = 0, r_wait = 0;
  logic [31:0] awaddr_p, wdata_p, araddr_p, rdata_p;
  logic [3:0]  wstrb_p;
  logic [1:0]  bresp_p, rresp_p;

  task fail(input string msg);
    errors = errors + 1;
    $display("FAIL: protocol: %s at %0t", msg, $time);
  endtask

  always @(posedge aclk) begin
    if (!aresetn) begin
      if (bvalid !== 1'b0 || rvalid !== 1'b0) fail("BVALID/RVALID high in reset");
      aw_wait = 0; w_wait = 0; b_wait = 0; ar_wait = 0; r_wait = 0;
      n_aw = 0; n_w = 0; n_b = 0; n_ar = 0; n_r = 0;
    end else begin
      // VALID must stay high, with the same payload, until READY
      if (aw_wait && (!awvalid || awaddr !== awaddr_p)) fail("AW changed before AWREADY");
      if (w_wait && (!wvalid || wdata !== wdata_p || wstrb !== wstrb_p)) fail("W changed before WREADY");
      if (b_wait && (!bvalid || bresp !== bresp_p)) fail("B changed before BREADY");
      if (ar_wait && (!arvalid || araddr !== araddr_p)) fail("AR changed before ARREADY");
      if (r_wait && (!rvalid || rdata !== rdata_p || rresp !== rresp_p)) fail("R changed before RREADY");

      // a response needs its request first
      if (bvalid && (n_aw <= n_b || n_w <= n_b)) fail("BVALID before AW and W were accepted");
      if (rvalid && n_ar <= n_r) fail("RVALID before AR was accepted");

      // only OKAY and SLVERR are allowed
      if (bvalid && bresp !== 2'b00 && bresp !== 2'b10) fail("bad BRESP");
      if (rvalid && rresp !== 2'b00 && rresp !== 2'b10) fail("bad RRESP");

      if (awvalid && awready) n_aw++;
      if (wvalid && wready)   n_w++;
      if (bvalid && bready)   n_b++;
      if (arvalid && arready) n_ar++;
      if (rvalid && rready)   n_r++;

      aw_wait = awvalid && !awready;  awaddr_p = awaddr;
      w_wait  = wvalid && !wready;    wdata_p = wdata;  wstrb_p = wstrb;
      b_wait  = bvalid && !bready;    bresp_p = bresp;
      ar_wait = arvalid && !arready;  araddr_p = araddr;
      r_wait  = rvalid && !rready;    rdata_p = rdata;  rresp_p = rresp;
    end
  end
endmodule
