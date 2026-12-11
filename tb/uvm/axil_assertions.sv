// SVA protocol checks, instantiated on both sides of the bridge
`timescale 1ns/1ps

module axil_assertions (
  input logic        aclk, rst_n,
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
  // number of handshakes seen on each channel
  int n_aw, n_w, n_b, n_ar, n_r;
  always @(posedge aclk or negedge rst_n)
    if (!rst_n) begin
      n_aw <= 0; n_w <= 0; n_b <= 0; n_ar <= 0; n_r <= 0;
    end else begin
      if (awvalid && awready) n_aw <= n_aw + 1;
      if (wvalid && wready)   n_w  <= n_w + 1;
      if (bvalid && bready)   n_b  <= n_b + 1;
      if (arvalid && arready) n_ar <= n_ar + 1;
      if (rvalid && rready)   n_r  <= n_r + 1;
    end

  // VALID and payload hold until READY
  a_aw_stable: assert property (@(posedge aclk) disable iff (!rst_n)
    awvalid && !awready |=> awvalid && $stable(awaddr)) else $error("AW not stable");
  a_w_stable: assert property (@(posedge aclk) disable iff (!rst_n)
    wvalid && !wready |=> wvalid && $stable(wdata) && $stable(wstrb)) else $error("W not stable");
  a_b_stable: assert property (@(posedge aclk) disable iff (!rst_n)
    bvalid && !bready |=> bvalid && $stable(bresp)) else $error("B not stable");
  a_ar_stable: assert property (@(posedge aclk) disable iff (!rst_n)
    arvalid && !arready |=> arvalid && $stable(araddr)) else $error("AR not stable");
  a_r_stable: assert property (@(posedge aclk) disable iff (!rst_n)
    rvalid && !rready |=> rvalid && $stable(rdata) && $stable(rresp)) else $error("R not stable");

  // no response without a request
  a_b_after_aw_w: assert property (@(posedge aclk) disable iff (!rst_n)
    bvalid |-> (n_aw > n_b) && (n_w > n_b)) else $error("B before AW and W");
  a_r_after_ar: assert property (@(posedge aclk) disable iff (!rst_n)
    rvalid |-> (n_ar > n_r)) else $error("R before AR");

  // only OKAY or SLVERR
  a_bresp_legal: assert property (@(posedge aclk) disable iff (!rst_n)
    bvalid |-> (bresp == 2'b00 || bresp == 2'b10)) else $error("bad BRESP");
  a_rresp_legal: assert property (@(posedge aclk) disable iff (!rst_n)
    rvalid |-> (rresp == 2'b00 || rresp == 2'b10)) else $error("bad RRESP");

  // responses are low in reset
  a_reset_quiet: assert property (@(posedge aclk)
    !rst_n ##1 !rst_n |-> !bvalid && !rvalid) else $error("response during reset");
endmodule
