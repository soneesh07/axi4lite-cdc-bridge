// Passive monitor: rebuilds complete transfers from the five channels
class axil_monitor extends uvm_monitor;
  `uvm_component_utils(axil_monitor)

  virtual axil_if vif;
  uvm_analysis_port #(axil_txn) ap;

  bit [31:0] awq[$], arq[$], wdq[$];
  bit [3:0]  wsq[$];
  int        awc[$], wc[$];       // cycle of each AW / W handshake
  int cycle, b_wait, r_wait;
  int last_req = -100;            // cycle of the previous AW / AR handshake
  int awgq[$], argq[$];           // gap before each AW / AR
  bit awov[$], arov[$];           // a transfer of the other kind was in flight

  function new(string name, uvm_component parent);
    super.new(name, parent);
    ap = new("ap", this);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual axil_if)::get(this, "", "vif", vif))
      `uvm_fatal("MON", "no virtual interface")
  endfunction

  task run_phase(uvm_phase phase);
    bit in_reset = 1;
    forever begin
      axil_txn t;
      @(vif.mon_cb);
      cycle++;
      if (vif.rst_n !== 1'b1) begin
        if (!in_reset) begin
          t = axil_txn::type_id::create("rst");
          t.is_reset = 1;
          ap.write(t);
        end
        in_reset = 1;
        awq.delete(); arq.delete(); wdq.delete(); wsq.delete(); awc.delete(); wc.delete();
        awgq.delete(); argq.delete(); awov.delete(); arov.delete(); last_req = cycle - 100;
        b_wait = 0; r_wait = 0;
        continue;
      end
      in_reset = 0;

      if (vif.mon_cb.awvalid && vif.mon_cb.awready) begin
        awq.push_back(vif.mon_cb.awaddr);
        awc.push_back(cycle);
        awgq.push_back(cycle - last_req);
        awov.push_back(arq.size() > 0);
        foreach (arov[k]) if (awq.size() > 0) arov[k] = 1;   // reads already in flight now overlap this write
        last_req = cycle;
      end
      if (vif.mon_cb.wvalid && vif.mon_cb.wready) begin
        wdq.push_back(vif.mon_cb.wdata);
        wsq.push_back(vif.mon_cb.wstrb);
        wc.push_back(cycle);
      end
      if (vif.mon_cb.arvalid && vif.mon_cb.arready)
        begin
          arq.push_back(vif.mon_cb.araddr);
          argq.push_back(cycle - last_req);
          arov.push_back(awq.size() > 0);
          if (awq.size() > 0) foreach (awov[k]) awov[k] = 1;
          last_req = cycle;
        end

      if (vif.mon_cb.bvalid && !vif.mon_cb.bready) b_wait++;
      if (vif.mon_cb.bvalid && vif.mon_cb.bready) begin
        if (awq.size() == 0 || wdq.size() == 0)
          `uvm_error("MON", "B response without a request")
        else begin
          int a, w;
          t = axil_txn::type_id::create("wr");
          t.is_write = 1;
          t.addr = awq.pop_front();
          t.data = wdq.pop_front();
          t.strb = wsq.pop_front();
          a = awc.pop_front();
          w = wc.pop_front();
          t.order = (a < w) ? 0 : (w < a) ? 1 : 2;
          t.resp = vif.mon_cb.bresp;
          t.wait_cycles = b_wait;
          t.gap_obs = awgq.pop_front();
          t.overlapped = awov.pop_front();
          ap.write(t);
        end
        b_wait = 0;
      end

      if (vif.mon_cb.rvalid && !vif.mon_cb.rready) r_wait++;
      if (vif.mon_cb.rvalid && vif.mon_cb.rready) begin
        if (arq.size() == 0)
          `uvm_error("MON", "R response without a request")
        else begin
          t = axil_txn::type_id::create("rd");
          t.is_write = 0;
          t.addr = arq.pop_front();
          t.rdata = vif.mon_cb.rdata;
          t.resp = vif.mon_cb.rresp;
          t.wait_cycles = r_wait;
          t.gap_obs = argq.pop_front();
          t.overlapped = arov.pop_front();
          ap.write(t);
        end
        r_wait = 0;
      end
    end
  endtask

  function void check_phase(uvm_phase phase);
    if (awq.size() != 0 || wdq.size() != 0 || arq.size() != 0)
      `uvm_error("MON", "requests left without a response")
  endfunction
endclass
