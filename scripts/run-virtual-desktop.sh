#!/usr/bin/env bash
set -euo pipefail

# Run an isolated headless Xvnc desktop session completely detached from physical monitors.

DISPLAY_NUM="${VIRTUAL_DISPLAY:-1}"
VNC_PORT="${VIRTUAL_VNC_PORT:-5901}"
GEOMETRY="${VIRTUAL_GEOMETRY:-1920x1080}"
PASSWD_FILE="${VIRTUAL_PASSWD_FILE:-$HOME/.vnc/passwd}"
SESSION_CMD="${VIRTUAL_SESSION_CMD:-}"

if ! command -v Xtigervnc >/dev/null 2>&1; then
  echo "Error: Xtigervnc not found. Install with: sudo apt install tigervnc-standalone-server xfce4 dbus-x11" >&2
  exit 1
fi

if [[ ! -f "$PASSWD_FILE" ]]; then
  echo "Error: VNC password file not found at $PASSWD_FILE. Run: vncpasswd" >&2
  exit 1
fi

if [[ -z "$SESSION_CMD" ]]; then
  for candidate in startxfce4 xfce4-session openbox-session fluxbox; do
    if command -v "$candidate" >/dev/null 2>&1; then
      SESSION_CMD="$candidate"
      break
    fi
  done
fi

if [[ -z "$SESSION_CMD" ]]; then
  echo "Error: no lightweight desktop/WM found (tried startxfce4, xfce4-session, openbox-session, fluxbox)." >&2
  echo "Install one (e.g. sudo apt install xfce4 dbus-x11) or set VIRTUAL_SESSION_CMD." >&2
  exit 1
fi

XVNC_PID=""
cleanup() {
  if [[ -n "$XVNC_PID" ]] && kill -0 "$XVNC_PID" 2>/dev/null; then
    kill "$XVNC_PID" 2>/dev/null || true
    wait "$XVNC_PID" 2>/dev/null || true
  fi
}
trap cleanup EXIT INT TERM

Xtigervnc ":${DISPLAY_NUM}" \
  -localhost yes \
  -rfbport "${VNC_PORT}" \
  -SecurityTypes VncAuth \
  -PasswordFile "${PASSWD_FILE}" \
  -geometry "${GEOMETRY}" \
  -depth 24 \
  -AlwaysShared \
  -desktop "Privacy Virtual Desktop" &
XVNC_PID=$!

# Wait for X11 socket to become ready
for _ in $(seq 1 50); do
  [[ -S "/tmp/.X11-unix/X${DISPLAY_NUM}" ]] && break
  if ! kill -0 "$XVNC_PID" 2>/dev/null; then
    echo "Error: Xtigervnc exited prematurely." >&2
    exit 1
  fi
  sleep 0.1
done

# Unset Wayland/D-Bus vars so apps launched here never bleed onto the physical GNOME desktop.
exec env \
  -u WAYLAND_DISPLAY \
  -u XDG_SESSION_TYPE \
  -u DBUS_SESSION_BUS_ADDRESS \
  -u GNOME_DESKTOP_SESSION_ID \
  DISPLAY=":${DISPLAY_NUM}" \
  XDG_SESSION_TYPE=x11 \
  dbus-run-session -- ${SESSION_CMD}
