// AXI4-Lite clock domain crossing bridge: one async FIFO per channel.
//   m_* ports are in the m_clk domain and connect to the AXI master
//   s_* ports are in the s_clk domain and connect to the AXI slave
// m_rst_n / s_rst_n must come from reset synchronizers fed by the SAME reset.
`timescale 1ns/1ps

module axil_cdc_bridge #(
  parameter ADDR_WIDTH = 32,
  parameter FIFO_AW    = 3          // each FIFO holds 2**FIFO_AW entries
) (
  // ---------------- master side ----------------
  input  logic                  m_clk,
  input  logic                  m_rst_n,
  input  logic                  m_awvalid,
  output logic                  m_awready,
  input  logic [ADDR_WIDTH-1:0] m_awaddr,
  input  logic [2:0]            m_awprot,
  input  logic                  m_wvalid,
  output logic                  m_wready,
  input  logic [31:0]           m_wdata,
  input  logic [3:0]            m_wstrb,
  output logic                  m_bvalid,
  input  logic                  m_bready,
  output logic [1:0]            m_bresp,
  input  logic                  m_arvalid,
  output logic                  m_arready,
  input  logic [ADDR_WIDTH-1:0] m_araddr,
  input  logic [2:0]            m_arprot,
  output logic                  m_rvalid,
  input  logic                  m_rready,
  output logic [31:0]           m_rdata,
  output logic [1:0]            m_rresp,

  // ---------------- slave side ----------------
  input  logic                  s_clk,
  input  logic                  s_rst_n,
  output logic                  s_awvalid,
  input  logic                  s_awready,
  output logic [ADDR_WIDTH-1:0] s_awaddr,
  output logic [2:0]            s_awprot,
  output logic                  s_wvalid,
  input  logic                  s_wready,
  output logic [31:0]           s_wdata,
  output logic [3:0]            s_wstrb,
  input  logic                  s_bvalid,
  output logic                  s_bready,
  input  logic [1:0]            s_bresp,
  output logic                  s_arvalid,
  input  logic                  s_arready,
  output logic [ADDR_WIDTH-1:0] s_araddr,
  output logic [2:0]            s_arprot,
  input  logic                  s_rvalid,
  output logic                  s_rready,
  input  logic [31:0]           s_rdata,
  input  logic [1:0]            s_rresp
);

  // source side of a FIFO: READY = not full     (and not in reset)
  // sink side of a FIFO:   VALID = not empty    (FIFO is fall-through)
  logic aw_full, aw_empty, w_full, w_empty, ar_full, ar_empty;
  logic b_full, b_empty, r_full, r_empty;

  // ---------------- AW: master -> slave ----------------
  assign m_awready = m_rst_n && !aw_full;
  assign s_awvalid = !aw_empty;

  async_fifo #(.DATA_WIDTH(ADDR_WIDTH + 3), .ADDR_WIDTH(FIFO_AW)) u_aw_fifo (
    .wclk(m_clk), .wrst_n(m_rst_n), .winc(m_awvalid && m_awready),
    .wdata({m_awprot, m_awaddr}), .wfull(aw_full),
    .rclk(s_clk), .rrst_n(s_rst_n), .rinc(s_awvalid && s_awready),
    .rdata({s_awprot, s_awaddr}), .rempty(aw_empty));

  // ---------------- W: master -> slave ----------------
  assign m_wready = m_rst_n && !w_full;
  assign s_wvalid = !w_empty;

  async_fifo #(.DATA_WIDTH(36), .ADDR_WIDTH(FIFO_AW)) u_w_fifo (
    .wclk(m_clk), .wrst_n(m_rst_n), .winc(m_wvalid && m_wready),
    .wdata({m_wstrb, m_wdata}), .wfull(w_full),
    .rclk(s_clk), .rrst_n(s_rst_n), .rinc(s_wvalid && s_wready),
    .rdata({s_wstrb, s_wdata}), .rempty(w_empty));

  // ---------------- AR: master -> slave ----------------
  assign m_arready = m_rst_n && !ar_full;
  assign s_arvalid = !ar_empty;

  async_fifo #(.DATA_WIDTH(ADDR_WIDTH + 3), .ADDR_WIDTH(FIFO_AW)) u_ar_fifo (
    .wclk(m_clk), .wrst_n(m_rst_n), .winc(m_arvalid && m_arready),
    .wdata({m_arprot, m_araddr}), .wfull(ar_full),
    .rclk(s_clk), .rrst_n(s_rst_n), .rinc(s_arvalid && s_arready),
    .rdata({s_arprot, s_araddr}), .rempty(ar_empty));

  // ---------------- B: slave -> master ----------------
  assign s_bready = s_rst_n && !b_full;
  assign m_bvalid = !b_empty;

  async_fifo #(.DATA_WIDTH(2), .ADDR_WIDTH(FIFO_AW)) u_b_fifo (
    .wclk(s_clk), .wrst_n(s_rst_n), .winc(s_bvalid && s_bready),
    .wdata(s_bresp), .wfull(b_full),
    .rclk(m_clk), .rrst_n(m_rst_n), .rinc(m_bvalid && m_bready),
    .rdata(m_bresp), .rempty(b_empty));

  // ---------------- R: slave -> master ----------------
  assign s_rready = s_rst_n && !r_full;
  assign m_rvalid = !r_empty;

  async_fifo #(.DATA_WIDTH(34), .ADDR_WIDTH(FIFO_AW)) u_r_fifo (
    .wclk(s_clk), .wrst_n(s_rst_n), .winc(s_rvalid && s_rready),
    .wdata({s_rresp, s_rdata}), .wfull(r_full),
    .rclk(m_clk), .rrst_n(m_rst_n), .rinc(m_rvalid && m_rready),
    .rdata({m_rresp, m_rdata}), .rempty(r_empty));

endmodule
