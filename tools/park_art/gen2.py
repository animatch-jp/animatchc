"""どうぶつ公園の絵（12/1 作り直し。社長「動物公園のイラストは全然ダメ」）
上から見た、本物に近い公園。光は左上から、影は右下へ。
  python3 tools/park_art/gen2.py  →  assets/images/park.webp（1200×1500）
Playwright（Chromium）で SVG を描いて、Pillow で webp にする。
場所の位置（SPOTS）は lib/pages/animal_park.dart の _spots と同じにする。
"""
import math
import pathlib
import random

from playwright.sync_api import sync_playwright

W, H = 1200, 1500
R = random.Random(11)
ROOT = pathlib.Path(__file__).resolve().parents[2]

# 場所の中心（animal_park.dart の _spots と同じ）
SPOTS = {
    "areas": (600, 210),
    "photo": (215, 520),
    "yatai": (985, 520),
    "tent": (215, 930),
    "bench": (985, 930),
    "org": (240, 1290),
    "info": (965, 1300),
}

MAIN = [  # 太い道
    "M600 1540 C600 1420 600 1320 600 1200",
    "M600 1200 C420 1170 340 1060 345 900 C350 720 440 560 600 540 C760 560 850 720 855 900 C860 1060 780 1170 600 1200",
    "M600 540 C600 460 600 400 600 350",
]
BRANCH = [  # 細い道
    "M440 600 C360 580 300 560 260 545",
    "M760 600 C840 580 900 560 940 545",
    "M350 930 C310 930 290 930 270 930",
    "M850 930 C890 930 910 930 930 930",
    "M480 1160 C400 1210 340 1250 300 1270",
    "M720 1160 C800 1210 860 1250 905 1280",
]


def defs():
    return """<defs>
<filter id="grass" x="0" y="0" width="100%" height="100%">
 <feTurbulence type="fractalNoise" baseFrequency="2.1" numOctaves="2" seed="3" result="n"/>
 <feColorMatrix in="n" type="matrix" values="0 0 0 0 .22  0 0 0 0 .36  0 0 0 0 .13  0 0 0 -2.3 1.4" result="dots"/>
 <feTurbulence type="fractalNoise" baseFrequency=".006" numOctaves="3" seed="9" result="m"/>
 <feColorMatrix in="m" type="matrix" values="0 0 0 0 .52  0 0 0 0 .64  0 0 0 0 .27  0 0 0 -2.4 1.35" result="patch"/>
 <feMerge><feMergeNode in="SourceGraphic"/><feMergeNode in="patch"/><feMergeNode in="dots"/></feMerge>
</filter>
<filter id="gravel" x="-5%" y="-5%" width="110%" height="110%">
 <feTurbulence type="fractalNoise" baseFrequency=".85" numOctaves="3" seed="5" result="n"/>
 <feDiffuseLighting in="n" surfaceScale="1.3" lighting-color="#fff4dc" result="lit"><feDistantLight azimuth="225" elevation="55"/></feDiffuseLighting>
 <feComposite in="lit" in2="SourceGraphic" operator="in" result="tex"/>
 <feBlend in="SourceGraphic" in2="tex" mode="multiply"/>
</filter>
<filter id="ragged" x="-5%" y="-5%" width="110%" height="110%">
 <feTurbulence type="fractalNoise" baseFrequency=".3" numOctaves="2" seed="2" result="t"/>
 <feDisplacementMap in="SourceGraphic" in2="t" scale="10"/>
</filter>
<filter id="leafy" x="-30%" y="-30%" width="160%" height="160%">
 <feTurbulence type="fractalNoise" baseFrequency=".18" numOctaves="2" seed="4" result="t"/>
 <feDisplacementMap in="SourceGraphic" in2="t" scale="12"/>
</filter>
<filter id="water" x="0" y="0" width="100%" height="100%">
 <feTurbulence type="fractalNoise" baseFrequency=".02 .12" numOctaves="2" seed="8" result="n"/>
 <feColorMatrix in="n" type="matrix" values="0 0 0 0 1  0 0 0 0 1  0 0 0 0 1  0 0 0 -3 1.02" result="hl"/>
 <feComposite in="hl" in2="SourceGraphic" operator="in" result="hl2"/>
 <feMerge><feMergeNode in="SourceGraphic"/><feMergeNode in="hl2"/></feMerge>
</filter>
<filter id="wood" x="0" y="0" width="100%" height="100%">
 <feTurbulence type="fractalNoise" baseFrequency=".02 .5" numOctaves="2" seed="6" result="n"/>
 <feColorMatrix in="n" type="matrix" values="0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 -1.4 .9" result="g"/>
 <feComposite in="g" in2="SourceGraphic" operator="in" result="g2"/>
 <feMerge><feMergeNode in="SourceGraphic"/><feMergeNode in="g2"/></feMerge>
</filter>
<filter id="soft" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="9"/></filter>
<filter id="soft2" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="4"/></filter>
<filter id="glow" x="-100%" y="-100%" width="300%" height="300%"><feGaussianBlur stdDeviation="5"/></filter>
<radialGradient id="g1" cx=".38" cy=".33" r=".72"><stop offset="0" stop-color="#6b9a42"/><stop offset="1" stop-color="#2c4d1d"/></radialGradient>
<radialGradient id="g2" cx=".38" cy=".33" r=".72"><stop offset="0" stop-color="#8cb352"/><stop offset="1" stop-color="#4c772b"/></radialGradient>
<radialGradient id="g3" cx=".38" cy=".33" r=".72"><stop offset="0" stop-color="#5f8f4c"/><stop offset="1" stop-color="#284a2a"/></radialGradient>
<radialGradient id="a1" cx=".38" cy=".33" r=".72"><stop offset="0" stop-color="#d99a3a"/><stop offset="1" stop-color="#8f5a1d"/></radialGradient>
<radialGradient id="a2" cx=".38" cy=".33" r=".72"><stop offset="0" stop-color="#e8b75a"/><stop offset="1" stop-color="#b9772a"/></radialGradient>
<radialGradient id="pond" cx=".45" cy=".4" r=".65"><stop offset="0" stop-color="#5fa9c4"/><stop offset=".75" stop-color="#2f7898"/><stop offset="1" stop-color="#245f78"/></radialGradient>
<radialGradient id="peb" cx=".35" cy=".3" r=".8"><stop offset="0" stop-color="#f4ecdc"/><stop offset="1" stop-color="#9c8b70"/></radialGradient>
<linearGradient id="roofL" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#c4623e"/><stop offset="1" stop-color="#a84e30"/></linearGradient>
<linearGradient id="roofR" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#8a3d25"/><stop offset="1" stop-color="#7a341f"/></linearGradient>
<linearGradient id="metal" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#7d868c"/><stop offset="1" stop-color="#5a6268"/></linearGradient>
<linearGradient id="glass" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#cfe9f5"/><stop offset=".5" stop-color="#7fb6d1"/><stop offset="1" stop-color="#b9dcec"/></linearGradient>
<pattern id="stripe" width="22" height="22" patternUnits="userSpaceOnUse"><rect width="22" height="22" fill="#f6f1e7"/><rect width="11" height="22" fill="#d6423a"/></pattern>
<pattern id="paving" width="26" height="26" patternUnits="userSpaceOnUse"><rect width="26" height="26" fill="#ddd0b6"/><path d="M0 0H26V26" fill="none" stroke="#c4b393" stroke-width="1.4"/></pattern>
</defs>"""


def tree(x, y, r, tone):
    dark, mid, light = tone
    g = ['<g filter="url(#leafy)">',
         f'<ellipse cx="{x + r * .4:.0f}" cy="{y + r * .5:.0f}" rx="{r * 1.05:.0f}" ry="{r * .95:.0f}" fill="#16280c" opacity=".42" filter="url(#soft)"/>']
    for _ in range(8):
        a = R.random() * 6.28; d = R.random() * r * .45; rr = r * (.55 + R.random() * .3)
        g.append(f'<circle cx="{x + math.cos(a) * d:.0f}" cy="{y + math.sin(a) * d:.0f}" r="{rr:.0f}" fill="url(#{dark})"/>')
    for _ in range(6):
        a = R.random() * 6.28; d = R.random() * r * .35; rr = r * (.32 + R.random() * .2)
        g.append(f'<circle cx="{x - r * .15 + math.cos(a) * d:.0f}" cy="{y - r * .2 + math.sin(a) * d:.0f}" r="{rr:.0f}" fill="url(#{mid})" opacity=".9"/>')
    g.append(f'<circle cx="{x - r * .3:.0f}" cy="{y - r * .35:.0f}" r="{r * .3:.0f}" fill="{light}" opacity=".3" filter="url(#soft2)"/>')
    g.append('</g>')
    return "".join(g)


def shadow_rect(x, y, w, h, rx=6, off=14):
    return f'<rect x="{x + off}" y="{y + off}" width="{w}" height="{h}" rx="{rx}" fill="#1d2f12" opacity=".38" filter="url(#soft2)"/>'


def dog_run(cx, cy):
    w, h = 440, 250; x, y = cx - w / 2, cy - h / 2
    s = [f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="18" fill="#8fbd5f" filter="url(#grass)"/>']
    for _ in range(9):  # 走ってすり減ったところ
        px, py = R.uniform(x + 40, x + w - 40), R.uniform(y + 30, y + h - 30)
        s.append(f'<ellipse cx="{px:.0f}" cy="{py:.0f}" rx="{R.uniform(18, 40):.0f}" ry="{R.uniform(8, 16):.0f}" fill="#b9a073" opacity=".5" filter="url(#soft2)"/>')
    # トンネル・ハードル・水飲み
    s.append(f'<path d="M{x + 70} {y + 70} q60 -40 120 0" fill="none" stroke="#2f6fb5" stroke-width="22" stroke-linecap="round"/>'
             f'<path d="M{x + 70} {y + 70} q60 -40 120 0" fill="none" stroke="#5f9be0" stroke-width="10" stroke-linecap="round"/>')
    for i in range(3):
        bx = x + 270 + i * 50
        s.append(f'<rect x="{bx}" y="{y + 160}" width="8" height="54" fill="#e9e3d6"/><rect x="{bx - 4}" y="{y + 160}" width="16" height="8" fill="#d6423a"/><rect x="{bx - 4}" y="{y + 206}" width="16" height="8" fill="#d6423a"/>')
    s.append(f'<circle cx="{x + 60}" cy="{y + 200}" r="14" fill="#cfd6db"/><circle cx="{x + 60}" cy="{y + 200}" r="9" fill="#6fb0d6"/>')
    # さく（入口は下のまん中）
    gap0, gap1 = cx - 40, cx + 40
    s.append(f'<path d="M{gap0} {y + h} H{x + 18} Q{x} {y + h} {x} {y + h - 18} V{y + 18} Q{x} {y} {x + 18} {y} H{x + w - 18} Q{x + w} {y} {x + w} {y + 18} V{y + h - 18} Q{x + w} {y + h} {x + w - 18} {y + h} H{gap1}" '
             f'fill="none" stroke="#5b4a36" stroke-width="5" stroke-linejoin="round"/>')
    for t in range(0, 1400, 34):
        pass
    for px in range(int(x) + 20, int(x + w) - 10, 34):
        for py in (y, y + h):
            if py == y + h and gap0 - 6 < px < gap1 + 6:
                continue
            s.append(f'<rect x="{px - 4}" y="{py - 4}" width="8" height="8" fill="#3e3124"/>')
    for py in range(int(y) + 20, int(y + h) - 10, 34):
        for px in (x, x + w):
            s.append(f'<rect x="{px - 4}" y="{py - 4}" width="8" height="8" fill="#3e3124"/>')
    return "".join(s)


def studio(cx, cy):
    w, h = 250, 170; x, y = cx - w / 2, cy - h / 2 - 20
    s = [shadow_rect(x, y, w, h, 8, 18),
         f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="6" fill="url(#metal)"/>']
    for i in range(1, 12):
        s.append(f'<path d="M{x + i * w / 12:.0f} {y + 4} V{y + h - 4}" stroke="#4a5257" stroke-width="2" opacity=".5"/>')
    s.append(f'<rect x="{x + 40}" y="{y + 40}" width="{w - 80}" height="70" rx="4" fill="url(#glass)" stroke="#e8eef1" stroke-width="4"/>')
    s.append(f'<path d="M{x + 40} {y + 75} H{x + w - 40}" stroke="#e8eef1" stroke-width="3"/>')
    # 入口の前のウッドデッキ（写真をとる場所）
    s.append(f'<rect x="{cx - 70}" y="{y + h}" width="140" height="56" fill="#b98a5a" filter="url(#wood)"/>')
    for i in range(1, 7):
        s.append(f'<path d="M{cx - 70} {y + h + i * 8}" />')
    s.append(f'<path d="M{cx - 70} {y + h + 14} H{cx + 70} M{cx - 70} {y + h + 28} H{cx + 70} M{cx - 70} {y + h + 42} H{cx + 70}" stroke="#8a6440" stroke-width="1.5" opacity=".7"/>')
    return "".join(s)


def stalls(cx, cy):
    s = []
    # ちょうちんのひも
    s.append(f'<path d="M{cx - 190} {cy - 90} Q{cx} {cy - 50} {cx + 190} {cy - 90}" fill="none" stroke="#3b2d22" stroke-width="2"/>')
    for i in range(9):
        t = i / 8; px = cx - 190 + 380 * t; py = cy - 90 + 40 * 4 * t * (1 - t)
        s.append(f'<circle cx="{px:.0f}" cy="{py:.0f}" r="14" fill="#ffb347" opacity=".45" filter="url(#glow)"/><circle cx="{px:.0f}" cy="{py:.0f}" r="8" fill="#e0453a"/>')
    for i, dx in enumerate((-125, 0, 125)):
        x, y = cx + dx - 52, cy - 40
        s.append(shadow_rect(x, y, 104, 86, 4, 12))
        s.append(f'<rect x="{x}" y="{y}" width="104" height="86" rx="4" fill="url(#stripe)"/>')
        s.append(f'<rect x="{x}" y="{y + 72}" width="104" height="14" fill="#f6f1e7" opacity=".8"/>')
        s.append(f'<path d="M{x} {y + 86} ' + " ".join(f'q6.5 8 13 0' for _ in range(8)) + '" fill="#d6423a"/>')
    # テーブルといす
    for tx, ty in ((cx - 120, cy + 90), (cx + 10, cy + 105), (cx + 130, cy + 88)):
        s.append(f'<circle cx="{tx + 8}" cy="{ty + 8}" r="22" fill="#1d2f12" opacity=".3" filter="url(#soft2)"/><circle cx="{tx}" cy="{ty}" r="22" fill="#c9a06a" filter="url(#wood)"/>')
        for a in range(0, 360, 90):
            r = math.radians(a + 45)
            s.append(f'<circle cx="{tx + math.cos(r) * 34:.0f}" cy="{ty + math.sin(r) * 34:.0f}" r="8" fill="#6d4c33"/>')
    return "".join(s)


def tent(cx, cy):
    r = 104
    s = [f'<circle cx="{cx + 16}" cy="{cy + 18}" r="{r}" fill="#1d2f12" opacity=".4" filter="url(#soft2)"/>']
    n = 12
    for i in range(n):
        a0 = 2 * math.pi * i / n; a1 = 2 * math.pi * (i + 1) / n
        c = "#3f86d6" if i % 2 == 0 else "#f3f1ea"
        lite = .12 * math.cos(a0 - math.radians(225))
        s.append(f'<path d="M{cx} {cy} L{cx + r * math.cos(a0):.1f} {cy + r * math.sin(a0):.1f} A{r} {r} 0 0 1 {cx + r * math.cos(a1):.1f} {cy + r * math.sin(a1):.1f} Z" fill="{c}"/>')
        s.append(f'<path d="M{cx} {cy} L{cx + r * math.cos(a0):.1f} {cy + r * math.sin(a0):.1f} A{r} {r} 0 0 1 {cx + r * math.cos(a1):.1f} {cy + r * math.sin(a1):.1f} Z" fill="{"#fff" if lite > 0 else "#000"}" opacity="{abs(lite):.2f}"/>')
    s.append(f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="none" stroke="#2a5f9e" stroke-width="3"/>')
    s.append(f'<circle cx="{cx}" cy="{cy}" r="10" fill="#e9c46a" stroke="#8a6d2a" stroke-width="2"/>')
    # 入口の前の小さなマット
    s.append(f'<rect x="{cx - 28}" y="{cy + r - 4}" width="56" height="26" rx="4" fill="#c46b4c"/>')
    return "".join(s)


def plaza(cx, cy):
    r = 128
    s = [f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="url(#paving)" filter="url(#gravel)"/>',
         f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="none" stroke="#b7a684" stroke-width="6"/>',
         f'<circle cx="{cx}" cy="{cy}" r="{r - 40}" fill="none" stroke="#c8b897" stroke-width="3"/>',
         f'<circle cx="{cx}" cy="{cy}" r="34" fill="#cfc6b4" stroke="#a89d86" stroke-width="5"/>',
         f'<circle cx="{cx}" cy="{cy}" r="26" fill="url(#pond)" filter="url(#water)"/>',
         f'<circle cx="{cx}" cy="{cy}" r="6" fill="#e9f6fb"/>']
    for a in (0, 90, 180, 270):  # ベンチ
        rad = math.radians(a + 45)
        bx, by = cx + math.cos(rad) * (r - 18), cy + math.sin(rad) * (r - 18)
        s.append(f'<g transform="translate({bx:.0f} {by:.0f}) rotate({a + 135})">'
                 f'<rect x="-34" y="-9" width="68" height="18" rx="3" fill="#1d2f12" opacity=".35" transform="translate(6 6)" filter="url(#soft2)"/>'
                 f'<rect x="-34" y="-9" width="68" height="18" rx="3" fill="#a8743f" filter="url(#wood)"/>'
                 f'<path d="M-34 -3 H34 M-34 3 H34" stroke="#7a5230" stroke-width="1.4"/></g>')
    for a in (0, 120, 240):  # 街灯
        rad = math.radians(a + 90)
        lx, ly = cx + math.cos(rad) * (r + 18), cy + math.sin(rad) * (r + 18)
        s.append(f'<circle cx="{lx:.0f}" cy="{ly:.0f}" r="16" fill="#ffe9a8" opacity=".35" filter="url(#glow)"/><circle cx="{lx:.0f}" cy="{ly:.0f}" r="6" fill="#2d3236"/>')
    return "".join(s)


def house(cx, cy):
    w, h = 230, 160; x, y = cx - w / 2, cy - h / 2 - 20
    s = [shadow_rect(x, y, w, h, 4, 20),
         f'<rect x="{x}" y="{y}" width="{w / 2}" height="{h}" fill="url(#roofL)"/>',
         f'<rect x="{x + w / 2}" y="{y}" width="{w / 2}" height="{h}" fill="url(#roofR)"/>']
    for i in range(1, 9):
        s.append(f'<path d="M{x} {y + i * h / 9:.0f} H{x + w}" stroke="#5f2816" stroke-width="1.4" opacity=".45"/>')
    s.append(f'<path d="M{cx} {y} V{y + h}" stroke="#f0d7c4" stroke-width="5"/>')
    s.append(f'<rect x="{x + 40}" y="{y + 26}" width="26" height="30" fill="#7b7470"/><rect x="{x + 40}" y="{y + 26}" width="26" height="6" fill="#5a5450"/>')
    # 庭（さく・花・犬小屋）
    gy = y + h
    s.append(f'<rect x="{x + 10}" y="{gy}" width="{w - 20}" height="70" fill="#9cc46a" filter="url(#grass)"/>')
    s.append(f'<path d="M{x + 10} {gy} V{gy + 70} H{cx - 26} M{cx + 26} {gy + 70} H{x + w - 10} V{gy}" fill="none" stroke="#f2efe6" stroke-width="5"/>')
    for i in range(14):
        px = x + 24 + i * 13
        s.append(f'<circle cx="{px}" cy="{gy + 12 + (i % 2) * 6}" r="5" fill="{R.choice(["#f2d45c", "#e9a2b8", "#f4f1e6", "#e8784a"])}"/>')
    s.append(f'<rect x="{x + w - 70}" y="{gy + 24}" width="40" height="34" fill="#1d2f12" opacity=".3" transform="translate(5 5)"/>'
             f'<rect x="{x + w - 70}" y="{gy + 24}" width="20" height="34" fill="#4f7fb8"/><rect x="{x + w - 50}" y="{gy + 24}" width="20" height="34" fill="#3d6a9e"/>')
    return "".join(s)


def kiosk(cx, cy):
    r = 70
    pts = " ".join(f"{cx + r * math.cos(math.radians(60 * i + 30)):.0f},{cy + r * math.sin(math.radians(60 * i + 30)):.0f}" for i in range(6))
    pts2 = " ".join(f"{cx + 16 + r * math.cos(math.radians(60 * i + 30)):.0f},{cy + 18 + r * math.sin(math.radians(60 * i + 30)):.0f}" for i in range(6))
    s = [f'<polygon points="{pts2}" fill="#1d2f12" opacity=".38" filter="url(#soft2)"/>',
         f'<polygon points="{pts}" fill="#3f7a55"/>']
    for i in range(6):
        a = math.radians(60 * i + 30)
        s.append(f'<path d="M{cx} {cy} L{cx + r * math.cos(a):.0f} {cy + r * math.sin(a):.0f}" stroke="#2c5a3d" stroke-width="3"/>')
    s.append(f'<polygon points="{pts}" fill="none" stroke="#e9e3d6" stroke-width="4"/>')
    s.append(f'<circle cx="{cx}" cy="{cy}" r="10" fill="#e9c46a"/>')
    # 案内板と旗
    s.append(f'<rect x="{cx - 120}" y="{cy + 30}" width="54" height="34" rx="3" fill="#7a5230"/><rect x="{cx - 116}" y="{cy + 34}" width="46" height="26" fill="#f6f1e7"/>'
             f'<path d="M{cx - 110} {cy + 42} h34 M{cx - 110} {cy + 50} h24" stroke="#5b4a36" stroke-width="2"/>')
    s.append(f'<circle cx="{cx + 92}" cy="{cy - 50}" r="5" fill="#2d3236"/><path d="M{cx + 92} {cy - 50} l38 -6 l-6 14 l8 10 l-40 -2z" fill="#e8845a"/>')
    return "".join(s)


def pond():
    cx, cy = 600, 870
    s = [f'<ellipse cx="{cx}" cy="{cy}" rx="190" ry="140" fill="#8b9a7b" filter="url(#ragged)"/>',
         f'<ellipse cx="{cx}" cy="{cy}" rx="176" ry="126" fill="url(#pond)" filter="url(#water)"/>',
         f'<ellipse cx="{cx - 40}" cy="{cy - 50}" rx="90" ry="34" fill="#ffffff" opacity=".12" filter="url(#soft2)"/>']
    for _ in range(36):  # ふちの石
        a = R.random() * 6.28
        px, py = cx + math.cos(a) * 186, cy + math.sin(a) * 136
        r = R.uniform(6, 13)
        s.append(f'<ellipse cx="{px:.0f}" cy="{py:.0f}" rx="{r:.0f}" ry="{r * .75:.0f}" fill="url(#peb)"/>')
    for px, py, r in ((cx + 70, cy + 40, 16), (cx + 95, cy + 25, 11), (cx - 110, cy + 30, 14), (cx - 90, cy + 55, 10)):
        s.append(f'<path d="M{px} {py} m{r} 0 a{r} {r} 0 1 1 -2 -5 L{px} {py} z" fill="#4f8a3a"/>')
    s.append(f'<circle cx="{cx + 75}" cy="{cy + 34}" r="4" fill="#f4b6c8"/>')
    return "".join(s)


def gate():
    return ('<rect x="520" y="1440" width="26" height="26" fill="#1d2f12" opacity=".3" transform="translate(6 6)"/>'
            '<rect x="654" y="1440" width="26" height="26" fill="#1d2f12" opacity=".3" transform="translate(6 6)"/>'
            '<rect x="520" y="1440" width="26" height="26" fill="#b5a68a" stroke="#8c7f66" stroke-width="3"/>'
            '<rect x="654" y="1440" width="26" height="26" fill="#b5a68a" stroke="#8c7f66" stroke-width="3"/>'
            '<path d="M533 1453 Q600 1420 667 1453" fill="none" stroke="#6d5a44" stroke-width="8" stroke-linecap="round"/>')


def build(pts):
    def near(x, y, r):
        return any((x - a) ** 2 + (y - b) ** 2 < r * r for a, b in pts[::3])

    def near_spot(x, y, r):
        return any((x - a) ** 2 + (y - b) ** 2 < r * r for a, b in SPOTS.values()) or (x - 600) ** 2 / 230 ** 2 + (y - 870) ** 2 / 180 ** 2 < 1

    s = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">', defs(),
         f'<rect width="{W}" height="{H}" fill="#7fa653" filter="url(#grass)"/>']
    for i in range(-8, 26):  # 芝刈りのすじ
        x = i * 120
        s.append(f'<path d="M{x} 0 L{x + 60} 0 L{x + 60 - 700} {H} L{x - 700} {H} Z" fill="#ffffff" opacity=".028"/>')
    allp = MAIN + BRANCH
    for d, wdt in [(d, 78) for d in MAIN] + [(d, 56) for d in BRANCH]:
        s.append(f'<path d="{d}" fill="none" stroke="#3d5a26" stroke-opacity=".3" stroke-width="{wdt + 12}" stroke-linecap="round" filter="url(#soft)"/>')
    s.append('<g filter="url(#ragged)">')
    for d, wdt in [(d, 78) for d in MAIN] + [(d, 56) for d in BRANCH]:
        s.append(f'<path d="{d}" fill="none" stroke="#a88f68" stroke-width="{wdt}" stroke-linecap="round"/>')
    for d, wdt in [(d, 72) for d in MAIN] + [(d, 50) for d in BRANCH]:
        s.append(f'<path d="{d}" fill="none" stroke="#dcc79f" stroke-width="{wdt}" stroke-linecap="round" filter="url(#gravel)"/>')
    s.append('</g>')
    for i in range(0, len(pts), 2):
        if R.random() < .5:
            x, y = pts[i]; a = R.random() * 6.28; d = R.random() * 26
            px, py = x + math.cos(a) * d, y + math.sin(a) * d; r = .9 + R.random() * 2
            s.append(f'<ellipse cx="{px:.1f}" cy="{py:.1f}" rx="{r:.1f}" ry="{r * .75:.1f}" fill="url(#peb)"/>')
    # 草むら・花
    for _ in range(700):
        x, y = R.random() * W, R.random() * H
        if near(x, y, 44) or near_spot(x, y, 150): continue
        c = R.choice(["#5f8a3b", "#6b9744", "#8fb560"])
        s.append(f'<path d="M{x:.0f} {y:.0f}l-1.8 -7M{x:.0f} {y:.0f}l1.2 -8M{x:.0f} {y:.0f}l3.5 -6" stroke="{c}" stroke-width="1.3" stroke-linecap="round"/>')
    for _ in range(70):
        x, y = R.random() * W, R.random() * H
        if near(x, y, 46) or near_spot(x, y, 160): continue
        c = R.choice(["#f4f1e6", "#f2d45c", "#e9a2b8"])
        for _k in range(R.randint(3, 6)):
            s.append(f'<circle cx="{x + R.uniform(-7, 7):.1f}" cy="{y + R.uniform(-7, 7):.1f}" r="2.2" fill="{c}"/>')
    # 入口の花だん
    for fx in (470, 730):
        s.append(f'<ellipse cx="{fx}" cy="1395" rx="70" ry="34" fill="#6b4a2f"/>')
        for _k in range(60):
            s.append(f'<circle cx="{fx + R.uniform(-60, 60):.0f}" cy="{1395 + R.uniform(-26, 26):.0f}" r="{R.uniform(3, 5):.1f}" fill="{R.choice(["#e8784a", "#f2d45c", "#e9a2b8", "#f4f1e6", "#c94f6d"])}"/>')
    s.append(pond())
    s.append(dog_run(*SPOTS["areas"]))
    s.append(studio(*SPOTS["photo"]))
    s.append(stalls(*SPOTS["yatai"]))
    s.append(tent(*SPOTS["tent"]))
    s.append(plaza(*SPOTS["bench"]))
    s.append(house(*SPOTS["org"]))
    s.append(kiosk(*SPOTS["info"]))
    s.append(gate())
    # 木（道・場所にかからないところ）
    tones = [("g1", "g2", "#c8e08a"), ("g3", "g2", "#c8e08a"), ("g1", "g2", "#c8e08a"), ("a1", "a2", "#ffe2a0")]
    placed = []
    for _ in range(3000):
        if len(placed) >= 38: break
        x, y, r = R.uniform(-20, W + 20), R.uniform(-10, H - 60), R.uniform(34, 58)
        if near(x, y, r + 40) or near_spot(x, y, r + 175): continue
        if any((x - a) ** 2 + (y - b) ** 2 < (r + c) ** 2 * .75 for a, b, c in placed): continue
        placed.append((x, y, r))
    for x, y, r in sorted(placed, key=lambda t: t[1]):
        s.append(tree(x, y, r, R.choice(tones)))
    s.append('</svg>')
    return "".join(s)


if __name__ == "__main__":
    out = ROOT / "assets" / "images" / "park.webp"
    with sync_playwright() as pw:
        b = pw.chromium.launch(args=["--enable-unsafe-swiftshader"])
        pg = b.new_page(viewport={"width": W, "height": H}, device_scale_factor=1)
        pg.set_content("<html><body style='margin:0'></body></html>")
        pts = pg.evaluate("""(ds)=>{const out=[];const s=document.createElementNS('http://www.w3.org/2000/svg','svg');document.body.appendChild(s);
          for(const d of ds){const p=document.createElementNS('http://www.w3.org/2000/svg','path');p.setAttribute('d',d);s.appendChild(p);
          const L=p.getTotalLength();for(let i=0;i<=L;i+=4){const q=p.getPointAtLength(i);out.push([q.x,q.y])}}return out}""", MAIN + BRANCH)
        svg = build(pts)
        pg.set_content(f"<html><body style='margin:0'>{svg}</body></html>")
        pg.wait_for_timeout(800)
        png = pathlib.Path("/tmp/park_big.png")
        pg.screenshot(path=str(png), clip={"x": 0, "y": 0, "width": W, "height": H})
        b.close()
    from PIL import Image
    Image.open(png).convert("RGB").save(out, "WEBP", quality=86, method=6)
    print("ok", out, out.stat().st_size)
