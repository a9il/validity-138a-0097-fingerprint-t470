#!/usr/bin/python3 -I
"""Read-only check of the 138a:0097 fingerprint sensor.

Sends exactly three queries and prints the answers:
  01     firmware (ROM) version
  3e     flash layout: is the sensor already set up?
  43 02  is the firmware extension loaded?

It never sends write, erase, reset, reboot or pairing commands, does not reset
the USB device, and changes no files. Run: sudo ./check-sensor.py
"""
import ctypes
import fcntl
import glob
import os
import struct
import sys

VID, PID = "138a", "0097"
VERSION, FLASH_INFO, FW_INFO = b"\x01", b"\x3e", b"\x43\x02"
ALLOWED = frozenset((VERSION, FLASH_INFO, FW_INFO))
EP_OUT, EP_IN = 0x01, 0x81
TIMEOUT_MS = 5000
STATUS_OK, STATUS_NO_FW = 0x0000, 0x04B0
PARTITIONS = {1: "pairing keys", 2: "firmware extension",
              4: "fingerprint database", 6: "calibration"}


class BulkTransfer(ctypes.Structure):       # struct usbdevfs_bulktransfer
    _fields_ = [("ep", ctypes.c_uint), ("len", ctypes.c_uint),
                ("timeout", ctypes.c_uint), ("data", ctypes.c_void_p)]


USBDEVFS_BULK = (3 << 30) | (ctypes.sizeof(BulkTransfer) << 16) | (ord("U") << 8) | 2
USBDEVFS_CLAIMINTERFACE = (2 << 30) | (4 << 16) | (ord("U") << 8) | 15
USBDEVFS_RELEASEINTERFACE = (2 << 30) | (4 << 16) | (ord("U") << 8) | 16


def bulk(fd, ep, buf, length):
    return fcntl.ioctl(fd, USBDEVFS_BULK,
                       BulkTransfer(ep, length, TIMEOUT_MS, ctypes.addressof(buf)))


def query(fd, cmd, transfer=bulk):
    """Send one allowed query; return (status, data)."""
    if cmd not in ALLOWED:
        raise ValueError(f"refusing to send command {cmd.hex()}")
    out = ctypes.create_string_buffer(cmd, len(cmd))
    if transfer(fd, EP_OUT, out, len(cmd)) != len(cmd):
        raise OSError("the query was not fully sent")
    buf = ctypes.create_string_buffer(4096)
    n = transfer(fd, EP_IN, buf, len(buf))
    if n < 2:
        raise OSError("the sensor's answer was too short")
    return struct.unpack_from("<H", buf.raw)[0], buf.raw[2:n]


def parse_version(d):
    f = struct.unpack_from("<LL8B", d)
    return {"build": f[1], "major": f[2], "minor": f[3], "product": f[5]}


def parse_flash(d):
    _, _, blocks, _, blocksize, _, count = struct.unpack_from("<7H", d)
    parts = [struct.unpack_from("<BBHLL", d, 14 + i * 12) for i in range(count)]
    return blocks * blocksize, parts


def parse_fw(d):
    major, minor, modules, _ = struct.unpack_from("<HHHL", d)
    return major, minor, modules


def report(ask):
    """Run the queries through ask(cmd), print results, return the verdict."""
    is_set_up = fw_loaded = None

    status, d = ask(VERSION)
    if status == STATUS_OK:
        v = parse_version(d)
        print(f"Sensor ROM version:  {v['major']}.{v['minor']} "
              f"(build {v['build']}, product {v['product']})")
    else:
        print(f"Sensor ROM version:  unknown (status 0x{status:04x})")

    status, d = ask(FLASH_INFO)
    if status == STATUS_OK:
        size, parts = parse_flash(d)
        is_set_up = len(parts) > 0
        print(f"Flash memory:        {size // 1024} KiB, {len(parts)} partitions")
        for pid, _, _, offset, psize in parts:
            print(f"    {pid}: {psize // 1024:4} KiB at 0x{offset:06x}  "
                  f"{PARTITIONS.get(pid, '')}".rstrip())
    else:
        print(f"Flash memory:        unknown (status 0x{status:04x})")

    status, d = ask(FW_INFO)
    if status == STATUS_OK:
        major, minor, modules = parse_fw(d)
        fw_loaded = True
        print(f"Firmware extension:  loaded, version {major}.{minor}, {modules} modules")
    elif status == STATUS_NO_FW:
        fw_loaded = False
        print("Firmware extension:  not loaded")
    else:
        print(f"Firmware extension:  unknown (status 0x{status:04x})")

    if is_set_up is None or (is_set_up and fw_loaded is None):
        verdict = "UNCLEAR: the sensor did not answer every query. Do not continue yet."
    elif not is_set_up:
        verdict = "BLANK: starting the driver would pair the sensor and write to it."
    elif fw_loaded:
        verdict = "SET UP, firmware loaded: lowest-risk case."
    else:
        verdict = "SET UP, but Lenovo's firmware is missing."
    print(f"\nResult: {verdict}")
    return verdict


def find_device():
    for path in glob.glob("/sys/bus/usb/devices/*/idVendor"):
        base = os.path.dirname(path)

        def attr(name):
            with open(os.path.join(base, name)) as f:
                return f.read().strip()

        if attr("idVendor") == VID and attr("idProduct") == PID:
            return f"/dev/bus/usb/{int(attr('busnum')):03}/{int(attr('devnum')):03}"
    return None


def main():
    if os.geteuid() != 0:
        sys.exit("Please run this with sudo.")
    node = find_device()
    if node is None:
        sys.exit(f"No {VID}:{PID} sensor found.")
    fd = os.open(node, os.O_RDWR | os.O_CLOEXEC)
    try:
        interface = struct.pack("I", 0)
        fcntl.ioctl(fd, USBDEVFS_CLAIMINTERFACE, interface)
        try:
            report(lambda cmd: query(fd, cmd))
        finally:
            fcntl.ioctl(fd, USBDEVFS_RELEASEINTERFACE, interface)
    except (OSError, struct.error) as e:
        sys.exit(f"Stopped: {e}. Nothing was written to the sensor.")
    finally:
        os.close(fd)


if __name__ == "__main__":
    main()
