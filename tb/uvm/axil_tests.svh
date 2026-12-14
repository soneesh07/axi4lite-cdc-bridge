class axil_base_test extends uvm_test;
  `uvm_component_utils(axil_base_test)

  axil_env env;
  virtual axil_if vif;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    env = axil_env::type_id::create("env", this);
    uvm_top.set_timeout(5ms, 1);   // a deadlocked design must not hang the test
    if (!uvm_config_db#(virtual axil_if)::get(this, "", "vif", vif))
      `uvm_fatal("TEST", "no virtual interface")
  endfunction

  // each test overrides this
  virtual task stimulus();
  endtask

  task run_random(int n, int mode);
    axil_random_seq s = axil_random_seq::type_id::create("s");
    s.n = n;
    s.mode = mode;
    s.start(env.agent.sqr);
  endtask

  // wait until everything that is still in flight has finished
  task wait_idle();
    do @(posedge vif.aclk); while (!env.agent.drv.idle());
    repeat (20) @(posedge vif.aclk);
  endtask

  // reset pulse long enough for the slowest clock
  task pulse_reset();
    int slow = (vif.tm_ps > vif.ts_ps) ? vif.tm_ps : vif.ts_ps;
    vif.rst_req = 1;
    #((4.0 * slow / 1000.0 > 500.0) ? 4.0 * slow / 1000.0 : 500.0);
    vif.rst_req = 0;
    wait (vif.rst_n === 1'b1);
    #(6.0 * slow / 1000.0);   // let the slower domain leave reset as well
  endtask

  // random traffic while the whole design is reset at random moments
  task run_reset_midflight(int n_transfers, int n_resets);
    fork
      run_random(n_transfers, 0);
      repeat (n_resets) begin
        repeat ($urandom_range(150, 20)) @(posedge vif.aclk);
        #($urandom_range(9, 1) * 1ns);   // not aligned to a clock edge
        pulse_reset();
      end
    join
    wait_idle();
    env.rebaseline();   // transfers lost to a reset are not counted as missing
  endtask

  task run_phase(uvm_phase phase);
    phase.raise_objection(this);
    wait (vif.rst_n === 1'b1);
    stimulus();
    wait_idle();
    phase.drop_objection(this);
  endtask

  function void report_phase(uvm_phase phase);
    uvm_report_server rs = uvm_report_server::get_server();
    if (rs.get_severity_count(UVM_ERROR) + rs.get_severity_count(UVM_FATAL) == 0)
      `uvm_info("RESULT", $sformatf("PASS %s", get_type_name()), UVM_NONE)
    else
      `uvm_info("RESULT", $sformatf("FAIL %s", get_type_name()), UVM_NONE)
  endfunction
endclass

`define AXIL_SEQ_TEST(TEST, SEQ) \
  class TEST extends axil_base_test; \
    `uvm_component_utils(TEST) \
    function new(string name, uvm_component parent); \
      super.new(name, parent); \
    endfunction \
    task stimulus(); \
      SEQ s = SEQ::type_id::create("s"); \
      s.start(env.agent.sqr); \
    endtask \
  endclass

`AXIL_SEQ_TEST(test_smoke, axil_smoke_seq)
`AXIL_SEQ_TEST(test_reg_rw, axil_reg_rw_seq)
`AXIL_SEQ_TEST(test_strobes, axil_strobe_seq)
`AXIL_SEQ_TEST(test_error_addr, axil_error_seq)
`AXIL_SEQ_TEST(test_overlap, axil_overlap_seq)

class test_back_to_back extends axil_base_test;
  `uvm_component_utils(test_back_to_back)
  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction
  task stimulus();
    run_random(1000, 1);
  endtask
endclass

class test_backpressure extends axil_base_test;
  `uvm_component_utils(test_backpressure)
  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction
  task stimulus();
    run_random(500, 2);
  endtask
endclass

class test_random_long extends axil_base_test;
  `uvm_component_utils(test_random_long)
  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction
  task stimulus();
    run_random(10000, 0);
  endtask
endclass

class test_reset_midflight extends axil_base_test;
  `uvm_component_utils(test_reset_midflight)
  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction
  task stimulus();
    run_reset_midflight(600, 5);
  endtask
endclass

// Every directed sequence and every kind of random traffic at each of the 8
// clock ratios, in one simulation. Coverage therefore adds up over the ratios.
class test_ratio_sweep extends axil_base_test;
  `uvm_component_utils(test_ratio_sweep)
  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    uvm_top.set_timeout(100ms, 1);
  endfunction

  task set_ratio(int tm, int ts);
    wait_idle();
    vif.tm_ps = tm;
    vif.ts_ps = ts;
    pulse_reset();
  endtask

  task stimulus();
    //                 1:1    2:1    1:2    5:3    3:5    10:1    1:10    drift
    int tm[8] = '{10000, 10000, 20000,  6000, 10000, 10000, 100000, 10100};
    int ts[8] = '{10000, 20000, 10000, 10000,  6000, 100000, 10000, 10000};
    foreach (tm[i]) begin
      axil_smoke_seq  smoke  = axil_smoke_seq::type_id::create("smoke");
      axil_reg_rw_seq reg_rw = axil_reg_rw_seq::type_id::create("reg_rw");
      axil_strobe_seq strobe = axil_strobe_seq::type_id::create("strobe");
      axil_error_seq  err    = axil_error_seq::type_id::create("err");
      axil_overlap_seq ov    = axil_overlap_seq::type_id::create("ov");
      `uvm_info("SWEEP", $sformatf("ratio %0d: master %0d ps, slave %0d ps", i, tm[i], ts[i]), UVM_NONE)
      set_ratio(tm[i], ts[i]);
      smoke.start(env.agent.sqr);
      reg_rw.start(env.agent.sqr);
      strobe.start(env.agent.sqr);
      err.start(env.agent.sqr);
      ov.start(env.agent.sqr);
      run_random(120, 1);   // back-to-back
      run_random(60, 2);    // slow B and R
      run_random(150, 0);   // fully random
      wait_idle();
      env.check_counts($sformatf("ratio %0d", i));
      run_reset_midflight(80, 1);
    end
  endtask
endclass
