#!/bin/bash
# Undo stages 4 and 5: restore the normal login screen rule, delete your enrolled fingerprints, then remove fprintd, the
# local driver and its data files. The sensor stays paired. Run with sudo.
set -uo pipefail
[ "$(id -u)" = 0 ] || { echo "Please run this with sudo."; exit 1; }
P=/etc/pam.d/plasmalogin
if grep -qs LOCAL-FINGERPRINT "$P"; then rm -f "$P"; fi
if command -v fprintd-delete >/dev/null; then
  fprintd-delete "${SUDO_USER:-root}" || echo "Could not delete the fingerprints from the sensor."
fi
systemctl stop fprintd.service 2>/dev/null
pacman -Rs fprintd
rm -f /etc/systemd/system/fprintd.service.d/50-validity-driver.conf
rmdir /etc/systemd/system/fprintd.service.d 2>/dev/null
rm -f /usr/local/lib/libfprint-validity/libfprint-2.so.2
rmdir /usr/local/lib/libfprint-validity 2>/dev/null
D=/usr/share/libfprint/validity
rm -f "$D"/6_07f_lenovo_mis_qm.xpfwext "$D"/{ca_pubkey,fw_pubkey_x,fw_pubkey_y,gwk_sign,partition_sig_0090,partition_sig_standard,tls_password}.bin \
  "$D"/138a_0097/{db_write_enable,init,init_clean_slate,reset}.bin
rmdir "$D/138a_0097" "$D" /usr/share/libfprint 2>/dev/null
systemctl daemon-reload
echo "Done."
