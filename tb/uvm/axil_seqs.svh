// All sequences. The base class has helpers for directed traffic.
class axil_base_seq extends uvm_sequence #(axil_txn);
  `uvm_object_utils(axil_base_seq)
  function new(string name = "axil_base_seq");
    super.new(name);
  endfunction

  // random delays, chosen kind/address/data/strobe
  task send(bit is_write, bit [31:0] addr, bit [31:0] data = 0, bit [3:0] strb = 4'hF);
    axil_txn t = axil_txn::type_id::create("t");
    start_item(t);
    if (!t.randomize()) `uvm_fatal("SEQ", "randomize failed")
    t.is_write = is_write;
    t.addr = addr;
    t.data = data;
    t.strb = strb;
    finish_item(t);
  endtask

  task wr(bit [31:0] addr, bit [31:0] data, bit [3:0] strb = 4'hF);
    send(1, addr, data, strb);
  endtask

  task rd(bit [31:0] addr);
    send(0, addr);
  endtask
endclass

class axil_smoke_seq extends axil_base_seq;
  `uvm_object_utils(axil_smoke_seq)
  function new(string name = "axil_smoke_seq");
    super.new(name);
  endfunction
  task body();
    rd(32'h10);
    wr(32'h00, 32'h1234_5678);
    rd(32'h00);
    rd(32'h14);
  endtask
endclass

// write every register, then read every register
class axil_reg_rw_seq extends axil_base_seq;
  `uvm_object_utils(axil_reg_rw_seq)
  function new(string name = "axil_reg_rw_seq");
    super.new(name);
  endfunction
  task body();
    repeat (4) begin
      for (int i = 0; i < 16; i++) wr(i * 4, $urandom());
      for (int i = 0; i < 16; i++) rd(i * 4);
    end
  endtask
endclass

// every strobe pattern on a few registers, read after each write
class axil_strobe_seq extends axil_base_seq;
  `uvm_object_utils(axil_strobe_seq)
  function new(string name = "axil_strobe_seq");
    super.new(name);
  endfunction
  task body();
    for (int s = 0; s < 16; s++) begin
      wr(32'h0C, 32'h1122_3344);
      wr(32'h0C, $urandom(), s[3:0]);
      rd(32'h0C);
    end
  endtask
endclass

// read-only writes, unmapped addresses and W1C
class axil_error_seq extends axil_base_seq;
  `uvm_object_utils(axil_error_seq)
  function new(string name = "axil_error_seq");
    super.new(name);
  endfunction
  task body();
    wr(32'h04, '1); wr(32'h10, '1); wr(32'h14, '1);
    rd(32'h04); rd(32'h18);
    wr(32'h18, 32'h1); rd(32'h18);
    for (int i = 6; i < 32; i++) begin
      wr(32'h1 << i, $urandom());
      rd(32'h1 << i);
      rd(32'h18);
    end
    wr(32'h18, 32'h3); rd(32'h18); rd(32'h04); rd(32'h14);
  endtask
endclass

// constrained-random traffic; mode changes the delays
class axil_random_seq extends axil_base_seq;
  `uvm_object_utils(axil_random_seq)
  int n = 200;
  int mode = 0;   // 0 = fully random, 1 = back-to-back, 2 = slow B/R
  function new(string name = "axil_random_seq");
    super.new(name);
  endfunction
  task body();
    bit kind = 1;
    int left = 0;
    for (int i = 0; i < n; i++) begin
      axil_txn t = axil_txn::type_id::create("t");
      // runs of the same kind, so that several transfers are in flight
      if (left == 0) begin
        kind = $urandom_range(1);
        left = $urandom_range(24, 1);
      end
      left--;
      start_item(t);
      if (!t.randomize()) `uvm_fatal("SEQ", "randomize failed")
      t.is_write = kind;
      if (mode == 1) begin t.aw_dly = 0; t.w_dly = 0; t.rsp_dly = 0; t.gap = 0; end
      if (mode == 2) begin t.rsp_dly = $urandom_range(60, 20); t.gap = 0; end
      finish_item(t);
    end
  endtask
endclass
