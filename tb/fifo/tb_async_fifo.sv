`timescale 1ps/1ps
// Self-checking randomized async FIFO testbench with a golden queue.
// Frequencies are relative: wclk freq : rclk freq = FW : FR.
module tb_async_fifo #(
  parameter FW         = 1,
  parameter FR         = 1,
  parameter PHASE_PS   = 0,        // rclk starts this long after wclk
  parameter NWORDS     = 100000,
  parameter ADDR_WIDTH = 3,
  parameter DATA_WIDTH = 16,
  parameter SEED       = 1,
  parameter DUMP       = 0
);
  localparam L     = 6060000;      // divisible by every FW/FR we use
  localparam WP    = L / FW;       // wclk period (ps)
  localparam RP    = L / FR;       // rclk period (ps)
  localparam MAXP  = (WP > RP) ? WP : RP;
  localparam DEPTH = 1 << ADDR_WIDTH;

  reg wclk = 0, rclk = 0, arst_n = 0;
  wire wrst_n, rrst_n;
  reg  winc = 0, rinc = 0;
  reg  [DATA_WIDTH-1:0] wdata = 0;
  wire [DATA_WIDTH-1:0] rdata;
  wire wfull, rempty;

  initial begin wclk = 0; forever #(WP/2) wclk = ~wclk; end
  initial begin rclk = 0; #(PHASE_PS); forever #(RP/2) rclk = ~rclk; end
  initial begin arst_n = 0; #(3*MAXP + 777); arst_n = 1; end

  reset_sync u_wrs (.clk(wclk), .arst_n(arst_n), .srst_n(wrst_n));
  reset_sync u_rrs (.clk(rclk), .arst_n(arst_n), .srst_n(rrst_n));

  async_fifo #(.DATA_WIDTH(DATA_WIDTH), .ADDR_WIDTH(ADDR_WIDTH)) dut (
    .wclk(wclk), .wrst_n(wrst_n), .winc(winc), .wdata(wdata), .wfull(wfull),
    .rclk(rclk), .rrst_n(rrst_n), .rinc(rinc), .rdata(rdata), .rempty(rempty));

  // ---------------- scoreboard state ----------------
  reg [DATA_WIDTH-1:0] exp_q [$];
  integer nwr = 0, nrd = 0, errors = 0, mismatches = 0;
  integer ignored_w = 0, ignored_r = 0, full_events = 0, empty_events = 0;
  integer overlap_rw = 0, gray_viol = 0;
  integer seed = SEED;
  integer mode = 0;
  reg prev_wfull = 0, prev_rempty = 1;
  reg [ADDR_WIDTH:0] last_wgray = 0, last_rgray = 0;
  time last_wacc = 0;
  reg [DATA_WIDTH-1:0] exp_word;

  function integer rnd100(input integer dummy);
    rnd100 = $unsigned($random(seed)) % 100;
  endfunction
  function integer wprob(input integer m);
    case (m) 0: wprob = 100; 1: wprob = 10; 2: wprob = 70; default: wprob = 100; endcase
  endfunction
  function integer rprob(input integer m);
    case (m) 0: rprob = 10; 1: rprob = 100; 2: rprob = 70; default: rprob = 100; endcase
  endfunction
  function integer popcnt(input [ADDR_WIDTH:0] v);
    integer i; begin popcnt = 0; for (i = 0; i <= ADDR_WIDTH; i = i + 1) popcnt = popcnt + v[i]; end
  endfunction

  // ---------------- write side ----------------
  always @(posedge wclk) if (wrst_n) begin
    if (winc && wfull) ignored_w = ignored_w + 1;
    // conservative-flag check: truly full => wfull must be 1
    if ((nwr - nrd) == DEPTH && !wfull) begin
      errors = errors + 1; $display("FAIL: wfull low while FIFO truly full @%0t", $time);
    end
    if ((nwr - nrd) > DEPTH) begin
      errors = errors + 1; $display("FAIL: overflow, occupancy %0d @%0t", nwr-nrd, $time);
    end
    if (winc && !wfull) begin
      exp_q.push_back(wdata);
      nwr = nwr + 1;
      last_wacc = $time;
      wdata <= wdata + 1'b1;
    end
    if (wfull && !prev_wfull) full_events = full_events + 1;
    prev_wfull = wfull;
    // checked on the synchronizer input, i.e. on what really crosses the clock domains
    if (popcnt(dut.u_sync_w2r.d ^ last_wgray) > 1) begin
      gray_viol = gray_viol + 1; errors = errors + 1;
      $display("FAIL: wgray changed >1 bit @%0t", $time);
    end
    last_wgray = dut.u_sync_w2r.d;
    mode = (nwr / 2000) % 4;
    winc <= (nwr < NWORDS) && (rnd100(0) < wprob(mode));
  end

  // ---------------- read side ----------------
  always @(posedge rclk) if (rrst_n) begin
    if (rinc && rempty) ignored_r = ignored_r + 1;
    if ((nwr - nrd) == 0 && !rempty) begin
      errors = errors + 1; $display("FAIL: rempty low while FIFO truly empty @%0t", $time);
    end
    if (rinc && !rempty) begin
      if (exp_q.size() == 0) begin
        errors = errors + 1; $display("FAIL: underflow (read with empty golden queue) @%0t", $time);
      end else begin
        exp_word = exp_q.pop_front();
        if (rdata !== exp_word) begin
          mismatches = mismatches + 1; errors = errors + 1;
          if (mismatches < 10) $display("FAIL: mismatch got %h exp %h @%0t", rdata, exp_word, $time);
        end
      end
      nrd = nrd + 1;
      if ($time - last_wacc < RP) overlap_rw = overlap_rw + 1;
    end
    if (rempty && !prev_rempty) empty_events = empty_events + 1;
    prev_rempty = rempty;
    if (popcnt(dut.u_sync_r2w.d ^ last_rgray) > 1) begin
      gray_viol = gray_viol + 1; errors = errors + 1;
      $display("FAIL: rgray changed >1 bit @%0t", $time);
    end
    last_rgray = dut.u_sync_r2w.d;
    rinc <= (rnd100(0) < rprob(mode));
  end

  // ---------------- finish / watchdog ----------------
  initial begin
    wait (nrd == NWORDS);
    repeat (12) @(posedge rclk);
    repeat (12) @(posedge wclk);
    if (!rempty)           begin errors = errors + 1; $display("FAIL: rempty not set at end"); end
    if (wfull)             begin errors = errors + 1; $display("FAIL: wfull still set at end"); end
    if (exp_q.size() != 0) begin errors = errors + 1; $display("FAIL: golden queue not empty at end"); end
    $display("RESULT %0d:%0d phase=%0d depth=%0d | written=%0d read=%0d mismatches=%0d errors=%0d | wraps=%0d full_ev=%0d empty_ev=%0d ign_w=%0d ign_r=%0d rw_overlap=%0d gray_viol=%0d",
             FW, FR, PHASE_PS, DEPTH, nwr, nrd, mismatches, errors,
             nwr / DEPTH, full_events, empty_events, ignored_w, ignored_r, overlap_rw, gray_viol);
    if (errors == 0) $display("PASS: tb_async_fifo %0d:%0d", FW, FR);
    else             $display("FAIL: tb_async_fifo %0d:%0d (%0d errors)", FW, FR, errors);
    $finish;
  end

  localparam longint TIMEOUT = longint'(NWORDS) * 40 * MAXP;
  initial begin
    #(TIMEOUT);
    $display("FAIL: timeout %0d:%0d (written=%0d read=%0d)", FW, FR, nwr, nrd);
    $finish;
  end

  initial if (DUMP) begin
    $dumpfile("build/tb_async_fifo.vcd");
    $dumpvars(0, tb_async_fifo);
  end
endmodule
