#!/usr/bin/env python3
"""Start a region screenshot with a four-finger tap or press on the Magic Trackpad.

libinput drops four-finger taps, so Hyprland never sees them. This reads the
kernel's finger count straight from the trackpad's event devices instead.

The command must open slurp, as `hyprshot -m region` does. Once slurp is on
screen, a virtual mouse button is held down so the selection starts at the
pointer. Moving one finger grows it, and lifting that finger finishes it.

Usage: four-finger-tap.py <shell command>
"""

import fcntl
import json
import os
import select
import struct
import subprocess
import sys
import time

from trackpad import (
    ABS_X, ABS_Y, BTN_LEFT, BTN_TOOL_QUADTAP, BTN_TOOL_QUINTTAP, BTN_TOUCH, EV_KEY, EV_REL,
    EV_ABS, EV_SYN, EVENT, REL_X, REL_Y, SYN_REPORT, find_devices,
)

MAX_TAP_SECONDS = 0.8
MAX_TAP_TRAVEL = 235  # trackpad units, about 5 mm at 47 units per mm
MIN_DRAG_PIXELS = 10  # pointer movement needed before lifting a finger ends the selection
SLURP_NAMESPACE = "selection"
SLURP_WAIT_SECONDS = 3
SELECTION_TIMEOUT_SECONDS = 30
POLL_SECONDS = 0.03
RESCAN_SECONDS = 2

UI_SET_EVBIT, UI_SET_KEYBIT, UI_SET_RELBIT = 0x40045564, 0x40045565, 0x40045566
UI_DEV_SETUP, UI_DEV_CREATE = 0x405C5503, 0x5501
BUS_VIRTUAL = 0x06


def cursor_position():
    output = subprocess.run(["hyprctl", "cursorpos", "-j"], capture_output=True, text=True).stdout
    position = json.loads(output)
    return position["x"], position["y"]


def slurp_is_open():
    output = subprocess.run(["hyprctl", "layers", "-j"], capture_output=True, text=True).stdout
    return any(
        layer["namespace"] == SLURP_NAMESPACE
        for monitor in json.loads(output or "{}").values()
        for level in monitor["levels"].values()
        for layer in level
    )


class VirtualButton:
    """A uinput mouse with only a left button, for pressing on slurp's behalf."""

    def __init__(self):
        self.fd = os.open("/dev/uinput", os.O_WRONLY | os.O_NONBLOCK)
        fcntl.ioctl(self.fd, UI_SET_EVBIT, EV_KEY)
        fcntl.ioctl(self.fd, UI_SET_KEYBIT, BTN_LEFT)
        # libinput only treats a device as a pointer if it can also move.
        fcntl.ioctl(self.fd, UI_SET_EVBIT, EV_REL)
        fcntl.ioctl(self.fd, UI_SET_RELBIT, REL_X)
        fcntl.ioctl(self.fd, UI_SET_RELBIT, REL_Y)
        setup = struct.pack("HHHH80sI", BUS_VIRTUAL, 0, 0, 1, b"four-finger-tap button", 0)
        fcntl.ioctl(self.fd, UI_DEV_SETUP, setup)
        fcntl.ioctl(self.fd, UI_DEV_CREATE)

    def set(self, pressed):
        os.write(self.fd, EVENT.pack(0, 0, EV_KEY, BTN_LEFT, int(pressed)))
        os.write(self.fd, EVENT.pack(0, 0, EV_SYN, SYN_REPORT, 0))


class Tap:
    """Tracks one touch, from the first finger down to the last finger up."""

    def __init__(self, start):
        self.start = start
        self.origin = None
        self.four_fingers = False
        self.too_many_fingers = False
        self.moved = False

    def set_four_fingers(self, down, position):
        # The kernel's single-finger position jumps to another finger whenever
        # one lifts, so only movement while all four rest counts as a swipe.
        if down:
            self.four_fingers = True
            self.origin = dict(position)
        else:
            self.origin = None

    def move(self, axis, value):
        if self.origin is None:
            return
        self.origin.setdefault(axis, value)
        if abs(value - self.origin[axis]) > MAX_TAP_TRAVEL:
            self.moved = True

    def is_four_finger_press(self):
        return self.origin is not None and not self.too_many_fingers and not self.moved

    def is_four_finger_tap(self, end):
        return (
            self.four_fingers
            and not self.too_many_fingers
            and not self.moved
            and end - self.start <= MAX_TAP_SECONDS
        )


class Selection:
    """One screenshot, from starting the command to releasing the virtual button."""

    def __init__(self, command, button):
        self.button = button
        self.started = time.monotonic()
        self.dragging = False
        self.drag_start = None
        self.physical_button_down = False
        subprocess.Popen(["sh", "-c", command], start_new_session=True)

    def tick(self):
        """Returns False once the selection is over."""
        elapsed = time.monotonic() - self.started
        if not self.dragging:
            # Hyprland keeps sending pointer events to the window under a held
            # physical click, so slurp can only get the press once it is released.
            if not self.physical_button_down and slurp_is_open():
                self.button.set(True)
                self.dragging = True
                self.drag_start = cursor_position()
            return elapsed < SLURP_WAIT_SECONDS or self.physical_button_down
        if elapsed > SELECTION_TIMEOUT_SECONDS:
            return self.finish()
        return True

    def touch_ended(self):
        """Lifting ends the selection only after the pointer moved, so fingers can
        be put down again after the four-finger press."""
        if not self.dragging:
            return True
        x, y = cursor_position()
        start_x, start_y = self.drag_start
        if max(abs(x - start_x), abs(y - start_y)) >= MIN_DRAG_PIXELS:
            return self.finish()
        return True

    def finish(self):
        if self.dragging:
            self.button.set(False)
        return False


def handle(event, state, path, command, button):
    seconds, micros, kind, code, value = event
    now = seconds + micros / 1e6
    taps, positions = state["taps"], state["positions"]
    tap = taps.get(path)
    position = positions.setdefault(path, {})
    selection = state.get("selection")

    if kind == EV_ABS and code in (ABS_X, ABS_Y):
        position[code] = value
        if tap:
            tap.move(code, value)
    elif kind == EV_KEY and code == BTN_TOUCH:
        if value == 1:
            taps[path] = Tap(now)
            return
        taps.pop(path, None)
        if selection:
            if not selection.touch_ended():
                state.pop("selection")
        elif tap and tap.is_four_finger_tap(now):
            state["selection"] = Selection(command, button)
    elif kind == EV_KEY and code == BTN_LEFT:
        if selection:
            selection.physical_button_down = value == 1
        elif tap and value == 1 and tap.is_four_finger_press():
            # A click can't be the start of a swipe, so a four-finger press
            # starts right away instead of waiting for the fingers to lift.
            taps.pop(path)
            selection = state["selection"] = Selection(command, button)
            selection.physical_button_down = True
    elif tap and kind == EV_KEY and code == BTN_TOOL_QUADTAP:
        tap.set_four_fingers(value == 1, position)
    elif tap and kind == EV_KEY and code == BTN_TOOL_QUINTTAP and value == 1:
        tap.too_many_fingers = True


def listen(command):
    button = VirtualButton()
    while True:
        paths = find_devices()
        if not paths:
            time.sleep(RESCAN_SECONDS)
            continue

        files = {open(path, "rb", buffering=0): path for path in paths}
        state = {"taps": {}, "positions": {}}
        last_scan = time.monotonic()
        try:
            while True:
                timeout = POLL_SECONDS if "selection" in state else RESCAN_SECONDS
                ready, _, _ = select.select(list(files), [], [], timeout)
                for f in ready:
                    data = f.read(EVENT.size * 64)
                    for event in EVENT.iter_unpack(data):
                        handle(event, state, files[f], command, button)
                if "selection" in state and not state["selection"].tick():
                    state.pop("selection")
                if time.monotonic() - last_scan > RESCAN_SECONDS:
                    last_scan = time.monotonic()
                    if find_devices() != paths:
                        break
        except OSError:
            pass  # the trackpad disconnected; scan for it again
        finally:
            if "selection" in state:
                state["selection"].finish()
            for f in files:
                f.close()


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    listen(sys.argv[1])
