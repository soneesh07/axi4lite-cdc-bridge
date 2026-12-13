// AXI4-Lite master-side interface used by the UVM driver and monitor
`timescale 1ns/1ps

interface axil_if (input logic aclk);
  logic        rst_n;        // reset of the master clock domain (from the DUT)
  logic        rst_req = 0;  // a test sets this to reset the whole design
  int          tm_ps = 10000; // master clock period, a test may change it
  int          ts_ps = 10000; // slave clock period, a test may change it

  logic        awvalid, awready, wvalid, wready, bvalid, bready;
  logic        arvalid, arready, rvalid, rready;
  logic [31:0] awaddr, wdata, araddr, rdata;
  logic [3:0]  wstrb;
  logic [1:0]  bresp, rresp;

  clocking drv_cb @(posedge aclk);
    output awvalid, awaddr, wvalid, wdata, wstrb, bready, arvalid, araddr, rready;
    input  awready, wready, bvalid, arready, rvalid;
  endclocking

  clocking mon_cb @(posedge aclk);
    input awvalid, awready, awaddr, wvalid, wready, wdata, wstrb;
    input bvalid, bready, bresp, arvalid, arready, araddr;
    input rvalid, rready, rdata, rresp;
  endclocking
endinterface
