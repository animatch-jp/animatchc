# 木と植えこみの絵を作る（いろんな形を少しずつ変えて）
import random, math

def grad(id, c0, c1, c2):
    return (f'<radialGradient id="{id}" cx=".32" cy=".28" r=".8">'
            f'<stop offset="0" stop-color="{c0}"/><stop offset=".55" stop-color="{c1}"/><stop offset="1" stop-color="{c2}"/></radialGradient>')

PAL = {
    'g1': ('#a6dc84', '#64b453', '#3b8139', '#2f6a2f'),
    'g2': ('#b9e28a', '#7cbf4f', '#4b8f35', '#3a7329'),
    'g3': ('#93d18a', '#4fa45c', '#2f7a43', '#245f35'),
    'p':  ('#fff0f5', '#f8bdd0', '#e98fae', '#c9718f'),
    'y':  ('#fff1a6', '#f7cf45', '#e0a51f', '#b98317'),
    'o':  ('#ffd59a', '#f3a249', '#d9782b', '#b05e1f'),
}

def clump(cx, cy, r, gid, dark, rnd):
    # ふちが少しでこぼこした葉のかたまり
    n = 18
    pts = []
    for i in range(n):
        a = i / n * 2 * math.pi
        rr = r * (1 + 0.06 * math.sin(a * 3 + rnd) + 0.08 * abs(math.sin(a * 4.5 + rnd * 2)))
        pts.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr * 0.92))
    # 点のあいだをなめらかにつなぐ
    mids = [((pts[i][0]+pts[(i+1)%n][0])/2, (pts[i][1]+pts[(i+1)%n][1])/2) for i in range(n)]
    d = f'M{mids[-1][0]:.1f},{mids[-1][1]:.1f}' + ''.join(f' Q{pts[i][0]:.1f},{pts[i][1]:.1f} {mids[i][0]:.1f},{mids[i][1]:.1f}' for i in range(n)) + 'Z'
    out = f'<path d="{d}" fill="url(#{gid})" stroke="{dark}" stroke-opacity=".35" stroke-width="1.2" stroke-linejoin="round"/>'
    # 下のほうのかげの小さな葉
    for k in range(3):
        a = math.pi * (0.25 + 0.25 * k)
        x, y = cx + math.cos(a) * r * 0.55, cy + math.sin(a) * r * 0.55
        out += f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r*0.28:.1f}" fill="{dark}" opacity=".16"/>'
    # 上の光
    out += f'<ellipse cx="{cx - r*0.3:.1f}" cy="{cy - r*0.38:.1f}" rx="{r*0.32:.1f}" ry="{r*0.18:.1f}" fill="#fff" opacity=".28" transform="rotate(-25 {cx - r*0.3:.1f} {cy - r*0.38:.1f})"/>'
    return out

def broadleaf(name, pal, seed, W=140, H=170, flowers=None):
    rnd = random.Random(seed)
    c0, c1, c2, dark = PAL[pal]
    gid = f'g_{name}'
    cx = W / 2
    base = H - 14
    s = [f'<svg xmlns="http://www.w3.org/2000/svg" class="s" id="{name}" viewBox="0 0 {W} {H}" width="{W}" height="{H}"><defs>{grad(gid, c0, c1, c2)}'
         '<linearGradient id="tr" x1="0" x2="1"><stop offset="0" stop-color="#8d6140"/><stop offset="1" stop-color="#5f3d24"/></linearGradient>'
         '<radialGradient id="sh" cx=".5" cy=".5" r=".5"><stop offset="0" stop-color="#1e3a12" stop-opacity=".36"/><stop offset="1" stop-color="#1e3a12" stop-opacity="0"/></radialGradient></defs>']
    s.append(f'<ellipse cx="{cx+8}" cy="{base}" rx="{W*0.4}" ry="{W*0.09}" fill="url(#sh)"/>')
    # みき
    s.append(f'<path d="M{cx-7},{base} Q{cx-4},{base-22} {cx-5},{base-46} L{cx+5},{base-46} Q{cx+4},{base-22} {cx+8},{base} Q{cx},{base+4} {cx-7},{base}Z" fill="url(#tr)"/>')
    s.append(f'<path d="M{cx-2},{base-38} Q{cx-12},{base-48} {cx-20},{base-58} M{cx+2},{base-42} Q{cx+12},{base-52} {cx+18},{base-62}" stroke="#6b4528" stroke-width="4" fill="none" stroke-linecap="round"/>')
    # 葉のかたまり（奥から）
    cl = []
    top = base - 104
    for i in range(9):
        a = rnd.uniform(0, 2 * math.pi)
        rr = rnd.uniform(0, 26)
        x = cx + math.cos(a) * rr * 1.25
        y = top + 14 + math.sin(a) * rr * 0.9 + (i % 3) * 6
        r = rnd.uniform(22, 30)
        cl.append((y, x, r))
    cl += [(top + 50, cx - 32, 25), (top + 52, cx + 32, 25), (top + 56, cx, 26), (top + 6, cx, 30)]
    cl.sort()
    for y, x, r in cl:
        s.append(clump(x, y, r, gid, dark, rnd.uniform(0, 6)))
    if flowers:
        for _ in range(26):
            a = rnd.uniform(0, 2 * math.pi); rr = rnd.uniform(0, 44)
            x = cx + math.cos(a) * rr * 1.1; y = top + 20 + math.sin(a) * rr * 0.75
            s.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{rnd.uniform(1.6,2.8):.1f}" fill="{flowers}" opacity=".9"/>')
    s.append('</svg>')
    return ''.join(s)

def conifer(name, seed, W=100, H=180, snow=False):
    rnd = random.Random(seed)
    cx = W / 2; base = H - 12
    s = [f'<svg xmlns="http://www.w3.org/2000/svg" class="s" id="{name}" viewBox="0 0 {W} {H}" width="{W}" height="{H}"><defs>'
         '<radialGradient id="sh" cx=".5" cy=".5" r=".5"><stop offset="0" stop-color="#1e3a12" stop-opacity=".36"/><stop offset="1" stop-color="#1e3a12" stop-opacity="0"/></radialGradient>'
         f'<linearGradient id="cf{seed}" x1="0" x2="1"><stop offset="0" stop-color="#5aa565"/><stop offset=".5" stop-color="#3e8a4d"/><stop offset="1" stop-color="#2b6a3a"/></linearGradient></defs>']
    s.append(f'<ellipse cx="{cx+6}" cy="{base}" rx="{W*0.38}" ry="{W*0.09}" fill="url(#sh)"/>')
    s.append(f'<rect x="{cx-4}" y="{base-26}" width="8" height="26" fill="#6b4528"/>')
    tiers = 5
    for i in range(tiers):
        t = i / (tiers - 1)
        y0 = base - 150 + i * 26
        w = 14 + t * 32
        h = 46
        # ふちがぎざぎざの三角
        pts = [(cx, y0)]
        steps = 8
        for k in range(steps + 1):
            x = cx + w - (2 * w) * k / steps
            y = y0 + h + (9 if k % 2 else -2)
            pts.append((x, y))
        d = 'M' + ' '.join(f'{x:.1f},{y:.1f}' for x, y in pts) + 'Z'
        s.append(f'<path d="{d}" fill="url(#cf{seed})" stroke="#24563a" stroke-opacity=".4" stroke-width="1"/>')
        s.append(f'<path d="M{cx},{y0} L{cx-w*0.7:.1f},{y0+h-2} L{cx-w*0.35:.1f},{y0+h-4}Z" fill="#fff" opacity=".12"/>')
        if snow:
            s.append(f'<path d="M{cx},{y0} L{cx-w*0.45:.1f},{y0+h*0.45:.1f} Q{cx},{y0+h*0.3:.1f} {cx+w*0.45:.1f},{y0+h*0.45:.1f}Z" fill="#fff" opacity=".95"/>')
    s.append('</svg>')
    return ''.join(s)

def bush(name, pal, seed, flowers=None, W=90, H=60):
    rnd = random.Random(seed)
    c0, c1, c2, dark = PAL[pal]
    gid = f'g_{name}'
    s = [f'<svg xmlns="http://www.w3.org/2000/svg" class="s" id="{name}" viewBox="0 0 {W} {H}" width="{W}" height="{H}"><defs>{grad(gid, c0, c1, c2)}'
         '<radialGradient id="sh" cx=".5" cy=".5" r=".5"><stop offset="0" stop-color="#1e3a12" stop-opacity=".34"/><stop offset="1" stop-color="#1e3a12" stop-opacity="0"/></radialGradient></defs>']
    s.append(f'<ellipse cx="{W/2+4}" cy="{H-8}" rx="{W*0.44}" ry="8" fill="url(#sh)"/>')
    for x, y, r in sorted([(W*0.3, H-24, 16), (W*0.7, H-24, 16), (W*0.5, H-30, 19), (W*0.4, H-20, 14), (W*0.62, H-19, 14)], key=lambda t: t[1]):
        s.append(clump(x, y, r, gid, dark, rnd.uniform(0, 6)))
    if flowers:
        for _ in range(14):
            s.append(f'<circle cx="{rnd.uniform(W*0.18,W*0.82):.1f}" cy="{rnd.uniform(H-44,H-14):.1f}" r="{rnd.uniform(1.8,2.8):.1f}" fill="{flowers}"/>')
    s.append('</svg>')
    return ''.join(s)

items = [
    broadleaf('tG1', 'g1', 1), broadleaf('tG2', 'g2', 2), broadleaf('tG3', 'g3', 3), broadleaf('tG4', 'g1', 4),
    broadleaf('tP1', 'p', 5, flowers='#ffffff'), broadleaf('tP2', 'p', 6, flowers='#ffe3ec'),
    broadleaf('tY1', 'y', 7), broadleaf('tO1', 'o', 8),
    conifer('tC1', 9), conifer('tC2', 10, W=90, H=160),
    bush('b1', 'g2', 11), bush('b2', 'g3', 12, flowers='#ff8fb0'), bush('b3', 'g1', 13, flowers='#ffffff'), bush('b4', 'g2', 14, flowers='#ffd23f'),
]
html = '<!DOCTYPE html><html><head><meta charset="utf-8"><style>body{margin:0;background:transparent}.s{display:inline-block;margin:8px}</style></head><body>' + ''.join(items) + '</body></html>'
open('trees.html', 'w').write(html)
print(len(items))
