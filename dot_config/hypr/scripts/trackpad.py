"""Shared bits for scripts that read the Magic Trackpad's event devices directly."""

import fcntl
import re
import struct

DEVICE_NAME = "Apple Inc. Magic Trackpad"

EV_SYN, EV_KEY, EV_REL, EV_ABS = 0, 1, 2, 3
SYN_REPORT, REL_X, REL_Y = 0, 0, 1
ABS_X, ABS_Y = 0, 1
ABS_MT_SLOT, ABS_MT_POSITION_X, ABS_MT_POSITION_Y, ABS_MT_TRACKING_ID = 0x2F, 0x35, 0x36, 0x39
BTN_LEFT, BTN_TOUCH = 0x110, 0x14A
BTN_TOOL_FINGER, BTN_TOOL_QUINTTAP = 0x145, 0x148
BTN_TOOL_DOUBLETAP, BTN_TOOL_TRIPLETAP, BTN_TOOL_QUADTAP = 0x14D, 0x14E, 0x14F
EVENT = struct.Struct("llHHi")
ABSINFO = struct.Struct("6i")  # value, minimum, maximum, fuzz, flat, units per mm
EVIOCGABS = 0x80184540


def find_devices():
    with open("/proc/bus/input/devices") as f:
        blocks = f.read().split("\n\n")
    return sorted(
        "/dev/input/" + match.group()
        for block in blocks
        if f'Name="{DEVICE_NAME}"' in block
        for match in [re.search(r"event\d+", block)]
        if match
    )


def axis_range(f, code):
    """Returns (minimum, maximum, units per mm) for one absolute axis."""
    info = bytearray(ABSINFO.size)
    fcntl.ioctl(f, EVIOCGABS + code, info)
    _, minimum, maximum, _, _, resolution = ABSINFO.unpack(info)
    return minimum, maximum, resolution
