#!/usr/bin/env python3
"""Media, volume and brightness from one-finger swipes along the Magic Trackpad's edges.

  - Swipe right or left in the thin strip along the top edge for the next or
    previous track.
  - Slide up or down along the right edge to change the volume.
  - Slide up or down along the left edge to change the brightness.

libinput only reports gestures as deltas, so Hyprland can't tell where on the
pad a swipe starts. This reads the finger's absolute position from the
trackpad's event devices instead. The pointer still moves during these swipes,
because grabbing the device would also take it away from Hyprland.
"""

import select
import subprocess
import time

from trackpad import (
    ABS_X, ABS_Y, BTN_TOOL_DOUBLETAP, BTN_TOOL_FINGER, BTN_TOOL_QUADTAP, BTN_TOOL_QUINTTAP,
    BTN_TOOL_TRIPLETAP, BTN_TOUCH, EV_ABS, EV_KEY, EV_SYN, EVENT, SYN_REPORT, axis_range,
    find_devices,
)

TOP_STRIP_MM = 6  # how far down from the top edge a track swipe may start
SIDE_STRIP_MM = 10  # how far in from the left or right edge a level slide may start
AXIS_LOCK_MM = 3  # travel before a touch counts as horizontal or vertical
TRACK_SWIPE_MM = 15
LEVEL_STEP_MM = 2
LEVEL_STEP_PERCENT = 3
RESCAN_SECONDS = 2

MULTI_FINGER_TOOLS = (BTN_TOOL_DOUBLETAP, BTN_TOOL_TRIPLETAP, BTN_TOOL_QUADTAP, BTN_TOOL_QUINTTAP)


def run(*command):
    subprocess.Popen(command, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def skip_track(command):
    # Plain playerctl picks the first player it finds, which is often a paused browser tab.
    statuses = subprocess.run(
        ["playerctl", "-a", "metadata", "-f", "{{playerInstance}} {{status}}"],
        capture_output=True, text=True,
    ).stdout.split("\n")
    playing = [line.split()[0] for line in statuses if line.endswith(" Playing")]
    run("playerctl", *(["-p", playing[0]] if playing else []), command)


def change_volume(steps):
    sign = "+" if steps > 0 else "-"
    run("wpctl", "set-volume", "-l", "1", "@DEFAULT_AUDIO_SINK@", f"{abs(steps) * LEVEL_STEP_PERCENT}%{sign}")


def change_brightness(steps):
    sign = "+" if steps > 0 else "-"
    run("brightnessctl", "-q", "-n2", "set", f"{abs(steps) * LEVEL_STEP_PERCENT}%{sign}")


class Pad:
    """One event device's axis ranges, in trackpad units."""

    def __init__(self, f):
        self.min_x, self.max_x, self.units_x = axis_range(f, ABS_X)
        self.min_y, self.max_y, self.units_y = axis_range(f, ABS_Y)

    def edges_at(self, x, y):
        return {
            edge
            for edge, distance_mm in [
                ("top", (y - self.min_y) / self.units_y),
                ("left", (x - self.min_x) / self.units_x),
                ("right", (self.max_x - x) / self.units_x),
            ]
            if distance_mm < (TOP_STRIP_MM if edge == "top" else SIDE_STRIP_MM)
        }


class Swipe:
    """One finger that landed in an edge strip, until it lifts."""

    def __init__(self, pad, edges, x, y):
        self.pad = pad
        self.edges = edges
        self.origin = (x, y)
        self.axis = None
        self.done = False
        self.level_anchor_y = y

    def move(self, x, y):
        if self.done:
            return
        dx_mm = (x - self.origin[0]) / self.pad.units_x
        dy_mm = (y - self.origin[1]) / self.pad.units_y
        if self.axis is None:
            if max(abs(dx_mm), abs(dy_mm)) < AXIS_LOCK_MM:
                return
            self.axis = "x" if abs(dx_mm) > abs(dy_mm) else "y"
            wanted_edges = {"top"} if self.axis == "x" else {"left", "right"}
            if not self.edges & wanted_edges:
                self.done = True
                return
        if self.axis == "x":
            self.skip_track(dx_mm)
        else:
            self.slide_level(y)

    def skip_track(self, dx_mm):
        if abs(dx_mm) >= TRACK_SWIPE_MM:
            skip_track("next" if dx_mm > 0 else "previous")
            self.done = True

    def slide_level(self, y):
        # Y grows downward, so moving up is a negative change.
        steps = int((self.level_anchor_y - y) / self.pad.units_y / LEVEL_STEP_MM)
        if steps == 0:
            return
        self.level_anchor_y -= steps * LEVEL_STEP_MM * self.pad.units_y
        (change_brightness if "left" in self.edges else change_volume)(steps)


class Touch:
    """Follows one event device's single-touch position and finger count."""

    def __init__(self, pad):
        self.pad = pad
        self.position = {}
        self.touching = False
        self.one_finger = False
        self.ignored = False
        self.swipe = None

    def handle(self, kind, code, value):
        if kind == EV_ABS and code in (ABS_X, ABS_Y):
            self.position[code] = value
        elif kind == EV_KEY and code == BTN_TOUCH:
            self.touching = value == 1
            if not self.touching:
                self.ignored = False
                self.swipe = None
        elif kind == EV_KEY and code == BTN_TOOL_FINGER:
            self.one_finger = value == 1
        elif kind == EV_KEY and code in MULTI_FINGER_TOOLS and value == 1:
            # A second finger means scrolling or a Hyprland gesture, and the
            # single-touch position jumps between fingers as they lift.
            self.ignored = True
            self.swipe = None
        elif kind == EV_SYN and code == SYN_REPORT:
            self.frame_done()

    def frame_done(self):
        if not self.touching or self.ignored or len(self.position) < 2:
            return
        x, y = self.position[ABS_X], self.position[ABS_Y]
        if self.swipe:
            self.swipe.move(x, y)
        elif self.one_finger and (edges := self.pad.edges_at(x, y)):
            self.swipe = Swipe(self.pad, edges, x, y)
        elif self.one_finger:
            # A touch that lands outside the strips never becomes a swipe, even if it slides into one.
            self.ignored = True


def listen():
    while True:
        paths = find_devices()
        if not paths:
            time.sleep(RESCAN_SECONDS)
            continue

        files = [open(path, "rb", buffering=0) for path in paths]
        last_scan = time.monotonic()
        try:
            touches = {f: Touch(Pad(f)) for f in files}
            while True:
                ready, _, _ = select.select(files, [], [], RESCAN_SECONDS)
                for f in ready:
                    for _, _, kind, code, value in EVENT.iter_unpack(f.read(EVENT.size * 64)):
                        touches[f].handle(kind, code, value)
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
