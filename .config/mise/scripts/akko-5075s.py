#!/usr/bin/env python3
"""Read, back up, restore, and remap Akko 5075S (3151:4010, device_id 1509).

Uses the RongYuan YC300/YC3121 (`rongyuan_k_rgb`) 64-byte HID feature-report
protocol over Interface 2 (Usage Page 0xFFFF, Usage 0x02, Report ID 0):
  - GET_INFOR     0x8F : device_id (u32 LE at bytes 1..4)
  - GET_PROFILE   0x85 : active profile (byte 1)
  - GET_KEYMATRIX 0x89 : 8 x 64-byte pages = 512 bytes (128 slots x 4 bytes)
  - SET_KEYMATRIX 0x09 : 9 x [header(8) + payload(56)] pages (first 504 bytes)
  - GET_FNMATRIX  0x90 : 8 x 64-byte pages = 512 bytes (Fn layers 0/1)
  - SET_FNMATRIX  0x10 : 9 x [header(8) + payload(56)] pages (first 504 bytes)
"""

from __future__ import annotations

import argparse
import datetime as dt
import fcntl
import glob
import os
import sys
import tempfile
import time
from pathlib import Path

EXPECTED_UEVENT_VID_PID = "00003151:00004010"
EXPECTED_UEVENT_IFACE = "input2"
EXPECTED_DEVICE_ID = 1509  # 0x05E5

CMD_SET_KEYMATRIX = 0x09
CMD_SET_FNMATRIX = 0x10
CMD_GET_PROFILE = 0x85
CMD_GET_KEYMATRIX = 0x89
CMD_GET_FNMATRIX = 0x90
CMD_GET_INFOR = 0x8F

REPORT_LEN = 65  # Report ID (1 byte) + 64-byte payload
MATRIX_BYTES = 512
MATRIX_WRITE_BYTES = 504
NUM_SLOTS = MATRIX_BYTES // 4

HID_NAMES = {
    0x00: "---", 0x04: "A", 0x05: "B", 0x06: "C", 0x07: "D", 0x08: "E", 0x09: "F",
    0x0A: "G", 0x0B: "H", 0x0C: "I", 0x0D: "J", 0x0E: "K", 0x0F: "L", 0x10: "M",
    0x11: "N", 0x12: "O", 0x13: "P", 0x14: "Q", 0x15: "R", 0x16: "S", 0x17: "T",
    0x18: "U", 0x19: "V", 0x1A: "W", 0x1B: "X", 0x1C: "Y", 0x1D: "Z",
    0x1E: "1", 0x1F: "2", 0x20: "3", 0x21: "4", 0x22: "5", 0x23: "6", 0x24: "7",
    0x25: "8", 0x26: "9", 0x27: "0", 0x28: "Enter", 0x29: "Esc", 0x2A: "Bspc",
    0x2B: "Tab", 0x2C: "Space", 0x2D: "Minus", 0x2E: "Equal", 0x2F: "LBrack",
    0x30: "RBrack", 0x31: "Bksl", 0x32: "NonUS#", 0x33: "Semicln", 0x34: "Apos",
    0x35: "Grave", 0x36: "Comma", 0x37: "Dot", 0x38: "Slash", 0x39: "Caps",
    0x3A: "F1", 0x3B: "F2", 0x3C: "F3", 0x3D: "F4", 0x3E: "F5", 0x3F: "F6",
    0x40: "F7", 0x41: "F8", 0x42: "F9", 0x43: "F10", 0x44: "F11", 0x45: "F12",
    0x46: "PrtSc", 0x47: "ScrLk", 0x48: "Pause", 0x49: "Ins", 0x4A: "Home",
    0x4B: "PgUp", 0x4C: "Del", 0x4D: "End", 0x4E: "PgDn",
    0x4F: "Right", 0x50: "Left", 0x51: "Down", 0x52: "Up",
    0x56: "KP-", 0x57: "KP+",
    0x64: "102ND", 0x65: "App", 0x87: "ABNT_C1(ro)",
    0xE0: "LCtrl", 0xE1: "LShift", 0xE2: "LAlt", 0xE3: "LGui",
    0xE4: "RCtrl", 0xE5: "RShift", 0xE6: "RAlt", 0xE7: "RGui",
}

KNOWN_FN_HEX = {
    "0a 0c 00 00": "Light ON/OFF",
    "0a 0a 00 00": "WASD <-> Arrows swap",
    "0a 03 00 00": "Win Lock",
    "0a 02 00 00": "Factory Reset",
    "0a 17 00 00": "Swap RCtrl/Menu",
    "0d 01 04 00": "RGB effects group 1",
    "0d 01 05 00": "RGB effects group 2",
    "0d 01 06 00": "RGB effects group 3",
    "0d 01 07 00": "RGB effects group 4",
    "0d 02 01 00": "RGB brighter",
    "0d 02 02 00": "RGB dimmer",
    "0d 03 01 00": "RGB slower",
    "0d 03 02 00": "RGB faster",
    "0d 05 00 01": "RGB dir right",
    "0d 05 00 02": "RGB dir left",
    "0d 05 01 00": "RGB cycle color",
    "0d 08 00 00": "LED strip effect",
    "0d 08 01 00": "LED strip brightness",
    "0d 08 02 00": "LED strip speed",
    "0d 08 03 00": "LED strip color/mode",
    "03 00 cd 00": "Play/Pause",
    "03 00 b6 00": "Prev Track",
    "03 00 b5 00": "Next Track",
    "03 00 e2 00": "Mute",
    "03 00 ea 00": "Vol Down",
    "03 00 e9 00": "Vol Up",
    "03 00 94 01": "File Explorer",
    "03 00 92 01": "Calculator",
    "03 00 8a 01": "Email",
    "03 00 83 01": "Media Player",
    "03 00 70 00": "Brightness Down",
    "03 00 6f 00": "Brightness Up",
    "03 00 21 02": "Search",
    "03 00 23 02": "Browser Home",
    "08 00 04 00": "Profile 1",
    "08 00 04 01": "Profile 2",
    "08 00 04 02": "Profile 3",
    "08 00 04 03": "Profile 4",
}

# Layout A: native Shift|Win|Alt bottom row + stacked [ { / ] } + ; : beside , . + standard \ |
LAYOUT_A_PATCH: dict[int, tuple[bytes, bytes, str]] = {
    5: (bytes.fromhex("00e20000"), bytes.fromhex("00e10000"), "Bottom-left: LAlt -> LShift"),
    23: (bytes.fromhex("00e10000"), bytes.fromhex("00e20000"), "Next to Space: LShift -> LAlt"),
    10: (bytes.fromhex("00003800"), bytes.fromhex("00006400"), "Left of Z: Slash -> 102ND (\\| / ?|)"),
    39: (bytes.fromhex("00003100"), bytes.fromhex("00003000"), "Right of G: Bksl -> RBrack ([{ / ())"),
    46: (bytes.fromhex("00003000"), bytes.fromhex("00003100"), "Right of B: RBrack -> Bksl (]} / [])"),
    52: (bytes.fromhex("00006400"), bytes.fromhex("00003800"), "Left of N: 102ND -> Slash (;:/ '\")"),
}

# Align fn=0 lighting stragglers with Layout A key positions
FN_ALIGN_LAYOUT_A_PATCH: dict[int, tuple[bytes, bytes, str]] = {
    57: (bytes.fromhex("0a0c0000"), bytes.fromhex("00000000"), "Clear Light ON/OFF from J"),
    69: (bytes.fromhex("00000000"), bytes.fromhex("0a0c0000"), "Move Light ON/OFF to L"),
    67: (bytes.fromhex("0d030100"), bytes.fromhex("00000000"), "Clear RGB slower from 8"),
    37: (bytes.fromhex("00000000"), bytes.fromhex("0d030100"), "Move RGB slower to Minus"),
    73: (bytes.fromhex("0d030200"), bytes.fromhex("00000000"), "Clear RGB faster from 9"),
    43: (bytes.fromhex("00005700"), bytes.fromhex("0d030200"), "Move RGB faster to Equal (replaces KP+)"),
    5: (bytes.fromhex("0d080000"), bytes.fromhex("00000000"), "Clear LED strip effect from LShift"),
    3: (bytes.fromhex("00000000"), bytes.fromhex("0d080000"), "Move LED strip effect to LCtrl"),
}


def hidiocsfeature(length: int) -> int:
    return 0xC0004806 | (length << 16)


def hidiocgfeature(length: int) -> int:
    return 0xC0004807 | (length << 16)


def build_bit7(payload: list[int]) -> bytearray:
    buf = bytearray(REPORT_LEN)
    buf[0] = 0x00
    for i, b in enumerate(payload):
        buf[1 + i] = b & 0xFF
    buf[8] = (0xFF - (sum(buf[1:8]) & 0xFF)) & 0xFF
    return buf


def build_paged_packet(cmd: int, index: int, page: int, chunk: bytes) -> bytearray:
    buf = bytearray(REPORT_LEN)
    buf[0] = 0x00
    header = [cmd, index, 0xF8, 0x01, page, 0x00, 0x00, 0x00]
    header[7] = (0xFF - (sum(header[:7]) & 0xFF)) & 0xFF
    buf[1:9] = bytes(header)
    padded = chunk.ljust(56, b"\x00")[:56]
    buf[9:65] = padded
    return buf


def find_hidraw() -> str:
    for sys_path in sorted(glob.glob("/sys/class/hidraw/hidraw*")):
        uevent_path = Path(sys_path) / "device" / "uevent"
        if not uevent_path.is_file():
            continue
        uevent = uevent_path.read_text(errors="replace")
        if EXPECTED_UEVENT_VID_PID in uevent and EXPECTED_UEVENT_IFACE in uevent:
            return f"/dev/{Path(sys_path).name}"
    raise RuntimeError(
        f"Akko 5075S vendor config interface ({EXPECTED_UEVENT_VID_PID}, {EXPECTED_UEVENT_IFACE}) not found"
    )


def ioctl_feature(fd: int, op: int, buf: bytearray, label: str) -> None:
    rc = fcntl.ioctl(fd, op, buf)
    if rc != len(buf):
        raise RuntimeError(f"{label} short transfer: got {rc} bytes, expected {len(buf)}")


def xfer_feature(fd: int, req: bytearray, wait_s: float = 0.05) -> bytes:
    ioctl_feature(fd, hidiocsfeature(REPORT_LEN), req, "HIDIOCSFEATURE")
    time.sleep(wait_s)
    resp = bytearray(REPORT_LEN)
    resp[0] = 0x00
    ioctl_feature(fd, hidiocgfeature(REPORT_LEN), resp, "HIDIOCGFEATURE")
    return bytes(resp[1:])


def query_echo(fd: int, payload: list[int], retries: int = 4) -> bytes | None:
    cmd = payload[0]
    req = build_bit7(payload)
    for _ in range(retries):
        data = xfer_feature(fd, req, wait_s=0.06)
        if data[0] == cmd:
            return data
    return None


def verify_device(fd: int) -> int:
    info = query_echo(fd, [CMD_GET_INFOR])
    if info is None:
        raise RuntimeError("No echo response from GET_INFOR (0x8F)")
    dev_id = int.from_bytes(info[1:5], "little")
    if dev_id != EXPECTED_DEVICE_ID:
        raise RuntimeError(
            f"Unexpected device_id={dev_id} (0x{dev_id:04x}); expected {EXPECTED_DEVICE_ID} (0x{EXPECTED_DEVICE_ID:04x})"
        )
    return dev_id


def detect_profile(fd: int) -> int:
    resp = query_echo(fd, [CMD_GET_PROFILE])
    if resp is not None and resp[1] in (0, 1, 2, 3):
        return resp[1]
    raise RuntimeError(
        "Failed to detect active profile via GET_PROFILE (0x85); pass --profile <0-3> explicitly."
    )


def read_paged_once(fd: int, read_cmd: int, index: int) -> bytes:
    out = bytearray()
    for page in range(8):
        req = build_bit7([read_cmd, index, page])
        data = xfer_feature(fd, req, wait_s=0.05)
        out.extend(data)
    return bytes(out)


def read_paged_verified(fd: int, read_cmd: int, index: int, attempts: int = 3) -> bytes:
    for _ in range(attempts):
        a = read_paged_once(fd, read_cmd, index)
        b = read_paged_once(fd, read_cmd, index)
        if a == b and len(a) == MATRIX_BYTES:
            return a
        time.sleep(0.05)
    raise RuntimeError(
        f"Double-read verification failed after {attempts} attempts (unstable HID read)"
    )


def write_paged(fd: int, write_cmd: int, index: int, matrix: bytes, settle_s: float = 1.0) -> None:
    if len(matrix) != MATRIX_BYTES:
        raise ValueError(f"Expected {MATRIX_BYTES}-byte matrix, got {len(matrix)}")
    for page in range(9):
        start = page * 56
        chunk = matrix[start : start + 56]
        pkt = build_paged_packet(write_cmd, index, page, chunk)
        ioctl_feature(fd, hidiocsfeature(REPORT_LEN), pkt, f"HIDIOCSFEATURE page {page}")
        time.sleep(0.025)
    time.sleep(settle_s)


def fmt_fn(b: bytes) -> str:
    hx = b.hex(" ")
    if hx in KNOWN_FN_HEX:
        return KNOWN_FN_HEX[hx]
    if b[0] == 0 and b[2]:
        if b[3]:
            return f"HID {HID_NAMES.get(b[2], hex(b[2]))} + {HID_NAMES.get(b[3], hex(b[3]))}"
        return f"HID {HID_NAMES.get(b[2], hex(b[2]))}"
    return fmt_slot(b)


def fmt_slot(b: bytes) -> str:
    t, m, k, k2 = b[0], b[1], b[2], b[3]
    if b == b"\x00\x00\x00\x00":
        return ""
    if t == 0:
        if m and not k:
            return HID_NAMES.get(m, f"mod:0x{m:02x}")
        if not m and k:
            return HID_NAMES.get(k, f"0x{k:02x}")
        return f"0x{m:02x}+{HID_NAMES.get(k, f'0x{k:02x}')}"
    return f"t{t}:{m:02x},{k:02x},{k2:02x}"


def print_matrix(matrix: bytes) -> None:
    for row in range(6):
        cells = []
        for col in range(21):
            idx = col * 6 + row
            s = fmt_slot(matrix[idx * 4 : idx * 4 + 4])
            if s:
                cells.append(f"[{idx:03d}]{s}")
        print(f"Row {row}: " + "  ".join(cells))


def print_fn_matrix(fn_matrix: bytes, base_matrix: bytes) -> None:
    for idx in range(NUM_SLOTS):
        s = fn_matrix[idx * 4 : idx * 4 + 4]
        if s != b"\x00\x00\x00\x00":
            base_s = fmt_slot(base_matrix[idx * 4 : idx * 4 + 4]) or "empty"
            print(
                f"  [{idx:03d}] (c{idx // 6:02d},r{idx % 6}) base={base_s:<11} | "
                f"{s.hex(' ')}  {fmt_fn(s)}"
            )


def print_diff(before: bytes, after: bytes, *, is_fn: bool = False) -> int:
    fmt = fmt_fn if is_fn else fmt_slot
    changed = 0
    for idx in range(NUM_SLOTS):
        b0 = before[idx * 4 : idx * 4 + 4]
        b1 = after[idx * 4 : idx * 4 + 4]
        if b0 != b1:
            changed += 1
            print(
                f"  slot [{idx:03d}] (col={idx // 6:2d}, row={idx % 6}): "
                f"{b0.hex(' ')} ({fmt(b0) or 'empty'}) -> "
                f"{b1.hex(' ')} ({fmt(b1) or 'empty'})"
            )
    return changed


def save_backup(matrix: bytes, backup_dir: Path, label: str, index: int) -> Path:
    backup_dir.mkdir(parents=True, exist_ok=True)
    ts = dt.datetime.now().strftime("%Y%m%d-%H%M%S")
    path = backup_dir / f"akko-5075s-{label}{index}-{ts}.bin"
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    try:
        view = memoryview(matrix)
        written = 0
        while written < len(view):
            n = os.write(fd, view[written:])
            if n <= 0:
                raise OSError(f"Short backup write to {path}: {written}/{len(view)} bytes")
            written += n
        os.fsync(fd)
    except Exception:
        os.close(fd)
        path.unlink(missing_ok=True)
        raise
    os.close(fd)
    return path


def apply_and_verify(
    fd: int,
    write_cmd: int,
    read_cmd: int,
    label: str,
    index: int,
    current: bytes,
    target: bytes,
    backup_dir: Path,
    settle_s: float = 1.0,
) -> None:
    backup_path = save_backup(current, backup_dir, label, index)
    print(f"Saved 512-byte backup: {backup_path}")
    print(f"Writing 9 paged packets via 0x{write_cmd:02X}...")
    write_paged(fd, write_cmd, index, target, settle_s=settle_s)
    print(f"Verifying read-back via 0x{read_cmd:02X}...")
    readback = read_paged_verified(fd, read_cmd, index)
    if readback[:MATRIX_WRITE_BYTES] != target[:MATRIX_WRITE_BYTES]:
        mismatches = [
            i for i in range(MATRIX_WRITE_BYTES) if readback[i] != target[i]
        ]
        print(
            f"ERROR: Read-back mismatch at {len(mismatches)} byte(s), "
            f"first offsets: {mismatches[:16]}",
            file=sys.stderr,
        )
        print_diff(target, readback, is_fn=(read_cmd == CMD_GET_FNMATRIX))
        raise RuntimeError(f"Read-back verification failed (backup preserved at {backup_path})")
    print(f"OK: Verified {MATRIX_WRITE_BYTES}/{MATRIX_WRITE_BYTES} bytes identical on chip.")


def default_backup_dir() -> Path:
    xdg_state = os.environ.get("XDG_STATE_HOME")
    base = Path(xdg_state) if xdg_state else Path.home() / ".local" / "state"
    return base / "akko-5075s"


def open_verified_device(dev_arg: str | None) -> tuple[int, int, str, int]:
    path = os.path.realpath(dev_arg or find_hidraw())
    uevent_path = Path(f"/sys/class/hidraw/{Path(path).name}/device/uevent")
    if not uevent_path.is_file():
        raise RuntimeError(f"Cannot verify sysfs uevent for {path}")
    uevent = uevent_path.read_text(errors="replace")
    if EXPECTED_UEVENT_VID_PID not in uevent or EXPECTED_UEVENT_IFACE not in uevent:
        raise RuntimeError(f"{path} is not {EXPECTED_UEVENT_VID_PID} {EXPECTED_UEVENT_IFACE}")
    if os.environ.get("XDG_RUNTIME_DIR"):
        lock_dir = Path(os.environ["XDG_RUNTIME_DIR"])
    else:
        lock_dir = Path(tempfile.gettempdir()) / f"akko-5075s-{os.getuid()}"
        lock_dir.mkdir(mode=0o700, parents=True, exist_ok=True)
    lock_path = lock_dir / f"akko-5075s-{Path(path).name}.lock"
    lock_fd = os.open(lock_path, os.O_CREAT | os.O_RDWR, 0o600)
    try:
        fcntl.flock(lock_fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        os.close(lock_fd)
        raise RuntimeError(f"Another akko-5075s operation holds lock {lock_path}") from None
    except Exception:
        os.close(lock_fd)
        raise
    try:
        fd = os.open(path, os.O_RDWR)
    except Exception:
        os.close(lock_fd)
        raise
    try:
        dev_id = verify_device(fd)
    except Exception:
        os.close(fd)
        os.close(lock_fd)
        raise
    return fd, lock_fd, path, dev_id


def main() -> int:
    parser = argparse.ArgumentParser(description="Akko 5075S (3151:4010) Linux keymatrix tool")
    parser.add_argument("--dev", help="Explicit /dev/hidrawX path (auto-detected by default)")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_dump = sub.add_parser("dump", help="Double-read and print current hardware keymatrix")
    p_dump.add_argument("--profile", type=int, choices=range(4))
    p_dump.add_argument("--out", type=Path, help="Optional path to save raw 512-byte backup")

    p_la = sub.add_parser("apply-layout-a", help="Preview or flash Layout A (6 slots)")
    p_la.add_argument("--profile", type=int, choices=range(4))
    p_la.add_argument("--apply", action="store_true", help="Actually write flash (default: dry-run)")
    p_la.add_argument("--force", action="store_true", help="Skip expected-before slot check")
    p_la.add_argument("--backup-dir", type=Path, default=default_backup_dir())

    p_res = sub.add_parser("restore", help="Restore a 512-byte keymatrix backup")
    p_res.add_argument("backup", type=Path)
    p_res.add_argument("--profile", type=int, choices=range(4))
    p_res.add_argument("--apply", action="store_true", help="Actually write flash (default: dry-run)")
    p_res.add_argument("--backup-dir", type=Path, default=default_backup_dir())

    p_set = sub.add_parser("set-slot", help="Set a single 4-byte matrix slot (hex)")
    p_set.add_argument("idx", type=int)
    p_set.add_argument("hex4", help="4-byte hex string, e.g. 00e10000 or '00 e1 00 00'")
    p_set.add_argument("--profile", type=int, choices=range(4))
    p_set.add_argument("--apply", action="store_true", help="Actually write flash (default: dry-run)")
    p_set.add_argument("--backup-dir", type=Path, default=default_backup_dir())

    p_fnd = sub.add_parser("fn-dump", help="Double-read and print an Fn layer matrix")
    p_fnd.add_argument("--fn", type=int, choices=(0, 1), default=0)
    p_fnd.add_argument("--profile", type=int, choices=range(4))
    p_fnd.add_argument("--out", type=Path, help="Optional path to save raw 512-byte Fn backup")

    p_fna = sub.add_parser("fn-align-layout-a", help="Preview or flash fn=0 straggler moves for Layout A")
    p_fna.add_argument("--fn", type=int, choices=(0, 1), default=0)
    p_fna.add_argument("--apply", action="store_true", help="Actually write flash (default: dry-run)")
    p_fna.add_argument("--force", action="store_true", help="Skip expected-before slot check")
    p_fna.add_argument("--backup-dir", type=Path, default=default_backup_dir())

    p_fns = sub.add_parser("fn-set", help="Set a single 4-byte Fn matrix slot (hex)")
    p_fns.add_argument("idx", type=int)
    p_fns.add_argument("hex4", help="4-byte hex string, e.g. 0a0c0000 or '0a 0c 00 00'")
    p_fns.add_argument("--fn", type=int, choices=(0, 1), default=0)
    p_fns.add_argument("--apply", action="store_true", help="Actually write flash (default: dry-run)")
    p_fns.add_argument("--backup-dir", type=Path, default=default_backup_dir())

    p_fnr = sub.add_parser("fn-restore", help="Restore a 512-byte Fn matrix backup")
    p_fnr.add_argument("backup", type=Path)
    p_fnr.add_argument("--fn", type=int, choices=(0, 1), default=0)
    p_fnr.add_argument("--apply", action="store_true", help="Actually write flash (default: dry-run)")
    p_fnr.add_argument("--backup-dir", type=Path, default=default_backup_dir())

    args = parser.parse_args()
    fd, lock_fd, path, dev_id = open_verified_device(args.dev)
    try:
        if args.cmd.startswith("fn-"):
            fn_idx = args.fn
            print(f"Device: {path} (device_id={dev_id} / 0x{dev_id:04x}, fn={fn_idx})")
            current = read_paged_verified(fd, CMD_GET_FNMATRIX, fn_idx)
            print("Double-read verification: OK (512/512 bytes matched)")

            if args.cmd == "fn-dump":
                profile = args.profile if args.profile is not None else detect_profile(fd)
                base = read_paged_verified(fd, CMD_GET_KEYMATRIX, profile)
                print_fn_matrix(current, base)
                if args.out:
                    args.out.parent.mkdir(parents=True, exist_ok=True)
                    args.out.write_bytes(current)
                    print(f"Wrote {len(current)} bytes to {args.out}")
                return 0

            if args.cmd == "fn-align-layout-a":
                target = bytearray(current)
                for idx, (exp_before, exp_after, desc) in FN_ALIGN_LAYOUT_A_PATCH.items():
                    cur_slot = current[idx * 4 : idx * 4 + 4]
                    if not args.force and cur_slot not in (exp_before, exp_after):
                        raise RuntimeError(
                            f"Fn slot [{idx:03d}] ({desc}) unexpected current value {cur_slot.hex(' ')}; "
                            f"expected {exp_before.hex(' ')} (or {exp_after.hex(' ')} if already flashed). "
                            f"Re-run with --force only if you verified this intentionally."
                        )
                    target[idx * 4 : idx * 4 + 4] = exp_after
                print("Diff for fn-align-layout-a:")
                n = print_diff(current, bytes(target), is_fn=True)
                if n == 0:
                    print("  (already aligned — nothing to write)")
                    return 0
                if not args.apply:
                    print("Dry-run only (pass --apply to write flash).")
                    return 0
                apply_and_verify(
                    fd,
                    CMD_SET_FNMATRIX,
                    CMD_GET_FNMATRIX,
                    "fn",
                    fn_idx,
                    current,
                    bytes(target),
                    args.backup_dir,
                    settle_s=1.2,
                )
                return 0

            if args.cmd == "fn-restore":
                target = args.backup.read_bytes()
                if len(target) != MATRIX_BYTES:
                    raise RuntimeError(f"Backup {args.backup} must be {MATRIX_BYTES} bytes, got {len(target)}")
                print(f"Diff to restore Fn matrix from {args.backup}:")
                n = print_diff(current, target, is_fn=True)
                if n == 0:
                    print("  (already matches backup — nothing to write)")
                    return 0
                if not args.apply:
                    print("Dry-run only (pass --apply to write flash).")
                    return 0
                apply_and_verify(
                    fd,
                    CMD_SET_FNMATRIX,
                    CMD_GET_FNMATRIX,
                    "fn",
                    fn_idx,
                    current,
                    target,
                    args.backup_dir,
                    settle_s=1.2,
                )
                return 0

            if args.cmd == "fn-set":
                if not (0 <= args.idx < MATRIX_WRITE_BYTES // 4):
                    raise RuntimeError(f"Slot index must be 0..{MATRIX_WRITE_BYTES // 4 - 1}")
                val = bytes.fromhex(args.hex4.replace(" ", ""))
                if len(val) != 4:
                    raise RuntimeError(f"Expected 4 bytes in hex4, got {len(val)}")
                target = bytearray(current)
                target[args.idx * 4 : args.idx * 4 + 4] = val
                print("Diff:")
                n = print_diff(current, bytes(target), is_fn=True)
                if n == 0:
                    print("  (no change — nothing to write)")
                    return 0
                if not args.apply:
                    print("Dry-run only (pass --apply to write flash).")
                    return 0
                apply_and_verify(
                    fd,
                    CMD_SET_FNMATRIX,
                    CMD_GET_FNMATRIX,
                    "fn",
                    fn_idx,
                    current,
                    bytes(target),
                    args.backup_dir,
                    settle_s=1.2,
                )
                return 0

        profile = args.profile if args.profile is not None else detect_profile(fd)
        print(f"Device: {path} (device_id={dev_id} / 0x{dev_id:04x}, profile={profile})")
        current = read_paged_verified(fd, CMD_GET_KEYMATRIX, profile)
        print("Double-read verification: OK (512/512 bytes matched)")

        if args.cmd == "dump":
            print_matrix(current)
            if args.out:
                args.out.parent.mkdir(parents=True, exist_ok=True)
                args.out.write_bytes(current)
                print(f"Wrote {len(current)} bytes to {args.out}")
            return 0

        if args.cmd == "apply-layout-a":
            target = bytearray(current)
            for idx, (exp_before, exp_after, desc) in LAYOUT_A_PATCH.items():
                cur_slot = current[idx * 4 : idx * 4 + 4]
                if not args.force and cur_slot not in (exp_before, exp_after):
                    raise RuntimeError(
                        f"Slot [{idx:03d}] ({desc}) unexpected current value {cur_slot.hex(' ')}; "
                        f"expected {exp_before.hex(' ')} (or {exp_after.hex(' ')} if already flashed). "
                        f"Re-run with --force only if you verified this intentionally."
                    )
                target[idx * 4 : idx * 4 + 4] = exp_after
            print("Diff for Layout A:")
            n = print_diff(current, bytes(target))
            if n == 0:
                print("  (already matches Layout A — nothing to write)")
                return 0
            if not args.apply:
                print("Dry-run only (pass --apply to write flash).")
                return 0
            apply_and_verify(
                fd, CMD_SET_KEYMATRIX, CMD_GET_KEYMATRIX, "profile", profile, current, bytes(target), args.backup_dir
            )
            return 0

        if args.cmd == "restore":
            target = args.backup.read_bytes()
            if len(target) != MATRIX_BYTES:
                raise RuntimeError(f"Backup {args.backup} must be {MATRIX_BYTES} bytes, got {len(target)}")
            print(f"Diff to restore {args.backup}:")
            n = print_diff(current, target)
            if n == 0:
                print("  (already matches backup — nothing to write)")
                return 0
            if not args.apply:
                print("Dry-run only (pass --apply to write flash).")
                return 0
            apply_and_verify(
                fd, CMD_SET_KEYMATRIX, CMD_GET_KEYMATRIX, "profile", profile, current, target, args.backup_dir
            )
            return 0

        if args.cmd == "set-slot":
            if not (0 <= args.idx < MATRIX_WRITE_BYTES // 4):
                raise RuntimeError(f"Slot index must be 0..{MATRIX_WRITE_BYTES // 4 - 1}")
            val = bytes.fromhex(args.hex4.replace(" ", ""))
            if len(val) != 4:
                raise RuntimeError(f"Expected 4 bytes in hex4, got {len(val)}")
            target = bytearray(current)
            target[args.idx * 4 : args.idx * 4 + 4] = val
            print("Diff:")
            n = print_diff(current, bytes(target))
            if n == 0:
                print("  (no change — nothing to write)")
                return 0
            if not args.apply:
                print("Dry-run only (pass --apply to write flash).")
                return 0
            apply_and_verify(
                fd, CMD_SET_KEYMATRIX, CMD_GET_KEYMATRIX, "profile", profile, current, bytes(target), args.backup_dir
            )
            return 0

        return 1
    finally:
        os.close(fd)
        os.close(lock_fd)


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        raise SystemExit(1)
