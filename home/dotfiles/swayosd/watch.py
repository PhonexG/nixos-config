"""Show master-volume/backlight changes without replacing any existing controls.

100% event-driven (0 idle CPU wakeups):
- PulseAudio events (`pactl subscribe`) drive audio OSD updates.
- udev backlight events (`udevadm monitor --udev --subsystem-match=backlight`) drive brightness OSD updates.
SwayOSD only renders feedback: this observer never writes audio or backlight state.
"""

import math
import os
from pathlib import Path
import re
import selectors
import subprocess
import sys
import time


AUDIO_EVENT = re.compile(rb"Event '(?:change|new|remove)' on (?:sink|server) #")
MIC_EVENT = re.compile(rb"Event '(?:change|new|remove)' on (?:source|server) #")
AUDIO_COALESCE = 0.02
MIC_COALESCE = 0.02
BRIGHTNESS_COALESCE = 0.02


class EventSchedule:
    """Read the first event immediately; coalesce rapid bursts without idle polling."""

    def __init__(self, interval):
        self.interval = interval
        self.deadline = None
        self.ready_at = 0.0

    def queue(self, now):
        if self.deadline is None:
            self.deadline = max(now, self.ready_at)

    def complete(self, now):
        self.deadline = None
        self.ready_at = now + self.interval


def audio_state():
    result = subprocess.run(
        ["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"],
        capture_output=True, text=True, timeout=2, check=False,
    )
    match = re.fullmatch(r"Volume:\s+([0-9]+(?:\.[0-9]+)?)(\s+\[MUTED\])?\s*", result.stdout)
    if result.returncode or not match:
        return None
    volume = round(float(match[1]), 2)
    return (volume, bool(match[2])) if math.isfinite(volume) else None


def mic_state():
    result = subprocess.run(
        ["wpctl", "get-volume", "@DEFAULT_AUDIO_SOURCE@"],
        capture_output=True, text=True, timeout=2, check=False,
    )
    match = re.fullmatch(r"Volume:\s+([0-9]+(?:\.[0-9]+)?)(\s+\[MUTED\])?\s*", result.stdout)
    if result.returncode or not match:
        return None
    volume = round(float(match[1]), 2)
    return (volume, bool(match[2])) if math.isfinite(volume) else None


def read_text(path):
    try:
        return path.read_text().strip()
    except OSError:
        return ""


def backlight_device(root=Path("/sys/class/backlight")):
    devices = sorted(path for path in root.glob("*")
                     if (path / "brightness").is_file() and (path / "max_brightness").is_file())
    return next((path for path in devices if read_text(path / "type") == "raw"),
                next(iter(devices), None))


def brightness_state(device):
    if device is None:
        return None
    try:
        current = int(read_text(device / "brightness"))
        maximum = int(read_text(device / "max_brightness"))
        return (current, maximum) if maximum > 0 else None
    except ValueError:
        return None


def audio_feedback(state):
    volume, muted = state
    percent = round(volume * 100)
    level = "muted" if muted or percent == 0 else (
        "low" if percent <= 33 else "medium" if percent <= 66 else "high")
    return ("progress", f"audio-volume-{level}-symbolic", 0.0 if muted else volume,
            "Muted" if muted else f"{percent}%")


def mic_mute_feedback(state):
    volume, muted = state
    if muted:
        return ("message", "microphone-sensitivity-muted-symbolic", "Mic Off")
    return ("message", "microphone-sensitivity-high-symbolic", f"Mic {round(volume * 100)}%")


def mic_volume_feedback(state):
    volume, muted = state
    percent = round(volume * 100)
    level = "muted" if muted or percent == 0 else (
        "low" if percent <= 33 else "medium" if percent <= 66 else "high")
    return ("progress", f"microphone-sensitivity-{level}-symbolic",
            0.0 if muted else min(1.0, max(0.0, volume)),
            "Mic Off" if muted else f"{percent}%")


def brightness_feedback(state):
    current, maximum = state
    fraction = current / maximum
    return ("progress", "display-brightness-symbolic", fraction, f"{round(fraction * 100)}%")


def show_feedback(feedback):
    kind = feedback[0]
    if kind == "message":
        _, icon, text = feedback
        cmd = ["swayosd-client", "--custom-icon", icon, "--custom-message", text]
    else:
        _, icon, fraction, text = feedback
        # SwayOSD 0.2.1/GLib omits a zero-valued double from its parsed options.
        progress = min(1.0, max(0.0001, fraction))
        cmd = [
            "swayosd-client", "--custom-icon", icon,
            "--custom-progress", f"{progress:.4f}",
            "--custom-progress-text", text,
        ]
    result = subprocess.run(cmd, capture_output=True, text=True, timeout=2, check=False)
    if result.returncode:
        print(f"OSD unavailable: {result.stderr.strip()}", file=sys.stderr, flush=True)


def stop_proc(proc):
    if proc is None:
        return
    proc.terminate()
    try:
        proc.wait(timeout=2)
    except subprocess.TimeoutExpired:
        proc.kill()
        proc.wait()


def main():
    device = backlight_device()
    previous_audio = audio_state()
    previous_mic = mic_state()
    previous_brightness = brightness_state(device)
    audio_sched = EventSchedule(AUDIO_COALESCE)
    mic_sched = EventSchedule(MIC_COALESCE)
    bright_sched = EventSchedule(BRIGHTNESS_COALESCE)
    audio_buf = b""
    udev_buf = b""
    env = dict(os.environ, LC_ALL="C")

    audio_proc = subprocess.Popen(["pactl", "subscribe"], stdout=subprocess.PIPE, env=env)
    udev_proc = subprocess.Popen(
        ["udevadm", "monitor", "--udev", "--subsystem-match=backlight"],
        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, env=env,
    )

    try:
        with selectors.DefaultSelector() as selector:
            selector.register(audio_proc.stdout, selectors.EVENT_READ, data="audio")
            selector.register(udev_proc.stdout, selectors.EVENT_READ, data="backlight")

            while True:
                now = time.monotonic()
                deadlines = [
                    d for d in (audio_sched.deadline, mic_sched.deadline, bright_sched.deadline)
                    if d is not None
                ]
                timeout = max(0.0, min(deadlines) - now) if deadlines else None

                for key, _ in selector.select(timeout):
                    data = os.read(key.fd, 65536)
                    if not data:
                        raise RuntimeError(f"{key.data} event monitor disconnected")
                    if key.data == "audio":
                        audio_buf += data
                        lines = audio_buf.split(b"\n")
                        audio_buf = lines.pop()
                        now_ev = time.monotonic()
                        if any(AUDIO_EVENT.search(line) for line in lines):
                            audio_sched.queue(now_ev)
                        if any(MIC_EVENT.search(line) for line in lines):
                            mic_sched.queue(now_ev)
                    else:
                        udev_buf += data
                        lines = udev_buf.split(b"\n")
                        udev_buf = lines.pop()
                        if any(b"(backlight)" in line for line in lines):
                            bright_sched.queue(time.monotonic())

                now = time.monotonic()
                if audio_sched.deadline is not None and now >= audio_sched.deadline:
                    state = audio_state()
                    audio_sched.complete(time.monotonic())
                    if state is not None and state != previous_audio:
                        if previous_audio is not None:
                            show_feedback(audio_feedback(state))
                        previous_audio = state

                if mic_sched.deadline is not None and now >= mic_sched.deadline:
                    state = mic_state()
                    mic_sched.complete(time.monotonic())
                    if state is not None:
                        if previous_mic is None:
                            show_feedback(mic_mute_feedback(state))
                        elif state[1] != previous_mic[1]:
                            show_feedback(mic_mute_feedback(state))
                        elif abs(state[0] - previous_mic[0]) >= 0.01:
                            show_feedback(mic_volume_feedback(state))
                        previous_mic = state

                if bright_sched.deadline is not None and now >= bright_sched.deadline:
                    if device is None:
                        device = backlight_device()
                    state = brightness_state(device)
                    bright_sched.complete(time.monotonic())
                    if state is not None and state != previous_brightness:
                        if previous_brightness is not None:
                            show_feedback(brightness_feedback(state))
                        previous_brightness = state
    finally:
        stop_proc(audio_proc)
        stop_proc(udev_proc)


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, subprocess.TimeoutExpired) as error:
        print(error, file=sys.stderr, flush=True)
        sys.exit(1)
