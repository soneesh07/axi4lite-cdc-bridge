#!/usr/bin/env python3
"""Render a transfer from a VCD file as a PNG.

usage: plot_waves.py <file.vcd> <out.png> <write|read> "<title>"

Reads the VCD written by tb_axil_waves, finds the transfer and draws the master
side (m_clk) and slave side (s_clk) channel signals. Needs matplotlib.
"""
import sys
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt


WIDTH = {}


def read_vcd(path):
    """returns {hierarchical name: [(time_ps, value string), ...]}"""
    ids, scope, sigs, cur_t = {}, [], {}, 0
    WIDTH.clear()
    in_defs = True
    for line in open(path):
        line = line.strip()
        if not line:
            continue
        if in_defs:
            p = line.split()
            if p[0] == "$scope":
                scope.append(p[2])
            elif p[0] == "$upscope":
                scope.pop()
            elif p[0] == "$var":
                name = ".".join(scope + [p[4]])
                WIDTH[name] = int(p[2])
                ids.setdefault(p[3], []).append(name)
                for n in ids[p[3]]:
                    sigs.setdefault(n, [])
            elif p[0] == "$enddefinitions":
                in_defs = False
            continue
        if line[0] == "#":
            cur_t = int(line[1:])
        elif line[0] in "01xzXZ":
            for n in ids.get(line[1:], []):
                sigs[n].append((cur_t, line[0]))
        elif line[0] in "bB":
            val, ident = line[1:].split()
            for n in ids.get(ident, []):
                sigs[n].append((cur_t, val))
    return sigs


def value_at(changes, t):
    v = "x"
    for ct, cv in changes:
        if ct > t:
            break
        v = cv
    return v


def as_int(v):
    try:
        return int(v, 2)
    except ValueError:
        return None


def main():
    vcd, out, kind, title = sys.argv[1:5]
    top = "tb_axil_waves"
    sigs = read_vcd(vcd)
    g = lambda n: sigs[f"{top}.{n}"]
    d = lambda n: sigs[f"{top}.dut.{n}"]
    wid = lambda ch: next(WIDTH[k] for k, v in sigs.items() if v is ch)

    # window: from just before the request to just after the response
    t_req = next(t for t, v in g("awvalid" if kind == "write" else "arvalid") if v == "1")
    resp_v, resp_r = ("bvalid", "bready") if kind == "write" else ("rvalid", "rready")
    t_resp = next(t for t, v in g(resp_r) if v == "1" and t > t_req)
    t_done = next(t for t, v in g(resp_r) if v == "0" and t > t_resp)
    clk_edges = [t for t, v in g("aclk") if v == "1"]
    period = clk_edges[2] - clk_edges[1]
    t0, t1 = t_req - 2 * period, t_done + 3 * period

    if kind == "write":
        rows = [("MASTER SIDE  (m_clk)", None), ("m_clk", g("aclk")),
                ("AWVALID", g("awvalid")), ("AWREADY", g("awready")),
                ("WVALID", g("wvalid")), ("WREADY", g("wready")),
                ("BVALID", g("bvalid")), ("BREADY", g("bready")), ("BRESP", g("bresp")),
                ("SLAVE SIDE  (s_clk)", None), ("s_clk", g("s_clk")),
                ("AWVALID", d("s_awvalid")), ("AWREADY", d("s_awready")),
                ("WVALID", d("s_wvalid")), ("WREADY", d("s_wready")),
                ("BVALID", d("s_bvalid")), ("BREADY", d("s_bready"))]
    else:
        rows = [("MASTER SIDE  (m_clk)", None), ("m_clk", g("aclk")),
                ("ARVALID", g("arvalid")), ("ARREADY", g("arready")),
                ("RVALID", g("rvalid")), ("RREADY", g("rready")),
                ("RDATA", g("rdata")), ("RRESP", g("rresp")),
                ("SLAVE SIDE  (s_clk)", None), ("s_clk", g("s_clk")),
                ("ARVALID", d("s_arvalid")), ("ARREADY", d("s_arready")),
                ("RVALID", d("s_rvalid")), ("RREADY", d("s_rready"))]

    fig, ax = plt.subplots(figsize=(11, 0.42 * len(rows) + 1.3), dpi=130)
    n = len(rows)
    for i, (label, ch) in enumerate(rows):
        y = n - 1 - i
        if ch is None:
            ax.text(t0 / 1000, y + 0.1, label, fontsize=9, fontweight="bold", va="center")
            continue
        pts = [(t0, value_at(ch, t0))] + [(t, v) for t, v in ch if t0 < t <= t1] + [(t1, None)]
        bus = wid(ch) > 1
        for (ta, va), (tb, _) in zip(pts, pts[1:]):
            xa, xb = ta / 1000, tb / 1000
            if not bus:
                lvl = 1 if va == "1" else 0
                ax.plot([xa, xb], [y + 0.15 + 0.6 * lvl] * 2, color="black", lw=1.2)
                if tb < t1:
                    nxt = 1 if dict(ch).get(tb) == "1" else 0
                    ax.plot([xb, xb], [y + 0.15, y + 0.75], color="black", lw=1.2)
            else:
                val = as_int(va)
                txt = f"0x{val:X}" if val is not None else ""
                ax.plot([xa, xb], [y + 0.15] * 2, color="black", lw=1)
                ax.plot([xa, xb], [y + 0.75] * 2, color="black", lw=1)
                ax.plot([xb, xb], [y + 0.15, y + 0.75], color="black", lw=1)
                if xb - xa > 1.0:
                    ax.text((xa + xb) / 2, y + 0.45, txt, ha="center", va="center", fontsize=8)
        ax.text(t0 / 1000 - 0.5, y + 0.45, label, ha="right", va="center", fontsize=9)

    # mark handshakes: VALID and READY both high at a rising clock edge
    if kind == "write":
        master = [(g("awvalid"), g("awready"), "AW"), (g("wvalid"), g("wready"), "W"), (g("bvalid"), g("bready"), "B")]
        slave = [(d("s_awvalid"), d("s_awready"), "AW"), (d("s_wvalid"), d("s_wready"), "W"), (d("s_bvalid"), d("s_bready"), "B")]
    else:
        master = [(g("arvalid"), g("arready"), "AR"), (g("rvalid"), g("rready"), "R")]
        slave = [(d("s_arvalid"), d("s_arready"), "AR"), (d("s_rvalid"), d("s_rready"), "R")]
    i_s = next(i for i, (lab, c) in enumerate(rows) if c is None and lab.startswith("SLAVE"))
    y_s = n - 1 - i_s                      # y of the slave header row
    blocks = ((master, g("aclk"), y_s + 0.9, n), (slave, g("s_clk"), 0, y_s + 0.9))
    for pairs, clk, ylo, yhi in blocks:
        for te in [t for t, v in clk if v == "1" and t0 <= t <= t1]:
            tags = [tag for vc, rc, tag in pairs if value_at(vc, te - 1) == "1" and value_at(rc, te - 1) == "1"]
            if tags:
                ax.plot([te / 1000] * 2, [ylo, yhi - 0.2], color="tab:red", lw=0.8, ls="--", alpha=0.6)
                ax.text(te / 1000, yhi - 0.15, "+".join(tags), color="tab:red", fontsize=8, ha="center", va="bottom")

    ax.set_xlim(t0 / 1000, t1 / 1000)
    ax.set_ylim(-0.2, n + 0.6)
    ax.set_yticks([])
    ax.set_xlabel("time (ns)")
    ax.set_title(title, fontsize=11)
    for s in ("left", "right", "top"):
        ax.spines[s].set_visible(False)
    fig.subplots_adjust(left=0.12, right=0.98, top=0.93, bottom=0.12)
    fig.savefig(out)
    print(f"{out}: {t0/1000:.0f} ns .. {t1/1000:.0f} ns")


main()
