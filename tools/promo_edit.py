#!/usr/bin/env python3
"""Assemble the trailer rough cut from promo_capture recordings.

Usage: promo_edit.py <recordings dir> <labels dir> <title art png> <output.mp4>
Each recording NAME.avi has a NAME.log whose "PROMO mark start/end SHOT frame=N" lines give the usable frame ranges
(everything outside a shot, such as loading screens and the settle second, is cut away).
Labels are label_NN.png from tools/promo_labels.gd, dropped in at a tilt with a bounce, away from the subtitle strip.
"""
import re, subprocess, sys, os

REC, LAB, ART, OUT = sys.argv[1:5]
BADGE = sys.argv[6] if len(sys.argv) > 6 else ""   # optional: the official Google Play badge image, used on the end card instead of the text plate
MUSIC = sys.argv[5] if len(sys.argv) > 5 else ""   # optional: a music file laid under the whole cut (fade in, fade out)
FPS = 30
TRANS = 0.35
W, H = 1280, 720


def marks(name):
    out = []
    for line in open(f"{REC}/{name}.log", errors="ignore"):
        m = re.match(r"PROMO mark (start|end) (\w+) frame=(\d+)", line)
        if m:
            k, shot, f = m.group(1), m.group(2), int(m.group(3))
            if k == "start":
                out.append([shot, f, None])
            elif out:
                out[-1][2] = f
    return [o for o in out if o[2] is not None]


# (recording, first shot, last shot, label no., corner, tilt degrees, label start s, label end s)
SEGMENTS = [
    ("a_concept", "cockpit", "lamp", 2, "tl", -4, 0.4, 4.6),
    ("b_wheel", "wheel", "wheel", None, "", 0, 0, 0),
    ("c_unfold", "rise", "rise", 3, "tl", -3, 0.3, 3.7),
    ("d_snow", "pass", "pass", 4, "bl", 3, 0.2, 2.3),
    ("r4_rain", "cockpit", "cockpit", None, "", 0, 0, 0),
    ([("e_surfaces", 0), ("l_lakes", 0), ("k_canyon", 0)], "", "", None, "", 0, 0, 0),
    ("f_jump", "ramp", "ramp", None, "", 0, 0, 0),
    ("o_top", "top", "top", None, "", 0, 0, 0),
    ("g2_damage", "frontclose", "frontclose", 6, "bl", -3, 0.3, 2.8),
    ([("h_classes", 0), ("h_classes", 2), ("h_classes", 3), ("h_classes", 4)], "", "", 5, "tr", 3, 0.3, 5.0),
    ("i_susp", "suspspring", "suspspring", 10, "bl", 3, 0.4, 3.0),
    ("a_aero", "aero", "aero", 13, "tl", -3, 0.3, 3.0),   # dynamic aero: the wing flap tips up under braking for a hairpin
    ("n_brake4", "brake", "brake", None, "", 0, 0, 0),
    ([("p_drone", 0, 0, 22, False), ("j_screen", 0, 70, 0, True)], "", "", None, "", 0, 0, 0),   # the drone glides onto the board, which dissolves to its live picture
    ([("q_timber", 0, 0, 85), ("q_apex", 0, 68, 54), ("s_funnel", 0, 0, 0)], "", "", 11, "tl", -3, 0.3, 3.4),   # closed circuits: a rainy pack start, then a gap jump
    ([("q_turb2", 0, 0, 45), ("q_turb3", 0, 0, 70), ("s_cork2", 0, 36, 0)], "", "", 12, "bl", 3, 0.3, 3.4),   # stadium events: a duel at the turbine hall
]
LABEL_W = {"tl": 0.44, "tr": 0.42, "bl": 0.42, "br": 0.42, "c": 0.6}


def pos(corner):
    return {"tl": ("W*0.04", "H*0.07"), "tr": ("W-w-W*0.04", "H*0.07"), "bl": ("W*0.04", "H-h-H*0.09"),
            "br": ("W-w-W*0.04", "H-h-H*0.09"), "c": ("(W-w)/2", "(H-h)/2")}[corner]


def dark_cut(avi, s, e, thresh=22.0, run=4):
    """First frame where `run` frames in a row are nearly black (the camera has gone inside scenery), else e."""
    out = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", avi, "-vf", f"select=between(n\\,{s}\\,{e}),signalstats,metadata=print:key=lavfi.signalstats.YAVG:file=-",
                          "-an", "-f", "null", "-"], capture_output=True, text=True).stdout
    vals = [float(m) for m in re.findall(r"YAVG=([0-9.]+)", out)]
    streak = 0
    for i, v in enumerate(vals):
        streak = streak + 1 if v < thresh else 0
        if streak >= run:
            return max(s + i - run, s + 20)
    return e


TAIL = {"a_aero": 80, "i_susp": 12, "o_top": 30, "n_brake4": 62, "f_jump": 102}   # frames dropped from the end of a recording (a quieter ending, or a cut-down)
SLOW = {"f_jump": 3.0, "q_apex": 3.0}   # recordings made in real time at 60 fps, slowed this many times
HEAD = {"a_aero": 45, "j_screen": 30, "b_wheel": 4, "f_jump": 55}   # frames dropped from the start of a recording's first shot (the screen feed is still warming up)


def make_segment(idx, rec, first, last, lab, corner, tilt, t0, t1):
    """rec is a recording name (all shots from `first` to `last`), or a list of (recording, shot number) for a montage."""
    sources = []   # (avi, start, end)
    if isinstance(rec, str):
        ms = marks(rec)
        names = [m[0] for m in ms]
        if first not in names or last not in names:
            print("skip", rec)
            return None
        i0 = names.index(first)
        i1 = len(names) - 1 - names[::-1].index(last)
        for j, (nm, s, e) in enumerate(ms[i0:i1 + 1]):
            sources.append((f"{REC}/{rec}.avi", s + (HEAD.get(rec, 0) if j == 0 else 0), e - TAIL.get(rec, 0), False))
    else:
        for r, n, *extra in rec:
            nm, s, e = marks(r)[n]
            hd, tl = (extra[0], extra[1]) if len(extra) >= 2 else (0, 0)
            sources.append((f"{REC}/{r}.avi", s + hd, e - tl, bool(extra[2]) if len(extra) >= 3 else False))
    out = f"{OUT}.seg{idx:02d}.mp4"
    chain = ""
    inputs = []
    lens = []
    for j, (avi, s, e, fd) in enumerate(sources):
        e = dark_cut(avi, s, e)
        lens.append((e - s) / (60.0 if os.path.splitext(os.path.basename(avi))[0] in SLOW else FPS))
        inputs += ["-i", avi]
        stem = os.path.splitext(os.path.basename(avi))[0]
        sl = SLOW.get(stem, 1.0)   # slow motion made here from a real-time 60 fps recording, so every frame is a true moment (no stepping)
        if sl > 1.0:
            lens[-1] = lens[-1] * sl
            mi = f"minterpolate=fps={int(FPS * sl)}:mi_mode=mci:mc_mode=aobmc:vsbmc=1," if FPS * sl > 60 else ""
            chain += f"[{j}:v]trim=start_frame={s}:end_frame={e},setpts=PTS-STARTPTS,{mi}setpts={sl}*PTS,fps={FPS},scale={W}:{H},format=yuv420p[p{j}];"
        else:
            chain += f"[{j}:v]trim=start_frame={s}:end_frame={e},setpts=PTS-STARTPTS,fps={FPS},scale={W}:{H},format=yuv420p[p{j}];"
    if any(sc[3] for sc in sources):   # a dissolve between the pieces instead of a hard cut
        cur, tot = "p0", lens[0]
        for j in range(1, len(sources)):
            chain += f"[{cur}][p{j}]xfade=transition=fade:duration=0.6:offset={tot - 0.6:.3f}[x{j}];"
            cur, tot = f"x{j}", tot + lens[j] - 0.6
        chain += f"[{cur}]null[v]"
    else:
        chain += "".join(f"[p{j}]" for j in range(len(sources))) + f"concat=n={len(sources)}:v=1:a=0[v]"
    nsrc = len(sources)
    vout = "[v]"
    if lab:
        x, y = pos(corner)
        a = tilt * 3.14159 / 180
        lw = int(W * LABEL_W[corner])
        inputs += ["-i", f"{LAB}/label_{lab:02d}.png"]
        chain += (f";[{nsrc}:v]format=rgba,scale={lw}:-1,rotate={a}:ow=rotw({a}):oh=roth({a}):c=none[lb]"
                  f";[v][lb]overlay=x={x.replace('W', 'main_w').replace('H', 'main_h')}:"
                  f"y='({y.replace('W', 'main_w').replace('H', 'main_h')})-420*pow(max(0,1-(t-{t0})/0.30),2)+420*pow(max(0,(t-({t1}-0.3))/0.3),2)':"
                  f"enable='between(t,{t0},{t1})'[v2]")
        vout = "[v2]"
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y"] + inputs + ["-filter_complex", chain, "-map", vout, "-an",
                    "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "18", out], check=True)
    return out


ART_CROP = "crop=1776:999:0:0"   # the title art has a smudge along its bottom edge: crop it away


def intro_card(idx):
    out = f"{OUT}.seg{idx:02d}.mp4"
    chain = (f"[0:v]{ART_CROP},scale=2560:1440,zoompan=z='1.14-0.0014*on':x='(iw-iw/zoom)*0.2':y='(ih-ih/zoom)*0.1':d=75:s={W}x{H}:fps={FPS},"
             f"fade=t=in:st=0:d=0.35:color=0xf4ecd8,format=yuv420p[v]")
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", ART, "-filter_complex", chain, "-map", "[v]",
                    "-c:v", "libx264", "-crf", "18", out], check=True)
    return out


def end_card(idx):
    out = f"{OUT}.seg{idx:02d}.mp4"
    inputs = ["-framerate", "30", "-loop", "1", "-t", "4.2", "-i", ART, "-loop", "1", "-t", "4.2", "-i", (BADGE or f"{LAB}/label_07.png"), "-loop", "1", "-t", "4.2", "-i", f"{LAB}/label_09.png"]
    chain = (f"[0:v]{ART_CROP},scale={W}:{H},fps={FPS},format=yuv420p[bg];"
             f"[1:v]format=rgba,scale={int(W*(0.27 if BADGE else 0.40))}:-1" + ("" if BADGE else ",rotate=-0.03:ow=rotw(-0.03):oh=roth(-0.03):c=none") + "[gp];"
             f"[2:v]format=rgba,scale={int(W*0.34)}:-1,rotate=0.03:ow=rotw(0.03):oh=roth(0.03):c=none[ps];"
             f"[bg][gp]overlay=x=main_w*0.05:y='main_h-overlay_h-main_h*0.07+500*pow(max(0,1-(t-0.4)/0.4),2)':enable='gte(t,0.4)'[a];"
             f"[a][ps]overlay=x=main_w-overlay_w-main_w*0.05:y='main_h-overlay_h-main_h*0.07+500*pow(max(0,1-(t-0.8)/0.4),2)':enable='gte(t,0.8)',format=yuv420p[v]")
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y"] + inputs + ["-filter_complex", chain, "-map", "[v]", "-c:v", "libx264", "-crf", "18", out], check=True)
    return out


segs = [intro_card(90)]
for i, sg in enumerate(SEGMENTS):
    o = make_segment(i, *sg)
    if o:
        segs.append(o)
segs.append(end_card(99))

durs = [float(subprocess.check_output(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", s])) for s in segs]
styles = ["fade", "wipeleft", "slideup", "circleopen", "wiperight", "slidedown", "diagtl", "wipeup", "circleclose", "fadewhite"]
inp = []
for s in segs:
    inp += ["-i", s]
fc = ""
cur = "[0:v]"
acc = durs[0]
for i in range(1, len(segs)):
    off = acc - TRANS
    nxt = f"[x{i}]"
    fc += f"{cur}[{i}:v]xfade=transition={styles[(i-1) % len(styles)]}:duration={TRANS}:offset={off:.3f}{nxt};"
    cur = nxt
    acc = off + durs[i]
fc = fc.rstrip(";")
if MUSIC:
    fc += f";[{len(segs)}:a]atrim=0:{acc:.2f},asetpts=PTS-STARTPTS,volume=0.85,afade=t=in:d=1.0,afade=t=out:st={acc-3.0:.2f}:d=3.0[a]"
    inp += ["-i", MUSIC]
    amap = ["-map", "[a]", "-c:a", "aac", "-b:a", "192k"]
else:
    amap = []
subprocess.run(["ffmpeg", "-loglevel", "error", "-y"] + inp + ["-filter_complex", fc, "-map", cur] + amap + ["-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20", OUT], check=True)
print("wrote", OUT, "%.1f s" % acc)
for s in segs:
    os.remove(s)
