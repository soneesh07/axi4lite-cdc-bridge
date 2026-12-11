// 2-flop synchronizer. Use ONLY for a single bit or a Gray-coded bus
// (at most one bit changes per source cycle). Never for arbitrary multi-bit data.
`timescale 1ns/1ps

module sync_2ff #(
  parameter int WIDTH = 1
) (
  input  logic             clk,    // destination clock
  input  logic             rst_n,  // async assert (destination domain reset)
  input  logic [WIDTH-1:0] d,      // from source domain
  output logic [WIDTH-1:0] q       // synchronized into clk domain
);
  (* ASYNC_REG = "TRUE" *) logic [WIDTH-1:0] sync_ff1, sync_ff2;

  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) begin
      sync_ff1 <= '0;
      sync_ff2 <= '0;
    end else begin
      sync_ff1 <= d;
      sync_ff2 <= sync_ff1;
    end

  assign q = sync_ff2;
endmodule
