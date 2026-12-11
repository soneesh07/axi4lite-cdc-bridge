# Register map (axil_regfile_slave)

| Offset    | Name      | Access | Contents |
|-----------|-----------|--------|----------|
| 0x00      | CTRL      | RW     | general control word |
| 0x04      | STATUS    | RO     | bit 0 = any error flag set |
| 0x08      | DATA      | RW     | |
| 0x0C      | SCRATCH   | RW     | |
| 0x10      | ID        | RO     | 0xA1170001 |
| 0x14      | COUNT     | RO     | number of writes answered with OKAY |
| 0x18      | W1C       | W1C    | bit 0 = write error seen, bit 1 = read error seen |
| 0x1C-0x3C | GEN0-GEN8 | RW     | general registers |

All registers reset to 0 (ID is constant).

## Behaviour
- Write to a read-only register: SLVERR, nothing changes.
- Access outside 0x00-0x3F: SLVERR; reads return 0.
- Address bits [1:0] are ignored. AWPROT/ARPROT are not used.
- AW and W are accepted in any order.
- One write and one read in flight at a time, so each takes at least 2 cycles.
- A read accepted in the same cycle as a write returns the old value.
- If a flag is set and cleared in the same cycle, set wins.
