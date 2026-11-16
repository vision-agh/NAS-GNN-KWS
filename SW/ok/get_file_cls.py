#!/usr/bin/env python3
"""Play a random recorded sample of one class through the jack output.

Usage:
    python3 get_file_cls.py <class>          # e.g. up, down, marvin, _background_noise_
    python3 get_file_cls.py --list           # list available classes
    python3 get_file_cls.py <class> --no-play  # just print the picked path

Dataset is the vox-populi recordings at /home/pwz/vox-populi-dataset/
(<label>/<speaker>_nohash_<take>.wav), not the old archive gen_file.py reads
from. Playback config mirrors gen_file.py: same samplerate/gain/soft-clip so
the signal on the jack matches what the FPGA ADC input expects.
"""

import argparse
import os
import random
import sys

import numpy as np
import sounddevice as sd
from scipy.io import wavfile

DATASET_ROOT = "/home/pwz/vox-populi-dataset"

# Same playback config as gen_file.py, so both scripts produce a signal the
# FPGA ADC input expects (see gen_file.py for the rationale on GAIN).
sd.default.samplerate = 48000
sd.default.channels = 1
sd.default.dtype = "float32"
sd.default.latency = ("high", "high")
sd.default.blocksize = 2048
GAIN = 0.8

NON_CLASS_ENTRIES = {"manifest.csv", "testing_list.txt", "validation_list.txt"}


def list_classes():
    return sorted(
        d
        for d in os.listdir(DATASET_ROOT)
        if d not in NON_CLASS_ENTRIES and os.path.isdir(os.path.join(DATASET_ROOT, d))
    )


def resolve_class_folder(class_name):
    class_name = class_name.strip()
    if os.path.isdir(os.path.join(DATASET_ROOT, class_name)):
        return class_name
    for candidate in list_classes():
        if candidate.lower() == class_name.lower():
            return candidate
    return None


def pick_random_wav(class_folder):
    folder_path = os.path.join(DATASET_ROOT, class_folder)
    wavs = [f for f in os.listdir(folder_path) if f.endswith(".wav")]
    if not wavs:
        return None
    return os.path.join(folder_path, random.choice(wavs))


def play_wav(wav_path):
    samplerate, audio_data = wavfile.read(wav_path)

    if audio_data.dtype != np.float32:
        audio_data = audio_data.astype(np.float32) / np.iinfo(audio_data.dtype).max
        audio_data = np.clip(audio_data, -1.0, 1.0)

    audio_data = np.tanh(audio_data * GAIN).astype(np.float32)

    sd.play(audio_data, samplerate)
    sd.wait()


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("class_name", nargs="?", help="class/folder name, e.g. up, marvin, _background_noise_")
    parser.add_argument("--list", action="store_true", help="list available classes and exit")
    parser.add_argument("--no-play", action="store_true", help="print the picked file path instead of playing it")
    args = parser.parse_args()

    if args.list:
        print("\n".join(list_classes()))
        return

    if not args.class_name:
        parser.print_usage()
        sys.exit(1)

    class_folder = resolve_class_folder(args.class_name)
    if class_folder is None:
        print(f"Nieznana klasa '{args.class_name}'. Dostępne: {', '.join(list_classes())}", file=sys.stderr)
        sys.exit(1)

    wav_path = pick_random_wav(class_folder)
    if wav_path is None:
        print(f"Brak plików .wav w folderze '{class_folder}'", file=sys.stderr)
        sys.exit(1)

    if args.no_play:
        print(wav_path)
        return

    print(f"-> odtwarzam [{class_folder}] {os.path.basename(wav_path)}")
    play_wav(wav_path)


if __name__ == "__main__":
    main()
