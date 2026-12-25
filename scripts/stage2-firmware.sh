#!/bin/bash
# Stage 2: install Lenovo's firmware file and let the driver upload it to the
# paired sensor. WRITES to the sensor's firmware section. Does not touch login
# settings. Run with sudo.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")/.."
[ "$(id -u)" = 0 ] || { echo "Please run this with sudo."; exit 1; }
D=/usr/share/libfprint/validity
F=6_07f_lenovo_mis_qm.xpfwext
SUM=ed2b1b5818c4072dd5c1a66e5d556888e81e3806ab0fc653164bea823ccfa2b1
LOG=$PWD/stage2.log

echo "$SUM  firmware/$F" | sha256sum -c --quiet || { echo "Firmware file is not the checked one; stopping."; exit 1; }
out=$(scripts/check-sensor.py) || { echo "$out"; echo "Check failed; nothing written."; exit 1; }
echo "$out"
grep -q "SET UP, but Lenovo's firmware is missing" <<<"$out" ||
  { echo "Sensor is not in the expected state; nothing written."; exit 1; }

echo
echo "This writes Lenovo's firmware to the fingerprint sensor."
echo "Keep the charger connected. Do not close the lid or press Ctrl+C."
read -r -p "Type UPLOAD to continue: " a
[ "$a" = UPLOAD ] || { echo "Cancelled; nothing written."; exit 1; }

install -m 644 "firmware/$F" "$D/$F"
echo "$SUM  $D/$F" | sha256sum -c --quiet || { echo "Copy is wrong; stopping."; exit 1; }

trap '' INT HUP
env -u FP_VALIDITY_WRITE_CALIBRATION -u VALIDITY_FWEXT_ERASE_ONLY -u VALIDITY_FWEXT_CHUNK_DELAY_MS \
  systemd-inhibit --what=sleep:shutdown:handle-lid-switch --why="Uploading fingerprint sensor firmware" \
  ./open-sensor >"$LOG" 2>&1 </dev/null || true
chown "${SUDO_UID:-0}:${SUDO_GID:-0}" "$LOG"
grep '^RESULT' "$LOG" || echo "No result line; see $LOG"
sleep 5
echo; echo "Sensor state now:"
scripts/check-sensor.py || true
echo "Log: $LOG"
