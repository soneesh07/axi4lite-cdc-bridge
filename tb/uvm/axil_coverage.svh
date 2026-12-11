// Functional coverage of what the monitor saw
class axil_coverage extends uvm_subscriber #(axil_txn);
  `uvm_component_utils(axil_coverage)

  axil_txn tr;

  covergroup cg;
    option.per_instance = 1;
    cp_kind: coverpoint tr.is_write { bins rd = {0}; bins wr = {1}; }
    cp_reg: coverpoint ((tr.addr < 32'h40) ? int'(tr.addr[5:2]) : 16) {
      bins r[] = {[0:15]};
      bins unmapped = {16};
    }
    cp_resp: coverpoint tr.resp { bins okay = {0}; bins slverr = {2}; }
    x_kind_reg:  cross cp_kind, cp_reg;
    x_kind_resp: cross cp_kind, cp_resp;
    cp_strb: coverpoint tr.strb iff (tr.is_write) {
      bins none = {0};
      bins all = {15};
      bins one_byte[] = {1, 2, 4, 8};
      bins other = {3, 5, 6, 7, 9, 10, 11, 12, 13, 14};
    }
    cp_order: coverpoint tr.order iff (tr.is_write) {
      bins aw_first = {0};
      bins w_first = {1};
      bins same = {2};
    }
    cp_wait: coverpoint tr.wait_cycles {
      bins none = {0};
      bins short_wait = {[1:5]};
      bins long_wait = {[6:1000]};
    }
    x_kind_wait: cross cp_kind, cp_wait;
  endgroup

  function new(string name, uvm_component parent);
    super.new(name, parent);
    cg = new();
  endfunction

  function void write(axil_txn t);
    if (t.is_reset) return;
    tr = t;
    cg.sample();
  endfunction

  function void report_phase(uvm_phase phase);
    `uvm_info("COV", $sformatf("functional coverage = %0.2f%%", cg.get_inst_coverage()), UVM_NONE)
  endfunction
endclass
