#!/usr/bin/env python3
"""Switch to workspace 1-4 by resting a thumb on the Magic Trackpad and tapping a zone.

The top part of the pad is split into four columns, one per workspace:

    +------+------+------+------+
    |  1   |  2   |  3   |  4   |
    +------+------+------+------+
    |                           |
    |          (thumb)          |
    +---------------------------+

Put a thumb down below the zones first, then tap a column with another finger.
While the thumb stays down, each further tap switches again.

The single-touch position the other trackpad scripts read jumps between fingers,
so this follows each finger through the kernel's multitouch slots instead.
"""

import select
import subprocess
import time

from trackpad import (
    ABS_MT_POSITION_X, ABS_MT_POSITION_Y, ABS_MT_SLOT, ABS_MT_TRACKING_ID, EV_ABS, EV_SYN,
    EVENT, SYN_REPORT, axis_range, find_devices,
)

WORKSPACES = (1, 2, 3, 4)
ZONE_DEPTH = 0.37  # share of the pad's height, from the top, that holds the zones
MAX_TAP_SECONDS = 0.35
MAX_TAP_TRAVEL_MM = 3
RESCAN_SECONDS = 2


def focus_workspace(workspace):
    subprocess.Popen(
        ["hyprctl", "dispatch", f"hl.dsp.focus({{workspace={workspace}}})"],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
    )


class Pad:
    """One event device's multitouch axis ranges, in trackpad units."""

    def __init__(self, f):
        self.min_x, self.max_x, self.units_x = axis_range(f, ABS_MT_POSITION_X)
        self.min_y, self.max_y, self.units_y = axis_range(f, ABS_MT_POSITION_Y)

    def zone_at(self, x, y):
        """Returns the workspace under (x, y), or None below the zones."""
        if (y - self.min_y) / (self.max_y - self.min_y) >= ZONE_DEPTH:
            return None
        column = int((x - self.min_x) / (self.max_x - self.min_x + 1) * len(WORKSPACES))
        return WORKSPACES[min(max(column, 0), len(WORKSPACES) - 1)]

    def travel_mm(self, start, end):
        return max(abs(end[0] - start[0]) / self.units_x, abs(end[1] - start[1]) / self.units_y)


class Finger:
    def __init__(self, now):
        self.landed = now
        self.origin = None
        self.position = [None, None]


class Chord:
    """Follows every finger on one event device and spots thumb-plus-tap chords."""

    def __init__(self, pad):
        self.pad = pad
        self.slot = 0
        self.fingers = {}
        self.thumb = None  # slot of the resting thumb
        self.blocked = False  # set until every finger lifts, once a touch can't be a chord

    def handle(self, now, kind, code, value):
        if kind == EV_ABS and code == ABS_MT_SLOT:
            self.slot = value
        elif kind == EV_ABS and code == ABS_MT_TRACKING_ID:
            if value == -1:
                self.lift(now, self.slot)
            else:
                self.fingers[self.slot] = Finger(now)
        elif kind == EV_ABS and code in (ABS_MT_POSITION_X, ABS_MT_POSITION_Y):
            finger = self.fingers.get(self.slot)
            if finger:
                finger.position[code == ABS_MT_POSITION_Y] = value
        elif kind == EV_SYN and code == SYN_REPORT:
            self.frame_done()

    def frame_done(self):
        for slot, finger in self.fingers.items():
            if finger.origin is None and None not in finger.position:
                finger.origin = tuple(finger.position)
                self.landed(slot, finger)

    def landed(self, slot, finger):
        others = len(self.fingers) - 1
        if others == 0:
            in_zones = self.pad.zone_at(*finger.origin) is not None
            self.thumb = None if in_zones else slot
            self.blocked = in_zones
        elif self.thumb is None or others > 1 or self.pad.zone_at(*finger.origin) is None:
            self.blocked = True

    def lift(self, now, slot):
        finger = self.fingers.pop(slot, None)
        if not self.fingers:
            self.thumb, self.blocked = None, False
        elif slot == self.thumb:
            self.thumb, self.blocked = None, True
        elif finger and finger.origin and self.is_tap(now, finger):
            focus_workspace(self.pad.zone_at(*finger.origin))

    def is_tap(self, now, finger):
        return (
            self.thumb is not None
            and not self.blocked
            and now - finger.landed <= MAX_TAP_SECONDS
            and self.pad.travel_mm(finger.origin, finger.position) <= MAX_TAP_TRAVEL_MM
        )


def listen():
    while True:
        paths = find_devices()
        if not paths:
            time.sleep(RESCAN_SECONDS)
            continue

        files = [open(path, "rb", buffering=0) for path in paths]
        last_scan = time.monotonic()
        try:
            chords = {f: Chord(Pad(f)) for f in files}
            while True:
                ready, _, _ = select.select(files, [], [], RESCAN_SECONDS)
                for f in ready:
                    for seconds, micros, kind, code, value in EVENT.iter_unpack(f.read(EVENT.size * 64)):
                        chords[f].handle(seconds + micros / 1e6, kind, code, value)
                if time.monotonic() - last_scan > RESCAN_SECONDS:
                    last_scan = time.monotonic()
                    if find_devices() != paths:
                        break
        except OSError:
            pass  # the trackpad disconnected; scan for it again
        finally:
            for f in files:
                f.close()


if __name__ == "__main__":
    listen()
