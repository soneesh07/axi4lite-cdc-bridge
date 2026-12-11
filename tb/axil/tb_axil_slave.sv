// Directed tests for axil_regfile_slave.
// Inputs are driven on the falling edge so they are stable at the rising edge.
`timescale 1ns/1ps

module tb_axil_slave;
  logic aclk = 0;
  logic aresetn = 1;
  always #5 aclk = ~aclk;

  logic        awvalid = 0, wvalid = 0, bready = 0, arvalid = 0, rready = 0;
  logic        awready, wready, bvalid, arready, rvalid;
  logic [31:0] awaddr = 0, wdata = 0, araddr = 0, rdata;
  logic [3:0]  wstrb = 0;
  logic [1:0]  bresp, rresp;

  axil_regfile_slave dut (.awprot(3'b000), .arprot(3'b000), .*);
  axil_checker chk (.*);

  localparam [1:0] OKAY = 2'b00, SLVERR = 2'b10;
  integer errors = 0, checks = 0, writes_ok = 0;

  task check(input logic [31:0] got, input logic [31:0] exp, input string what);
    checks++;
    if (got !== exp) begin
      errors++;
      $display("FAIL: %s: got %h, expected %h", what, got, exp);
    end
  endtask

  // aw_d / w_d / b_d = cycles to wait before AWVALID / WVALID / BREADY
  task automatic axi_write(input logic [31:0] addr, input logic [31:0] data,
                           input logic [3:0] strb, input logic [1:0] exp_resp,
                           input integer aw_d = 0, input integer w_d = 0,
                           input integer b_d = 0);
    @(negedge aclk);
    fork
      begin
        repeat (aw_d) @(negedge aclk);
        awaddr = addr; awvalid = 1;
        while (!awready) @(negedge aclk);
        @(negedge aclk); awvalid = 0;
      end
      begin
        repeat (w_d) @(negedge aclk);
        wdata = data; wstrb = strb; wvalid = 1;
        while (!wready) @(negedge aclk);
        @(negedge aclk); wvalid = 0;
      end
      begin
        while (!bvalid) @(negedge aclk);
        repeat (b_d) @(negedge aclk);
        bready = 1;
        check(bresp, exp_resp, $sformatf("BRESP @%h", addr));
        @(negedge aclk); bready = 0;
      end
    join
    if (exp_resp == OKAY) writes_ok++;
  endtask

  task automatic axi_read(input logic [31:0] addr, input logic [31:0] exp_data,
                          input logic [1:0] exp_resp, input integer r_d = 0);
    @(negedge aclk);
    araddr = addr; arvalid = 1;
    while (!arready) @(negedge aclk);
    @(negedge aclk); arvalid = 0;
    while (!rvalid) @(negedge aclk);
    repeat (r_d) @(negedge aclk);
    rready = 1;
    check(rdata, exp_data, $sformatf("RDATA @%h", addr));
    check(rresp, exp_resp, $sformatf("RRESP @%h", addr));
    @(negedge aclk); rready = 0;
  endtask

  task do_reset;
    aresetn = 0;
    awvalid = 0; wvalid = 0; bready = 0; arvalid = 0; rready = 0;
    writes_ok = 0;
    repeat (3) @(negedge aclk);
    aresetn = 1;
    repeat (2) @(negedge aclk);
  endtask

  function automatic bit is_rw(input integer i);
    return !(i == 1 || i == 4 || i == 5 || i == 6);
  endfunction

  integer i, s;
  logic [31:0] exp;

  initial begin
    #1;               // so that reset has a real falling edge
    do_reset();

    // 1. reset values
    for (i = 0; i < 16; i++)
      axi_read(i*4, (i == 4) ? 32'hA117_0001 : 32'h0, OKAY);
    $display("test 1: reset values done");

    // 2. write all RW registers, then read all back
    for (i = 0; i < 16; i++)
      if (is_rw(i)) axi_write(i*4, 32'h1000_0000 + i*32'h111, 4'hF, OKAY);
    for (i = 0; i < 16; i++)
      if (is_rw(i)) axi_read(i*4, 32'h1000_0000 + i*32'h111, OKAY);
    $display("test 2: write/read back done");

    // 3. all 16 strobe patterns
    for (s = 0; s < 16; s++) begin
      axi_write(32'h0C, 32'h1122_3344, 4'hF, OKAY);
      axi_write(32'h0C, 32'hAABB_CCDD, s[3:0], OKAY);
      exp[7:0]   = s[0] ? 8'hDD : 8'h44;
      exp[15:8]  = s[1] ? 8'hCC : 8'h33;
      exp[23:16] = s[2] ? 8'hBB : 8'h22;
      exp[31:24] = s[3] ? 8'hAA : 8'h11;
      axi_read(32'h0C, exp, OKAY);
    end
    $display("test 3: byte strobes done");

    // 4. AW first, W first, same cycle
    axi_write(32'h08, 32'hCAFE_0001, 4'hF, OKAY, 0, 4, 0);
    axi_read (32'h08, 32'hCAFE_0001, OKAY);
    axi_write(32'h08, 32'hCAFE_0002, 4'hF, OKAY, 4, 0, 0);
    axi_read (32'h08, 32'hCAFE_0002, OKAY);
    axi_write(32'h08, 32'hCAFE_0003, 4'hF, OKAY, 0, 0, 0);
    axi_read (32'h08, 32'hCAFE_0003, OKAY);
    $display("test 4: AW/W ordering done");

    // 5. backpressure on B and R
    axi_write(32'h1C, 32'h5555_AAAA, 4'hF, OKAY, 0, 0, 10);
    axi_read (32'h1C, 32'h5555_AAAA, OKAY, 10);
    $display("test 5: backpressure done");

    // 6. writes to read-only registers return SLVERR and change nothing
    do_reset();
    axi_write(32'h04, 32'hFFFF_FFFF, 4'hF, SLVERR);
    axi_write(32'h10, 32'hFFFF_FFFF, 4'hF, SLVERR);
    axi_write(32'h14, 32'hFFFF_FFFF, 4'hF, SLVERR);
    axi_read (32'h10, 32'hA117_0001, OKAY);
    axi_read (32'h14, 32'h0, OKAY);
    axi_read (32'h04, 32'h1, OKAY);     // STATUS: some error flag is set
    axi_read (32'h18, 32'h1, OKAY);     // W1C: write error flag
    $display("test 6: read-only writes done");

    // 7. addresses outside the map (low bits alias CTRL, so check CTRL)
    axi_write(32'h00, 32'h1234_5678, 4'hF, OKAY);
    axi_write(32'h40, 32'hDEAD_BEEF, 4'hF, SLVERR);
    axi_write(32'h8000_0000, 32'hDEAD_BEEF, 4'hF, SLVERR);
    axi_read (32'h00, 32'h1234_5678, OKAY);
    axi_read (32'h40, 32'h0, SLVERR);
    axi_read (32'hFFFF_FFFC, 32'h0, SLVERR);
    axi_read (32'h18, 32'h3, OKAY);     // both flags
    $display("test 7: bad address done");

    // 8. write-1-to-clear
    axi_write(32'h18, 32'h0, 4'hF, OKAY);   // writing 0 clears nothing
    axi_read (32'h18, 32'h3, OKAY);
    axi_write(32'h18, 32'h3, 4'h0, OKAY);   // no strobe, nothing cleared
    axi_read (32'h18, 32'h3, OKAY);
    axi_write(32'h18, 32'h1, 4'hF, OKAY);
    axi_read (32'h18, 32'h2, OKAY);
    axi_write(32'h18, 32'h2, 4'hF, OKAY);
    axi_read (32'h18, 32'h0, OKAY);
    axi_read (32'h04, 32'h0, OKAY);
    $display("test 8: W1C done");

    // 9. COUNT counts the OKAY writes
    axi_read(32'h14, writes_ok, OKAY);
    $display("test 9: COUNT done");

    // 10. back-to-back: VALIDs held high for 20 transfers
    do_reset();
    @(negedge aclk);
    bready = 1;
    for (i = 0; i < 20; i++) begin
      awaddr = 32'h20; wdata = i; wstrb = 4'hF;
      awvalid = 1; wvalid = 1;
      while (!(awready && wready)) @(negedge aclk);
      @(negedge aclk);
    end
    awvalid = 0; wvalid = 0;
    repeat (4) @(negedge aclk);
    bready = 0;
    check(chk.n_b, 20, "number of B responses");
    axi_read(32'h20, 32'd19, OKAY);
    axi_read(32'h14, 32'd20, OKAY);
    $display("test 10: back-to-back done");

    // 11. reset while a response is waiting
    @(negedge aclk);
    awaddr = 32'h00; wdata = 32'hFFFF_FFFF; wstrb = 4'hF; awvalid = 1; wvalid = 1;
    @(negedge aclk); awvalid = 0; wvalid = 0;
    while (!bvalid) @(negedge aclk);
    aresetn = 0;
    #1 check(bvalid, 1'b0, "BVALID cleared by reset");
    do_reset();
    axi_read(32'h00, 32'h0, OKAY);
    $display("test 11: reset mid-transaction done");

    errors = errors + chk.errors;
    if (errors == 0)
      $display("PASS: tb_axil_slave (%0d checks, 0 errors)", checks);
    else
      $display("FAIL: tb_axil_slave (%0d errors)", errors);
    $finish;
  end

  // stop a hung handshake
  initial begin
    #100000;
    $display("FAIL: timeout");
    $finish;
  end
endmodule
