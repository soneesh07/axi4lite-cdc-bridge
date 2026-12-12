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
    uvm_top.set_timeout(5ms, 0);   // a deadlocked design must not hang the test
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

  task run_phase(uvm_phase phase);
    phase.raise_objection(this);
    wait (vif.rst_n === 1'b1);
    stimulus();
    // let everything that is still in flight finish
    do @(posedge vif.aclk); while (!env.agent.drv.idle());
    repeat (20) @(posedge vif.aclk);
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
    fork
      run_random(600, 0);
      repeat (5) begin
        repeat ($urandom_range(300, 50)) @(posedge vif.aclk);
        #($urandom_range(9, 1) * 1ns);   // not aligned to a clock edge
        vif.rst_req = 1;
        #500ns;
        vif.rst_req = 0;
        wait (vif.rst_n === 1'b1);
      end
    join
  endtask
endclass
