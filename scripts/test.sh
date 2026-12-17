#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

echo "1. Checking bash syntax..."
bash -n "$REPO_DIR/install.sh" "$REPO_DIR/uninstall.sh" "$REPO_DIR/scripts/test.sh"

echo "2. Checking CLI help output..."
"$REPO_DIR/install.sh" --help >/dev/null
"$REPO_DIR/uninstall.sh" --help >/dev/null

echo "3. Checking systemd template substitution..."
rendered="$(sed \
  -e 's|__INSTALL_DIR__|/opt/test-rd|g' \
  -e 's|__NOVNC_PORT__|6081|g' \
  -e 's|__VNC_PORT__|5901|g' \
  "$REPO_DIR/systemd/remote-desktop-novnc.service.tmpl")"
echo "$rendered" | grep -q 'ExecStart=/opt/test-rd/venv/bin/websockify --web /opt/test-rd 127.0.0.1:6081 127.0.0.1:5901'

echo "4. Checking templates and web assets have no hardcoded host paths or ts.net domains..."
if grep -rnE '/home/[a-zA-Z0-9_-]+|[a-zA-Z0-9-]+\.ts\.net' "$REPO_DIR/web" "$REPO_DIR/systemd"; then
  echo "FAIL: Found hardcoded user path or Tailscale domain in runtime templates!" >&2
  exit 1
fi

echo "All checks passed."
