#!/bin/bash
# Stage 1: install the driver's data files and pair the BLANK sensor.
# WRITES PERMANENTLY to the sensor. Does not upload firmware, does not touch
# login settings. Run with sudo.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")/.."
[ "$(id -u)" = 0 ] || { echo "Please run this with sudo."; exit 1; }
D=/usr/share/libfprint/validity
LOG=$PWD/stage1.log

# Only a sensor that is still blank right now may be paired.
out=$(scripts/check-sensor.py) || { echo "$out"; echo "Check failed; nothing written."; exit 1; }
echo "$out"
grep -q 'BLANK:' <<<"$out" || { echo "Sensor is not blank; nothing written."; exit 1; }

# With the firmware file absent, this stage cannot upload firmware.
for p in "$D" /var/lib/python-validity /var/run/python-validity /usr/share/python-validity; do
  [ ! -e "$p/6_07f_lenovo_mis_qm.xpfwext" ] || { echo "Firmware file already in $p; stopping."; exit 1; }
done

echo
echo "This permanently writes pairing data to the fingerprint sensor."
echo "Keep the charger connected. Do not close the lid or press Ctrl+C."
read -r -p "Type PAIR to continue: " a
[ "$a" = PAIR ] || { echo "Cancelled; nothing written."; exit 1; }

install -d -m 755 "$D" "$D/138a_0097"
install -m 644 validity-data/output/*.bin "$D/"
install -m 644 validity-data/output/138a_0097/*.bin "$D/138a_0097/"

trap '' INT HUP
env -u FP_VALIDITY_WRITE_CALIBRATION -u VALIDITY_FWEXT_ERASE_ONLY \
  systemd-inhibit --what=sleep:shutdown:handle-lid-switch --why="Pairing fingerprint sensor" \
  ./open-sensor >"$LOG" 2>&1 </dev/null || true
chown "${SUDO_UID:-0}:${SUDO_GID:-0}" "$LOG"
grep '^RESULT' "$LOG" || echo "No result line; see $LOG"
sleep 5
echo; echo "Sensor state now:"
scripts/check-sensor.py || true
echo "Log: $LOG"
