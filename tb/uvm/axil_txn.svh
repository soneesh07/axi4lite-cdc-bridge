class axil_txn extends uvm_sequence_item;
  // stimulus
  rand bit        is_write;
  rand bit [31:0] addr;
  rand bit [31:0] data;
  rand bit [3:0]  strb;
  rand int unsigned aw_dly;   // cycles before AWVALID / ARVALID
  rand int unsigned w_dly;    // cycles before WVALID
  rand int unsigned rsp_dly;  // cycles before BREADY / RREADY
  rand int unsigned gap;      // idle cycles before this transfer is started
  bit overlap_ok;             // set by a sequence: may run while the other kind is in flight

  // filled in by the monitor
  bit [31:0] rdata;
  bit [1:0]  resp;
  bit        is_reset;        // marks "a reset happened", not a transfer
  int        order;           // 0 = AW first, 1 = W first, 2 = same cycle
  int        wait_cycles;     // cycles the response waited for READY
  int        gap_obs;         // cycles since the previous request handshake
  bit        overlapped;      // a read and a write were in flight together

  `uvm_object_utils(axil_txn)

  constraint c_align { addr[1:0] == 2'b00; }
  constraint c_addr  { addr dist { [32'h0 : 32'h3C] :/ 90, [32'h40 : 32'hFFFF_FFFC] :/ 10 }; }
  constraint c_strb  { strb dist { 4'hF := 30, 4'h0 := 5, 4'h1 := 8, 4'h2 := 8,
                                   4'h4 := 8, 4'h8 := 8, [4'h3 : 4'hE] :/ 33 }; }
  constraint c_dly   {
    aw_dly  dist { 0 := 60, [1:3] :/ 30, [4:12] :/ 10 };
    w_dly   dist { 0 := 60, [1:3] :/ 30, [4:12] :/ 10 };
    rsp_dly dist { 0 := 60, [1:3] :/ 25, [4:30] :/ 15 };
    gap     dist { 0 := 70, [1:3] :/ 20, [4:20] :/ 10 };
  }

  function new(string name = "axil_txn");
    super.new(name);
  endfunction

  function string convert2string();
    return $sformatf("%s addr=%h data=%h strb=%b rdata=%h resp=%0d",
                     is_write ? "WR" : "RD", addr, data, strb, rdata, resp);
  endfunction
endclass
