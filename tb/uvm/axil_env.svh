class axil_agent extends uvm_agent;
  `uvm_component_utils(axil_agent)

  uvm_sequencer #(axil_txn) sqr;
  axil_driver  drv;
  axil_monitor mon;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    sqr = uvm_sequencer#(axil_txn)::type_id::create("sqr", this);
    drv = axil_driver::type_id::create("drv", this);
    mon = axil_monitor::type_id::create("mon", this);
  endfunction

  function void connect_phase(uvm_phase phase);
    drv.seq_item_port.connect(sqr.seq_item_export);
  endfunction
endclass

class axil_env extends uvm_env;
  `uvm_component_utils(axil_env)

  axil_agent      agent;
  axil_scoreboard scb;
  axil_coverage   cov;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    agent = axil_agent::type_id::create("agent", this);
    scb = axil_scoreboard::type_id::create("scb", this);
    cov = axil_coverage::type_id::create("cov", this);
  endfunction

  function void connect_phase(uvm_phase phase);
    agent.mon.ap.connect(scb.analysis_export);
    agent.mon.ap.connect(cov.analysis_export);
  endfunction

  // every transfer that was sent must have been checked
  function void check_counts(string where);
    if (agent.drv.sent_wr != scb.n_wr || agent.drv.sent_rd != scb.n_rd)
      `uvm_error("ENV", $sformatf("%s: sent %0d wr / %0d rd but checked %0d / %0d", where,
                 agent.drv.sent_wr, agent.drv.sent_rd, scb.n_wr, scb.n_rd))
  endfunction

  // after a reset with transfers in flight, those transfers are gone for good
  function void rebaseline();
    agent.drv.sent_wr = scb.n_wr;
    agent.drv.sent_rd = scb.n_rd;
  endfunction

  function void check_phase(uvm_phase phase);
    check_counts("end of test");
  endfunction
endclass
