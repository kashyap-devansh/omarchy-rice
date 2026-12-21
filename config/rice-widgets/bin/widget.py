#!/usr/bin/env python3
"""Desktop TUI widgets for rice-widgets. Usage: widget.py <clock|calendar|sysmon|music>

Colors come from the current Omarchy theme (colors.toml) and are re-read when it changes.
"""
import calendar, datetime, json, os, re, shutil, signal, subprocess, sys, time

THEME = os.path.expanduser("~/.local/state/omarchy/current/theme/colors.toml")
WALL = os.path.expanduser("~/.local/state/omarchy/current/background")
_theme = {"mtime": None, "c": {}, "checked": 0, "wall": None}

def theme_match(c, hue):
    """The theme colour whose hue is closest to the wallpaper's."""
    import colorsys
    best, dist = None, 9
    for name in ("accent", "red", "orange", "yellow", "green", "cyan", "blue", "magenta"):
        hx = c.get(name)
        if not hx:
            continue
        r, g, b = (int(hx[i:i + 2], 16) / 255 for i in (1, 3, 5))
        h, l, sat = colorsys.rgb_to_hls(r, g, b)
        if sat < 0.15:
            continue
        d = min(abs(h - hue), 1 - abs(h - hue))
        if d < dist:
            best, dist = hx, d
    return best

def wallpaper_accent(path):
    """Dominant hue of the wallpaper, 0-1 (cached per wallpaper)."""
    import colorsys, hashlib as _h
    key = _h.md5(("%s:%s" % (path, os.path.getmtime(path))).encode()).hexdigest()
    cache = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "rice-widgets-hue-" + key)
    try:
        return open(cache).read().strip()
    except OSError:
        pass
    try:
        out = subprocess.run(["magick", path + "[0]", "-resize", "150x150", "-colors", "12", "-format", "%c", "histogram:info:-"],
                             capture_output=True, text=True, timeout=10).stdout
    except Exception:
        return None
    best, score = None, 0
    for line in out.splitlines():
        m = re.match(r"\s*(\d+):.*#([0-9A-Fa-f]{6})", line)
        if not m:
            continue
        n, hx = int(m.group(1)), m.group(2)
        r, g, b = (int(hx[i:i + 2], 16) / 255 for i in (0, 2, 4))
        h, l, sat = colorsys.rgb_to_hls(r, g, b)
        if l < 0.22 or l > 0.92 or sat < 0.15:
            continue
        sc = n * sat
        if sc > score:
            best, score = h, sc
    if best is None:
        return None
    try:
        open(cache, "w").write(str(best))
    except OSError:
        pass
    return str(best)

def colors():
    mode = os.environ.get("RW_ACCENT", "theme")
    if mode == "wallpaper" and time.time() - _theme["checked"] > 5:
        _theme["checked"] = time.time()
        w = os.path.realpath(WALL)
        if w != _theme["wall"]:
            _theme["wall"], _theme["mtime"] = w, "reload"
    try:
        m = os.path.getmtime(THEME)
    except OSError:
        m = None
    if m != _theme["mtime"]:
        c = {}
        try:
            for line in open(THEME):
                mm = re.match(r'\s*([a-z_]+)\s*=\s*"(#[0-9a-fA-F]{6})', line)
                if mm:
                    c[mm.group(1)] = mm.group(2)
        except OSError:
            pass
        if mode == "wallpaper" and _theme["wall"]:
            hue = wallpaper_accent(_theme["wall"])
            a = theme_match(c, float(hue)) if hue else None
            if a:
                c["accent"] = a
        elif re.match(r"#[0-9a-fA-F]{6}$", mode):
            c["accent"] = mode
        _theme.update(mtime=m, c=c)
    return _theme["c"]

def fg(name, fallback="#cdd6f4"):
    h = colors().get(name, fallback).lstrip("#")
    return "\x1b[38;2;%d;%d;%dm" % (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16))

def bg(name, fallback="#89b4fa"):
    h = colors().get(name, fallback).lstrip("#")
    return "\x1b[48;2;%d;%d;%dm" % (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16))

R, B = "\x1b[0m", "\x1b[1m"
ANSI = re.compile(r"\x1b\[[0-9;]*m")
SCALED = re.compile(r"\x1b\]66;s=(\d);(.*?)\x07")
SKIP = "\x00skip"   # second row of a 2x-scaled line: leave those cells alone

import unicodedata

def cwidth(ch):
    """Terminal columns one character takes: 0 for invisible ones (variation
    selectors, zero-width joiners, combining marks), 2 for wide ones (emoji,
    CJK), else 1. Counting every character as 1 misaligned borders on song
    titles like '♫︎ NIGHT ♡︎' (U+FE0E is invisible)."""
    o = ord(ch)
    if o < 0x300:
        return 1
    if 0xFE00 <= o <= 0xFE0F or 0xE0100 <= o <= 0xE01EF or unicodedata.category(ch) in ("Mn", "Me", "Cf"):
        return 0
    return 2 if unicodedata.east_asian_width(ch) in ("W", "F") else 1

def swidth(s):
    return sum(cwidth(c) for c in s)

def clip_cols(s, room):
    """Shorten s to at most `room` columns, ending with … when cut."""
    if swidth(s) <= room:
        return s
    out, n = "", 0
    for c in s:
        w = cwidth(c)
        if n + w > max(1, room - 1):
            break
        out += c
        n += w
    return out + "…"

def vis(s):
    n = 0
    for m in SCALED.finditer(s):
        n += int(m.group(1)) * swidth(m.group(2))
    return n + swidth(ANSI.sub("", SCALED.sub("", s)))

def big(text, color="", scale=2):
    """Text drawn at `scale` times the font size (kitty text-sizing protocol)."""
    return color + "\x1b]66;s=%d;" % scale + text + "\x07"

def size():
    s = shutil.get_terminal_size((40, 10))
    return s.columns, s.lines

TITLE = ""
# The glass is painted per cell in this exact colour; kitty draws it translucent
# (transparent_background_colors), everything else in the panel is clear.
GLASS = os.environ.get("RW_GLASS", "#11111b").lstrip("#")
GBG = "\x1b[48;2;%d;%d;%dm" % (int(GLASS[0:2], 16), int(GLASS[2:4], 16), int(GLASS[4:6], 16))

def glass(text):
    return GBG + text.replace(R, R + GBG) + R

def hide():
    sys.stdout.write("\x1b[0m\x1b[?25l\x1b[H\x1b[2J")
    sys.stdout.flush()

BLOCK = False   # centre the block as a whole (keeps columns aligned)

def frame(lines, left=None):
    """Draw lines centred inside a rounded border, without flicker."""
    if lines is None:
        if not os.environ.get("RW_EDIT"):
            return hide()
        lines = [fg("muted", "#585b70") + "hidden when idle"]
    w, h = size()
    inner_w, inner_h = w - 2, h - 2
    top = max(0, (inner_h - len(lines)) // 2)
    if left is None and BLOCK and lines:
        left = max(0, (inner_w - max(vis(l) for l in lines)) // 2)
    edge = fg("muted", "#585b70")
    label = " %s " % TITLE if TITLE else ""
    # \x1b[?7l: no auto-wrap. A line that is too long gets cut at the edge
    # instead of wrapping, which would scroll the panel and push the top border
    # (and any album art) off screen.
    out = ["\x1b[?25l\x1b[?7l\x1b[H", glass(edge + "╭─" + fg("accent") + B + label + R + edge + "─" * max(0, w - 3 - len(label)) + "╮") + "\r\n"]
    last = (0, 0)
    for row in range(inner_h):
        i = row - top
        body = ""
        if 0 <= i < len(lines) and lines[i].startswith(SKIP):
            # glass either side of the scaled text, leave its own cells alone;
            # an optional overlay "SKIP\x01col\x01text" draws inside the span
            # overlays: SKIP then any number of "\x01col\x01text" pairs
            parts = lines[i].split("\x01")[1:]
            mid, at = "", 0
            for k in range(0, len(parts) - 1, 2):
                col, text = int(parts[k]), parts[k + 1]
                if col > at:
                    mid += "\x1b[%dC" % (col - at)
                mid += GBG + text + R + GBG
                at = col + vis(text)
            if last[1] > at:
                mid += "\x1b[%dC" % (last[1] - at)
            out.append(GBG + edge + "│" + " " * last[0] + mid
                       + " " * max(0, inner_w - last[0] - last[1]) + edge + "│" + R + "\r\n")
            continue
        if 0 <= i < len(lines):
            ln = lines[i]
            pad = left if left is not None else max(0, (inner_w - vis(ln)) // 2)
            last = (pad, vis(ln))
            body = " " * pad + ln + R
            fill = max(0, inner_w - pad - vis(ln))
        else:
            fill = inner_w
        out.append(glass(edge + "│" + R + body + " " * fill + edge + "│") + "\r\n")
    out.append(glass(edge + "╰" + "─" * max(0, w - 2) + "╯"))
    sys.stdout.write("".join(out))
    sys.stdout.flush()

# ---------------------------------------------------------------- clock
DIGITS = {
    "0": ["▄▀▀▀▄", "█   █", "█   █", "█   █", "▀▄▄▄▀"],
    "1": ["  ▄█ ", " ▀ █ ", "   █ ", "   █ ", " ▄▄█▄"],
    "2": ["▄▀▀▀▄", "    █", "  ▄▀ ", "▄▀   ", "█▄▄▄▄"],
    "3": ["▄▀▀▀▄", "    █", "  ▀▀▄", "    █", "▀▄▄▄▀"],
    "4": ["   ▄█", "  ▀ █", "▄▀  █", "▀▀▀▀█", "    █"],
    "5": ["█▀▀▀▀", "█▄▄▄ ", "    █", "    █", "▀▄▄▄▀"],
    "6": ["▄▀▀▀ ", "█    ", "█▀▀▀▄", "█   █", "▀▄▄▄▀"],
    "7": ["▀▀▀▀█", "   ▄▀", "  █  ", " █   ", " █   "],
    "8": ["▄▀▀▀▄", "█   █", "▄▀▀▀▄", "█   █", "▀▄▄▄▀"],
    "9": ["▄▀▀▀▄", "█   █", "▀▄▄▄█", "    █", " ▄▄▄▀"],
}

def clock():
    now = datetime.datetime.now()
    hh, mm = now.strftime("%H"), now.strftime("%M")
    # The time in JetBrainsMono at 6x, laid out like the block digits:
    # a 1-column gap inside each pair and a 3-column colon slot.
    S = 6
    hc, mc = B + fg("accent"), B + fg("foreground")
    g1, cs, g2 = S, 2 * S + 1, 2 * S + 4 + S        # gap, colon slot, gap columns
    dots = big(":" if now.second % 2 == 0 else " ", fg("dark_foreground"), 3)
    def ov(*pairs):
        return SKIP + "".join("\x01%d\x01%s" % p for p in pairs)
    rows = [big(hh[0], hc, S) + " " + big(hh[1], hc, S) + "   " + big(mm[0], mc, S) + " " + big(mm[1], mc, S) + R]
    for r in range(1, S):
        pairs = [(g1, " ")]
        if r == 2:
            pairs.append((cs, dots))
        elif r not in (3, 4):
            pairs.append((cs, "   "))
        pairs.append((g2, " "))
        rows.append(ov(*pairs))
    date = now.strftime("%a %d %b").upper()
    return rows + [fg("light_foreground") + " ".join(date)]

# ---------------------------------------------------------------- calendar
def cal():
    today = datetime.date.today()
    c = calendar.Calendar(firstweekday=0)
    out = [B + fg("accent") + " ".join(today.strftime("%B %Y").upper()), ""]
    out.append(fg("dark_foreground") + " ".join(d[:2] for d in ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]))
    for week in c.monthdayscalendar(today.year, today.month):
        cells = []
        for i, d in enumerate(week):
            if d == 0:
                cells.append("  ")
            elif d == today.day:
                cells.append(B + bg("accent") + fg("background", "#1e1e2e") + "%2d" % d + R)
            else:
                cells.append((fg("muted") if i >= 5 else fg("foreground")) + "%2d" % d + R)
        out.append(" ".join(cells))
    while len(out) < 9:
        out.append("")
    return out

# ---------------------------------------------------------------- sysmon
_prev = {}

def cpu_pct():
    with open("/proc/stat") as f:
        v = [int(x) for x in f.readline().split()[1:]]
    idle, total = v[3] + v[4], sum(v)
    p = _prev.get("cpu")
    _prev["cpu"] = (idle, total)
    if not p or total == p[1]:
        return 0.0
    return 100.0 * (1 - (idle - p[0]) / (total - p[1]))

def mem_pct():
    m = {}
    for line in open("/proc/meminfo"):
        k, v = line.split(":")
        m[k] = int(v.split()[0])
    used = m["MemTotal"] - m["MemAvailable"]
    return 100.0 * used / m["MemTotal"], used / 1048576, m["MemTotal"] / 1048576

def temp_c():
    for d in sorted(os.listdir("/sys/class/hwmon")):
        try:
            if open("/sys/class/hwmon/%s/name" % d).read().strip() == "coretemp":
                return int(open("/sys/class/hwmon/%s/temp1_input" % d).read()) / 1000
        except OSError:
            pass
    try:
        return int(open("/sys/class/thermal/thermal_zone0/temp").read()) / 1000
    except OSError:
        return 0

def battery():
    for b in ("BAT1", "BAT0"):
        try:
            cap = int(open("/sys/class/power_supply/%s/capacity" % b).read())
            st = open("/sys/class/power_supply/%s/status" % b).read().strip()
            return cap, st
        except OSError:
            pass
    return None, ""

def bar(pct, color, width):
    n = max(0, min(width, round(pct / 100 * width)))
    return fg(color) + "━" * n + fg("selection", "#45475a") + "━" * (width - n) + R

def sysmon():
    w, _ = size()
    bw = max(8, min(22, w - 18))
    cpu = cpu_pct()
    mp, mu, mt = mem_pct()
    du = shutil.disk_usage("/")
    dp = 100 * du.used / du.total
    t = temp_c()
    cap, st = battery()
    up = int(float(open("/proc/uptime").read().split()[0]))
    rows = [
        ("", "cpu ", cpu, "blue", "%3d%%" % cpu),
        ("", "ram ", mp, "green", "%3d%%" % mp),
        ("", "disk", dp, "magenta", "%3d%%" % dp),
        ("", "temp", min(100, t), "red" if t >= 80 else "yellow", "%3d°" % t),
    ]
    if cap is not None:
        rows.append(("" if st == "Charging" else "", "bat ", cap, "red" if cap <= 15 else "cyan", "%3d%%" % cap))
    out = []
    for icon, label, pct, col, val in rows:
        out.append(fg(col) + icon + "  " + fg("light_foreground") + label + "  " + bar(pct, col, bw) + "  " + fg("foreground") + B + val + R)
    out.append("")
    out.append(fg("light_foreground") + "up %dh %02dm   ·   %.1f / %.0f GiB" % (up // 3600, up % 3600 // 60, mu, mt))
    return out

# ---------------------------------------------------------------- music
def busctl(*args):
    try:
        r = subprocess.run(["busctl", "--user", "--json=short", *args], capture_output=True, text=True, timeout=2)
        return json.loads(r.stdout) if r.returncode == 0 and r.stdout else None
    except Exception:
        return None

def prop(name, iface, p):
    d = busctl("get-property", name, "/org/mpris/MediaPlayer2", iface, p)
    return d.get("data") if d else None

def players():
    d = busctl("call", "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "ListNames")
    names = d["data"][0] if d else []
    return [n for n in names if n.startswith("org.mpris.MediaPlayer2.")]

def mmss(us):
    s = int(us // 1_000_000)
    return "%d:%02d" % (s // 60, s % 60)

_art = {"url": "", "shown": None, "cols": 0}
_frozen = {}
ART_ROWS = 4

def art_png(url):
    """Album art as a square PNG (cached by URL), or None."""
    if not url:
        return None
    cache = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "rice-widgets-art-" + hashlib.md5(url.encode()).hexdigest() + ".png")
    if not os.path.exists(cache):
        src = cache + ".src"
        try:
            if url.startswith("file://"):
                src = urllib.request.url2pathname(url[7:])
            else:
                urllib.request.urlretrieve(url, src)
            subprocess.run(["magick", src + "[0]", "-resize", "256x256^", "-gravity", "center", "-extent", "256x256",
                            "(", "+clone", "-alpha", "extract", "-draw", "fill black polygon 0,0 0,24 24,0 fill white circle 24,24 24,0",
                            "(", "+clone", "-flip", ")", "-compose", "Multiply", "-composite",
                            "(", "+clone", "-flop", ")", "-compose", "Multiply", "-composite", ")",
                            "-alpha", "off", "-compose", "CopyOpacity", "-composite", cache], check=True, capture_output=True, timeout=10)
        except Exception:
            return None
    try:
        return open(cache, "rb").read()
    except OSError:
        return None

def draw_art():
    png = art_png(_art["url"])
    if png is None:
        if _art["shown"]:
            gfx_clear(7)
        _art["shown"], _art["cols"] = None, 0
        return
    cw, ch = cell_px()
    cols = max(1, round(ART_ROWS * ch / cw))
    if _art["shown"] != _art["url"] or _art["cols"] != cols:
        _, h = size()
        top = max(1, (h - ART_ROWS) // 2)
        sys.stdout.write("\x1b[%d;3H" % (top + 1))
        gfx("a=T,f=100,i=7,p=1,q=2,C=1,c=%d,r=%d" % (cols, ART_ROWS), png)
        _art["shown"], _art["cols"] = _art["url"], cols

def music():
    P = "org.mpris.MediaPlayer2.Player"
    best = None
    for n in players():
        st = prop(n, P, "PlaybackStatus")
        if st == "Playing":
            best = (n, st)
            break
        if st == "Paused" and not best:
            best = (n, st)
    w, _ = size()
    if not best:
        return None
    n, st = best
    md = prop(n, P, "Metadata") or {}
    def mv(k):
        v = md.get(k, {})
        v = v.get("data") if isinstance(v, dict) else v
        return ", ".join(v) if isinstance(v, list) else (v or "")
    title = str(mv("xesam:title")) or "unknown"
    _art["url"] = str(mv("mpris:artUrl") or "")
    artist = str(mv("xesam:artist")) or n.split(".")[-1]
    length = mv("mpris:length") or 0
    pos = prop(n, P, "Position") or 0
    # Some players (Firefox with many sites) keep extrapolating Position after a
    # pause. Freeze it at the moment playback stopped being "Playing".
    key = (n, title)
    if st == "Playing":
        _frozen.pop(key, None)
    else:
        pos = _frozen.setdefault(key, pos)
    has_art = bool(_art["url"]) and art_png(_art["url"]) is not None
    textw = w - 4 - (round(ART_ROWS * cell_px()[1] / cell_px()[0]) + 3 if has_art else 0)
    maxw = max(10, textw)
    # `room` is what is left after any prefix on the line (the title has the
    # play icon and three spaces in front of it), so the line never overflows.
    clip = lambda s, room=maxw: clip_cols(s, room)
    icon = "" if st == "Playing" else ""
    bw = max(6, min(36, textw - 14))
    frac = (pos / length) if length else 0
    k = max(0, min(bw - 1, int(frac * bw)))
    prog = fg("accent") + "━" * k + B + "●" + R + fg("selection", "#45475a") + "━" * (bw - k - 1)
    return [
        fg("accent") + icon + "   " + B + fg("foreground") + clip(title, maxw - 4),
        fg("light_foreground") + clip(artist),
        "",
        fg("dark_foreground") + mmss(pos) + "  " + prog + "  " + fg("dark_foreground") + (mmss(length) if length else "--:--"),
    ]

# ---------------------------------------------------------------- kitty graphics
import base64, fcntl, struct, termios, zlib, urllib.request, hashlib

def cell_px():
    """Pixel size of one terminal cell."""
    try:
        r, c, xp, yp = struct.unpack("HHHH", fcntl.ioctl(sys.stdout.fileno(), termios.TIOCGWINSZ, b"\0" * 8))
        if xp and yp and c and r:
            return xp / c, yp / r
    except OSError:
        pass
    return 9.0, 19.0

def gfx(ctrl, data=b""):
    """Send a kitty graphics command, chunked."""
    b = base64.standard_b64encode(data)
    if not b:
        sys.stdout.write("\x1b_G%s\x1b\\" % ctrl)
        return
    first = True
    while b:
        chunk, b = b[:4096], b[4096:]
        head = (ctrl + "," if first else "") + "m=%d" % (1 if b else 0)
        sys.stdout.write("\x1b_G%s;%s\x1b\\" % (head, chunk.decode()))
        first = False

def gfx_clear(img_id):
    gfx("a=d,d=I,i=%d,q=2" % img_id)

# ---------------------------------------------------------------- fetch
ARCH = [
    "      /\\      ",
    "     /  \\     ",
    "    /\\   \\    ",
    "   /      \\   ",
    "  /   ,,   \\  ",
    " /   |  |  -\\ ",
    "/_-''    ''-_\\",
]
_fetch = {"t": 0, "pkgs": "?"}

def term_shell():
    """The shell kitty opens (its `shell` setting), else the login shell."""
    try:
        for line in open(os.path.expanduser("~/.config/kitty/kitty.conf")):
            m = re.match(r"\s*shell\s+(\S+)", line)
            if m and m.group(1) != ".":
                return os.path.basename(m.group(1))
    except OSError:
        pass
    return os.path.basename(os.environ.get("SHELL", "bash"))

def fetch():
    if time.time() - _fetch["t"] > 600:
        try:
            _fetch["pkgs"] = str(len(subprocess.run(["pacman", "-Qq"], capture_output=True, text=True).stdout.split()))
        except Exception:
            pass
        _fetch["t"] = time.time()
    up = int(float(open("/proc/uptime").read().split()[0]))
    user = os.environ.get("USER", "user")
    host = open("/etc/hostname").read().strip() if os.path.exists("/etc/hostname") else os.uname().nodename
    info = [
        (None, B + fg("accent") + user + fg("dark_foreground") + "@" + fg("accent") + host),
        ("os", "Arch · Omarchy"),
        ("kernel", os.uname().release.split("-")[0]),
        ("wm", "Hyprland"),
        ("shell", term_shell()),
        ("pkgs", _fetch["pkgs"]),
        ("up", "%dh %02dm" % (up // 3600, up % 3600 // 60)),
    ]
    out = []
    for i in range(max(len(ARCH), len(info))):
        logo = fg("accent") + (ARCH[i] if i < len(ARCH) else " " * 14) + R
        k, v = info[i] if i < len(info) else (None, "")
        txt = v if k is None else fg("light_foreground") + "%-7s" % k + fg("foreground") + v
        out.append(logo + "   " + txt)
    dots = " ".join(fg(c) + "●" for c in ("red", "yellow", "green", "cyan", "blue", "magenta"))
    return out + ["", " " * 17 + dots]

# ---------------------------------------------------------------- weather
_wx = {"t": 0, "d": None}
WX_ICON = [  # (wttr code set, glyph, colour)
    ({113}, "\U000f0599", "yellow"),
    ({116}, "\U000f0595", "yellow"),
    ({119, 122}, "\U000f0590", "light_foreground"),
    ({143, 248, 260}, "\U000f0591", "light_foreground"),
    ({200, 386, 389, 392, 395}, "\U000f0593", "magenta"),
    ({179, 182, 185, 227, 230, 281, 284, 311, 314, 317, 320, 323, 326, 329, 332, 335, 338, 350, 362, 365, 368, 371, 374, 377}, "\U000f0598", "cyan"),
]

def weather():
    if _wx["d"] is None or time.time() - _wx["t"] > 900:
        try:
            with urllib.request.urlopen("https://wttr.in/?format=j1", timeout=8) as r:
                _wx["d"] = json.loads(r.read())
            _wx["t"] = time.time()
        except Exception:
            _wx["t"] = time.time() - 840  # retry in a minute
    d = _wx["d"]
    if not d:
        return [fg("dark_foreground") + "weather unavailable"]
    cc = d["current_condition"][0]
    code = int(cc.get("weatherCode", 0))
    glyph, col = "\U000f0596", "blue"
    for codes, g, c in WX_ICON:
        if code in codes:
            glyph, col = g, c
    try:
        area = d["nearest_area"][0]["areaName"][0]["value"]
    except Exception:
        area = ""
    desc = cc["weatherDesc"][0]["value"].strip().lower()
    return [
        fg(col) + glyph + "  " + B + fg("foreground") + "%s°" % cc["temp_C"] + R + "  " + fg("light_foreground") + desc,
        "",
        fg("dark_foreground") + "feels " + fg("foreground") + "%s°" % cc["FeelsLikeC"]
        + fg("dark_foreground") + "   hum " + fg("foreground") + "%s%%" % cc["humidity"]
        + fg("dark_foreground") + "   wind " + fg("foreground") + "%skm/h" % cc["windspeedKmph"],
        fg("muted") + area.lower(),
    ]

# ---------------------------------------------------------------- visualizer
BLOCKS = " ▁▂▃▄▅▆▇█"

def hexrgb(name, fallback):
    h = colors().get(name, fallback).lstrip("#")
    return int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)

BAR_W, BAR_GAP = 2, 4   # px: thin bars with soft rounded tops

def render_bars(vals, W, H, top_rgb, bot_rgb):
    """RGBA rows: thin bars with semicircular (anti-aliased) tops, flat bottoms."""
    n = len(vals)
    r = BAR_W / 2.0
    total = n * BAR_W + (n - 1) * BAR_GAP
    x0 = max(0, (W - total) // 2)
    blank = b"\0\0\0\0"
    rows = []
    # per-row colour (vertical gradient)
    cols = []
    for y in range(H):
        t = 1 - y / max(1, H - 1)
        cols.append(bytes(int(a + (b - a) * t) for a, b in zip(bot_rgb, top_rgb)))
    heights = [max(0.0, min(1.0, v)) * H for v in vals]
    # coverage for cap pixel columns at a given distance below the bar top
    sub = [(k + 0.5) / 4 for k in range(4)]
    for y in range(H):
        row = bytearray(blank * x0)
        for bi, hgt in enumerate(heights):
            if bi:
                row += blank * BAR_GAP
            top = H - hgt
            if hgt < 1 or y + 1 <= top:
                row += blank * BAR_W
                continue
            if y >= top + r:            # straight body
                a = 255
                row += (cols[y] + bytes([a])) * BAR_W
                continue
            cy = top + r                # cap: circle centred r below the top
            for px in range(BAR_W):
                hit = 0
                for sy in sub:
                    yy = y + sy
                    if yy < top:
                        continue
                    for sx in sub:
                        dx, dy = px + sx - r, yy - cy
                        if dy >= 0 or dx * dx + dy * dy <= r * r:
                            hit += 1
                row += cols[y] + bytes([hit * 255 // 16])
        row += blank * (W - len(row) // 4)
        rows.append(bytes(row[: W * 4]))
    return b"".join(rows)

def _hypr(cmd):
    """Query Hyprland's socket for JSON (no hyprctl process per call)."""
    import socket
    path = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "hypr",
                        os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", ""), ".socket.sock")
    s = socket.socket(socket.AF_UNIX)
    s.settimeout(0.5)
    try:
        s.connect(path)
        s.sendall(("j/" + cmd).encode())
        data = b""
        while True:
            chunk = s.recv(65536)
            if not chunk:
                break
            data += chunk
    finally:
        s.close()
    return json.loads(data or b"null")

_cov = {"t": 0.0, "v": False, "dirty": True, "watching": False}

def _watch_windows():
    """Mark the cover state stale whenever windows open, close, move or
    workspaces change (Hyprland's event socket), so covered() only queries
    Hyprland when something actually changed."""
    import socket, threading
    path = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "hypr",
                        os.environ.get("HYPRLAND_INSTANCE_SIGNATURE", ""), ".socket2.sock")
    def run():
        while True:
            try:
                s = socket.socket(socket.AF_UNIX)
                s.connect(path)
                for line in s.makefile("r", errors="replace"):
                    if not line.startswith(("windowtitle", "activewindow>>", "activewindowv2")):
                        _cov["dirty"] = True
            except Exception:
                pass
            _cov["dirty"] = True
            time.sleep(2)
    threading.Thread(target=run, daemon=True).start()
    _cov["watching"] = True

def covered(namespace):
    """True when a single window on a visible workspace completely covers
    this widget.

    Every frame a desktop widget draws makes Hyprland redo the blur behind
    the windows above it, so drawing frames nobody can see costs GPU time
    (and causes lag on the Intel GPU in balanced/power-saver). Re-checked
    when Hyprland reports a window change, and every 3 s as a fallback
    (resizing a window sends no event); on any error, assume visible.
    """
    if not _cov["watching"]:
        _watch_windows()
    now = time.time()
    if not _cov["dirty"] and now - _cov["t"] < 3:
        return _cov["v"]
    _cov["dirty"] = False
    _cov["t"] = now
    try:
        me = None
        for mon in _hypr("layers").values():
            for lvl in mon["levels"].values():
                for l in lvl:
                    if l["namespace"] == namespace:
                        me = l
        visible = set()
        for m in _hypr("monitors"):
            visible.add(m["activeWorkspace"]["name"])
            if m["specialWorkspace"]["name"]:
                visible.add(m["specialWorkspace"]["name"])
        v = False
        if me:
            for c in _hypr("clients"):
                if not c["mapped"] or c["hidden"] or c["workspace"]["name"] not in visible:
                    continue
                (cx, cy), (cw, ch) = c["at"], c["size"]
                if cx <= me["x"] and cy <= me["y"] and me["x"] + me["w"] <= cx + cw and me["y"] + me["h"] <= cy + ch:
                    v = True
                    break
        _cov["v"] = v
    except Exception:
        _cov["v"] = False
    return _cov["v"]

def visualizer():
    """Thin, round-topped bars from cava; the widget vanishes when silent."""
    w, h = size()
    cw, ch = cell_px()
    icols, irows = max(4, w - 4), max(1, h - 3)
    W, H = int(icols * cw), int(irows * ch)
    nbars = max(4, (W + BAR_GAP) // (BAR_W + BAR_GAP))
    conf = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "rice-widgets-viz.conf")
    with open(conf, "w") as f:
        f.write(("[general]\nframerate = 30\nbars = %d\nsleep_timer = 1\nautosens = 1\n" % nbars)
                + (os.environ.get("RW_CAVA_INPUT") or "[input]\nmethod = pipewire\nsource = auto\n") +
                "[output]\nmethod = raw\nraw_target = /dev/stdout\ndata_format = ascii\n"
                "ascii_max_range = 1000\nbar_delimiter = 59\nframe_delimiter = 10\nchannels = mono\n"
                "[smoothing]\nnoise_reduction = 77\n")
    p = subprocess.Popen(["cava", "-p", conf], stdout=subprocess.PIPE, text=True, bufsize=1)
    signal.signal(signal.SIGWINCH, lambda *a: (p.terminate(), os.execv(sys.executable, [sys.executable] + sys.argv)))
    showing = False
    last = 0.0
    for line in p.stdout:
        vals = [int(v) / 1000 for v in line.strip().split(";") if v.isdigit()][:nbars]
        if not any(vals):
            if showing or os.environ.get("RW_EDIT"):
                gfx_clear(9)
                frame(None)
                showing = False
            continue
        now = time.time()
        if now - last < 1 / 30:
            continue
        last = now
        # Behind a window: skip drawing (the last frame stays, unseen).
        if not os.environ.get("RW_EDIT") and covered("rice-widget-visualizer"):
            continue
        if not showing:
            frame([])
            showing = True
        rgba = render_bars(vals, W, H, hexrgb("accent", "#89b4fa"), hexrgb("cyan", "#94e2d5"))
        sys.stdout.write("\x1b[3;3H")
        gfx("a=T,f=32,o=z,s=%d,v=%d,i=9,p=1,q=2,C=1,z=1" % (W, H), zlib.compress(rgba, 1))
        sys.stdout.flush()

# ---------------------------------------------------------------- bonsai
import random

def mix(a, b, t):
    ca, cb = hexrgb(a, "#7b5b55"), hexrgb(b, "#cdd6f4")
    return "\x1b[38;2;%d;%d;%dm" % tuple(int(x + (y - x) * t) for x, y in zip(ca, cb))

def grow_bonsai(W, H, seed):
    """cbonsai-style growth. Returns placements in growth order: (y, x, char, kind)."""
    rnd = random.Random(seed)
    out = []
    pot_h = 3
    life0, mult = max(12, min(32, int(H * 1.35))), 5
    state = {"cool": mult, "count": 0}

    def put(y, x, text, kind):
        for i, ch in enumerate(text):
            if 0 <= y < H - pot_h and 1 <= x + i < W - 1:
                out.append((y, x + i, ch, kind))

    def branch(y, x, kind, life):
        maxlife = life
        while life > 0:
            life -= 1
            age = maxlife - life
            r10 = rnd.randrange(10)
            if kind == "trunk":
                if age <= 2 or life < 4:
                    dy, dx = 0, rnd.randrange(3) - 1
                elif age < mult * 3:
                    dy = -1 if age % max(1, mult // 2) == 0 else 0
                    dx = [-2, -1, -1, -1, 0, 0, 1, 1, 1, 2][r10]
                else:
                    dy = -1 if r10 > 2 else 0
                    dx = rnd.randrange(3) - 1
            elif kind in ("left", "right"):
                dy = [-1, -1, 0, 0, 0, 0, 0, 0, 1, 1][r10]
                dx = [-2, -2, -1, -1, -1, -1, 0, 0, 0, 1][rnd.randrange(10)]
                if kind == "right":
                    dx = -dx
            elif kind == "dying":
                dy = [-1, -1, 0, 0, 0, 0, 0, 0, 0, 1][r10]
                dx = [-3, -2, -2, -1, -1, -1, 0, 0, 0, 1, 1, 1, 2, 2, 3][rnd.randrange(15)]
            else:  # dead / leaves
                dy = [-1, -1, -1, 0, 0, 0, 0, 1, 1, 1][r10]
                dx = rnd.randrange(3) - 1
            if dy > 0 and y >= H - pot_h - 2:
                dy = 0
            if kind == "trunk" and y + dy < 2:
                dy = 0
            if life < 3:
                branch(y, x, "dead", life)
            elif kind == "trunk" and life < mult + 2:
                branch(y, x, "dying", life)
            elif kind in ("left", "right") and life < mult + 2:
                branch(y, x, "dying", life)
            elif kind == "trunk" and (rnd.randrange(3) == 0 or life % mult == 0):
                if rnd.randrange(8) == 0 and life > 7:
                    state["cool"] = mult * 2
                    branch(y, x, "trunk", life + rnd.randrange(5) - 2)
                elif state["cool"] <= 0:
                    state["cool"] = mult * 2
                    state["count"] += 1
                    branch(y, x, "left" if state["count"] % 2 else "right", life + mult)
            state["cool"] -= 1
            x += dx
            y += dy
            if kind in ("dying", "dead"):
                put(y, x, rnd.choice("&&&&%@*"), "leaf")
            elif kind == "trunk":
                put(y, x, "/~" if dy == 0 else ("\\|" if dx < 0 else ("/|\\" if dx == 0 else "|/")), "wood")
            elif kind == "left":
                put(y, x, "\\_" if dy == 0 else ("\\|" if dx < 0 else ("/|" if dx == 0 else "/")), "wood")
            else:
                put(y, x, "_/" if dy == 0 else ("\\|" if dx < 0 else ("/|" if dx == 0 else "/")), "wood")

    branch(H - pot_h - 1, W // 2, "trunk", life0)
    return out

def bonsai_pot(W):
    pw = min(W - 8, 22)
    pad = " " * ((W - pw) // 2)
    return [pad + ":" + "_" * ((pw - 7) // 2) + "./~~\\." + "_" * (pw - 7 - (pw - 7) // 2) + ":",
            pad + " \\" + " " * (pw - 2) + "/",
            pad + "  \\" + "_" * (pw - 4) + "/"]

def bonsai():
    """A tree grows in, holds for half an hour, then a new one grows."""
    while True:
        w, h = size()
        W, H = w - 4, h - 3
        tree = grow_bonsai(W, H, int(time.time() // 1800))
        leafc = [fg("green"), fg("cyan"), fg("green"), fg("accent")]
        rnd = random.Random(len(tree))
        # centre tree + pot vertically: drop half of the empty rows above the tree
        lift = (min((y for y, _, _, _ in tree), default=H - 3) // 2) if tree else 0
        cells = {}
        step = max(3, len(tree) // 90)
        for i in range(0, len(tree) + step, step):
            for (y, x, ch, kind) in tree[i:i + step]:
                cells[(y, x)] = (mix("brown", "foreground", 0.45) if kind == "wood" else rnd.choice(leafc)) + ch
            rows = []
            for y in range(lift, H - 3):
                rows.append("".join(cells.get((y, x), " ") + R for x in range(W)))
            rows += [fg("muted", "#585b70") + p for p in bonsai_pot(W)]
            rows += [""] * lift
            frame(rows)
            time.sleep(0.04)
        end = (int(time.time() // 1800) + 1) * 1800
        while time.time() < end and size() == (w, h):
            time.sleep(5)

# ---------------------------------------------------------------- network
SPARK = "▁▂▃▄▅▆▇█"
_net = {"t": 0, "rx": 0, "tx": 0, "hrx": [], "htx": [], "wifi": ("", None), "wt": 0}

def human(bps):
    for unit in ("B/s", "KB/s", "MB/s", "GB/s"):
        if bps < 1000 or unit == "GB/s":
            return ("%.0f %s" if unit == "B/s" else "%.1f %s") % (bps, unit)
        bps /= 1000.0

def default_iface():
    try:
        for line in open("/proc/net/route").readlines()[1:]:
            f = line.split()
            if f[1] == "00000000":
                return f[0]
    except OSError:
        pass
    return None

def sparkline(hist, width, color):
    h = hist[-width:]
    top = max(h) if h and max(h) > 0 else 1
    cells = "".join(SPARK[min(7, int(v / top * 7.999))] if v > 0 else " " for v in h)
    return fg(color) + " " * (width - len(h)) + cells

def network():
    w, _ = size()
    iface = default_iface()
    if not iface:
        return [fg("dark_foreground") + "offline"]
    base = "/sys/class/net/%s/statistics/" % iface
    rx, tx, now = int(open(base + "rx_bytes").read()), int(open(base + "tx_bytes").read()), time.time()
    dt = now - _net["t"]
    if _net["t"] and dt > 0:
        _net["hrx"].append(max(0, rx - _net["rx"]) / dt)
        _net["htx"].append(max(0, tx - _net["tx"]) / dt)
        del _net["hrx"][:-120], _net["htx"][:-120]
    _net.update(t=now, rx=rx, tx=tx)
    if now - _net["wt"] > 15:
        _net["wt"] = now
        ssid, sig = "", None
        try:
            out = subprocess.run(["iw", "dev", iface, "link"], capture_output=True, text=True, timeout=2).stdout
            m = re.search(r"SSID: (.*)", out); ssid = m.group(1).strip() if m else ""
            m = re.search(r"signal: (-?\d+)", out); sig = int(m.group(1)) if m else None
        except Exception:
            pass
        _net["wifi"] = (ssid, sig)
    down = _net["hrx"][-1] if _net["hrx"] else 0
    up = _net["htx"][-1] if _net["htx"] else 0
    gw = max(8, w - 24)
    ssid, sig = _net["wifi"]
    if sig is None:
        link = fg("light_foreground") + "\U000f0200  " + iface            # wired
    else:
        bars = 4 if sig >= -55 else 3 if sig >= -67 else 2 if sig >= -75 else 1
        glyph = ["\U000f092f", "\U000f091f", "\U000f0922", "\U000f0925", "\U000f0928"][bars]
        link = (fg("green" if bars >= 3 else "yellow" if bars == 2 else "red") + glyph + "  "
                + fg("light_foreground") + (ssid or iface) + fg("dark_foreground") + "  %d dBm" % sig)
    return [
        fg("cyan") + "\uf063 " + fg("light_foreground") + "down " + B + fg("foreground") + "%-10s" % human(down) + R + " " + sparkline(_net["hrx"], gw, "cyan"),
        fg("magenta") + "\uf062 " + fg("light_foreground") + "up   " + B + fg("foreground") + "%-10s" % human(up) + R + " " + sparkline(_net["htx"], gw, "magenta"),
        "",
        link,
    ]

# ---------------------------------------------------------------- top apps
_procs = {"prev": {}, "total": 0}
PAGE = os.sysconf("SC_PAGE_SIZE")
NCPU = os.cpu_count() or 1

def top_apps():
    w, _ = size()
    total = sum(int(x) for x in open("/proc/stat").readline().split()[1:])
    cur, names, rss = {}, {}, {}
    for pid in os.listdir("/proc"):
        if not pid.isdigit():
            continue
        try:
            st = open("/proc/%s/stat" % pid).read()
            name = st[st.index("(") + 1: st.rindex(")")]
            f = st[st.rindex(")") + 2:].split()
            if f[6] == "0" and int(f[21]) == 0:      # kernel thread
                continue
            cur[pid] = int(f[11]) + int(f[12])
            # group by the program actually running (browser tabs/helpers -> browser)
            try:
                exe = os.path.basename(os.readlink("/proc/%s/exe" % pid))
                if exe and not exe.startswith(("python", "bash", "sh", "fish", "node", "ruby", "perl")):
                    name = exe
            except OSError:
                pass
            names[pid] = re.sub(r"-bin$", "", name)
            rss[pid] = int(f[21]) * PAGE
        except (OSError, ValueError, IndexError):
            continue
    dt = total - _procs["total"]
    usage, mem = {}, {}
    for pid, t in cur.items():
        n = names[pid]
        prev = _procs["prev"].get(pid)
        if prev is not None and dt > 0:
            usage[n] = usage.get(n, 0) + max(0, t - prev) / dt * 100 * NCPU
        mem[n] = mem.get(n, 0) + rss[pid]
    _procs.update(prev=cur, total=total)
    if not usage:
        return [fg("dark_foreground") + "measuring…"]
    top = sorted(usage, key=lambda n: (usage[n], mem.get(n, 0)), reverse=True)[:5]
    bw = max(6, w - 30)
    peak = max(usage[n] for n in top) or 1
    out = [fg("dark_foreground") + "%-12s %s %5s %7s" % ("app", " " * bw, "cpu", "mem"), ""]
    cols = ["accent", "blue", "cyan", "green", "yellow"]
    for i, n in enumerate(top):
        out.append(fg("foreground") + "%-12s " % n[:12] + bar(usage[n] / peak * 100, cols[i], bw)
                   + fg("foreground") + B + " %4.0f%%" % usage[n] + R + fg("light_foreground") + " %6s" % ("%.0fM" % (mem.get(n, 0) / 1048576)))
    return out

# ---------------------------------------------------------------- quote of the day
import textwrap
# Offline fallback: real quotes, no programming ones.
QUOTES = [
    ("The quieter you become, the more you are able to hear.", "Rumi"),
    ("We suffer more often in imagination than in reality.", "Seneca"),
    ("You have power over your mind, not outside events.", "Marcus Aurelius"),
    ("The obstacle is the way.", "Marcus Aurelius"),
    ("Well begun is half done.", "Aristotle"),
    ("Knowing yourself is the beginning of all wisdom.", "Aristotle"),
    ("He who has a why to live can bear almost any how.", "Friedrich Nietzsche"),
    ("It always seems impossible until it's done.", "Nelson Mandela"),
    ("Less, but better.", "Dieter Rams"),
    ("A journey of a thousand miles begins with a single step.", "Lao Tzu"),
    ("Nature does not hurry, yet everything is accomplished.", "Lao Tzu"),
    ("It does not matter how slowly you go as long as you do not stop.", "Confucius"),
    ("What we do now echoes in eternity.", "Marcus Aurelius"),
    ("Luck is what happens when preparation meets opportunity.", "Seneca"),
]
QUOTE_CACHE = os.path.expanduser("~/.cache/rice-widgets/quote.json")
_q = {"day": None, "q": None, "tried": 0}

def todays_quote():
    """ZenQuotes' quote of the day: fetched once a day, cached on disk."""
    today = datetime.date.today().isoformat()
    if _q["day"] == today and _q["q"]:
        return _q["q"]
    try:
        c = json.load(open(QUOTE_CACHE))
        if c.get("day") == today:
            _q.update(day=today, q=(c["q"], c["a"]))
            return _q["q"]
    except (OSError, ValueError, KeyError):
        pass
    if time.time() - _q["tried"] > 600:               # retry at most every 10 min
        _q["tried"] = time.time()
        try:
            req = urllib.request.Request("https://zenquotes.io/api/today", headers={"User-Agent": "rice-widgets"})
            with urllib.request.urlopen(req, timeout=8) as r:
                d = json.loads(r.read())[0]
            q = (d["q"].strip(), d["a"].strip())
            os.makedirs(os.path.dirname(QUOTE_CACHE), exist_ok=True)
            json.dump({"day": today, "q": q[0], "a": q[1]}, open(QUOTE_CACHE, "w"))
            _q.update(day=today, q=q)
            return q
        except Exception:
            pass
    return QUOTES[datetime.date.today().toordinal() % len(QUOTES)]

def quote():
    w, _ = size()
    text, who = todays_quote()
    lines = textwrap.wrap("\u201c" + text + "\u201d", max(16, w - 8))
    return ["\x1b[3m" + fg("foreground") + l + R for l in lines] + ["", fg("accent") + "\u2014 " + who]

# ---------------------------------------------------------------- main
def main():
    global TITLE, BLOCK
    kind = sys.argv[1] if len(sys.argv) > 1 else "clock"
    TITLE = {"clock": "time", "calendar": "cal", "sysmon": "sys", "music": "now playing", "visualizer": "audio",
             "fetch": "fetch", "weather": "weather", "bonsai": "bonsai",
             "network": "net", "topapps": "top", "quote": "quote"}[kind]
    BLOCK = kind in ("fetch", "weather", "sysmon", "network", "topapps")
    if kind == "bonsai":
        sys.stdout.write("\x1b[?1049h\x1b[?25l\x1b[2J")
        signal.signal(signal.SIGTERM, lambda *a: sys.exit(0))
        signal.signal(signal.SIGWINCH, lambda *a: None)
        bonsai()
        return
    if kind == "visualizer":
        sys.stdout.write("\x1b[?1049h\x1b[?25l\x1b[2J")
        sys.stdout.flush()
        if os.environ.get("RW_EDIT"):
            frame(None)
        signal.signal(signal.SIGTERM, lambda *a: sys.exit(0))
        visualizer()
        return
    fn, every = {"clock": (clock, 0.5), "calendar": (cal, 30), "sysmon": (sysmon, 2), "music": (music, 1),
                 "fetch": (fetch, 60), "weather": (weather, 60),
                 "network": (network, 1), "topapps": (top_apps, 2), "quote": (quote, 60)}[kind]
    sys.stdout.write("\x1b[?1049h\x1b[?25l\x1b[2J")
    signal.signal(signal.SIGWINCH, lambda *a: frame(fn()))
    def bye(*a):
        sys.stdout.write("\x1b[?7h\x1b[?25h\x1b[?1049l"); sys.stdout.flush(); sys.exit(0)
    signal.signal(signal.SIGTERM, bye)
    signal.signal(signal.SIGHUP, bye)
    if kind == "sysmon":
        cpu_pct(); time.sleep(0.3)
    ns = "rice-widget-" + kind
    try:
        while True:
            # Completely behind a window: draw nothing (it can't be seen, and
            # each frame makes Hyprland redo the blur above it). Check twice
            # a second and redraw at once when the widget is uncovered.
            if covered(ns):
                while covered(ns):
                    time.sleep(0.5)
                if kind == "sysmon":
                    cpu_pct(); time.sleep(0.3)
            lines = fn()
            if kind == "music":
                if lines is None:
                    if _art["shown"]:
                        gfx_clear(7)
                    _art["shown"] = None
                    frame(None)
                else:
                    has = bool(_art["url"]) and art_png(_art["url"]) is not None
                    frame(lines, left=(round(ART_ROWS * cell_px()[1] / cell_px()[0]) + 3) if has else None)
                    draw_art()
                sys.stdout.flush()
            else:
                frame(lines)
            time.sleep(every)
    except KeyboardInterrupt:
        bye()

if __name__ == "__main__":
    main()
