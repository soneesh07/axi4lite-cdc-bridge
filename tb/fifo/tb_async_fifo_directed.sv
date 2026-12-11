`timescale 1ns/1ps
// Directed async FIFO tests: fill/drain exactness, ignored write-when-full /
// read-when-empty, and reset in the middle of operation.
module tb_async_fifo_directed;
  localparam AW = 3, DW = 16, DEPTH = 1 << AW;
  reg wclk = 0, rclk = 0, arst_n = 0;
  always #5   wclk = ~wclk;     // 100 MHz
  always #7   rclk = ~rclk;     // ~71 MHz, asynchronous to wclk
  wire wrst_n, rrst_n;
  reg  winc = 0, rinc = 0;
  reg  [DW-1:0] wdata = 0;
  wire [DW-1:0] rdata;
  wire wfull, rempty;

  reset_sync u_wrs (.clk(wclk), .arst_n(arst_n), .srst_n(wrst_n));
  reset_sync u_rrs (.clk(rclk), .arst_n(arst_n), .srst_n(rrst_n));
  async_fifo #(.DATA_WIDTH(DW), .ADDR_WIDTH(AW)) dut (
    .wclk(wclk), .wrst_n(wrst_n), .winc(winc), .wdata(wdata), .wfull(wfull),
    .rclk(rclk), .rrst_n(rrst_n), .rinc(rinc), .rdata(rdata), .rempty(rempty));

  integer errors = 0, i, n;
  reg [DW-1:0] got;
  task chk(input cond, input [255:0] msg);
    if (!cond) begin errors = errors + 1; $display("FAIL: %0s @%0t", msg, $time); end
  endtask

  task wr(input [DW-1:0] d);   // one write attempt (may be ignored if full)
    begin @(posedge wclk); #1; winc = 1; wdata = d; @(posedge wclk); #1; winc = 0; end
  endtask
  task rd(output [DW-1:0] d);  // one read attempt, returns FWFT data seen
    begin @(posedge rclk); #1; d = rdata; rinc = 1; @(posedge rclk); #1; rinc = 0; end
  endtask

  initial begin
    #23 arst_n = 0; #100 arst_n = 1;
    repeat (6) @(posedge wclk); repeat (6) @(posedge rclk);
    chk(rempty === 1'b1 && wfull === 1'b0, "after reset: empty, not full");

    // fill to full: must accept exactly DEPTH words
    n = 0;
    for (i = 0; i < DEPTH + 4; i = i + 1) begin
      if (!wfull) n = n + 1;
      wr(16'hA000 + i);
    end
    $display("fill: accepted %0d words (DEPTH=%0d), wfull=%b", n, DEPTH, wfull);
    chk(n == DEPTH, "exactly DEPTH words accepted");
    chk(wfull === 1'b1, "wfull asserted when full (extra writes ignored)");

    // drain: must return the first DEPTH words in order, extra writes were dropped
    n = 0;
    for (i = 0; i < DEPTH; i = i + 1) begin
      rd(got);
      chk(got === 16'hA000 + i, "drain data order");
      n = n + 1;
    end
    repeat (6) @(posedge rclk);
    chk(rempty === 1'b1, "rempty after draining DEPTH words");
    // read-when-empty ignored
    rd(got); rd(got);
    repeat (6) @(posedge rclk);
    chk(rempty === 1'b1, "rempty still set after reads while empty (underflow ignored)");
    repeat (6) @(posedge wclk);
    chk(wfull === 1'b0, "wfull cleared after drain");
    $display("drain: %0d words in order, read-when-empty ignored", n);

    // reset in the middle of operation: write 5, read 2, async reset
    for (i = 0; i < 5; i = i + 1) wr(16'hB000 + i);
    repeat (4) @(posedge rclk);
    rd(got); rd(got);
    #3 arst_n = 0;
    #1 chk(rempty === 1'b1 && wfull === 1'b0, "flags reset immediately on async reset");
    #60 arst_n = 1;
    repeat (6) @(posedge wclk); repeat (6) @(posedge rclk);
    chk(rempty === 1'b1, "rempty after mid-operation reset (stale data gone)");
    for (i = 0; i < 3; i = i + 1) wr(16'hC000 + i);
    repeat (6) @(posedge rclk);
    for (i = 0; i < 3; i = i + 1) begin
      rd(got); chk(got === 16'hC000 + i, "post-reset data is only new data");
    end
    repeat (6) @(posedge rclk);
    chk(rempty === 1'b1, "empty after reading the 3 post-reset words");
    $display("reset mid-operation: flags cleared immediately, no stale data");

    if (errors == 0) $display("PASS: tb_async_fifo_directed (0 errors)");
    else             $display("FAIL: tb_async_fifo_directed (%0d errors)", errors);
    $finish;
  end
endmodule
