// Functional coverage of what the monitor saw
class axil_coverage extends uvm_subscriber #(axil_txn);
  `uvm_component_utils(axil_coverage)

  axil_txn tr;
  virtual axil_if vif;
  int ratio_bin;   // which clock ratio is running, see ratio_of()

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

    // kind x register x response; the impossible combinations are ignored
    x_kind_reg_resp: cross cp_kind, cp_reg, cp_resp {
      ignore_bins wr_ro_okay  = binsof(cp_kind) intersect {1} && binsof(cp_reg) intersect {1, 4, 5} && binsof(cp_resp) intersect {0};
      ignore_bins wr_rw_err   = binsof(cp_kind) intersect {1} && binsof(cp_reg) intersect {0, 2, 3, [6:15]} && binsof(cp_resp) intersect {2};
      ignore_bins wr_unm_okay = binsof(cp_kind) intersect {1} && binsof(cp_reg) intersect {16} && binsof(cp_resp) intersect {0};
      ignore_bins rd_map_err  = binsof(cp_kind) intersect {0} && binsof(cp_reg) intersect {[0:15]} && binsof(cp_resp) intersect {2};
      ignore_bins rd_unm_okay = binsof(cp_kind) intersect {0} && binsof(cp_reg) intersect {16} && binsof(cp_resp) intersect {0};
    }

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

    // idle cycles before a request: back-to-back or spaced
    cp_gap: coverpoint tr.gap_obs {
      bins b2b = {[0:2]};
      bins spaced = {[3:1000000]};
    }

    // clock ratio (master:slave frequency) x traffic type
    cp_ratio: coverpoint ratio_bin {
      bins r1_1 = {0};   bins r2_1 = {1};  bins r1_2 = {2};  bins r5_3 = {3};
      bins r3_5 = {4};   bins r10_1 = {5}; bins r1_10 = {6}; bins drift = {7};
    }
    x_ratio_traffic: cross cp_ratio, cp_kind, cp_gap;

    // was a transfer of the other kind in flight at the same time?
    cp_overlap: coverpoint tr.overlapped { bins alone = {0}; bins overlapped = {1}; }
    x_kind_overlap: cross cp_kind, cp_overlap;
  endgroup

  function new(string name, uvm_component parent);
    super.new(name, parent);
    cg = new();
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual axil_if)::get(this, "", "vif", vif))
      `uvm_fatal("COV", "no virtual interface")
  endfunction

  // master:slave frequency ratio from the two clock periods; 8 = none of the planned ones
  function int ratio_of(int tm, int ts);
    if (tm == ts)              return 0;   // 1:1
    if (ts == 2 * tm)          return 1;   // 2:1
    if (tm == 2 * ts)          return 2;   // 1:2
    if (ts * 3 == tm * 5)      return 3;   // 5:3
    if (ts * 5 == tm * 3)      return 4;   // 3:5
    if (ts == 10 * tm)         return 5;   // 10:1
    if (tm == 10 * ts)         return 6;   // 1:10
    if (tm != ts && (tm > ts ? tm - ts : ts - tm) * 50 <= tm) return 7;   // near-equal, drifting
    return 8;
  endfunction

  function void write(axil_txn t);
    if (t.is_reset) return;
    tr = t;
    ratio_bin = ratio_of(vif.tm_ps, vif.ts_ps);
    cg.sample();
  endfunction

  function void report_phase(uvm_phase phase);
    `uvm_info("COV", $sformatf("functional coverage = %0.2f%%", cg.get_inst_coverage()), UVM_NONE)
    `uvm_info("COVREP", $sformatf("cp_kind=%0.2f cp_reg=%0.2f cp_resp=%0.2f cp_strb=%0.2f cp_order=%0.2f cp_wait=%0.2f cp_gap=%0.2f cp_ratio=%0.2f cp_overlap=%0.2f",
      cg.cp_kind.get_inst_coverage(), cg.cp_reg.get_inst_coverage(), cg.cp_resp.get_inst_coverage(),
      cg.cp_strb.get_inst_coverage(), cg.cp_order.get_inst_coverage(), cg.cp_wait.get_inst_coverage(),
      cg.cp_gap.get_inst_coverage(), cg.cp_ratio.get_inst_coverage(), cg.cp_overlap.get_inst_coverage()), UVM_NONE)
    `uvm_info("COVREP", $sformatf("x_kind_reg=%0.2f x_kind_resp=%0.2f x_kind_reg_resp=%0.2f x_kind_wait=%0.2f x_ratio_traffic=%0.2f x_kind_overlap=%0.2f",
      cg.x_kind_reg.get_inst_coverage(), cg.x_kind_resp.get_inst_coverage(), cg.x_kind_reg_resp.get_inst_coverage(),
      cg.x_kind_wait.get_inst_coverage(), cg.x_ratio_traffic.get_inst_coverage(), cg.x_kind_overlap.get_inst_coverage()), UVM_NONE)
  endfunction
endclass
