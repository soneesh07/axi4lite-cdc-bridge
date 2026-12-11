// Reset synchronizer: asynchronous assert, synchronous de-assert (2-flop).
`timescale 1ns/1ps

module reset_sync (
  input  logic clk,
  input  logic arst_n,   // asynchronous active-low reset input
  output logic srst_n    // reset for this clock domain
);
  (* ASYNC_REG = "TRUE" *) logic sync_ff1, sync_ff2;

  always_ff @(posedge clk or negedge arst_n)
    if (!arst_n) begin
      sync_ff1 <= 1'b0;
      sync_ff2 <= 1'b0;
    end else begin
      sync_ff1 <= 1'b1;
      sync_ff2 <= sync_ff1;
    end

  assign srst_n = sync_ff2;
endmodule
