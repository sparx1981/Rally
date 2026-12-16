#!/usr/bin/env python3
"""Assemble the trailer rough cut from promo_capture recordings.

Usage: promo_edit.py <recordings dir> <labels dir> <output.mp4>
Each recording NAME.avi has a NAME.log whose "PROMO mark start/end SHOT frame=N" lines give the usable frame ranges
(everything before the first mark is the loading screen and the settle second, which are cut away).
Labels are label_NN.png from tools/promo_labels.gd, dropped in at a tilt with a bounce, away from the subtitle strip.
"""
import re, subprocess, sys, os

REC, LAB, OUT = sys.argv[1:4]
FPS = 30
TRANS = 0.35
W, H = 1280, 720


def marks(name):
    d = {}
    order = []
    for line in open(f"{REC}/{name}.log", errors="ignore"):
        m = re.match(r"PROMO mark (start|end) (\w+) frame=(\d+)", line)
        if m:
            k, shot, f = m.group(1), m.group(2), int(m.group(3))
            if k == "start":
                d.setdefault(shot, []).append([f, None])
                order.append(shot)
            else:
                d[shot][-1][1] = f
    return d, order


# (recording, first shot, last shot, label index or None, corner, tilt degrees, label start, label end)
SEGMENTS = [
    ("r1_concept", "cockpit", "handon", 2, "tl", -4, 0.5, 5.0),
    ("r1w_wheel", "wheel", "wheel", None, "", 0, 0, 0),
    ("r2_snow", "pass", "pass", 4, "bl", 3, 0.3, 2.3),
    ("r2_snow", "orbit", "orbit", None, "", 0, 0, 0),
    ("r3_jump", "ramp", "ramp", None, "", 0, 0, 0),
    ("r4_rain", "cockpit", "low", 3, "tr", 4, 0.4, 4.6),
    ("r5_damage", "front", "front", 6, "bl", -3, 0.4, 3.8),
    ("r6_screen", "screen", "screen", None, "", 0, 0, 0),
    ("r7_rx", "orbit", "pass", 5, "tl", -3, 0.3, 4.6),
]
LABEL_W = {"tl": 0.44, "tr": 0.42, "bl": 0.42, "br": 0.42, "c": 0.6}


def pos(corner, tilt):
    return {"tl": ("W*0.04", "H*0.07"), "tr": ("W-w-W*0.04", "H*0.07"), "bl": ("W*0.04", "H-h-H*0.09"),
            "br": ("W-w-W*0.04", "H-h-H*0.09"), "c": ("(W-w)/2", "(H-h)/2")}[corner]


def dark_cut(avi, s, e, thresh=22.0, run=4):
    """First frame (movie frame number) where `run` frames in a row are nearly black (the camera has gone inside scenery), else e."""
    out = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", avi, "-vf", f"select=between(n\\,{s}\\,{e}),signalstats,metadata=print:key=lavfi.signalstats.YAVG:file=-",
                          "-an", "-f", "null", "-"], capture_output=True, text=True).stdout
    vals = [float(m) for m in re.findall(r"YAVG=([0-9.]+)", out)]
    streak = 0
    for i, v in enumerate(vals):
        streak = streak + 1 if v < thresh else 0
        if streak >= run:
            return max(s + i - run, s + 20)
    return e


def make_segment(idx, rec, first, last, lab, corner, tilt, t0, t1):
    d, order = marks(rec)
    if first not in d or last not in d or d[last][-1][1] is None:
        print("skip", rec, first, last)
        return None
    s = d[first][0][0]
    e = d[last][-1][1]
    e = dark_cut(f"{REC}/{rec}.avi", s, e)
    out = f"{OUT}.seg{idx:02d}.mp4"
    chain = f"[0:v]trim=start_frame={s}:end_frame={e},setpts=PTS-STARTPTS,fps={FPS},scale={W}:{H},format=yuv420p[v]"
    inputs = ["-i", f"{REC}/{rec}.avi"]
    if lab:
        x, y = pos(corner, tilt)
        a = tilt * 3.14159 / 180
        lw = int(W * LABEL_W[corner])
        inputs += ["-i", f"{LAB}/label_{lab:02d}.png"]
        chain += (f";[1:v]format=rgba,scale={lw}:-1,rotate={a}:ow=rotw({a}):oh=roth({a}):c=none[lb]"
                  f";[v][lb]overlay=x={x.replace('W', 'main_w').replace('H', 'main_h')}:"
                  f"y='({y.replace('W', 'main_w').replace('H', 'main_h')})-420*pow(max(0,1-(t-{t0})/0.30),2)+420*pow(max(0,(t-({t1}-0.3))/0.3),2)':"
                  f"enable='between(t,{t0},{t1})'[v2]")
        vout = "[v2]"
    else:
        vout = "[v]"
    cmd = ["ffmpeg", "-loglevel", "error", "-y"] + inputs + ["-filter_complex", chain, "-map", vout, "-an",
           "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "18", out]
    subprocess.run(cmd, check=True)
    return out


def end_card(idx):
    out = f"{OUT}.seg{idx:02d}.mp4"
    inputs = ["-f", "lavfi", "-i", f"color=c=0xc9a574:s={W}x{H}:r={FPS}:d=3.2", "-i", f"{LAB}/label_08.png", "-i", f"{LAB}/label_07.png"]
    chain = (f"[1:v]format=rgba,scale={int(W*0.62)}:-1,rotate=-0.04:ow=rotw(-0.04):oh=roth(-0.04):c=none[t];"
             f"[2:v]format=rgba,scale={int(W*0.4)}:-1,rotate=0.03:ow=rotw(0.03):oh=roth(0.03):c=none[s];"
             f"[0:v][t]overlay=x=(main_w-overlay_w)/2:y='(main_h-overlay_h)/2-70-500*pow(max(0,1-t/0.4),2)'[a];"
             f"[a][s]overlay=x=(main_w-overlay_w)/2:y='(main_h-overlay_h)/2+110+500*pow(max(0,1-(t-0.5)/0.4),2)':enable='gte(t,0.5)',format=yuv420p[v]")
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y"] + inputs + ["-filter_complex", chain, "-map", "[v]", "-c:v", "libx264", "-crf", "18", out], check=True)
    return out


segs = []
for i, sg in enumerate(SEGMENTS):
    o = make_segment(i, *sg)
    if o:
        segs.append(o)
if os.path.exists(f"{LAB}/label_08.png"):
    segs.append(end_card(99))

durs = []
for s in segs:
    durs.append(float(subprocess.check_output(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", s])))
styles = ["wipeleft", "slideup", "circleopen", "wiperight", "slidedown", "diagtl", "wipeup", "circleclose"]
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
subprocess.run(["ffmpeg", "-loglevel", "error", "-y"] + inp + ["-filter_complex", fc, "-map", cur, "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20", OUT], check=True)
print("wrote", OUT, "%.1f s" % acc)
for s in segs:
    os.remove(s)
