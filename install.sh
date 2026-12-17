#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

INSTALL_DIR="${INSTALL_DIR:-$HOME/remote-desktop}"
NOVNC_VERSION="${NOVNC_VERSION:-1.5.0}"
NOVNC_PORT="${NOVNC_PORT:-6080}"
VNC_PORT="${VNC_PORT:-5900}"
VIRTUAL_DISPLAY="${VIRTUAL_DISPLAY:-1}"
VIRTUAL_VNC_PORT="${VIRTUAL_VNC_PORT:-5901}"
VIRTUAL_GEOMETRY="${VIRTUAL_GEOMETRY:-1920x1080}"
TS_HTTPS_PORT="${TS_HTTPS_PORT:-10443}"

NOVNC_SERVICE="remote-desktop-novnc.service"
VIRTUAL_SERVICE="remote-desktop-virtual.service"

WITH_VIRTUAL=0
SKIP_GRD=0
SKIP_TAILSCALE=0

usage() {
  cat <<EOF
Usage: ./install.sh [OPTIONS]

Install GNOME Remote Desktop + noVNC (websockify) + Tailscale Serve,
with multi-monitor single-screen cropping and optional isolated virtual desktop.

Options:
  --install-dir DIR        Target directory (default: \$HOME/remote-desktop)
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
  -h, --help               Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --install-dir) INSTALL_DIR="$2"; shift 2 ;;
    --novnc-version) NOVNC_VERSION="$2"; shift 2 ;;
    --novnc-port) NOVNC_PORT="$2"; shift 2 ;;
    --vnc-port) VNC_PORT="$2"; shift 2 ;;
    --https-port) TS_HTTPS_PORT="$2"; shift 2 ;;
    --with-virtual) WITH_VIRTUAL=1; shift ;;
    --virtual-display) VIRTUAL_DISPLAY="$2"; shift 2 ;;
    --virtual-port) VIRTUAL_VNC_PORT="$2"; shift 2 ;;
    --virtual-geometry) VIRTUAL_GEOMETRY="$2"; shift 2 ;;
    --skip-grd) SKIP_GRD=1; shift ;;
    --skip-tailscale) SKIP_TAILSCALE=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage; exit 1 ;;
  esac
done

require_cmd() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "Error: required command '$1' not found." >&2
    exit 1
  fi
}

require_cmd python3
require_cmd curl
require_cmd tar
require_cmd systemctl
[[ $SKIP_GRD -eq 0 ]] && require_cmd grdctl
[[ $SKIP_TAILSCALE -eq 0 ]] && require_cmd tailscale

mkdir -p "$INSTALL_DIR"
cp "$REPO_DIR/web/index.html" "$INSTALL_DIR/index.html"
cp "$REPO_DIR/scripts/export-monitors.py" "$INSTALL_DIR/export-monitors.py"
cp "$REPO_DIR/scripts/run-virtual-desktop.sh" "$INSTALL_DIR/run-virtual-desktop.sh"
chmod +x "$INSTALL_DIR/export-monitors.py" "$INSTALL_DIR/run-virtual-desktop.sh"

# Write websockify token routing table (physical GNOME VNC + privacy virtual VNC)
cat > "$INSTALL_DIR/tokens.conf" <<EOF
physical: 127.0.0.1:${VNC_PORT}
virtual: 127.0.0.1:${VIRTUAL_VNC_PORT}
EOF

# Export current monitor layout for frontend single-screen cropping
python3 "$INSTALL_DIR/export-monitors.py" "$INSTALL_DIR/monitors.json" || true

if [[ ! -f "$INSTALL_DIR/novnc/vnc.html" ]]; then
  echo "Downloading noVNC v${NOVNC_VERSION}..."
  tmp_dir="$(mktemp -d)"
  trap 'rm -rf "$tmp_dir"' EXIT
  curl -fsSL "https://github.com/novnc/noVNC/archive/refs/tags/v${NOVNC_VERSION}.tar.gz" -o "$tmp_dir/novnc.tar.gz"
  tar -xzf "$tmp_dir/novnc.tar.gz" -C "$tmp_dir"
  rm -rf "$INSTALL_DIR/novnc"
  mv "$tmp_dir/noVNC-${NOVNC_VERSION}" "$INSTALL_DIR/novnc"
  rm -rf "$tmp_dir"
  trap - EXIT
else
  echo "noVNC already present at $INSTALL_DIR/novnc, skipping download."
fi

if [[ ! -x "$INSTALL_DIR/venv/bin/websockify" ]]; then
  echo "Setting up Python venv and installing websockify..."
  python3 -m venv "$INSTALL_DIR/venv"
  "$INSTALL_DIR/venv/bin/pip" install --upgrade pip >/dev/null
  "$INSTALL_DIR/venv/bin/pip" install websockify >/dev/null
else
  echo "websockify already installed in $INSTALL_DIR/venv, skipping."
fi

if [[ $SKIP_GRD -eq 0 ]]; then
  echo "Configuring GNOME Remote Desktop (VNC)..."
  grdctl vnc enable
  grdctl vnc set-auth-method password
  grdctl vnc disable-view-only

  # Standard VNC auth uses up to 8 characters; prompt only when no password is set.
  if grdctl status 2>/dev/null | grep -A4 '^VNC:' | grep -q 'Password: (empty)'; then
    if [[ -t 0 ]]; then
      read -r -s -p "Set GNOME VNC password (max 8 chars): " vnc_pwd
      echo
      if [[ -z "$vnc_pwd" ]]; then
        echo "Warning: empty password skipped. Set one later with: grdctl vnc set-password <password>"
      else
        if [[ ${#vnc_pwd} -gt 8 ]]; then
          echo "Note: VNC protocol uses at most 8 characters."
        fi
        grdctl vnc set-password "$vnc_pwd"
      fi
    else
      echo "Note: VNC password is empty. Set it with: grdctl vnc set-password <password>"
    fi
  fi

  systemctl --user enable --now gnome-remote-desktop.service
fi

unit_dir="$HOME/.config/systemd/user"
mkdir -p "$unit_dir"

echo "Installing systemd user service: $NOVNC_SERVICE..."
sed \
  -e "s|__INSTALL_DIR__|${INSTALL_DIR}|g" \
  -e "s|__NOVNC_PORT__|${NOVNC_PORT}|g" \
  "$REPO_DIR/systemd/remote-desktop-novnc.service.tmpl" > "$unit_dir/$NOVNC_SERVICE"

if [[ $WITH_VIRTUAL -eq 1 ]]; then
  if ! command -v Xtigervnc >/dev/null 2>&1; then
    echo "Error: --with-virtual requires Xtigervnc and a lightweight desktop (e.g. xfce4 or openbox)." >&2
    echo "Install them first on Ubuntu/Debian:" >&2
    echo "  sudo apt update && sudo apt install -y tigervnc-standalone-server tigervnc-common xfce4 dbus-x11" >&2
    exit 1
  fi

  if [[ ! -f "$HOME/.vnc/passwd" ]]; then
    mkdir -p "$HOME/.vnc"
    chmod 700 "$HOME/.vnc"
    if [[ -t 0 ]] && command -v vncpasswd >/dev/null 2>&1; then
      echo "Set password for the isolated Privacy Virtual Desktop (~/.vnc/passwd):"
      vncpasswd
    else
      echo "Error: $HOME/.vnc/passwd not found. Run 'vncpasswd' first." >&2
      exit 1
    fi
  fi

  echo "Installing systemd user service: $VIRTUAL_SERVICE..."
  sed \
    -e "s|__INSTALL_DIR__|${INSTALL_DIR}|g" \
    -e "s|__VIRTUAL_DISPLAY__|${VIRTUAL_DISPLAY}|g" \
    -e "s|__VIRTUAL_VNC_PORT__|${VIRTUAL_VNC_PORT}|g" \
    -e "s|__VIRTUAL_GEOMETRY__|${VIRTUAL_GEOMETRY}|g" \
    "$REPO_DIR/systemd/remote-desktop-virtual.service.tmpl" > "$unit_dir/$VIRTUAL_SERVICE"
fi

systemctl --user daemon-reload
systemctl --user enable --now "$NOVNC_SERVICE"
systemctl --user restart "$NOVNC_SERVICE"

if [[ $WITH_VIRTUAL -eq 1 ]]; then
  systemctl --user enable --now "$VIRTUAL_SERVICE"
  systemctl --user restart "$VIRTUAL_SERVICE"
fi

if [[ $SKIP_TAILSCALE -eq 0 ]]; then
  echo "Configuring Tailscale Serve on HTTPS port ${TS_HTTPS_PORT}..."
  if ! tailscale serve --bg --https="$TS_HTTPS_PORT" "http://127.0.0.1:${NOVNC_PORT}"; then
    echo "Tailscale Serve failed (may need operator permission). Run either:" >&2
    echo "  sudo tailscale set --operator=$USER && tailscale serve --bg --https=${TS_HTTPS_PORT} http://127.0.0.1:${NOVNC_PORT}" >&2
    echo "or:" >&2
    echo "  sudo tailscale serve --bg --https=${TS_HTTPS_PORT} http://127.0.0.1:${NOVNC_PORT}" >&2
    exit 1
  fi
fi

echo
echo "Done!"
echo "Local URL:     http://127.0.0.1:${NOVNC_PORT}/"
if [[ $SKIP_TAILSCALE -eq 0 ]]; then
  echo "Tailscale Serve status:"
  tailscale serve status
fi
