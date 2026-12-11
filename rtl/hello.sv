// Phase 0 smoke module: confirms lint + sim flow works. Removed after Phase 1.
module hello (
  input  logic clk,
  input  logic rst_n,
  output logic [3:0] cnt
);
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) cnt <= '0;
    else        cnt <= cnt + 4'd1;
endmodule
