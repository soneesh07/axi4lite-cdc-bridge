// Phase 0 smoke testbench (self-checking, no classes).
module hello_tb;
  logic clk = 0, rst_n = 0;
  logic [3:0] cnt;
  hello dut (.*);
  always #5 clk = ~clk;
  initial begin
    repeat (3) @(posedge clk);
    rst_n = 1;
    repeat (20) @(posedge clk);
    if (cnt === 4'd4) $display("PASS: hello_tb cnt=%0d", cnt);
    else              $display("FAIL: hello_tb cnt=%0d", cnt);
    $finish;
  end
endmodule
