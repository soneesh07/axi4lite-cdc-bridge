# CDC notes

## Clock domains
`m_clk` (master side) and `s_clk` (slave side) are unrelated. A single
asynchronous reset `arst_n` feeds both domains.

## Crossings
| Signal | From | To | Method | Width |
|---|---|---|---|---|
| Write pointer (Gray), AW / W / AR FIFOs | m_clk | s_clk | `sync_2ff` | 4 bits each |
| Read pointer (Gray), AW / W / AR FIFOs | s_clk | m_clk | `sync_2ff` | 4 bits each |
| Write pointer (Gray), B / R FIFOs | s_clk | m_clk | `sync_2ff` | 4 bits each |
| Read pointer (Gray), B / R FIFOs | m_clk | s_clk | `sync_2ff` | 4 bits each |
| FIFO data: AW 35, W 36, AR 35 bits | m_clk | s_clk | FIFO memory, pointer protocol | |
| FIFO data: B 2, R 34 bits | s_clk | m_clk | FIFO memory, pointer protocol | |
| `arst_n` | asynchronous | both | `reset_sync` per domain | 1 bit |

That is 10 pointer crossings (5 FIFOs x 2 directions) of 4 bits each. Nothing
else crosses: every AXI handshake signal stays inside one domain.

## Why each crossing is safe
- **Pointers.** Each Gray pointer is a flip-flop output that goes straight into
  the first synchronizer flop, with no logic in between. A Gray pointer changes
  one bit per step, so the receiver sees either the old or the new value, never
  a mixture. Two flops give the first one time to settle.
- **Data.** The data never passes through a synchronizer. A slot is read only
  after its write pointer has crossed, and it is overwritten only after the read
  pointer has crossed back and FULL has dropped. The data is therefore stable
  whenever it is read.
- **Flags.** FULL and EMPTY are registered and computed from the synchronized
  (delayed) pointer, so they can stay set too long but never clear too early.
- **No reconvergence.** Each flag depends on one synchronized pointer only, so
  independently synchronized signals are never combined.
- **Reset.** Assertion is asynchronous and immediate; release is synchronous to
  the domain clock. Both domains are reset from the same source, so the two
  sides of every FIFO are cleared together. Resetting only one domain is not
  supported.

## What a CDC tool (Questa CDC, SpyGlass) would check
- Every crossing passes through a recognised synchronizer. Here the 40 pointer
  bits do.
- No logic between the source flop and the synchronizer. True for the pointers.
- Multi-bit buses cross with a safe scheme. The Gray pointers qualify, but a
  tool may need configuration to recognise them.
- The FIFO data path has no synchronizer, so a tool will report it as an
  unsynchronized multi-bit crossing. It is safe by the pointer protocol and
  would be waived, with a timing constraint (below).
- Reset crossing: the asynchronous reset is synchronized before release in each
  domain.

## Constraints a real flow needs
These are not in this repository, because no implementation tool was run.
- Keep the two synchronizer flops together, using the `ASYNC_REG` attribute that
  is already in the RTL.
- Bound the delay and skew of the Gray pointer bits, for example with
  `set_max_delay -datapath_only` from the pointer flops to the first
  synchronizer flop. The value comes from the timing budget of the design.
- Constrain the path from FIFO memory to the destination logic the same way. It
  is launched by one clock and captured by the other, so the timing tool would
  otherwise treat it as an ordinary synchronous path.
- Treat the reset input as asynchronous; release is checked by recovery and
  removal timing.

## MTBF
The mean time between synchronizer failures is estimated as

    MTBF = exp(t_s / tau) / (T_0 * f_clk * f_data)

where `t_s` is the time the flop has to resolve, `tau` and `T_0` are constants
of the flop and process, `f_clk` is the receiving clock and `f_data` is the rate
of data changes. A second flop adds nearly a whole clock period to `t_s`, which
improves MTBF exponentially. No number is given here, because `tau` and `T_0`
are not known for any real target.

## Ordering and latency
Each channel stays in order. Reads and writes are independent, so a master that
needs read-after-write must wait for BVALID before sending the read. Measured
read latency (AR handshake to RVALID) per clock ratio is in
`results/bridge_sweep.log`.

## Limits of this verification
RTL simulation does not model metastability or timing. Replacing the Gray
pointers by binary ones passes every functional test (`mutation_results.md`). It
is caught only by structural checks: that at most one bit of a crossing pointer
changes per source clock, and that every `sync_2ff` delays by two clocks. Those
checks verify the structure of the crossing, not that it survives metastability
at a given frequency, which needs a CDC tool and timing analysis.
