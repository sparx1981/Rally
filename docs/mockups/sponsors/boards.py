import random, math
random.seed(7)

PAPER = """
<filter id="grain" x="0" y="0" width="100%" height="100%"><feTurbulence type="fractalNoise" baseFrequency="0.9" numOctaves="2" seed="3"/><feColorMatrix values="0 0 0 0 0.3  0 0 0 0 0.25  0 0 0 0 0.18  0 0 0 0.16 0"/></filter>
"""

GAME = False

def frame(w, h, inner, accent="#c8553d", tab="RALLY PARTNER"):
    if GAME:
        return frame_game(w, h, inner, accent, tab)
    # Paper-card board: cream border, dark cut edge, soft grain, a small partner tab hanging off the top-left.
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">
<defs>{PAPER}
<clipPath id="c{w}{h}"><rect x="30" y="30" width="{w-60}" height="{h-60}" rx="26"/></clipPath></defs>
<rect x="6" y="14" width="{w-12}" height="{h-14}" rx="40" fill="#000" opacity=".28"/>
<rect x="2" y="2" width="{w-4}" height="{h-8}" rx="38" fill="#efe3c8" stroke="#3a2a1c" stroke-width="4"/>
<rect x="2" y="2" width="{w-4}" height="{h-8}" rx="38" filter="url(#grain)"/>
<g clip-path="url(#c{w}{h})">{inner}</g>
<rect x="30" y="30" width="{w-60}" height="{h-60}" rx="26" fill="none" stroke="#3a2a1c" stroke-width="3" opacity=".7"/>
<g transform="translate(70,{h-66})"><rect width="{len(tab)*15+34}" height="40" rx="10" fill="{accent}" stroke="#3a2a1c" stroke-width="3"/><text x="{(len(tab)*15+34)/2}" y="27" text-anchor="middle" font-family="Inter" font-weight="800" font-size="19" letter-spacing="3" fill="#efe3c8">{tab}</text></g>
</svg>'''

import base64, os
_BADGE = base64.b64encode(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "google-play-badge.png"), "rb").read()).decode()

def badge(x, y, width=400):
    # Official Google Play badge artwork, unmodified (478x142 source), scaled uniformly.
    h = width * 142 / 478
    return f'<image x="{x}" y="{y}" width="{width}" height="{h:.1f}" href="data:image/png;base64,{_BADGE}"/>'

def frame_game(w, h, inner, accent, tab):
    # Full-bleed artwork for the in-game board face: rounded corners, thin dark rule, partner tab.
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">
<defs><clipPath id="g{w}{h}"><rect width="{w}" height="{h}" rx="34"/></clipPath></defs>
<g clip-path="url(#g{w}{h})">{inner}</g>
<rect x="3" y="3" width="{w-6}" height="{h-6}" rx="32" fill="none" stroke="#3a2a1c" stroke-width="6" opacity=".8"/>
<g transform="translate(60,{h-62})"><rect width="{len(tab)*15+34}" height="40" rx="10" fill="{accent}" stroke="#3a2a1c" stroke-width="3"/><text x="{(len(tab)*15+34)/2}" y="27" text-anchor="middle" font-family="Inter" font-weight="800" font-size="19" letter-spacing="3" fill="#efe3c8">{tab}</text></g>
</svg>'''

def gplay(x, y, s=1.0, dark=True):
    # A simple "Available on Google Play" lozenge (stand-in for the official badge artwork).
    return f'''<g transform="translate({x},{y}) scale({s})"><rect width="330" height="92" rx="16" fill="#000" stroke="#a6a6a6" stroke-width="3"/>
<path d="M34 20 L34 72 L64 46 Z" fill="#00d2ff"/><path d="M34 20 L64 46 L78 32 Z" fill="#00f076"/><path d="M34 72 L64 46 L78 60 Z" fill="#ff3a44"/><path d="M64 46 L78 32 L92 46 L78 60 Z" fill="#ffd400"/>
<text x="112" y="36" font-family="Inter" font-weight="600" font-size="17" letter-spacing="2" fill="#fff">AVAILABLE ON</text>
<text x="110" y="70" font-family="Inter" font-weight="700" font-size="35" fill="#fff">Google Play</text></g>'''

# ---------------- RepoShelf ----------------
def shelf_art(w, h, tall):
    g = ['<rect x="0" y="0" width="%d" height="%d" fill="#0b0b0d"/>' % (w, h)]
    g.append('<rect x="0" y="0" width="%d" height="%d" fill="url(#rs)"/>' % (w, h))
    # grid of faint lines
    for i in range(0, w, 60):
        g.append(f'<line x1="{i}" y1="0" x2="{i}" y2="{h}" stroke="#16171a" stroke-width="2"/>')
    for j in range(0, h, 60):
        g.append(f'<line x1="0" y1="{j}" x2="{w}" y2="{j}" stroke="#16171a" stroke-width="2"/>')
    return g

def reposhelf(w, h, tall):
    cx = w * (0.52 if tall else 0.50)
    parts = shelf_art(w, h, tall)
    # shelf with repo cards standing on it (right side)
    sx0 = w * (0.62 if tall else 0.78); sy = h * (0.80 if tall else 0.80)
    parts.append(f'<rect x="{sx0-30}" y="{sy}" width="{w-sx0+30}" height="16" rx="6" fill="#d6fb79"/>')
    cards = [(0.0, 150 if tall else 90, "#202126"), (0.12, 200 if tall else 120, "#2b2c32"), (0.24, 130 if tall else 80, "#d6fb79"), (0.36, 220 if tall else 130, "#202126"), (0.48, 170 if tall else 100, "#3a3b43")]
    span = w - sx0 - 90
    for fx, ch, col in cards:
        x = sx0 + fx * span * 1.9
        cw = 80 if tall else 64
        if x + cw > w - 60: continue
        parts.append(f'<rect x="{x}" y="{sy-ch}" width="{cw}" height="{ch}" rx="10" fill="{col}" stroke="#3a3b43" stroke-width="2"/>')
        parts.append(f'<rect x="{x+12}" y="{sy-ch+14}" width="{cw-24}" height="8" rx="4" fill="{"#0b0b0d" if col=="#d6fb79" else "#d6fb79"}" opacity=".9"/>')
        parts.append(f'<rect x="{x+12}" y="{sy-ch+32}" width="{(cw-24)*0.6}" height="6" rx="3" fill="{"#0b0b0d" if col=="#d6fb79" else "#a2a2ab"}" opacity=".7"/>')
        for k in range(2):
            parts.append(f'<circle cx="{x+18+k*16}" cy="{sy-14}" r="5" fill="{"#0b0b0d" if col=="#d6fb79" else "#a2a2ab"}" opacity=".6"/>')
    # brand
    fs = 150 if tall else 118
    bx = 90; by = h * (0.40 if tall else 0.54)
    parts.append(f'<rect x="{bx}" y="{by-fs*0.80}" width="{fs*0.95}" height="{fs*0.95}" rx="{fs*0.22}" fill="#d6fb79"/>')
    parts.append(f'<text x="{bx+fs*0.475}" y="{by-fs*0.80+fs*0.70}" text-anchor="middle" font-family="Inter" font-weight="800" font-size="{fs*0.72}" letter-spacing="-4" fill="#111113">r.</text>')
    parts.append(f'<text x="{bx+fs*1.1}" y="{by}" font-family="Inter" font-weight="800" font-size="{fs}" letter-spacing="-6" fill="#f4f4f5">RepoShelf<tspan fill="#d6fb79">.</tspan></text>')
    if tall:
        parts.append(f'<text x="{bx+4}" y="{by+78}" font-family="Inter" font-weight="600" font-size="46" fill="#c5c5cd">Real open-source projects. Live demos.</text>')
        parts.append(f'<g transform="translate({bx+4},{by+118})"><rect width="420" height="70" rx="35" fill="#d6fb79"/><text x="210" y="47" text-anchor="middle" font-family="Inter" font-weight="800" font-size="34" fill="#111113">reposhelf.co.uk</text></g>')
    else:
        parts.append(f'<text x="{bx+fs*1.1+4}" y="{by+54}" font-family="Inter" font-weight="700" font-size="38" fill="#c5c5cd">Open-source projects &amp; live demos  ·  <tspan fill="#d6fb79">reposhelf.co.uk</tspan></text>')
    return frame(w, h, '<defs><radialGradient id="rs" cx="75%" cy="30%" r="80%"><stop offset="0" stop-color="#2a3315"/><stop offset="1" stop-color="#0b0b0d" stop-opacity="0"/></radialGradient></defs>' + "".join(parts), accent="#3d4a1c")

# ---------------- Plasmora ----------------
def ring_logo(cx, cy, r, uid):
    return f'''<defs><linearGradient id="pg{uid}" x1="0" y1="0.5" x2="1" y2="0.5"><stop offset="0" stop-color="#b44bff"/><stop offset="1" stop-color="#00e5ff"/></linearGradient></defs>
<circle cx="{cx}" cy="{cy}" r="{r*1.35}" fill="#7a3cff" opacity=".18"/>
<circle cx="{cx}" cy="{cy}" r="{r}" fill="url(#pg{uid})"/><circle cx="{cx}" cy="{cy}" r="{r*0.56}" fill="#080614"/><circle cx="{cx}" cy="{cy}" r="{r*0.27}" fill="#ff4d94"/>'''

def spectrum(cx, cy, r0, r1, n, seed):
    rnd = random.Random(seed); out = []
    for i in range(n):
        a = i / n * 2 * math.pi
        L = r0 + (r1 - r0) * (0.25 + 0.75 * abs(math.sin(i * 0.37 + rnd.random())) ** 1.3)
        hue = (i / n * 300 + 40) % 360
        col = f"hsl({hue:.0f},95%,62%)"
        x0, y0 = cx + math.cos(a) * r0, cy + math.sin(a) * r0
        x1, y1 = cx + math.cos(a) * L, cy + math.sin(a) * L
        out.append(f'<line x1="{x0:.1f}" y1="{y0:.1f}" x2="{x1:.1f}" y2="{y1:.1f}" stroke="{col}" stroke-width="11" stroke-linecap="round"/>')
    return "".join(out)

def plasmora(w, h, tall):
    p = [f'<rect width="{w}" height="{h}" fill="#07050d"/>']
    ccx = w * 0.82 if tall else w * 0.88; ccy = h * 0.5; R = h * (0.54 if tall else 0.85)
    p.append(f'<circle cx="{ccx}" cy="{ccy}" r="{R*1.1}" fill="url(#pl)"/>')
    p.append(f'<g opacity=".92">{spectrum(ccx, ccy, R*0.42, R*0.95 if tall else R*0.62, 64, 5)}</g>')
    p.append(f'<circle cx="{ccx}" cy="{ccy}" r="{R*0.36}" fill="#07050d"/>')
    lr = 62 if tall else 52
    lx, ly = 150, h * (0.40 if tall else 0.50)
    p.append(ring_logo(lx, ly, lr, "a" if tall else "b"))
    fs = 132 if tall else 100
    p.append(f'<text x="{lx+lr+34}" y="{ly+fs*0.34}" font-family="Inter" font-weight="800" font-size="{fs}" letter-spacing="-5" fill="#fff">Plasmora</text>')
    if tall:
        p.append(f'<text x="{lx-lr}" y="{ly+135}" font-family="Inter" font-weight="600" font-size="52" fill="#d0c8ff">3D music visualiser</text>')
        p.append(f'<text x="{lx-lr}" y="{ly+196}" font-family="Inter" font-weight="500" font-size="38" fill="#9a93c4">Turn any song into a live light show</text>')
        p.append(badge(lx - lr, h - 270, 400))
    else:
        p.append(f'<text x="{lx+lr+38}" y="{ly+fs*0.34+56}" font-family="Inter" font-weight="600" font-size="36" fill="#d0c8ff">3D music visualiser</text>')
        p.append(badge(640, 252, 300))
    defs = '<defs><radialGradient id="pl"><stop offset="0" stop-color="#6b2cff" stop-opacity=".55"/><stop offset=".55" stop-color="#00c8ff" stop-opacity=".12"/><stop offset="1" stop-color="#07050d" stop-opacity="0"/></radialGradient></defs>'
    return frame(w, h, defs + "".join(p), accent="#5b2fb0")

# ---------------- Marblix ----------------
def city(w, h, base, seed):
    rnd = random.Random(seed); out = []
    x = 0
    while x < w:
        bw = rnd.randint(70, 150); bh = rnd.randint(int(h*0.14), int(h*(0.34 if h > 500 else 0.16)))
        shade = rnd.choice(["#1c0f38", "#241247", "#2d1658"])
        out.append(f'<rect x="{x}" y="{base-bh}" width="{bw}" height="{bh+200}" fill="{shade}"/>')
        out.append(f'<rect x="{x}" y="{base-bh}" width="{bw}" height="6" fill="{rnd.choice(["#e040fb","#18ffff","#e040fb"])}" opacity=".8"/>')
        for wy in range(int(base-bh)+22, int(base), 26):
            for wx in range(x+12, x+bw-12, 22):
                if rnd.random() < 0.34:
                    out.append(f'<rect x="{wx}" y="{wy}" width="9" height="9" fill="{rnd.choice(["#ffd54f","#ff6ec7","#18ffff","#ffd54f"])}"/>')
        x += bw + rnd.randint(2, 14)
    return "".join(out)

def maze_sphere(cx, cy, R):
    rnd = random.Random(11); out = []
    out.append(f'<circle cx="{cx}" cy="{cy}" r="{R*1.18}" fill="url(#mg)"/>')
    out.append(f'<circle cx="{cx}" cy="{cy}" r="{R}" fill="#15102c" stroke="#ff2fd0" stroke-width="{R*0.07}"/>')
    out.append(f'<clipPath id="ms"><circle cx="{cx}" cy="{cy}" r="{R*0.97}"/></clipPath><g clip-path="url(#ms)" fill="none" stroke="#ff4bd8" stroke-width="{R*0.05}" stroke-linecap="round" stroke-linejoin="round">')
    for ring in range(1, 7):
        rr = R * ring / 6.8
        gaps = sorted(rnd.sample(range(0, 360, 15), 3))
        start = 0
        for gp in gaps + [360]:
            if gp - start > 20:
                a0, a1 = math.radians(start + 6), math.radians(gp - 6)
                x0, y0 = cx + rr * math.cos(a0), cy + rr * math.sin(a0)
                x1, y1 = cx + rr * math.cos(a1), cy + rr * math.sin(a1)
                large = 1 if (gp - start - 12) > 180 else 0
                out.append(f'<path d="M{x0:.1f} {y0:.1f} A{rr:.1f} {rr:.1f} 0 {large} 1 {x1:.1f} {y1:.1f}"/>')
            start = gp
    for k in range(18):
        a = math.radians(k * 20 + rnd.randint(0, 8)); r0 = R * rnd.choice([0, 1, 2, 3, 4, 5]) / 6.8; r1 = r0 + R / 6.8
        out.append(f'<line x1="{cx+r0*math.cos(a):.1f}" y1="{cy+r0*math.sin(a):.1f}" x2="{cx+r1*math.cos(a):.1f}" y2="{cy+r1*math.sin(a):.1f}"/>')
    out.append('</g>')
    out.append(f'<ellipse cx="{cx-R*0.35}" cy="{cy-R*0.5}" rx="{R*0.35}" ry="{R*0.18}" fill="#fff" opacity=".18" transform="rotate(-30 {cx-R*0.35} {cy-R*0.5})"/>')
    # marble
    mx, my = cx + R * 0.58, cy + R * 0.62
    out.append(f'<circle cx="{mx}" cy="{my}" r="{R*0.17}" fill="url(#mb)"/><ellipse cx="{mx-R*0.05}" cy="{my-R*0.06}" rx="{R*0.05}" ry="{R*0.03}" fill="#fff" opacity=".75"/>')
    # gold orbit ring
    out.append(f'<ellipse cx="{cx}" cy="{cy}" rx="{R*1.12}" ry="{R*0.3}" fill="none" stroke="#ffd54f" stroke-width="{R*0.03}" transform="rotate(-18 {cx} {cy})" opacity=".9"/>')
    return "".join(out)

def marblix(w, h, tall):
    p = [f'<rect width="{w}" height="{h}" fill="url(#sky)"/>']
    p.append(city(w, h, h * 0.97, 3))
    R = h * (0.34 if tall else 0.46)
    p.append(maze_sphere(w * (0.80 if tall else 0.88), h * 0.46, R))
    fs = 170 if tall else 120
    x = 100; y = h * (0.45 if tall else 0.56)
    p.append(f'<text x="{x+5}" y="{y+6}" font-family="Inter" font-weight="900" font-size="{fs}" letter-spacing="-6" fill="#12082a" opacity=".6">Marblix</text>')
    p.append(f'<text x="{x}" y="{y}" font-family="Inter" font-weight="900" font-size="{fs}" letter-spacing="-6" fill="#fff">Marblix</text>')
    if tall:
        p.append(f'<text x="{x+4}" y="{y+62}" font-family="Inter" font-weight="700" font-size="42" fill="#ffd9fa">Roll your marble through</text>')
        p.append(f'<text x="{x+4}" y="{y+114}" font-family="Inter" font-weight="700" font-size="42" fill="#ffd9fa">3D maze worlds</text>')
        p.append(badge(x + 4, h - 280, 400))
    else:
        p.append(f'<text x="{x+4}" y="{y+52}" font-family="Inter" font-weight="700" font-size="34" fill="#ffd9fa">3D maze worlds</text>')
        p.append(badge(400, 246, 300))
    defs = '''<defs><linearGradient id="sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#4a1a7a"/><stop offset=".6" stop-color="#2a0f50"/><stop offset="1" stop-color="#150a30"/></linearGradient>
<radialGradient id="mg"><stop offset="0" stop-color="#ff2fd0" stop-opacity=".5"/><stop offset="1" stop-color="#ff2fd0" stop-opacity="0"/></radialGradient>
<radialGradient id="mb" cx=".35" cy=".3"><stop offset="0" stop-color="#ff9be8"/><stop offset=".6" stop-color="#ff1aa8"/><stop offset="1" stop-color="#a30070"/></radialGradient></defs>'''
    return frame(w, h, defs + "".join(p), accent="#8a2fb0")

# ---------------- Paper Rally (the game's own series boards) ----------------
def hills(w, base, seed, amp, col, shade, n=7):
    # A layered cut-paper ridge: wavy top, flat bottom, a darker lip under the edge so it reads as stacked card.
    rnd = random.Random(seed); pts = []
    for i in range(n + 1):
        pts.append((w * i / n, base - amp * (0.35 + 0.65 * rnd.random())))
    d = f"M0 {base+400} L{pts[0][0]} {pts[0][1]:.0f} "
    for i in range(1, len(pts)):
        x0, y0 = pts[i-1]; x1, y1 = pts[i]
        d += f"C{x0+(x1-x0)*0.5:.0f} {y0:.0f} {x0+(x1-x0)*0.5:.0f} {y1:.0f} {x1:.0f} {y1:.0f} "
    d += f"L{w} {base+400} Z"
    return f'<path d="{d}" fill="{shade}" transform="translate(0,12)"/><path d="{d}" fill="{col}"/>'

def paper_car(x, y, s, body="#c8553d"):
    # Side-on cut-paper rally hatch, nose to the right: body card, roof card, window, number roundel, roof lamps, wheels.
    return f"""<g transform="translate({x},{y}) scale({s}) rotate(-6)">
<ellipse cx="0" cy="118" rx="210" ry="16" fill="#000" opacity=".25"/>
<path d="M-205 90 L-205 30 Q-205 14 -186 12 L-110 6 L-70 -48 Q-62 -58 -48 -58 L68 -58 Q86 -58 96 -44 L132 8 L196 24 Q214 28 214 48 L214 90 Z" fill="{body}" stroke="#3a2a1c" stroke-width="5" stroke-linejoin="round"/>
<path d="M-58 4 L-30 -40 L58 -40 L88 4 Z" fill="#9fd3e0" stroke="#3a2a1c" stroke-width="5" stroke-linejoin="round"/>
<path d="M-4 -40 L-4 4" stroke="#3a2a1c" stroke-width="5"/>
<path d="M-205 56 L214 56 L214 66 L-205 66 Z" fill="#efe3c8" opacity=".95"/>
<circle cx="-92" cy="34" r="22" fill="#efe3c8" stroke="#3a2a1c" stroke-width="4"/><text x="-92" y="43" text-anchor="middle" font-family="Inter" font-weight="900" font-size="26" fill="#2b2b2b">7</text>
<rect x="-30" y="-70" width="16" height="12" rx="3" fill="#e8b04a" stroke="#3a2a1c" stroke-width="3"/><rect x="2" y="-70" width="16" height="12" rx="3" fill="#e8b04a" stroke="#3a2a1c" stroke-width="3"/><rect x="34" y="-70" width="16" height="12" rx="3" fill="#e8b04a" stroke="#3a2a1c" stroke-width="3"/>
<rect x="196" y="40" width="20" height="12" rx="4" fill="#ffe9a8" stroke="#3a2a1c" stroke-width="3"/>
<g transform="translate(-122,96)"><circle r="40" fill="#2b2b2b" stroke="#3a2a1c" stroke-width="4"/><circle r="22" fill="#e8b04a"/><circle r="8" fill="#2b2b2b"/></g>
<g transform="translate(132,96)"><circle r="40" fill="#2b2b2b" stroke="#3a2a1c" stroke-width="4"/><circle r="22" fill="#e8b04a"/><circle r="8" fill="#2b2b2b"/></g>
</g>"""

def paperrally(w, h, tall):
    p = [f'<rect width="{w}" height="{h}" fill="url(#prs)"/>']
    sx, sy, sr = (w * 0.74, h * 0.34, h * 0.20) if tall else (w * 0.80, h * 0.36, h * 0.30)
    p.append(f'<circle cx="{sx}" cy="{sy}" r="{sr*1.35}" fill="#ffd27a" opacity=".35"/><circle cx="{sx}" cy="{sy}" r="{sr}" fill="#f3a63c"/>')
    base = h * (0.74 if tall else 0.80)
    p.append(hills(w, base - h * 0.10, 4, h * 0.20, "#8a6a8e", "#6d516f"))
    p.append(hills(w, base - h * 0.02, 9, h * 0.16, "#2f8a8a", "#226767"))
    p.append(hills(w, base + h * 0.05, 2, h * 0.10, "#5f7f4a", "#486239"))
    # the road: a ribbon swinging across the foreground with a dashed centre line
    top = h * (0.80 if tall else 0.84)
    p.append(f'<path d="M-20 {h} L-20 {top+40} Q{w*0.30} {top-30} {w*0.58} {top+14} T{w+20} {top-20} L{w+20} {h} Z" fill="#4a3f3a"/>')
    p.append(f'<path d="M-20 {top+44} Q{w*0.30} {top-26} {w*0.58} {top+18} T{w+20} {top-16}" fill="none" stroke="#efe3c8" stroke-width="5" stroke-dasharray="46 34"/>')
    car_s = 1.0 if tall else 0.55
    p.append(paper_car(w * (0.30 if tall else 0.50), (h * 0.74 if tall else h * 0.64), car_s))
    # dust puffs behind the car
    for i, (dx, dy, r) in enumerate([(-280, 8, 34), (-340, -10, 24), (-400, 14, 18)]):
        cx = w * (0.30 if tall else 0.50) + dx * car_s; cy = (h * 0.74 if tall else h * 0.64) + 112 * car_s + dy
        p.append(f'<circle cx="{cx:.0f}" cy="{cy:.0f}" r="{r*car_s:.0f}" fill="#efe3c8" opacity="{0.8-i*0.2:.1f}"/>')
    # wordmark
    fs = 168 if tall else 112
    x = 90; y = h * (0.27 if tall else 0.40)
    for dx, dy, col in [(7, 9, "#3a1d12"), (0, 0, "#fff3dc")]:
        p.append(f'<text x="{x+dx}" y="{y+dy}" font-family="Inter" font-weight="900" font-size="{fs}" letter-spacing="-5" fill="{col}">Paper Rally</text>')
    if tall:
        p.append(f'<text x="{x+6}" y="{y+70}" font-family="Inter" font-weight="700" font-size="46" fill="#3a1d12">Cut-paper rally racing</text>')
        # pace-note chips, the co-driver's calls
        for i, (t, c) in enumerate([("R3 →", "#c8553d"), ("CREST", "#e8b04a"), ("L5 ←", "#2f8a8a")]):
            cx = x + 6 + i * 190
            p.append(f'<g transform="translate({cx},{y+104})"><rect width="170" height="58" rx="12" fill="{c}" stroke="#3a2a1c" stroke-width="3"/><text x="85" y="40" text-anchor="middle" font-family="Inter" font-weight="800" font-size="30" letter-spacing="2" fill="#fff3dc">{t}</text></g>')
    else:
        p.append(f'<text x="{x+5}" y="{y+52}" font-family="Inter" font-weight="700" font-size="34" fill="#3a1d12">Cut-paper rally racing</text>')
    defs = '<defs><linearGradient id="prs" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#f6c98a"/><stop offset=".55" stop-color="#e98a5a"/><stop offset="1" stop-color="#b8503f"/></linearGradient></defs>'
    return frame(w, h, defs + "".join(p), accent="#2b2b2b", tab="THE SERIES")

# ---------------- Polyform Studio ----------------
def iso_block(cx, cy, s, top, left, right, edge="#3a2a1c"):
    # One cut-paper isometric block: three faces.
    a = s; b = s * 0.58
    t = f"{cx},{cy-b*1.0} {cx+a},{cy} {cx},{cy+b*1.0} {cx-a},{cy}"
    l = f"{cx-a},{cy} {cx},{cy+b} {cx},{cy+b+s*1.05} {cx-a},{cy+s*1.05}"
    r = f"{cx+a},{cy} {cx},{cy+b} {cx},{cy+b+s*1.05} {cx+a},{cy+s*1.05}"
    return "".join(f'<polygon points="{pts}" fill="{c}" stroke="{edge}" stroke-width="4" stroke-linejoin="round"/>' for pts, c in [(l, left), (r, right), (t, top)])

def polyform(w, h, tall):
    p = [f'<rect width="{w}" height="{h}" fill="#1d3a52"/><rect width="{w}" height="{h}" fill="url(#pfg)"/>']
    # blueprint grid
    for i in range(0, w, 50):
        p.append(f'<line x1="{i}" y1="0" x2="{i}" y2="{h}" stroke="#7fb4d6" stroke-opacity="{0.22 if i % 250 == 0 else 0.09}" stroke-width="2"/>')
    for j in range(0, h, 50):
        p.append(f'<line x1="0" y1="{j}" x2="{w}" y2="{j}" stroke="#7fb4d6" stroke-opacity="{0.22 if j % 250 == 0 else 0.09}" stroke-width="2"/>')
    # a little house built out of paper blocks (right side), dimension lines around it
    s = 92 if tall else 46
    cx = w * (0.76 if tall else 0.82); cy = h * (0.30 if tall else 0.30)
    p.append(f'<ellipse cx="{cx}" cy="{cy+s*2.35}" rx="{s*2.6}" ry="{s*0.9}" fill="#000" opacity=".25"/>')
    p.append(iso_block(cx - s, cy + s * 0.9, s, "#efe3c8", "#d9c8a6", "#c4af8a"))
    p.append(iso_block(cx + s, cy + s * 0.9, s, "#efe3c8", "#d9c8a6", "#c4af8a"))
    p.append(iso_block(cx, cy + s * 1.5, s, "#f0a58f", "#c8553d", "#a8412b"))
    # pitched roof on the top block
    rx, ry = cx, cy + s * 0.2
    p.append(f'<polygon points="{rx-s},{ry+s*0.58} {rx},{ry-s*0.95} {rx+s},{ry+s*0.58} {rx},{ry+s*1.16}" fill="#e8b04a" stroke="#3a2a1c" stroke-width="4" stroke-linejoin="round"/>')
    p.append(f'<polygon points="{rx},{ry+s*1.16} {rx+s},{ry+s*0.58} {rx+s},{ry+s*0.92} {rx},{ry+s*1.5}" fill="#c4902f" stroke="#3a2a1c" stroke-width="4" stroke-linejoin="round"/>')
    # dimension line
    dy = cy + s * 3.55
    p.append(f'<g stroke="#9fd3e0" stroke-width="3" fill="none"><line x1="{cx-s*1.9}" y1="{dy}" x2="{cx+s*1.9}" y2="{dy}"/><line x1="{cx-s*1.9}" y1="{dy-10}" x2="{cx-s*1.9}" y2="{dy+10}"/><line x1="{cx+s*1.9}" y1="{dy-10}" x2="{cx+s*1.9}" y2="{dy+10}"/></g>')
    p.append(f'<text x="{cx}" y="{dy+34}" text-anchor="middle" font-family="Inter" font-weight="700" font-size="{26 if tall else 20}" fill="#9fd3e0">12.40 m</text>')
    # brand
    fs = 140 if tall else 98
    x = 90; y = h * (0.36 if tall else 0.40)
    mk = fs * 0.78
    p.append(f'<g transform="translate({x},{y-mk*0.92})"><polygon points="{mk*0.5},0 {mk},{mk*0.28} {mk},{mk*0.78} {mk*0.5},{mk*1.06} 0,{mk*0.78} 0,{mk*0.28}" fill="#c8553d" stroke="#3a2a1c" stroke-width="4" stroke-linejoin="round"/><polygon points="{mk*0.5},{mk*0.3} {mk*0.82},{mk*0.46} {mk*0.5},{mk*0.62} {mk*0.18},{mk*0.46}" fill="#efe3c8"/><polygon points="{mk*0.5},{mk*0.62} {mk*0.82},{mk*0.46} {mk*0.82},{mk*0.74} {mk*0.5},{mk*0.9}" fill="#e8b04a"/></g>')
    tx = x + mk + 34
    p.append(f'<text x="{tx+5}" y="{y+6}" font-family="Inter" font-weight="800" font-size="{fs}" letter-spacing="-5" fill="#0c1b28" opacity=".7">PolyForm</text>')
    p.append(f'<text x="{tx}" y="{y}" font-family="Inter" font-weight="800" font-size="{fs}" letter-spacing="-5" fill="#fff3dc">PolyForm</text>')
    p.append(f'<text x="{tx+4}" y="{y+(82 if tall else 58)}" font-family="Inter" font-weight="700" font-size="{44 if tall else 30}" letter-spacing="8" fill="#e8b04a">STUDIO</text>')
    if tall:
        p.append(f'<text x="{x}" y="{y+190}" font-family="Inter" font-weight="600" font-size="48" fill="#cfe6f3">3D modelling for buildings,</text>')
        p.append(f'<text x="{x}" y="{y+248}" font-family="Inter" font-weight="600" font-size="48" fill="#cfe6f3">interiors and landscapes</text>')
    else:
        p.append(f'<text x="{x}" y="{y+112}" font-family="Inter" font-weight="600" font-size="30" fill="#cfe6f3">3D modelling for buildings &amp; landscapes</text>')
    defs = '<defs><radialGradient id="pfg" cx=".75" cy=".45" r=".8"><stop offset="0" stop-color="#3d7aa6" stop-opacity=".55"/><stop offset="1" stop-color="#1d3a52" stop-opacity="0"/></radialGradient></defs>'
    return frame(w, h, defs + "".join(p), accent="#c8553d", tab="BUILT WITH POLYFORM")

BOARDS = {
  "reposhelf_billboard": reposhelf(1600, 800, True), "reposhelf_banner": reposhelf(1600, 400, False),
  "plasmora_billboard": plasmora(1600, 800, True), "plasmora_banner": plasmora(1600, 400, False),
  "marblix_billboard": marblix(1600, 800, True), "marblix_banner": marblix(1600, 400, False),
  "paperrally_billboard": paperrally(1600, 800, True), "paperrally_banner": paperrally(1600, 400, False),
  "polyform_billboard": polyform(1600, 800, True), "polyform_banner": polyform(1600, 400, False),
}
for k, v in BOARDS.items():
    open(k + ".svg", "w").write(v)
GAME = True
os.makedirs("game", exist_ok=True)
for k, f, a in [("reposhelf_billboard", reposhelf, (1600, 800, True)), ("reposhelf_banner", reposhelf, (1600, 400, False)),
                ("plasmora_billboard", plasmora, (1600, 800, True)), ("plasmora_banner", plasmora, (1600, 400, False)),
                ("marblix_billboard", marblix, (1600, 800, True)), ("marblix_banner", marblix, (1600, 400, False)),
                ("paperrally_billboard", paperrally, (1600, 800, True)), ("paperrally_banner", paperrally, (1600, 400, False)),
                ("polyform_billboard", polyform, (1600, 800, True)), ("polyform_banner", polyform, (1600, 400, False))]:
    open("game/" + k + ".svg", "w").write(f(*a))
print("ok")
