#!/usr/bin/env python3
"""Plot the throughput of the two parallel FTP downloads (Exp 6, Run 3) on one graph.

Usage: python3 plot_throughput.py out.svg tux113=tux113.csv [tux112=tux112.csv]
Each CSV has lines "epoch_bucket_start,bytes" with 0.5 s buckets.
"""
import sys

BUCKET = 0.5


def load(path):
    rows = []
    with open(path) as f:
        for line in f:
            line = line.strip()
            if not line or not line[0].isdigit():
                continue
            t, b = line.split(",")[:2]
            rows.append((float(t), int(float(b))))
    return rows


def smooth(vals, k=2):
    out = []
    for i in range(len(vals)):
        win = vals[max(0, i - k):i + k + 1]
        out.append(sum(win) / len(win))
    return out


def main():
    # args: out.svg name=csv [name=csv]   (single series -> one-download graph)
    out = sys.argv[1]
    colors = {"tux113": "#1f5fbf", "tux112": "#1a9e4b"}
    inputs = [(a.split("=")[0], load(a.split("=")[1])) for a in sys.argv[2:]]
    t0 = min(rows[0][0] for _, rows in inputs)
    series = []
    for name, rows in inputs:
        color = colors.get(name, "#333")
        xs = [t - t0 for t, _ in rows]
        ys = smooth([by * 8 / BUCKET / 1e6 for _, by in rows])  # Mbit/s
        series.append((name, xs, ys, color))

    xmax = max(max(s[1]) for s in series) + BUCKET
    ymax = max(max(s[2]) for s in series)
    ymax = (int(ymax / 100) + 1) * 100

    W, H, L, R, T, B = 1100, 600, 80, 30, 50, 95
    pw, ph = W - L - R, H - T - B
    X = lambda x: L + x / xmax * pw
    Y = lambda y: T + ph - y / ymax * ph

    svg = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" '
           f'font-family="Helvetica, Arial, sans-serif" font-size="14">',
           f'<rect width="{W}" height="{H}" fill="white"/>',
           f'<text x="{W/2}" y="28" text-anchor="middle" font-size="18" font-weight="bold">'
           + ('Exp 6 - throughput of two parallel FTP downloads' if len(series) == 2 else f'Exp 6 - throughput of the {series[0][0]} download (parallel run)') + '</text>']
    for y in range(0, ymax + 1, 100):
        svg.append(f'<line x1="{L}" y1="{Y(y)}" x2="{L+pw}" y2="{Y(y)}" stroke="#e5e5e5"/>')
        svg.append(f'<text x="{L-8}" y="{Y(y)+5}" text-anchor="end">{y}</text>')
    for x in range(0, int(xmax) + 1, 10):
        svg.append(f'<line x1="{X(x)}" y1="{T+ph}" x2="{X(x)}" y2="{T+ph+5}" stroke="#333"/>')
        svg.append(f'<text x="{X(x)}" y="{T+ph+22}" text-anchor="middle">{x}</text>')
    # phase markers: where each download starts and stops (first/last non-zero bucket)
    def active(xs, ys):
        nz = [x for x, y in zip(xs, ys) if y > 5]
        return nz[0], nz[-1]
    if len(series) == 2:
        a113, a112 = active(*series[0][1:3]), active(*series[1][1:3])
        marks = [a113[0], a112[0], a113[1], a112[1]]
    else:
        marks = []
    for x in marks:
        svg.append(f'<line x1="{X(x)}" y1="{T}" x2="{X(x)}" y2="{T+ph}" stroke="#d33" '
                   'stroke-dasharray="6,5" stroke-width="1.5"/>')
    phases = [(a113[0], a112[0], "tux113 alone"), (a112[0], a113[1], "tux113 + tux112"),
              (a113[1], a112[1], "tux112 alone")] if marks else []
    for x1, x2, label in phases:
        svg.append(f'<text x="{(X(x1)+X(x2))/2}" y="{T+ph+44}" text-anchor="middle" '
                   f'fill="#d33" font-weight="bold">{label}</text>')
    svg.append(f'<line x1="{L}" y1="{T}" x2="{L}" y2="{T+ph}" stroke="#333"/>')
    svg.append(f'<line x1="{L}" y1="{T+ph}" x2="{L+pw}" y2="{T+ph}" stroke="#333"/>')
    svg.append(f'<text x="{L+pw/2}" y="{H-12}" text-anchor="middle">time (s)</text>')
    svg.append(f'<text x="20" y="{T+ph/2}" text-anchor="middle" '
               f'transform="rotate(-90 20 {T+ph/2})">throughput (Mbit/s)</text>')
    for i, (name, xs, ys, color) in enumerate(series):
        pts = " ".join(f"{X(x):.1f},{Y(y):.1f}" for x, y in zip(xs, ys))
        svg.append(f'<polyline points="{pts}" fill="none" stroke="{color}" stroke-width="2.5"/>')
        ly = T + 20 + i * 22
        svg.append(f'<line x1="{L+pw-150}" y1="{ly}" x2="{L+pw-120}" y2="{ly}" stroke="{color}" stroke-width="3"/>')
        svg.append(f'<text x="{L+pw-112}" y="{ly+5}">{name}</text>')
    svg.append("</svg>")
    with open(out, "w") as f:
        f.write("\n".join(svg))


if __name__ == "__main__":
    main()
