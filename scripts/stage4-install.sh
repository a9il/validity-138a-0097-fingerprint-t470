#!/bin/bash
# Stage 4: install the official fprintd service and make it (and only it) use
# the locally built driver. Edits no PAM or login files. Undo: uninstall.sh
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")/.."
[ "$(id -u)" = 0 ] || { echo "Please run this with sudo."; exit 1; }
L=/usr/local/lib/libfprint-validity
U=/etc/systemd/system/fprintd.service.d
SRC=build/libfprint/libfprint-2.so.2.0.0

out=$(scripts/check-sensor.py) || { echo "$out"; exit 1; }
grep -q 'SET UP, firmware loaded' <<<"$out" || { echo "$out"; echo "Sensor is not ready; stopping."; exit 1; }

install -d -m 755 "$L" "$U"
install -m 755 "$SRC" "$L/libfprint-2.so.2"
cat > "$U/50-validity-driver.conf" <<EOF
# Use the locally built libfprint with Validity 138a:0097 support.
[Service]
Environment=LD_LIBRARY_PATH=$L
EOF

pacman -S --needed fprintd
systemctl daemon-reload
systemctl restart fprintd.service
sleep 2
pid=$(systemctl show -p MainPID --value fprintd.service)
if [ "$pid" != 0 ] && grep -q "$L/libfprint-2.so.2" "/proc/$pid/maps"; then
  echo "OK: fprintd is using the local driver."
else
  echo "PROBLEM: fprintd is not using the local driver. Do not enroll; paste this output."
  systemctl status fprintd.service --no-pager | head -20
  exit 1
fi
fprintd-list "${SUDO_USER:-root}" || true
