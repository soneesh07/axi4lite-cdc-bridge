`timescale 1ns/1ps

package axil_pkg;
  import uvm_pkg::*;
  `include "uvm_macros.svh"

  `include "axil_txn.svh"
  `include "axil_seqs.svh"
  `include "axil_driver.svh"
  `include "axil_monitor.svh"
  `include "axil_scoreboard.svh"
  `include "axil_coverage.svh"
  `include "axil_env.svh"
  `include "axil_tests.svh"
endpackage
