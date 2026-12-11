// Phase 1 testbench: sync_2ff latency and reset_sync assert/deassert behaviour.
module tb_sync_blocks;
  logic clk = 0;
  always #5 clk = ~clk;

  int errors = 0;
  task automatic check(input bit cond, input string msg);
    if (!cond) begin errors++; $display("FAIL: %s @%0t", msg, $time); end
  endtask

  // ---- reset_sync ----
  logic arst_n = 1, srst_n;
  reset_sync u_rs (.clk(clk), .arst_n(arst_n), .srst_n(srst_n));

  // ---- sync_2ff (2-bit) ----
  logic       s_rst_n = 1;
  logic [1:0] din = 2'b00, dout;
  sync_2ff #(.WIDTH(2)) u_s (.clk(clk), .rst_n(s_rst_n), .d(din), .q(dout));

  initial begin
    // power-up: assert reset asynchronously (not aligned to a clock edge)
    #3 arst_n = 0; s_rst_n = 0;
    #1 check(srst_n === 1'b0, "reset_sync asserts immediately (async)");
    repeat (3) @(posedge clk);
    // de-assert away from a clock edge
    #2 arst_n = 1; s_rst_n = 1;
    #1 check(srst_n === 1'b0, "srst_n still low right after arst_n release");
    @(posedge clk); #1 check(srst_n === 1'b0, "srst_n low after 1st edge");
    @(posedge clk); #1 check(srst_n === 1'b1, "srst_n released on 2nd edge (sync)");
    $display("reset_sync: asserted immediately, released synchronously after 2 edges");

    // sync_2ff: change input, output must follow after exactly 2 edges
    @(negedge clk); din = 2'b10;
    @(posedge clk); #1 check(dout === 2'b00, "sync_2ff output unchanged after 1 edge");
    @(posedge clk); #1 check(dout === 2'b10, "sync_2ff output updated after 2 edges");
    @(negedge clk); din = 2'b11;
    repeat (2) @(posedge clk); #1 check(dout === 2'b11, "sync_2ff follows 2nd change");
    $display("sync_2ff: 2-cycle latency verified");

    if (errors == 0) $display("PASS: tb_sync_blocks (0 errors)");
    else             $display("FAIL: tb_sync_blocks (%0d errors)", errors);
    $finish;
  end

  initial begin
    $dumpfile("build/tb_sync_blocks.vcd");
    $dumpvars(0, tb_sync_blocks);
  end
endmodule
