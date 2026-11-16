#!/usr/bin/env python3
"""Live mic -> jack passthrough.

Meant to run standalone, side by side with kws_continuous.py: the FPGA board
takes audio from its analog ADC input, so this just forwards whatever
microphone is plugged in over USB (Ubuntu Sound Settings picks it as the
default input) to the headphone/line-out jack, which is cabled into the
board's ADC input. No file writing, no GUI - just a live wire.

Input-device handling reuses vox_populi.audio directly (same mechanism, same
code) from its absolute path at ~/Repo/vox-populi/src: PortAudio import with
a libportaudio2 hint, and device resolution by name so the mic picked in
Ubuntu Sound Settings is found the same way vox-populi finds it. There is no
equivalent for "same mechanism" on the output side - vox-populi never picks
an output device, it only plays finished clips on the system default - so
the jack output here is just the system default output too.

Unlike vox-populi's Recorder (InputStream + queue + Tk-thread pump, needed
to keep audio off the Tkinter thread), this has no GUI: a single duplex
sd.Stream with a callback that copies indata straight into outdata is the
lower-latency, more direct way to do a continuous passthrough.
"""

from __future__ import annotations

import argparse
import sys
import time
from pathlib import Path

VOX_POPULI_SRC = Path.home() / "Repo" / "vox-populi" / "src"
if str(VOX_POPULI_SRC) not in sys.path:
    sys.path.insert(0, str(VOX_POPULI_SRC))

try:
    from vox_populi.audio import (  # noqa: E402
        AudioError,
        DeviceInfo,
        _sd,
        default_input_device,
        list_input_devices,
        resolve_device,
    )
except ImportError as exc:
    raise SystemExit(
        f"Could not import vox_populi.audio from {VOX_POPULI_SRC} ({exc}).\n"
        "This script reuses vox-populi's mic-handling code directly - make sure "
        "~/Repo/vox-populi exists and its src/ layout hasn't changed."
    )


def list_devices() -> None:
    sd = _sd()
    print("Input devices (via vox_populi.audio.list_input_devices):")
    for d in list_input_devices():
        print(f"  {d.index:2d}  {d.label}")
    print("\nAll devices (sounddevice.query_devices):")
    print(sd.query_devices())


def resolve_input(name: str | None) -> DeviceInfo:
    if name is None:
        device = default_input_device()
        if device is None:
            raise AudioError("No input devices found (see --list-devices)")
        return device
    device = resolve_device(name)
    if device is None:
        raise AudioError(f"No input device named '{name}' (see --list-devices)")
    return device


def run(args: argparse.Namespace) -> None:
    sd = _sd()
    in_device = resolve_input(args.input)

    state = {"last_status": None}

    def callback(indata, outdata, frames, time_info, status):  # noqa: ARG001
        # Runs on the PortAudio thread: copy through, nothing else.
        if status:
            state["last_status"] = status
        outdata[:] = indata

    try:
        stream = sd.Stream(
            device=(in_device.index, args.output),  # output=None -> system default (jack)
            samplerate=args.samplerate,
            channels=(1, args.out_channels),
            dtype="float32",
            latency=args.latency,
            callback=callback,
        )
    except Exception as exc:  # sd.PortAudioError and friends
        raise AudioError(f"Could not open '{in_device.name}' for passthrough: {exc}") from exc

    with stream:
        out_name = sd.query_devices(stream.device[1])["name"]
        print(f"Passthrough live: '{in_device.name}' -> '{out_name}' @ {int(stream.samplerate)} Hz")
        print("Ctrl+C to stop.")
        last_reported = None
        try:
            while True:
                if state["last_status"] is not None and state["last_status"] != last_reported:
                    print(f"[warn] {state['last_status']}", file=sys.stderr)
                    last_reported = state["last_status"]
                    state["last_status"] = None
                time.sleep(0.2)
        except KeyboardInterrupt:
            print("\nStopped.")


def parse_args() -> argparse.Namespace:
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--list-devices", action="store_true", help="list audio devices and exit")
    p.add_argument(
        "--input",
        default=None,
        help="mic device name, exact as shown by --list-devices (default: system default mic, "
        "i.e. whatever is set in Ubuntu Sound Settings)",
    )
    p.add_argument(
        "--output",
        default=None,
        type=lambda v: int(v),
        help="output device index (default: system default output / jack)",
    )
    p.add_argument("--samplerate", type=float, default=None, help="Hz (default: device default)")
    p.add_argument("--out-channels", type=int, default=2)
    p.add_argument("--latency", default="low", help="'low', 'high', or seconds")
    return p.parse_args()


def main() -> None:
    args = parse_args()
    if args.list_devices:
        try:
            list_devices()
        except AudioError as exc:
            print(f"Error: {exc}", file=sys.stderr)
            sys.exit(1)
        return
    try:
        run(args)
    except AudioError as exc:
        print(f"Error: {exc}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
