#!/bin/bash
# Fetch the pinned sources, apply the patches, generate the data files and
# build. Run as a normal user. Does not touch the sensor or the system.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
MR_COMMIT=fa2892d9f854a811b1f160c832831858469a01fc     # libfprint MR !626
DATA_COMMIT=687c5ea51392582d5bcb1e4fa86eea0832a50c5f   # driver data v0.2.0

if [ ! -d libfprint ]; then
  git clone https://gitlab.freedesktop.org/libfprint/libfprint.git libfprint
  git -C libfprint fetch origin refs/merge-requests/626/head
  git -C libfprint checkout -q "$MR_COMMIT"
  for p in patches/*.patch; do git -C libfprint apply "../$p"; done
fi
if [ ! -d validity-data ]; then
  git clone https://gitlab.freedesktop.org/ggiesen/libfprint-validity-data.git validity-data
  git -C validity-data checkout -q "$DATA_COMMIT"
fi
make -C validity-data generate verify

OPTS=(-Ddrivers=validity -Ddoc=false -Dgtk-examples=false -Dudev_rules=disabled
      -Dudev_hwdb=disabled -Dinstalled-tests=false --buildtype=debugoptimized)
[ -d build ] || meson setup build libfprint "${OPTS[@]}"
ninja -C build
build/tests/test-validity | grep -E '^(not ok|1\.\.)' || true

PK=$(pkg-config --cflags --libs gusb gio-2.0 gio-unix-2.0)
for t in open-sensor finger-test; do
  # shellcheck disable=SC2086
  gcc -Wall "scripts/$t.c" -o "$t" -Ilibfprint -Ibuild/libfprint \
    -Lbuild/libfprint -lfprint-2 -Wl,-rpath,"$PWD/build/libfprint" $PK
done
gcc -Wall scripts/pam-check.c -o pam-check -lpam -lpam_misc
echo "Built."
