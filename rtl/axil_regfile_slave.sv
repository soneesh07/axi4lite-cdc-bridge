// AXI4-Lite slave with a 16 x 32-bit register file (single clock domain).
// Register map and design choices are listed in docs/register_map.md
`timescale 1ns/1ps

module axil_regfile_slave #(
  parameter ADDR_WIDTH = 32,
  parameter [31:0] ID_VALUE = 32'hA117_0001
) (
  input  logic                  aclk,
  input  logic                  aresetn,   // release must be synchronous to aclk

  // write address channel
  input  logic                  awvalid,
  output logic                  awready,
  /* verilator lint_off UNUSEDSIGNAL */
  input  logic [ADDR_WIDTH-1:0] awaddr,    // bits [1:0] ignored (word access)
  input  logic [2:0]            awprot,    // accepted but not used
  /* verilator lint_on UNUSEDSIGNAL */

  // write data channel
  input  logic                  wvalid,
  output logic                  wready,
  input  logic [31:0]           wdata,
  input  logic [3:0]            wstrb,

  // write response channel
  output logic                  bvalid,
  input  logic                  bready,
  output logic [1:0]            bresp,

  // read address channel
  input  logic                  arvalid,
  output logic                  arready,
  /* verilator lint_off UNUSEDSIGNAL */
  input  logic [ADDR_WIDTH-1:0] araddr,
  input  logic [2:0]            arprot,
  /* verilator lint_on UNUSEDSIGNAL */

  // read data channel
  output logic                  rvalid,
  input  logic                  rready,
  output logic [31:0]           rdata,
  output logic [1:0]            rresp
);

  localparam [1:0] OKAY   = 2'b00;
  localparam [1:0] SLVERR = 2'b10;

  // register index = byte address / 4
  localparam [3:0] IDX_STATUS = 4'd1;
  localparam [3:0] IDX_ID     = 4'd4;
  localparam [3:0] IDX_COUNT  = 4'd5;
  localparam [3:0] IDX_W1C    = 4'd6;

  logic [31:0] regs [0:15];   // entries 1, 4, 5, 6 are not used as storage
  logic [31:0] count;
  logic [1:0]  err_flags;     // bit0 = write error, bit1 = read error

  // ---------------- write side ----------------
  // AW and W can arrive in any order, so each one is held until both are here
  logic                  aw_held, w_held;
  logic [ADDR_WIDTH-1:2] awaddr_q;
  logic [31:0]           wdata_q;
  logic [3:0]            wstrb_q;

  // READY depends only on our own state, never on VALID
  assign awready = aresetn && !aw_held;
  assign wready  = aresetn && !w_held;

  logic       do_write;
  logic       wr_in_map, wr_read_only, wr_error;
  logic [3:0] wr_idx;

  // do the write once both halves are held and the B channel is free
  assign do_write     = aw_held && w_held && (!bvalid || bready);
  assign wr_in_map    = (awaddr_q[ADDR_WIDTH-1:6] == '0);
  assign wr_idx       = awaddr_q[5:2];
  assign wr_read_only = (wr_idx == IDX_STATUS) || (wr_idx == IDX_ID) || (wr_idx == IDX_COUNT);
  assign wr_error     = !wr_in_map || wr_read_only;

  always_ff @(posedge aclk or negedge aresetn) begin
    if (!aresetn) begin
      aw_held  <= 1'b0;
      w_held   <= 1'b0;
      awaddr_q <= '0;
      wdata_q  <= '0;
      wstrb_q  <= '0;
      bvalid   <= 1'b0;
      bresp    <= OKAY;
    end else begin
      if (awvalid && awready) begin
        aw_held  <= 1'b1;
        awaddr_q <= awaddr[ADDR_WIDTH-1:2];
      end
      if (wvalid && wready) begin
        w_held  <= 1'b1;
        wdata_q <= wdata;
        wstrb_q <= wstrb;
      end

      if (bvalid && bready)
        bvalid <= 1'b0;

      if (do_write) begin
        aw_held <= 1'b0;
        w_held  <= 1'b0;
        bvalid  <= 1'b1;
        bresp   <= wr_error ? SLVERR : OKAY;
      end
    end
  end

  // ---------------- registers ----------------
  logic rd_error;   // a read to an unmapped address is accepted this cycle

  integer i, b;
  always_ff @(posedge aclk or negedge aresetn) begin
    if (!aresetn) begin
      for (i = 0; i < 16; i = i + 1)
        regs[i] <= '0;
      count     <= '0;
      err_flags <= '0;
    end else begin
      if (do_write && !wr_error) begin
        count <= count + 1'b1;
        if (wr_idx == IDX_W1C) begin
          if (wstrb_q[0])
            err_flags <= err_flags & ~wdata_q[1:0];
        end else begin
          for (b = 0; b < 4; b = b + 1)
            if (wstrb_q[b])
              regs[wr_idx][8*b +: 8] <= wdata_q[8*b +: 8];
        end
      end

      // setting a flag comes last, so a new error wins over a clear
      if (do_write && wr_error)
        err_flags[0] <= 1'b1;
      if (rd_error)
        err_flags[1] <= 1'b1;
    end
  end

  // ---------------- read side ----------------
  logic        rd_in_map;
  logic [3:0]  rd_idx;
  logic [31:0] rd_value;

  assign arready   = aresetn && !rvalid;
  assign rd_in_map = (araddr[ADDR_WIDTH-1:6] == '0);
  assign rd_idx    = araddr[5:2];
  assign rd_error  = arvalid && arready && !rd_in_map;

  always @* begin
    case (rd_idx)
      IDX_STATUS: rd_value = {31'b0, |err_flags};
      IDX_ID:     rd_value = ID_VALUE;
      IDX_COUNT:  rd_value = count;
      IDX_W1C:    rd_value = {30'b0, err_flags};
      default:    rd_value = regs[rd_idx];
    endcase
  end

  always_ff @(posedge aclk or negedge aresetn) begin
    if (!aresetn) begin
      rvalid <= 1'b0;
      rdata  <= '0;
      rresp  <= OKAY;
    end else begin
      if (arvalid && arready) begin
        rvalid <= 1'b1;
        rdata  <= rd_in_map ? rd_value : 32'b0;
        rresp  <= rd_in_map ? OKAY : SLVERR;
      end else if (rready) begin
        rvalid <= 1'b0;
      end
    end
  end

endmodule
