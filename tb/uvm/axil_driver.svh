// Cycle-based master driver. Several writes (or several reads) can be in
// flight. By default it waits for all of them before switching between reads
// and writes, so the scoreboard knows the exact order the slave saw. A transfer
// flagged overlap_ok may run while the other kind is in flight, but only
// together with other flagged transfers: the sequence that sets the flag keeps
// the registers of the two kinds apart, so the expected data stays exact.
class axil_driver extends uvm_driver #(axil_txn);
  `uvm_component_utils(axil_driver)

  virtual axil_if vif;
  int outstanding = 0;
  int sent_wr = 0, sent_rd = 0;
  bit was_reset = 0;   // set if a reset happened with transfers in flight

  protected axil_txn pending;
  protected axil_txn aw_q[$], w_q[$], b_q[$], ar_q[$], r_q[$];
  protected int out_plain[2], out_flag[2];   // transfers in flight: [0] reads, [1] writes
  protected bit aw_on, w_on, ar_on, b_rdy, r_rdy;
  protected int aw_cnt, w_cnt, ar_cnt, b_cnt, r_cnt, gap_cnt;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual axil_if)::get(this, "", "vif", vif))
      `uvm_fatal("DRV", "no virtual interface")
  endfunction

  function bit idle();
    return outstanding == 0 && pending == null;
  endfunction

  protected function void clear();
    aw_q.delete(); w_q.delete(); b_q.delete(); ar_q.delete(); r_q.delete();
    aw_on = 0; w_on = 0; ar_on = 0; b_rdy = 0; r_rdy = 0;
    aw_cnt = 0; w_cnt = 0; ar_cnt = 0; b_cnt = 0; r_cnt = 0; gap_cnt = 0;
    outstanding = 0;
    out_plain[0] = 0; out_plain[1] = 0; out_flag[0] = 0; out_flag[1] = 0;
  endfunction

  // may this transfer start now?
  protected function bit can_dispatch(axil_txn t);
    int other = t.is_write ? 0 : 1;
    return (out_plain[other] == 0) && (t.overlap_ok || out_flag[other] == 0);
  endfunction

  protected function void finished(axil_txn t);
    int k = t.is_write ? 1 : 0;
    if (t.overlap_ok) out_flag[k]--; else out_plain[k]--;
    outstanding--;
  endfunction

  protected task drive_outputs();
    vif.drv_cb.awvalid <= aw_on;
    vif.drv_cb.wvalid  <= w_on;
    vif.drv_cb.arvalid <= ar_on;
    vif.drv_cb.bready  <= b_rdy;
    vif.drv_cb.rready  <= r_rdy;
  endtask

  task run_phase(uvm_phase phase);
    clear();
    forever begin
      @(vif.drv_cb);
      if (vif.rst_n !== 1'b1) begin
        if (outstanding > 0) was_reset = 1;
        clear();
        drive_outputs();
        continue;
      end

      // handshakes that completed on this edge
      if (aw_on && vif.drv_cb.awready) aw_on = 0;
      if (w_on  && vif.drv_cb.wready)  w_on = 0;
      if (ar_on && vif.drv_cb.arready) ar_on = 0;
      if (b_rdy && vif.drv_cb.bvalid) begin b_rdy = 0; b_cnt = 0; finished(b_q.pop_front()); end
      if (r_rdy && vif.drv_cb.rvalid) begin r_rdy = 0; r_cnt = 0; finished(r_q.pop_front()); end

      // take the next item from the sequencer
      if (pending == null) begin
        seq_item_port.try_next_item(req);
        if (req != null) begin
          pending = req;   // the sequence makes a new object each time
          gap_cnt = pending.gap;
          seq_item_port.item_done();
        end
      end

      // hand it to the channels
      if (pending != null) begin
        if (gap_cnt > 0)
          gap_cnt--;
        else if (can_dispatch(pending) &&
                 aw_q.size() < 2 && w_q.size() < 2 && ar_q.size() < 2) begin
          if (pending.is_write) begin
            aw_q.push_back(pending); w_q.push_back(pending); b_q.push_back(pending);
            sent_wr++;
          end else begin
            ar_q.push_back(pending); r_q.push_back(pending);
            sent_rd++;
          end
          if (pending.overlap_ok) out_flag[pending.is_write ? 1 : 0]++;
          else                    out_plain[pending.is_write ? 1 : 0]++;
          outstanding++;
          pending = null;
        end
      end

      // start new address / data beats
      if (!aw_on && aw_q.size() > 0) begin
        if (aw_cnt < aw_q[0].aw_dly) aw_cnt++;
        else begin
          axil_txn t = aw_q.pop_front();
          vif.drv_cb.awaddr <= t.addr;
          aw_on = 1; aw_cnt = 0;
        end
      end
      if (!w_on && w_q.size() > 0) begin
        if (w_cnt < w_q[0].w_dly) w_cnt++;
        else begin
          axil_txn t = w_q.pop_front();
          vif.drv_cb.wdata <= t.data;
          vif.drv_cb.wstrb <= t.strb;
          w_on = 1; w_cnt = 0;
        end
      end
      if (!ar_on && ar_q.size() > 0) begin
        if (ar_cnt < ar_q[0].aw_dly) ar_cnt++;
        else begin
          axil_txn t = ar_q.pop_front();
          vif.drv_cb.araddr <= t.addr;
          ar_on = 1; ar_cnt = 0;
        end
      end

      // raise READY after the chosen delay (backpressure)
      if (!b_rdy && b_q.size() > 0 && vif.drv_cb.bvalid) begin
        if (b_cnt < b_q[0].rsp_dly) b_cnt++;
        else b_rdy = 1;
      end
      if (!r_rdy && r_q.size() > 0 && vif.drv_cb.rvalid) begin
        if (r_cnt < r_q[0].rsp_dly) r_cnt++;
        else r_rdy = 1;
      end

      drive_outputs();
    end
  endtask
endclass
