#!/usr/bin/env python3
"""Play one random test sample of a given class, the same way nas_rec_infer.py does.

No OpalKelly / NAS involved - audio playback only (run the recording in another window).

Usage:
    python play_audio_file.py <class_name>
    e.g. python play_audio_file.py yes
"""
import os
import random
import sys

import sounddevice as sd
from scipy.io import wavfile

SPIKE_DATASET = "/media/pwz/KINGSTON/NAS-KWS/datasets-spike/gsc_v2_voice_spike"
AUDIO_DATASET = "/home/pwz/Music/NAS/gsc_v2"
TESTING_LIST = os.path.join(SPIKE_DATASET, "testing_list.txt")

# Same sounddevice setup as nas_rec_infer.py
sd.default.samplerate = 48000
sd.default.channels = 1
sd.default.dtype = 'float32'
sd.default.latency = ('high', 'high')
sd.default.blocksize = 2048


def pick_test_sample(class_name):
    with open(TESTING_LIST) as f:
        entries = [line.strip() for line in f if line.strip()]
    candidates = [e for e in entries if e.split("/")[0] == class_name]
    if not candidates:
        classes = sorted({e.split("/")[0] for e in entries})
        sys.exit(f"No test samples for class '{class_name}'. Available: {', '.join(classes)}")
    return random.choice(candidates)


def playsound(input_audio_path):
    # Identical to nas_rec_infer.convert_to_aedat playback (raw wav data, native samplerate)
    samplerate, audio_data = wavfile.read(input_audio_path)
    print(f"sample rate: {samplerate}")
    print(f"audio data: {len(audio_data)}")
    sd.play(audio_data, samplerate)
    sd.wait()


def main():
    if len(sys.argv) != 2:
        sys.exit(f"Usage: {os.path.basename(sys.argv[0])} <class_name>")
    rel_path = pick_test_sample(sys.argv[1])
    wav_path = os.path.join(AUDIO_DATASET, rel_path)
    if not os.path.isfile(wav_path):
        sys.exit(f"WAV not found: {wav_path}")
    print(f"Playing: {rel_path}")
    playsound(wav_path)


if __name__ == "__main__":
    main()
