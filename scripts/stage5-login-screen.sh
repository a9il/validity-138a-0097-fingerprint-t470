#!/bin/bash
# Stage 5: allow fingerprint on the login screen (Plasma Login Manager).
# Tests the new rule under a temporary name first; installs it only if every
# check passes. Creates one file: /etc/pam.d/plasmalogin
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")/.."
[ "$(id -u)" = 0 ] || { echo "Please run this with sudo."; exit 1; }
WHO=${SUDO_USER:?Run this with sudo from your own account}
T=/etc/pam.d/fp-login-test
F=/etc/pam.d/plasmalogin
[ ! -e "$F" ] || { echo "$F already exists; stopping."; exit 1; }
fprintd-list "$WHO" | grep -q -- '- #[0-9]' || { echo "No enrolled finger for $WHO; stopping."; exit 1; }

cleanup () { rm -f "$T"; faillock --user "$WHO" --reset || true; }
trap cleanup EXIT
# Same rule, without the wallet lines (the test opens no session).
grep -vE 'pam_(kwallet5|gnome_keyring)\.so' scripts/plasmalogin.pam > "$T"
chmod 644 "$T"

step () { # wanted result, instructions
  echo; echo "$2"
  local r
  if ./pam-check fp-login-test "$WHO"; then r=ACCEPTED; else r=REFUSED; fi
  [ "$r" = "$1" ] || { echo "Expected $1. Stopping: the login screen was NOT changed."; exit 1; }
  echo "  as expected"
}
step ACCEPTED "TEST 1 of 5: type your normal password. Do not touch the sensor."
step ACCEPTED "TEST 2 of 5: leave the password EMPTY, press Enter, then touch with your ENROLLED finger."
step REFUSED  "TEST 3 of 5: leave the password EMPTY, press Enter, then touch with a DIFFERENT finger."
step REFUSED  "TEST 4 of 5: type a WRONG password. Do not touch the sensor; wait about 15 seconds."
step ACCEPTED "TEST 5 of 5: type your normal password again."

install -m 644 scripts/plasmalogin.pam "$F"
echo; echo "All tests passed. Fingerprint is now enabled on the login screen."
echo "To undo: sudo rm $F"
