#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

echo "1. Checking bash and python syntax..."
bash -n "$REPO_DIR/install.sh" "$REPO_DIR/uninstall.sh" "$REPO_DIR/scripts/run-virtual-desktop.sh" "$REPO_DIR/scripts/test.sh"
python3 -c "import ast; ast.parse(open('$REPO_DIR/scripts/export-monitors.py', encoding='utf-8').read())"

echo "2. Checking CLI help output..."
"$REPO_DIR/install.sh" --help >/dev/null
"$REPO_DIR/uninstall.sh" --help >/dev/null

echo "3. Checking systemd template substitution..."
rendered_novnc="$(sed \
  -e 's|__INSTALL_DIR__|/opt/test-rd|g' \
  -e 's|__NOVNC_PORT__|6081|g' \
  "$REPO_DIR/systemd/remote-desktop-novnc.service.tmpl")"
echo "$rendered_novnc" | grep -q 'ExecStart=/opt/test-rd/venv/bin/websockify --web /opt/test-rd --token-plugin TokenFile --token-source /opt/test-rd/tokens.conf 127.0.0.1:6081'

rendered_virtual="$(sed \
  -e 's|__INSTALL_DIR__|/opt/test-rd|g' \
  -e 's|__VIRTUAL_DISPLAY__|2|g' \
  -e 's|__VIRTUAL_VNC_PORT__|5902|g' \
  -e 's|__VIRTUAL_GEOMETRY__|1920x1080|g' \
  "$REPO_DIR/systemd/remote-desktop-virtual.service.tmpl")"
echo "$rendered_virtual" | grep -q 'Environment=VIRTUAL_VNC_PORT=5902'
echo "$rendered_virtual" | grep -q 'ExecStart=/opt/test-rd/run-virtual-desktop.sh'

echo "4. Checking monitor exporter returns valid JSON..."
python3 "$REPO_DIR/scripts/export-monitors.py" | python3 -c "import json, sys; d = json.load(sys.stdin); assert isinstance(d['monitors'], list)"

echo "5. Checking templates and web assets have no hardcoded host paths or ts.net domains..."
if grep -rnE '/home/[a-zA-Z0-9_-]+|[a-zA-Z0-9-]+\.ts\.net' "$REPO_DIR/web" "$REPO_DIR/systemd"; then
  echo "FAIL: Found hardcoded user path or Tailscale domain in runtime templates!" >&2
  exit 1
fi

echo "All checks passed."
