#!/usr/bin/env python3
"""
Generate offline-mastered placeholder audio assets for Ansible client/assets/audio/
using Python wave module and ffmpeg for Ogg Vorbis compression.
Total budget: <= 10 MB compressed total (<= 1.5 MB voices).
"""

import os
import wave
import math
import subprocess
import struct

OUTPUT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), "../client/assets/audio"))
os.makedirs(OUTPUT_DIR, exist_ok=True)
os.makedirs(os.path.join(OUTPUT_DIR, "voices"), exist_ok=True)

SAMPLE_RATE = 11025  # 11.025 kHz for compact voices

def generate_tone(filepath, duration_sec=0.3, freq=440.0, wave_type="sine", is_stereo=False, volume=0.5, q_setting="2"):
    n_samples = int(SAMPLE_RATE * duration_sec)
    n_channels = 2 if is_stereo else 1
    
    samples = bytearray()
    for i in range(n_samples):
        t = i / SAMPLE_RATE
        env = 1.0
        if t < 0.02:
            env = t / 0.02
        elif t > duration_sec - 0.02:
            env = (duration_sec - t) / 0.02
            
        val = 0.0
        if wave_type == "sine":
            val = math.sin(2.5 * math.pi * freq * t)
        elif wave_type == "square":
            val = 1.0 if math.sin(2 * math.pi * freq * t) > 0 else -1.0
        elif wave_type == "noise":
            import random
            val = random.uniform(-1.0, 1.0)
        elif wave_type == "chord":
            val = (math.sin(2 * math.pi * freq * t) + math.sin(2 * math.pi * freq * 1.5 * t)) / 3.0
            
        sample_val = int(val * volume * env * 32767)
        sample_val = max(-32768, min(32767, sample_val))
        
        packed = struct.pack('<h', sample_val)
        samples.extend(packed)
        if is_stereo:
            samples.extend(packed)
            
    wav_path = filepath if filepath.endswith(".wav") else filepath + ".wav"
    with wave.open(wav_path, 'w') as wf:
        wf.setnchannels(n_channels)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        wf.writeframes(samples)
        
    ogg_path = filepath if filepath.endswith(".ogg") else filepath[:-4] + ".ogg"
    subprocess.run([
        "ffmpeg", "-y", "-i", wav_path,
        "-c:a", "libvorbis", "-q:a", q_setting,
        ogg_path
    ], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    if os.path.exists(wav_path) and wav_path != ogg_path:
        os.remove(wav_path)

print("Generating music loops & stingers...")
music_tracks = [
    ("title_outpost.ogg", 2.0, 220.0, "chord", True, 0.6, "3"),
    ("starmap_expedition.ogg", 2.0, 330.0, "sine", True, 0.6, "3"),
    ("standard_combat.ogg", 2.0, 440.0, "square", True, 0.6, "3"),
    ("boss_combat.ogg", 2.0, 150.0, "chord", True, 0.6, "3"),
    ("stinger_victory.ogg", 1.0, 587.33, "chord", False, 0.7, "3"),
    ("stinger_defeat.ogg", 1.0, 110.0, "sine", False, 0.7, "3"),
]

for name, dur, freq, wtype, stereo, vol, q in music_tracks:
    path = os.path.join(OUTPUT_DIR, name)
    generate_tone(path, duration_sec=dur, freq=freq, wave_type=wtype, is_stereo=stereo, volume=vol, q_setting=q)

print("Generating UI & HUD foley...")
ui_cues = [
    ("ui_revolver_tick.ogg", 0.05, 1200.0, "sine", False, 0.4, "1"),
    ("ui_hammer_clack.ogg", 0.06, 800.0, "square", False, 0.5, "1"),
    ("ui_drawer_slide.ogg", 0.15, 400.0, "noise", False, 0.4, "1"),
    ("ui_dry_fire.ogg", 0.04, 900.0, "noise", False, 0.3, "1"),
    ("ui_radio_chirp.ogg", 0.2, 1800.0, "sine", False, 0.4, "1"),
    ("ui_sonar_ping.ogg", 0.3, 880.0, "sine", False, 0.5, "1"),
    ("ui_warp_whoosh.ogg", 0.4, 200.0, "noise", False, 0.6, "1"),
]

for i in range(1, 6):
    ui_cues.append((f"ui_cylinder_ratchet_{i}.ogg", 0.04, 600.0 + i * 150, "sine", False, 0.4, "1"))

for name, dur, freq, wtype, stereo, vol, q in ui_cues:
    path = os.path.join(OUTPUT_DIR, name)
    generate_tone(path, duration_sec=dur, freq=freq, wave_type=wtype, is_stereo=stereo, volume=vol, q_setting=q)

print("Generating combat foley & status cues...")
combat_cues = [
    ("combat_weapon_revolver.ogg", 0.2, 300.0, "noise", False, 0.7, "1"),
    ("combat_weapon_plasma.ogg", 0.25, 1200.0, "sine", False, 0.7, "1"),
    ("combat_weapon_rail.ogg", 0.25, 2200.0, "square", False, 0.7, "1"),
    ("combat_weapon_demolition.ogg", 0.3, 120.0, "noise", False, 0.8, "1"),
    ("combat_weapon_shaman.ogg", 0.3, 550.0, "chord", False, 0.6, "1"),
    ("combat_guard_hum.ogg", 0.4, 180.0, "sine", False, 0.5, "1"),
    ("combat_shield_absorb.ogg", 0.25, 750.0, "sine", False, 0.6, "1"),
    ("combat_shield_shatter.ogg", 0.3, 350.0, "noise", False, 0.7, "1"),
    ("combat_pending_intent.ogg", 0.2, 950.0, "square", False, 0.5, "1"),
    ("combat_crossfire_chord.ogg", 0.4, 440.0, "chord", False, 0.8, "1"),
    ("status_burn.ogg", 0.2, 400.0, "noise", False, 0.5, "1"),
    ("status_shock.ogg", 0.15, 1400.0, "square", False, 0.5, "1"),
    ("status_stun.ogg", 0.2, 250.0, "sine", False, 0.5, "1"),
    ("status_marked.ogg", 0.15, 1100.0, "sine", False, 0.5, "1"),
]

for name, dur, freq, wtype, stereo, vol, q in combat_cues:
    path = os.path.join(OUTPUT_DIR, name)
    generate_tone(path, duration_sec=dur, freq=freq, wave_type=wtype, is_stereo=stereo, volume=vol, q_setting=q)

print("Generating vocal archetype packs...")
drifters = ["drifter_vega", "drifter_syl", "drifter_vance", "drifter_nova", "drifter_shaman", "drifter_iron", "drifter_ghost", "faction_outlaw", "faction_syndicate"]
vocal_cues = ["turn_select", "attack_effort", "crit_callout", "crossfire_bark", "hit_pain", "downed", "victory_cheer"]

for d in drifters:
    d_dir = os.path.join(OUTPUT_DIR, "voices", d)
    os.makedirs(d_dir, exist_ok=True)
    for idx, c in enumerate(vocal_cues):
        path = os.path.join(d_dir, f"{c}.ogg")
        freq = 300.0 + (hash(d) % 400) + idx * 50
        generate_tone(path, duration_sec=0.15, freq=freq, wave_type="sine", is_stereo=False, volume=0.6, q_setting="0")

print("Audio placeholder generation complete!")
