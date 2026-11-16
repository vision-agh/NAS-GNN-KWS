# --- Imports ---
import os
import random
import sys

import numpy as np
import sounddevice as sd
from scipy.io import wavfile

# --- Audio playback configuration ---
# Same parameters as in kws_PWZ.py / kws_sys_infer.py, so the signal on the jack
# matches what the ADC input/pipeline on the FPGA expects.
sd.default.samplerate = 48000
sd.default.channels = 1
sd.default.dtype = 'float32'
sd.default.latency = ('high', 'high')
sd.default.blocksize = 2048

# Signal gain before playback. The ALSA/PulseAudio mixers on this hardware
# (sof-hda-dsp) are already at 100%/0dB - Linux has no extra gain stage,
# unlike the Realtek driver on Windows, so we add the missing "boost" here, digitally.
# tanh() is a soft limiter (soft clip) - at GAIN=1.0 it changes nothing,
# at GAIN>1.0 it boosts loudness without hard-clipping the signal peaks.
GAIN = 0.8

# --- Path to the dataset (Google Speech Commands / similar set) ---
DATASET_ROOT = "/home/pwz/Music/model_ok/archive/"

# Keywords recognized by the model - these are the actual dataset subdirectories
KEYWORDS = ["yes", "no", "up", "down", "left", "right", "on", "off", "stop", "go"]

# Entries in DATASET_ROOT that are not class folders (helper files/lists)
NON_CLASS_ENTRIES = {"LICENSE", "README.md", "testing_list.txt", "validation_list.txt", "_background_noise_"}


def list_class_folders():
    return sorted(
        d for d in os.listdir(DATASET_ROOT)
        if d not in NON_CLASS_ENTRIES and os.path.isdir(os.path.join(DATASET_ROOT, d))
    )


def resolve_class_folder(class_name):
    class_name = class_name.strip().lower()

    if class_name == "unknown":
        # "unknown" has no folder of its own in the dataset - pick randomly from words outside KEYWORDS
        candidates = [c for c in list_class_folders() if c not in KEYWORDS]
        if not candidates:
            return None
        return random.choice(candidates)

    if os.path.isdir(os.path.join(DATASET_ROOT, class_name)):
        return class_name

    return None


def pick_random_wav(class_folder):
    folder_path = os.path.join(DATASET_ROOT, class_folder)
    wavs = [f for f in os.listdir(folder_path) if f.endswith(".wav")]
    if not wavs:
        return None
    return os.path.join(folder_path, random.choice(wavs))


def play_wav(wav_path):
    samplerate, audio_data = wavfile.read(wav_path)

    # Normalize to float32 in the [-1.0, 1.0] range if the file is in an int format (e.g. int16)
    if audio_data.dtype != np.float32:
        audio_data = audio_data.astype(np.float32) / np.iinfo(audio_data.dtype).max
        audio_data = np.clip(audio_data, -1.0, 1.0)

    audio_data = np.tanh(audio_data * GAIN).astype(np.float32)

    sd.play(audio_data, samplerate)
    sd.wait()


def main():
    all_classes = list_class_folders()
    print("\n=======================================================")
    print(" gen_file - puszczanie losowych próbek audio na jack")
    print(f" Dataset: {DATASET_ROOT}")
    print(f" Słowa kluczowe: {', '.join(KEYWORDS)} (+ unknown)")
    print(" Podaj nazwę klasy i Enter, 'q' aby wyjść.")
    print("=======================================================\n")

    try:
        while True:
            class_name = input("Klasa> ").strip()

            if class_name.lower() in ("q", "quit", "exit"):
                break
            if not class_name:
                continue

            class_folder = resolve_class_folder(class_name)
            if class_folder is None:
                print(f"Nieznana klasa '{class_name}'. Dostępne: {', '.join(all_classes)}, unknown")
                continue

            wav_path = pick_random_wav(class_folder)
            if wav_path is None:
                print(f"Brak plików .wav w folderze '{class_folder}'")
                continue

            print(f"-> odtwarzam [{class_folder}] {os.path.basename(wav_path)}")
            play_wav(wav_path)
    except KeyboardInterrupt:
        pass
    finally:
        print("\nZatrzymano gen_file.")


if __name__ == "__main__":
    main()
