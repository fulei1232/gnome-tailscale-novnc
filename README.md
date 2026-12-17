# gnome-tailscale-novnc

English | [简体中文](./README_zh.md)

Access a Linux GNOME (Wayland or X11) desktop from any browser over **Tailscale Serve + noVNC** — with automatic HTTPS/WSS, zero exposed public ports, a clean toolbar wrapper, and `systemd --user` auto-start.

## Architecture

```text
Browser (Desktop / Mobile on your Tailnet)
   │  HTTPS / WSS (Tailscale auto-TLS, Tailnet-only)
   ▼
Tailscale Serve  https://<your-node>.<your-tailnet>.ts.net:10443
   │  reverse proxy -> http://127.0.0.1:6080
   ▼
websockify + noVNC  (systemd --user: remote-desktop-novnc.service)
   │  WebSocket -> raw VNC (127.0.0.1:5900)
   ▼
GNOME Remote Desktop  (systemd --user: gnome-remote-desktop.service)
```

## Features

- **Wayland-native**: Uses GNOME's built-in `gnome-remote-desktop` VNC backend (no X11/x11vnc workaround needed).
- **Private & HTTPS by default**: `websockify` listens only on `127.0.0.1:6080`; Tailscale Serve exposes it over HTTPS solely to devices in your Tailnet.
- **Clean web wrapper (`web/index.html`)**: Adds Fit Screen / 1:1 Native scaling toggle, Reconnect, Fullscreen, and Change Password controls on top of noVNC, with password kept only in `sessionStorage` for the current tab.
- **One-command setup & teardown**: `install.sh` and `uninstall.sh` manage noVNC, Python `venv` + `websockify`, `grdctl`, `systemd --user`, and `tailscale serve`.

## Prerequisites

- Linux desktop running **GNOME** with `gnome-remote-desktop` (`grdctl`)
  - Tested on Ubuntu Desktop (GNOME on Wayland)
- `python3` with `venv` (`sudo apt install python3-venv` on Debian/Ubuntu if missing)
- `curl`, `tar`, `systemd` user session
- [Tailscale](https://tailscale.com/) installed, logged in, and **MagicDNS + HTTPS Certificates** enabled in the Tailscale admin console (required by `tailscale serve`)

## Quick Start

```bash
git clone https://github.com/fulei1232/gnome-tailscale-novnc.git
cd gnome-tailscale-novnc
./install.sh
```

During installation, if your GNOME VNC password is not yet set, `install.sh` will prompt you to set one (standard VNC auth uses up to **8 characters**).

Once finished, open the URL printed by `tailscale serve status` from any device connected to your Tailnet:

```text
https://<your-node>.<your-tailnet>.ts.net:10443/
```

For local testing on the host itself, open `http://127.0.0.1:6080/`.

### Options

```text
./install.sh [OPTIONS]
  --install-dir DIR      Target directory (default: $HOME/remote-desktop)
  --novnc-version VER    noVNC release version (default: 1.5.0)
  --novnc-port PORT      Local websockify port (default: 6080)
  --vnc-port PORT        Local GNOME VNC port (default: 5900)
  --https-port PORT      Tailscale Serve HTTPS port (default: 10443)
  --skip-grd             Skip grdctl VNC configuration
  --skip-tailscale       Skip tailscale serve configuration
```

## Daily Operations

Check status and view current VNC password:

```bash
grdctl status --show-credentials
systemctl --user status gnome-remote-desktop remote-desktop-novnc
tailscale serve status
```

Change VNC password (max 8 characters for standard VNC):

```bash
grdctl vnc set-password <new-password>
```

Restart services:

```bash
systemctl --user restart gnome-remote-desktop remote-desktop-novnc
```

## Troubleshooting

### 1. `New connection has been rejected with reason: password check failed`
- The password is your **GNOME Remote Desktop VNC password**, not necessarily your Linux login password.
- Standard VNC authentication only supports up to **8 characters**. Check or reset it with `grdctl status --show-credentials` or `grdctl vnc set-password <password>`.
- Because `index.html` caches the entered password in `sessionStorage`, click **Change Password** in the top bar (instead of **Reconnect**) when retrying.

### 2. Localhost works, but another device shows `Failed to connect to server`
- `gnome-remote-desktop` only allows **1 active VNC session at a time** (its journal logs `Refusing new VNC connection: already an active session`).
- Close the browser tab on the previous device (including any `http://127.0.0.1:6080/` test tab on the host), then click **Reconnect**.
- If a stale session remains, reset it with:
  ```bash
  systemctl --user restart gnome-remote-desktop
  ```

### 3. Screen is black or refuses connection when locked
- GNOME Remote Desktop's user VNC session requires an active, unlocked GNOME desktop session.

### 4. `tailscale serve` permission denied
- Grant your user operator access once, or run `tailscale serve` with `sudo`:
  ```bash
  sudo tailscale set --operator=$USER
  tailscale serve --bg --https=10443 http://127.0.0.1:6080
  ```

## Uninstall

```bash
./uninstall.sh          # Stop & remove systemd service and Tailscale Serve rule
./uninstall.sh --purge  # Also delete $HOME/remote-desktop
```

## License

MIT — see [LICENSE](./LICENSE). Third-party components ([noVNC](https://github.com/novnc/noVNC), [websockify](https://github.com/novnc/websockify)) retain their own licenses and are downloaded at install time.
