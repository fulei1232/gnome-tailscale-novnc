#!/usr/bin/env python3
"""Export current monitor geometry (x, y, w, h) as JSON for noVNC single-screen cropping."""

import json
import re
import subprocess
import sys


def parse_xrandr():
    out = subprocess.check_output(["xrandr", "--listmonitors"], text=True, stderr=subprocess.DEVNULL)
    monitors = []
    # Example: " 0: +*XWAYLAND0 1920/530x1080/300+1920+0  XWAYLAND0"
    pattern = re.compile(r"^\s*\d+:\s+(\+\*?)?(\S+)\s+(\d+)(?:/\d+)?x(\d+)(?:/\d+)?\+(\d+)\+(\d+)")
    for line in out.splitlines():
        m = pattern.match(line)
        if not m:
            continue
        flags, name, w, h, x, y = m.groups()
        monitors.append({
            "name": name,
            "x": int(x),
            "y": int(y),
            "w": int(w),
            "h": int(h),
            "primary": bool(flags and "*" in flags),
        })
    return monitors


def parse_mutter_dbus():
    out = subprocess.check_output(
        [
            "gdbus", "call", "--session",
            "--dest", "org.gnome.Mutter.DisplayConfig",
            "--object-path", "/org/gnome/Mutter/DisplayConfig",
            "--method", "org.gnome.Mutter.DisplayConfig.GetCurrentState",
        ],
        text=True,
        stderr=subprocess.DEVNULL,
    )

    # Map connector -> (current_w, current_h) from physical monitor list
    connector_sizes = {}
    conn_pat = re.compile(r"\(\('([^']+)',\s*'[^']*',\s*'[^']*',\s*'[^']*'\),\s*\[(.*?)\],\s*\{'is-builtin'", re.S)
    mode_pat = re.compile(r"\('[^']+',\s*(\d+),\s*(\d+),[^()]*?\{[^}]*?'is-current':\s*<true>")
    for cm in conn_pat.finditer(out):
        connector, modes_blob = cm.group(1), cm.group(2)
        mm = mode_pat.search(modes_blob)
        if mm:
            connector_sizes[connector] = (int(mm.group(1)), int(mm.group(2)))

    # Parse logical monitors: (x, y, scale, transform, primary, [('DP-1', ...)], {...})
    logical_pat = re.compile(
        r"\((\d+),\s*(\d+),\s*([0-9.]+),\s*(?:uint32\s+)?(\d+),\s*(true|false),\s*\[\('([^']+)'"
    )
    monitors = []
    for lm in logical_pat.finditer(out):
        x, y = int(lm.group(1)), int(lm.group(2))
        scale = float(lm.group(3)) or 1.0
        transform = int(lm.group(4))
        primary = lm.group(5) == "true"
        connector = lm.group(6)
        raw_w, raw_h = connector_sizes.get(connector, (0, 0))
        if raw_w <= 0 or raw_h <= 0:
            continue
        # Odd transforms (1, 3, 5, 7) are 90/270 degree rotations
        if transform % 2 == 1:
            raw_w, raw_h = raw_h, raw_w
        monitors.append({
            "name": connector,
            "x": x,
            "y": y,
            "w": int(round(raw_w / scale)),
            "h": int(round(raw_h / scale)),
            "primary": primary,
        })
    return monitors


def get_monitors():
    for fn in (parse_mutter_dbus, parse_xrandr):
        try:
            mons = fn()
            if mons:
                mons.sort(key=lambda m: (m["x"], m["y"]))
                return mons
        except Exception:
            continue
    return []


def main():
    monitors = get_monitors()
    payload = json.dumps({"monitors": monitors}, indent=2) + "\n"
    if len(sys.argv) > 1 and sys.argv[1] != "-":
        with open(sys.argv[1], "w", encoding="utf-8") as f:
            f.write(payload)
    else:
        sys.stdout.write(payload)


if __name__ == "__main__":
    main()
