#!/bin/bash
# Stage 3: guided finger test. Stores one test fingerprint on the sensor and
# deletes it at the end. Does not touch login settings. Run with sudo.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")/.."
[ "$(id -u)" = 0 ] || { echo "Please run this with sudo."; exit 1; }
out=$(scripts/check-sensor.py) || { echo "$out"; exit 1; }
grep -q 'SET UP, firmware loaded' <<<"$out" || { echo "$out"; echo "Sensor is not ready; stopping."; exit 1; }
rc=0
env -u FP_VALIDITY_WRITE_CALIBRATION -u VALIDITY_FWEXT_ERASE_ONLY ./finger-test "$PWD/stage3.log" || rc=$?
chown "${SUDO_UID:-0}:${SUDO_GID:-0}" stage3.log
echo "Log: $PWD/stage3.log"
exit $rc
