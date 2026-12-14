// Reference model of the register file
class axil_scoreboard extends uvm_subscriber #(axil_txn);
  `uvm_component_utils(axil_scoreboard)

  bit [31:0] regs[16];
  bit [31:0] count;
  bit [1:0]  err;
  int n_wr, n_rd, n_bad, n_ovl;   // n_ovl: transfers that overlapped one of the other kind

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void reset_model();
    foreach (regs[i]) regs[i] = 0;
    count = 0;
    err = 0;
  endfunction

  function void write(axil_txn t);
    bit       in_map = (t.addr < 32'h40);
    int       idx = t.addr[5:2];
    bit       ro = (idx == 1 || idx == 4 || idx == 5);
    bit [1:0] exp_resp;
    bit [31:0] exp_data;

    if (t.is_reset) begin
      reset_model();
      return;
    end

    if (t.overlapped) n_ovl++;

    if (t.is_write) begin
      n_wr++;
      exp_resp = (!in_map || ro) ? 2'b10 : 2'b00;
      if (exp_resp == 2'b10)
        err[0] = 1;
      else begin
        count++;
        if (idx == 6) begin
          if (t.strb[0]) err = err & ~t.data[1:0];
        end else begin
          for (int b = 0; b < 4; b++)
            if (t.strb[b]) regs[idx][8*b +: 8] = t.data[8*b +: 8];
        end
      end
    end else begin
      n_rd++;
      exp_resp = in_map ? 2'b00 : 2'b10;
      if (!in_map)
        exp_data = 0;
      else
        case (idx)
          1: exp_data = {31'b0, |err};
          4: exp_data = 32'hA117_0001;
          5: exp_data = count;
          6: exp_data = {30'b0, err};
          default: exp_data = regs[idx];
        endcase
      if (!in_map) err[1] = 1;
      if (t.rdata !== exp_data) begin
        n_bad++;
        `uvm_error("SCB", $sformatf("data: expected %h, %s", exp_data, t.convert2string()))
      end
    end

    if (t.resp !== exp_resp) begin
      n_bad++;
      `uvm_error("SCB", $sformatf("resp: expected %0d, %s", exp_resp, t.convert2string()))
    end
  endfunction

  function void report_phase(uvm_phase phase);
    `uvm_info("SCB", $sformatf("writes=%0d reads=%0d mismatches=%0d overlapped=%0d", n_wr, n_rd, n_bad, n_ovl), UVM_NONE)
    if (n_wr + n_rd == 0)
      `uvm_error("SCB", "no transfers were checked")
  endfunction
endclass
