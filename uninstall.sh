#!/usr/bin/env bash
set -euo pipefail

INSTALL_DIR="${INSTALL_DIR:-$HOME/remote-desktop}"
TS_HTTPS_PORT="${TS_HTTPS_PORT:-10443}"
SERVICE_NAME="remote-desktop-novnc.service"
PURGE=0
SKIP_TAILSCALE=0

usage() {
  cat <<EOF
Usage: ./uninstall.sh [OPTIONS]

Stop and remove the noVNC systemd user service and Tailscale Serve proxy.

Options:
  --install-dir DIR    Install directory to remove with --purge (default: \$HOME/remote-desktop)
  --https-port PORT    Tailscale Serve HTTPS port to turn off (default: 10443)
  --skip-tailscale     Do not modify Tailscale Serve config
  --purge              Also delete the install directory (\$INSTALL_DIR)
  -h, --help           Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --install-dir) INSTALL_DIR="$2"; shift 2 ;;
    --https-port) TS_HTTPS_PORT="$2"; shift 2 ;;
    --skip-tailscale) SKIP_TAILSCALE=1; shift ;;
    --purge) PURGE=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage; exit 1 ;;
  esac
done

unit_path="$HOME/.config/systemd/user/$SERVICE_NAME"
if systemctl --user list-unit-files "$SERVICE_NAME" >/dev/null 2>&1; then
  systemctl --user disable --now "$SERVICE_NAME" || true
fi
if [[ -f "$unit_path" ]]; then
  rm -f "$unit_path"
  systemctl --user daemon-reload
fi

if [[ $SKIP_TAILSCALE -eq 0 ]] && command -v tailscale >/dev/null 2>&1; then
  tailscale serve --https="$TS_HTTPS_PORT" off || true
fi

if [[ $PURGE -eq 1 ]]; then
  if [[ -n "$INSTALL_DIR" && "$INSTALL_DIR" != "/" && "$INSTALL_DIR" != "$HOME" ]]; then
    rm -rf "$INSTALL_DIR"
    echo "Removed $INSTALL_DIR"
  else
    echo "Refusing to remove unsafe path: $INSTALL_DIR" >&2
    exit 1
  fi
fi

echo "Uninstalled $SERVICE_NAME."
echo "Note: GNOME Remote Desktop VNC was left unchanged. To disable it, run: grdctl vnc disable"
