// Top level: AXI4-Lite master port (m_clk) -> CDC bridge -> register slave (s_clk)
`timescale 1ns/1ps

module axil_top #(
  parameter ADDR_WIDTH = 32,
  parameter FIFO_AW    = 3
) (
  input  logic                   m_clk,
  input  logic                   s_clk,
  input  logic                   arst_n,      // one asynchronous reset for both sides
  input  logic                   m_awvalid,
  output logic                   m_awready,
  input  logic [ADDR_WIDTH-1:0]  m_awaddr,
  input  logic [2:0]             m_awprot,
  input  logic                   m_wvalid,
  output logic                   m_wready,
  input  logic [31:0]            m_wdata,
  input  logic [3:0]             m_wstrb,
  output logic                   m_bvalid,
  input  logic                   m_bready,
  output logic [1:0]             m_bresp,
  input  logic                   m_arvalid,
  output logic                   m_arready,
  input  logic [ADDR_WIDTH-1:0]  m_araddr,
  input  logic [2:0]             m_arprot,
  output logic                   m_rvalid,
  input  logic                   m_rready,
  output logic [31:0]            m_rdata,
  output logic [1:0]             m_rresp
);

  logic m_rst_n, s_rst_n;

  reset_sync u_m_rst (.clk(m_clk), .arst_n(arst_n), .srst_n(m_rst_n));
  reset_sync u_s_rst (.clk(s_clk), .arst_n(arst_n), .srst_n(s_rst_n));

  // slave-domain AXI signals
  logic                   s_awvalid;
  logic                   s_awready;
  logic [ADDR_WIDTH-1:0]  s_awaddr;
  logic [2:0]             s_awprot;
  logic                   s_wvalid;
  logic                   s_wready;
  logic [31:0]            s_wdata;
  logic [3:0]             s_wstrb;
  logic                   s_bvalid;
  logic                   s_bready;
  logic [1:0]             s_bresp;
  logic                   s_arvalid;
  logic                   s_arready;
  logic [ADDR_WIDTH-1:0]  s_araddr;
  logic [2:0]             s_arprot;
  logic                   s_rvalid;
  logic                   s_rready;
  logic [31:0]            s_rdata;
  logic [1:0]             s_rresp;

  axil_cdc_bridge #(.ADDR_WIDTH(ADDR_WIDTH), .FIFO_AW(FIFO_AW)) u_bridge (
    .m_clk(m_clk), .m_rst_n(m_rst_n),
    .s_clk(s_clk), .s_rst_n(s_rst_n),
    .m_awvalid(m_awvalid),
    .m_awready(m_awready),
    .m_awaddr(m_awaddr),
    .m_awprot(m_awprot),
    .m_wvalid(m_wvalid),
    .m_wready(m_wready),
    .m_wdata(m_wdata),
    .m_wstrb(m_wstrb),
    .m_bvalid(m_bvalid),
    .m_bready(m_bready),
    .m_bresp(m_bresp),
    .m_arvalid(m_arvalid),
    .m_arready(m_arready),
    .m_araddr(m_araddr),
    .m_arprot(m_arprot),
    .m_rvalid(m_rvalid),
    .m_rready(m_rready),
    .m_rdata(m_rdata),
    .m_rresp(m_rresp),
    .s_awvalid(s_awvalid),
    .s_awready(s_awready),
    .s_awaddr(s_awaddr),
    .s_awprot(s_awprot),
    .s_wvalid(s_wvalid),
    .s_wready(s_wready),
    .s_wdata(s_wdata),
    .s_wstrb(s_wstrb),
    .s_bvalid(s_bvalid),
    .s_bready(s_bready),
    .s_bresp(s_bresp),
    .s_arvalid(s_arvalid),
    .s_arready(s_arready),
    .s_araddr(s_araddr),
    .s_arprot(s_arprot),
    .s_rvalid(s_rvalid),
    .s_rready(s_rready),
    .s_rdata(s_rdata),
    .s_rresp(s_rresp));

  axil_regfile_slave #(.ADDR_WIDTH(ADDR_WIDTH)) u_slave (
    .aclk(s_clk), .aresetn(s_rst_n),
    .awvalid(s_awvalid),
    .awready(s_awready),
    .awaddr(s_awaddr),
    .awprot(s_awprot),
    .wvalid(s_wvalid),
    .wready(s_wready),
    .wdata(s_wdata),
    .wstrb(s_wstrb),
    .bvalid(s_bvalid),
    .bready(s_bready),
    .bresp(s_bresp),
    .arvalid(s_arvalid),
    .arready(s_arready),
    .araddr(s_araddr),
    .arprot(s_arprot),
    .rvalid(s_rvalid),
    .rready(s_rready),
    .rdata(s_rdata),
    .rresp(s_rresp));

endmodule
