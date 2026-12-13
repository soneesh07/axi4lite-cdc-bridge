// Checks on the clock-domain crossings, bound into the design.
`timescale 1ns/1ps

// bound into every sync_2ff: two flops means the output is the input from two clocks ago
module sync_checker #(
  parameter int WIDTH = 1
) (
  input logic             clk,
  input logic             rst_n,
  input logic [WIDTH-1:0] d,
  input logic [WIDTH-1:0] q
);
  a_latency: assert property (@(posedge clk)
    (rst_n && $past(rst_n, 1) && $past(rst_n, 2)) |-> (q == $past(d, 2)))
    else $error("synchronizer latency is not 2 clocks");
endmodule

bind sync_2ff sync_checker #(.WIDTH(WIDTH)) u_sync_chk (.clk(clk), .rst_n(rst_n), .d(d), .q(q));

// bound into every async_fifo: what crosses is a Gray pointer, so at most one
// bit may change per clock of the clock that drives it (the source clock)
module fifo_cross_checker #(
  parameter int PW = 4
) (
  input logic          wclk, wrst_n,
  input logic          rclk, rrst_n,
  input logic [PW-1:0] wptr,   // write pointer, on its way to the read domain
  input logic [PW-1:0] rptr    // read pointer, on its way to the write domain
);
  a_gray_wptr: assert property (@(posedge wclk) disable iff (!wrst_n)
    ($countones(wptr ^ $past(wptr)) <= 1))
    else $error("write pointer crossing changed more than one bit");
  a_gray_rptr: assert property (@(posedge rclk) disable iff (!rrst_n)
    ($countones(rptr ^ $past(rptr)) <= 1))
    else $error("read pointer crossing changed more than one bit");
endmodule

bind async_fifo fifo_cross_checker #(.PW(ADDR_WIDTH + 1)) u_x_chk (
  .wclk(wclk), .wrst_n(wrst_n), .rclk(rclk), .rrst_n(rrst_n),
  .wptr(u_sync_w2r.d), .rptr(u_sync_r2w.d));
