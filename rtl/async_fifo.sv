// Asynchronous FIFO, Gray-coded pointers (after Cummings, "Simulation and
// Synthesis Techniques for Asynchronous FIFO Design", SNUG 2002).
//
//  * Depth = 2**ADDR_WIDTH. Power-of-2 depth is REQUIRED: the Gray code of a
//    binary counter is only cyclic (one bit change on wrap) when the count
//    range is a power of 2, and the full test relies on the top-two-bit
//    inversion property of an (ADDR_WIDTH+1)-bit Gray counter.
//  * Pointers are ADDR_WIDTH+1 bits; the extra MSB distinguishes full from empty.
//  * Read data is First-Word-Fall-Through: rdata is valid whenever !rempty
//    (rdata = mem[read address]); rinc pops the current word. This maps
//    directly onto AXI VALID/READY (valid = !rempty).
//  * Only the Gray pointers cross clock domains (through sync_2ff); data
//    stays in the dual-clock memory.
//  * wfull / rempty are registered and conservative: they may stay asserted a
//    few cycles late after the opposite side moves, but never de-assert early
//    (no overflow / underflow). winc while wfull and rinc while rempty are ignored.
//  * Both resets must be applied together (see docs/cdc_notes.md).
`timescale 1ns/1ps

module async_fifo #(
  parameter int DATA_WIDTH = 8,
  parameter int ADDR_WIDTH = 3      // >= 2
) (
  // write side
  input  logic                  wclk,
  input  logic                  wrst_n,
  input  logic                  winc,
  input  logic [DATA_WIDTH-1:0] wdata,
  output logic                  wfull,
  // read side
  input  logic                  rclk,
  input  logic                  rrst_n,
  input  logic                  rinc,
  output logic [DATA_WIDTH-1:0] rdata,
  output logic                  rempty
);

  if (ADDR_WIDTH < 2) begin : g_bad_param
    $error("async_fifo: ADDR_WIDTH must be >= 2");
  end

  localparam int DEPTH = 1 << ADDR_WIDTH;

  logic [DATA_WIDTH-1:0] mem [DEPTH];

  logic [ADDR_WIDTH:0] wbin, wbin_next, wgray, wgray_next;
  logic [ADDR_WIDTH:0] rbin, rbin_next, rgray, rgray_next;
  logic [ADDR_WIDTH:0] wq2_rgray;   // read pointer (Gray) synchronized into wclk
  logic [ADDR_WIDTH:0] rq2_wgray;   // write pointer (Gray) synchronized into rclk
  logic                wfull_val, rempty_val;
  logic                w_ok, r_ok;   // accepted write / read

  // ---------------- pointer synchronizers ----------------
  sync_2ff #(.WIDTH(ADDR_WIDTH+1)) u_sync_r2w (
    .clk(wclk), .rst_n(wrst_n), .d(rgray), .q(wq2_rgray));
  sync_2ff #(.WIDTH(ADDR_WIDTH+1)) u_sync_w2r (
    .clk(rclk), .rst_n(rrst_n), .d(wgray), .q(rq2_wgray));

  // ---------------- write domain ----------------
  assign w_ok       = winc & ~wfull;
  assign wbin_next  = wbin + {{ADDR_WIDTH{1'b0}}, w_ok};
  assign wgray_next = (wbin_next >> 1) ^ wbin_next;
  assign wfull_val  = (wgray_next == {~wq2_rgray[ADDR_WIDTH:ADDR_WIDTH-1],
                                       wq2_rgray[ADDR_WIDTH-2:0]});

  always_ff @(posedge wclk or negedge wrst_n)
    if (!wrst_n) begin
      wbin  <= '0;
      wgray <= '0;
      wfull <= 1'b0;
    end else begin
      wbin  <= wbin_next;
      wgray <= wgray_next;
      wfull <= wfull_val;
    end

  always_ff @(posedge wclk)
    if (w_ok) mem[wbin[ADDR_WIDTH-1:0]] <= wdata;

  // ---------------- read domain ----------------
  assign r_ok       = rinc & ~rempty;
  assign rbin_next  = rbin + {{ADDR_WIDTH{1'b0}}, r_ok};
  assign rgray_next = (rbin_next >> 1) ^ rbin_next;
  assign rempty_val = (rgray_next == rq2_wgray);

  always_ff @(posedge rclk or negedge rrst_n)
    if (!rrst_n) begin
      rbin   <= '0;
      rgray  <= '0;
      rempty <= 1'b1;
    end else begin
      rbin   <= rbin_next;
      rgray  <= rgray_next;
      rempty <= rempty_val;
    end

  assign rdata = mem[rbin[ADDR_WIDTH-1:0]];

endmodule
