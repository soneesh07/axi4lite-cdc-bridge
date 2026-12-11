# CDC notes

## Crossings
| Channel | Direction | FIFO width | Contents |
|---|---|---|---|
| AW | m_clk -> s_clk | 35 | AWPROT, AWADDR |
| W  | m_clk -> s_clk | 36 | WSTRB, WDATA |
| AR | m_clk -> s_clk | 35 | ARPROT, ARADDR |
| B  | s_clk -> m_clk | 2  | BRESP |
| R  | s_clk -> m_clk | 34 | RRESP, RDATA |

The only signals synchronized between the clocks are the Gray-coded FIFO
pointers (through `sync_2ff`).

## Why data buses are not synchronized directly
Each bit of a bus can resolve on a different edge, so the receiver could see a
value that was never sent. A Gray pointer changes one bit per step, so the
receiver sees either the old or the new value. Data stays in the FIFO memory
and is read only after the pointer shows that it was written.

## Why the flags are conservative
Each side compares its own pointer with a delayed copy of the other one. FULL
and EMPTY can therefore stay high a little too long, but never drop too early.

## Reset
One asynchronous `arst_n` feeds a `reset_sync` in each domain: assert is
immediate, release is synchronous to that clock. The two domains may leave
reset at different times; this is safe because both sides of every FIFO were
cleared together. Resetting only one domain is NOT supported (the pointers
would no longer match).

## Ordering
Each channel stays in order. Reads and writes are independent, so a master that
needs read-after-write must wait for BVALID before sending the read.

## Latency
The synchronizers add a few cycles in each direction. Measured read latency
(AR handshake to RVALID) for each clock ratio is in
`docs/results/bridge_sweep.log`. The FIFOs allow several transfers to be queued,
but the slave itself needs at least 2 s_clk cycles per read or write.

## Limits of this verification
RTL simulation does not model metastability or timing. No CDC tool or static
timing analysis has been run.
