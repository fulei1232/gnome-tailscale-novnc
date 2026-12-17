# gnome-tailscale-novnc

English | [简体中文](./README_zh.md)

Access a Linux GNOME (Wayland or X11) desktop from any browser over **Tailscale Serve + noVNC** — with automatic HTTPS/WSS, zero exposed public ports, **instant multi-monitor single-screen cropping**, and an optional **isolated background virtual desktop (privacy mode)** on the same URL.

## Architecture

```text
Browser (Desktop / Mobile on your Tailnet)
   │  HTTPS / WSS (Tailscale auto-TLS, Tailnet-only)
   ▼
Tailscale Serve  https://<your-node>.<your-tailnet>.ts.net:10443
   │  reverse proxy -> http://127.0.0.1:6080
   ▼
websockify + noVNC  (TokenFile routing on one port)
   ├── ?token=physical ──▶ 127.0.0.1:5900  GNOME Remote Desktop (multi-monitor + frontend crop)
   └── ?token=virtual  ──▶ 127.0.0.1:5901  TigerVNC + isolated XFCE/Openbox (privacy desktop)
```

## Features

- **Wayland-native Physical Desktop**: Uses GNOME's built-in `gnome-remote-desktop` VNC backend (no X11/x11vnc workaround needed).
- **Frontend Single-Screen Switching (0ms, no reconnect)**: Uses noVNC's `RFB` ES module and viewport clipping directly. Reads exact monitor geometry from GNOME `DisplayConfig` (`monitors.json`, with automatic Left/Right fallback for wide dual monitors) and keeps mouse coordinates pixel-accurate.
- **Privacy Virtual Desktop (optional `--with-virtual`)**: Runs a separate headless `Xtigervnc` session with an isolated `dbus-run-session` (`WAYLAND_DISPLAY` and `DBUS_SESSION_BUS_ADDRESS` unset). Nothing appears on your physical monitors, the session keeps running even if the physical screen is locked, and the desktop auto-resizes to your browser window.
- **Private & HTTPS by default**: `websockify` listens only on `127.0.0.1:6080`; Tailscale Serve exposes it over HTTPS solely to devices in your Tailnet.

## Prerequisites

- Linux desktop running **GNOME** with `gnome-remote-desktop` (`grdctl`) — tested on Ubuntu Desktop (GNOME on Wayland)
- `python3` with `venv` (`sudo apt install python3-venv` on Debian/Ubuntu if missing)
- `curl`, `tar`, `systemd` user session
- [Tailscale](https://tailscale.com/) installed, logged in, and **MagicDNS + HTTPS Certificates** enabled in the Tailscale admin console
- *(Optional, for Privacy Virtual Desktop)*:
  ```bash
  sudo apt update && sudo apt install -y tigervnc-standalone-server tigervnc-common xfce4 dbus-x11
  ```

## Quick Start

### Standard install (Physical desktop + multi-monitor cropping)

```bash
git clone https://github.com/fulei1232/gnome-tailscale-novnc.git
cd gnome-tailscale-novnc
./install.sh
```

### With Privacy Virtual Desktop enabled

```bash
sudo apt update && sudo apt install -y tigervnc-standalone-server tigervnc-common xfce4 dbus-x11
./install.sh --with-virtual
```

During installation:
- If GNOME VNC has no password yet, `install.sh` prompts for one (standard VNC auth uses up to **8 characters**).
- With `--with-virtual`, if `~/.vnc/passwd` does not exist yet, `install.sh` runs `vncpasswd` so you can set the virtual desktop password.

Open the URL printed by `tailscale serve status` from any device on your Tailnet:

```text
https://<your-node>.<your-tailnet>.ts.net:10443/
```

Use the top bar to switch between:
- **Physical** / **Privacy Virtual**
- **All** / **Screen 1** / **Screen 2** (shown automatically on multi-monitor physical desktops)
- **Fit** / **1:1**, **Reconnect**, **Fullscreen**, **Password**

### Options

```text
./install.sh [OPTIONS]
  --install-dir DIR        Target directory (default: $HOME/remote-desktop)
  --novnc-version VER      noVNC release version (default: 1.5.0)
  --novnc-port PORT        Local websockify port (default: 6080)
  --vnc-port PORT          Local GNOME VNC port (default: 5900)
  --https-port PORT        Tailscale Serve HTTPS port (default: 10443)
  --with-virtual           Enable isolated background virtual desktop (TigerVNC)
  --virtual-display NUM    X display number for virtual desktop (default: 1)
  --virtual-port PORT      Local VNC port for virtual desktop (default: 5901)
  --virtual-geometry WxH   Initial resolution for virtual desktop (default: 1920x1080)
  --skip-grd               Skip grdctl VNC configuration
  --skip-tailscale         Skip tailscale serve configuration
```

## Daily Operations

Refresh `monitors.json` if you change your physical display arrangement:

```bash
python3 ~/remote-desktop/export-monitors.py ~/remote-desktop/monitors.json
```

Check status and view current GNOME VNC password:

```bash
grdctl status --show-credentials
systemctl --user status gnome-remote-desktop remote-desktop-novnc remote-desktop-virtual
tailscale serve status
```

Change passwords:

```bash
grdctl vnc set-password <new-password>   # Physical GNOME desktop (max 8 chars)
vncpasswd                                # Privacy Virtual desktop (~/.vnc/passwd)
```

## Troubleshooting

### 1. `password check failed`
- Physical desktop uses the **GNOME Remote Desktop VNC password** (max 8 chars), not necessarily your Linux login password.
- Privacy Virtual desktop uses `~/.vnc/passwd` set via `vncpasswd`.
- Click **Password** in the top bar to clear the cached `sessionStorage` password and re-enter.

### 2. Localhost works, but another device fails on Physical desktop
- `gnome-remote-desktop` only allows **1 active VNC session at a time** (`Refusing new VNC connection: already an active session`).
- Close any other open remote desktop tab (including a localhost test tab), or reset the session:
  ```bash
  systemctl --user restart gnome-remote-desktop
  ```
- Note: **Privacy Virtual** (`Xtigervnc -AlwaysShared`) does not have this single-session restriction and keeps working even when the physical screen is locked.

### 3. `tailscale serve` permission denied
```bash
sudo tailscale set --operator=$USER
tailscale serve --bg --https=10443 http://127.0.0.1:6080
```

## Uninstall

```bash
./uninstall.sh          # Stop & remove systemd services and Tailscale Serve rule
./uninstall.sh --purge  # Also delete $HOME/remote-desktop
```

## License

MIT — see [LICENSE](./LICENSE). Third-party components ([noVNC](https://github.com/novnc/noVNC), [websockify](https://github.com/novnc/websockify)) retain their own licenses and are downloaded at install time.
