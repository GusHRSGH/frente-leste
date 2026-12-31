#!/usr/bin/env python3
"""
Ostfront Audio 2.0 DSP Mastering Pipeline (100% real recordings, 0% AI audio).
1. Strips leading silence (< -36 dB) on field weapon/cannon recordings for 0 ms muzzle-flash sync.
2. Applies cohesive WWII spectral EQ matching (lifts archival MG34/DP28 presence to match modern Mosin/Kar98k)
   and loudnorm (-14 LUFS, -1.5 dBTP) so every firearm & cannon lives in the same acoustic space.
3. Synthesizes physics-grounded Katyusha Stalin's Organ rocket launch
   by DSP-processing existing real recordings (plane_01.ogg, whistle_01.ogg, cookoff_01.ogg, burst_big_01.ogg).
"""
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(r"C:\Users\Diplomat 2\Desktop\FreeLLMAPI - Teste\ostfront")
FIELD_DIR = ROOT / "assets" / "audio" / "field"
AMB_DIR = ROOT / "assets" / "audio" / "ambience"

ARCHIVAL_PREFIXES = ("mg34", "dp28", "ppsh41", "mp40")
TRANSIENT_PREFIXES = (
    "kar98k", "mosin", "svt40", "mg34", "dp28", "mp40", "ppsh41", "pistol", "atr",
    "mortar", "tank_auto", "tank_mid", "tank_big", "burst_small", "burst_big",
    "armor_pierce", "armor_skip", "armor_stop", "ricochet", "crack",
)


def run_ff(args: list[str]) -> bool:
    r = subprocess.run(["ffmpeg", "-y", "-hide_banner", "-loglevel", "error"] + args, capture_output=True, text=True)
    if r.returncode != 0:
        print(f"[FFMPEG ERR] {' '.join(args[:8])}: {r.stderr.strip()}")
        return False
    return True


def master_field_recordings() -> int:
    processed = 0
    if not FIELD_DIR.exists():
        return 0
    with tempfile.TemporaryDirectory() as tmp:
        tmp_path = Path(tmp)
        for ogg in sorted(FIELD_DIR.glob("*.ogg")):
            stem = ogg.stem.lower()
            # Skip loops (engine/tracks) so we don't trim loop phase or break seamless crossfade
            if stem.startswith(("diesel", "petrol", "light", "tracks", "stuka_siren", "katyusha_launch")):
                continue
            filters = []
            if stem.startswith(TRANSIENT_PREFIXES):
                # 0ms muzzle-flash transient sync: strip dead air before gunshot attack
                filters.append("silenceremove=start_periods=1:start_duration=0:start_threshold=-36dB:detection=peak")
            # Cohesive WWII spectral mastering: remove sub-40Hz rumble, match archival MGs to modern rifles
            filters.append("highpass=f=42")
            if stem.startswith(ARCHIVAL_PREFIXES):
                filters.append("equalizer=f=3200:t=q:w=1.2:g=2.8")
                filters.append("equalizer=f=130:t=q:w=1.0:g=2.2")
                filters.append("equalizer=f=750:t=q:w=1.4:g=-1.6")
            elif stem.startswith(("tank_", "burst_", "mortar")):
                filters.append("equalizer=f=85:t=q:w=1.1:g=2.4")
                filters.append("equalizer=f=2400:t=q:w=1.2:g=1.2")
            filters.append("lowpass=f=14800")
            filters.append("loudnorm=I=-14:TP=-1.5:LRA=9")
            out_file = tmp_path / ogg.name
            if run_ff(["-i", str(ogg), "-af", ",".join(filters), "-c:a", "libvorbis", "-q:a", "6", str(out_file)]):
                if out_file.exists() and out_file.stat().st_size > 800:
                    shutil.copy2(out_file, ogg)
                    processed += 1
    return processed


def build_special_wwii_sfx() -> list[str]:
    created = []
    whistle_src = FIELD_DIR / "whistle_01.ogg"
    cookoff_src = FIELD_DIR / "cookoff_01.ogg"
    burst_src = FIELD_DIR / "burst_big_01.ogg"

    # 2. BM-13N Katyusha / Nebelwerfer screaming rail-rocket ignition ("Stalin's Organ" shriek + propellant roar from real cookoff + whistle + burst)
    if whistle_src.exists() and cookoff_src.exists() and burst_src.exists():
        for idx, pitch_m in [(1, 1.00), (2, 1.09)]:
            kat_out = FIELD_DIR / f"katyusha_launch_0{idx}.ogg"
            fc = (
                f"[0:a]atrim=0:1.6,asetrate=44100*{1.38 * pitch_m:.3f},aresample=44100,"
                "highpass=f=450,bandpass=f=1550:width_type=q:w=0.9,afade=t=in:st=0:d=0.04,afade=t=out:st=1.0:d=0.55,volume=1.15[shriek];"
                f"[1:a]atrim=0:1.7,asetrate=44100*{1.12 * pitch_m:.3f},aresample=44100,"
                "highpass=f=120,afade=t=in:st=0:d=0.02,afade=t=out:st=1.1:d=0.55,volume=0.95[roar];"
                "[2:a]atrim=0:0.45,lowpass=f=480,afade=t=out:st=0.18:d=0.25,volume=0.72[thump];"
                "[shriek][roar][thump]amix=inputs=3:duration=longest:normalize=0,loudnorm=I=-13:TP=-1.5:LRA=8[out]"
            )
            if run_ff(["-i", str(whistle_src), "-i", str(cookoff_src), "-i", str(burst_src),
                       "-filter_complex", fc, "-map", "[out]", "-c:a", "libvorbis", "-q:a", "6", str(kat_out)]):
                created.append(kat_out.name)
    return created


if __name__ == "__main__":
    n = master_field_recordings()
    sp = build_special_wwii_sfx()
    print(f"[AUDIO_2_0] MASTERED_FIELD={n} SPECIAL_CREATED={','.join(sp)}")
