# Validity 138a:0097 fingerprint reader on a ThinkPad T470 (Linux)

Notes, patches and scripts that got the `138a:0097` reader (sensor
55E FM209-001, type `0x00db`) working with the normal `fprintd`, starting from
a **blank sensor**.

> **This writes permanently to the sensor.** Pairing and the firmware upload
> can leave the reader unusable if they go wrong. It has been tested on **one
> laptop**. It is unofficial, comes with no warranty, and is not from Lenovo,
> Synaptics or the libfprint project.

## Result

Tested on 2026-12-25: ThinkPad T470, CachyOS (Arch), Plasma 6.8.4 on Wayland,
fprintd 1.94.5, sensor ROM 6.7.

| Step | Result |
|---|---|
| Pair a blank sensor (0 partitions) | Worked |
| Upload Lenovo's firmware (49 chunks, 50 ms pause) | Worked first time, without a cold boot |
| Enroll and match one finger | 3 of 3 matched |
| Reject six other fingers | 6 of 6 rejected |
| KDE lock screen and Plasma Login Manager | Worked |

This is a small functional test, not a measurement of false-accept rates.
Reading after suspend was not recorded separately.

## Findings

1. **The reboot after pairing was refused.** libfprint MR !626 sends the final
   reboot command (`05 02 00`) in the clear while a TLS session is open. This
   sensor answered with a TLS alert (`15 03 03 ...`, logged as status `0x0315`)
   and never left the USB bus. The pairing had already been stored, and the
   sensor worked afterwards. Patch 03 sends it over TLS, as python-validity
   does. **The changed reboot is untested on hardware**, because the sensor was
   already paired by then.
2. **Calibration did not need to be written to flash.** Enrolling and matching
   work with partition 6 empty. Patch 01 only warns about it unless
   `FP_VALIDITY_WRITE_CALIBRATION=1` is set, which was never done here.
3. **The upload worked with the 50 ms pause** from patch 02. It was not tried
   without the pause, so this does not prove that the pause is needed.
4. **An invalid ECDH key signature only caused a warning** in the base driver.
   Patch 03 refuses the sensor instead, and adds tests.
5. **`FP_DEVICE_EMULATION=1` skipped TLS and matching** in normal builds. Patch
   03 limits that to test builds (`-DVALIDITY_TEST_EMULATION`).

## Patches

They apply in order to libfprint MR !626 at commit `fa2892d9`.

| Patch | Author | Purpose |
|---|---|---|
| `01-berte-FM209-001-support` | berte | Capture support for this sensor |
| `02-guibrou-fwext-pacing-and-erase` | [Guibrou](https://github.com/Guibrou/libfprint-validity-t470) | Upload pause, and an erase mode for recovery |
| `03-local-fixes` | this repository | Findings 1, 4 and 5, and enabling `138a:0097` |

## Steps

Read every script before you run it. Needs git, meson, gcc, python3, and the
development files for glib2, libgusb, openssl, pixman, libgudev,
gobject-introspection and PAM.

1. `./build.sh` downloads the pinned sources, patches and builds them.
2. `sudo scripts/check-sensor.py` only sends three read queries. Continue with
   step 3 only if it says `BLANK`. If it says `SET UP`, the sensor is already
   paired: skip step 3, and step 4 too if the firmware is loaded.
3. `sudo scripts/stage1-pair.sh` pairs a blank sensor (**permanent**).
4. Get Lenovo's firmware, which is **not included here**, then run
   `sudo scripts/stage2-firmware.sh` (**writes to the sensor**):

   ```sh
   mkdir -p firmware/x && cd firmware
   curl -fO https://download.lenovo.com/pccbbs/mobiles/nz3gf07w.exe
   innoextract -s -d x nz3gf07w.exe
   find x -name 6_07f_lenovo_mis_qm.xpfwext -exec cp {} . \;
   sha256sum 6_07f_lenovo_mis_qm.xpfwext
   # ed2b1b5818c4072dd5c1a66e5d556888e81e3806ab0fc653164bea823ccfa2b1
   ```
5. `sudo scripts/stage3-finger-test.sh` checks one right finger and six wrong ones.
6. `sudo scripts/stage4-install.sh` (Arch only) installs `fprintd` and points
   only that service at this build. Then run
   `fprintd-enroll -f right-index-finger`. KDE's lock screen needs nothing else.
7. Optional: `sudo scripts/stage5-login-screen.sh` tests and then installs a PAM
   rule for Plasma Login Manager. A password works as before; for a finger,
   leave the password empty, press Enter and touch the sensor.

`sudo scripts/uninstall.sh` undoes steps 6 and 7 and removes the data files. It
does not unpair the sensor.

**If a firmware upload fails, do not simply retry.** Guibrou's README describes
the recovery that worked there: a full power cut, then erasing the half-written
partition.

The scripts here were moved into `scripts/` for sharing. The originals ran on
the laptop above; this layout has not been run against a sensor.

## Credits

- [libfprint MR !626](https://gitlab.freedesktop.org/libfprint/libfprint/-/merge_requests/626)
  and its authors, for the driver
- [python-validity](https://github.com/uunicorn/python-validity) by uunicorn (MIT),
  for the protocol work and the capture program
- berte and Guibrou for the patches above

This work was done with help from Claude (Anthropic).

## License

LGPL-2.1-or-later, the same as libfprint. See [LICENSE](LICENSE). This covers
the patches and the scripts. Parts of patch 01 come from python-validity,
Copyright (c) 2020 uunicorn, under the MIT License
(see [LICENSE.python-validity](LICENSE.python-validity)).

Lenovo's firmware is not included and is under Lenovo's own terms.
