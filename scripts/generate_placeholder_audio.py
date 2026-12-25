#!/usr/bin/env python3
"""
Deterministic offline placeholder synth generator for Ansible (client/assets/audio/).
Synthesizes recognizable synth-spaghetti western placeholder Ogg Vorbis assets
within the <= 10 MB total (<= 1.5 MB voices) budget with 1:1 drop-in replacement paths.
"""

import hashlib
import math
import os
import random
import struct
import subprocess
import tempfile
import wave

OUTPUT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), "../client/assets/audio"))
os.makedirs(OUTPUT_DIR, exist_ok=True)
os.makedirs(os.path.join(OUTPUT_DIR, "voices"), exist_ok=True)

MUSIC_RATE = 44100
SFX_RATE = 22050
PEAK_CEILING = 0.89125  # -1.0 dBTP


def _deterministic_seed(name: str) -> int:
    digest = hashlib.sha256(name.encode("utf-8")).digest()
    return int.from_bytes(digest[:4], "big")


def generate_ogg(
    ogg_path: str,
    duration_sec: float = 0.25,
    freq: float = 440.0,
    wave_type: str = "sine",
    is_stereo: bool = False,
    target_rms: float = 0.25,
    sample_rate: int = SFX_RATE,
    q_setting: str = "2",
) -> None:
    n_samples = max(1, int(sample_rate * duration_sec))
    n_channels = 2 if is_stereo else 1
    rng = random.Random(_deterministic_seed(os.path.basename(ogg_path)))

    raw_floats = []
    fade_s = min(0.02, duration_sec * 0.2)
    for i in range(n_samples):
        t = i / sample_rate
        env = 1.0
        if fade_s > 0.0:
            if t < fade_s:
                env = t / fade_s
            elif t > duration_sec - fade_s:
                env = max(0.0, (duration_sec - t) / fade_s)

        if wave_type == "sine":
            val = math.sin(2.0 * math.pi * freq * t)
        elif wave_type == "square":
            val = 0.85 if math.sin(2.0 * math.pi * freq * t) >= 0.0 else -0.85
        elif wave_type == "noise":
            val = rng.uniform(-1.0, 1.0)
        elif wave_type == "chord":
            val = (
                math.sin(2.0 * math.pi * freq * t)
                + 0.7 * math.sin(2.0 * math.pi * freq * 1.25 * t)
                + 0.6 * math.sin(2.0 * math.pi * freq * 1.5 * t)
            ) / 2.3
        else:
            val = math.sin(2.0 * math.pi * freq * t)

        raw_floats.append(val * env)

    rms = math.sqrt(sum(v * v for v in raw_floats) / len(raw_floats)) or 1.0
    gain = target_rms / rms
    peak = max((abs(v) for v in raw_floats), default=1.0) * gain
    if peak > PEAK_CEILING:
        gain *= PEAK_CEILING / peak

    pcm = bytearray()
    for v in raw_floats:
        s = max(-32768, min(32767, int(v * gain * 32767.0)))
        packed = struct.pack("<h", s)
        pcm.extend(packed)
        if is_stereo:
            pcm.extend(packed)

    os.makedirs(os.path.dirname(ogg_path), exist_ok=True)
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp:
        tmp_wav = tmp.name

    try:
        with wave.open(tmp_wav, "wb") as wf:
            wf.setnchannels(n_channels)
            wf.setsampwidth(2)
            wf.setframerate(sample_rate)
            wf.writeframes(pcm)

        subprocess.run(
            ["ffmpeg", "-y", "-i", tmp_wav, "-c:a", "libvorbis", "-q:a", q_setting, ogg_path],
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    finally:
        if os.path.exists(tmp_wav):
            os.remove(tmp_wav)


def main() -> None:
    print("Generating music loops & stingers (-16 LUFS target)...")
    music_tracks = [
        ("title_outpost.ogg", 2.0, 220.0, "chord", True, 0.16, "3"),
        ("starmap_expedition.ogg", 2.0, 293.66, "sine", True, 0.16, "3"),
        ("standard_combat.ogg", 2.0, 329.63, "square", True, 0.16, "3"),
        ("boss_combat.ogg", 2.0, 146.83, "chord", True, 0.16, "3"),
        ("stinger_victory.ogg", 1.0, 587.33, "chord", False, 0.22, "3"),
        ("stinger_defeat.ogg", 1.0, 110.0, "sine", False, 0.22, "3"),
    ]
    for name, dur, freq, wtype, stereo, rms, q in music_tracks:
        generate_ogg(
            os.path.join(OUTPUT_DIR, name),
            duration_sec=dur,
            freq=freq,
            wave_type=wtype,
            is_stereo=stereo,
            target_rms=rms,
            sample_rate=MUSIC_RATE,
            q_setting=q,
        )

    print("Generating UI & HUD foley (-10 LUFS target)...")
    ui_cues = [
        ("ui_revolver_tick.ogg", 0.05, 1200.0, "sine", False, 0.28, "1"),
        ("ui_hammer_clack.ogg", 0.06, 800.0, "square", False, 0.30, "1"),
        ("ui_drawer_slide.ogg", 0.15, 400.0, "noise", False, 0.26, "1"),
        ("ui_dry_fire.ogg", 0.04, 900.0, "noise", False, 0.24, "1"),
        ("ui_radio_chirp.ogg", 0.20, 1800.0, "sine", False, 0.28, "1"),
        ("ui_sonar_ping.ogg", 0.30, 880.0, "sine", False, 0.30, "1"),
        ("ui_warp_whoosh.ogg", 0.40, 200.0, "noise", False, 0.32, "1"),
    ]
    for i in range(1, 6):
        ui_cues.append((f"ui_cylinder_ratchet_{i}.ogg", 0.04, 600.0 + i * 150.0, "sine", False, 0.28, "1"))

    for name, dur, freq, wtype, stereo, rms, q in ui_cues:
        generate_ogg(os.path.join(OUTPUT_DIR, name), dur, freq, wtype, stereo, rms, SFX_RATE, q)

    print("Generating combat foley & status cues (-10 LUFS target)...")
    combat_cues = [
        ("combat_weapon_revolver.ogg", 0.20, 300.0, "noise", False, 0.32, "1"),
        ("combat_weapon_plasma.ogg", 0.25, 1200.0, "sine", False, 0.32, "1"),
        ("combat_weapon_rail.ogg", 0.25, 2200.0, "square", False, 0.32, "1"),
        ("combat_weapon_demolition.ogg", 0.30, 120.0, "noise", False, 0.35, "1"),
        ("combat_weapon_shaman.ogg", 0.30, 550.0, "chord", False, 0.30, "1"),
        ("combat_guard_hum.ogg", 0.40, 180.0, "sine", False, 0.26, "1"),
        ("combat_shield_absorb.ogg", 0.25, 750.0, "sine", False, 0.30, "1"),
        ("combat_shield_shatter.ogg", 0.30, 350.0, "noise", False, 0.34, "1"),
        ("combat_pending_intent.ogg", 0.20, 950.0, "square", False, 0.28, "1"),
        ("combat_crossfire_chord.ogg", 0.40, 440.0, "chord", False, 0.35, "1"),
        ("status_burn.ogg", 0.20, 400.0, "noise", False, 0.28, "1"),
        ("status_shock.ogg", 0.15, 1400.0, "square", False, 0.28, "1"),
        ("status_stun.ogg", 0.20, 250.0, "sine", False, 0.28, "1"),
        ("status_marked.ogg", 0.15, 1100.0, "sine", False, 0.28, "1"),
    ]
    for name, dur, freq, wtype, stereo, rms, q in combat_cues:
        generate_ogg(os.path.join(OUTPUT_DIR, name), dur, freq, wtype, stereo, rms, SFX_RATE, q)

    print("Generating 7 Drifter + 2 Enemy vocal archetype packs...")
    voice_packs = [
        "drifter_vega",
        "drifter_syl",
        "drifter_vance",
        "drifter_nova",
        "drifter_shaman",
        "drifter_iron",
        "drifter_ghost",
        "faction_outlaw",
        "faction_syndicate",
    ]
    vocal_cues = [
        "turn_select",
        "attack_effort",
        "crit_callout",
        "crossfire_bark",
        "hit_pain",
        "downed",
        "victory_cheer",
    ]
    for pack in voice_packs:
        base_freq = 280.0 + (_deterministic_seed(pack) % 360)
        for idx, cue in enumerate(vocal_cues):
            ogg_path = os.path.join(OUTPUT_DIR, "voices", pack, f"{cue}.ogg")
            generate_ogg(ogg_path, 0.15, base_freq + idx * 45.0, "sine", False, 0.28, SFX_RATE, "0")

    print("Audio placeholder generation complete!")


if __name__ == "__main__":
    main()
