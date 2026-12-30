"""Makes the ElevenLabs combat lines sound shouted: a pushed throat is faster, higher and brighter than a calm one.

    python tools/audio/urgent_voices.py FOLDER_WITH_THE_ORIGINAL_VOICES

Reads voices/<side>/<a|b|c>/<cue>_NN.ogg from that folder and writes the treated take over the one in the game. Always start
from the originals, never from takes already treated (they are in Git at cdb8485, assets/audio/voices). Calm lines stay.
"""
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

OUT = Path(__file__).resolve().parents[2] / "assets" / "audio" / "voices"
# cue: (faster, higher) by how frightened he is
PUSH = {**dict.fromkeys(["fear", "panic", "medic", "pain", "grenade_in", "bail", "surrender"], (1.12, 1.13)),
        **dict.fromkeys(["tank", "contact", "retreat", "casualty", "low_ammo", "reload", "cover", "attack", "grenade_out"], (1.10, 1.09)),
        **dict.fromkeys(["order", "steady", "hit", "medic_answer", "ammo_answer", "select_fire"], (1.06, 1.06))}


SHOUTS_ALREADY = "de/a"  # this take was near the top of his voice as it was


def push(job):
    p, to = job
    tempo, pitch = PUSH[p.stem.rsplit("_", 1)[0]]
    if SHOUTS_ALREADY in p.as_posix():
        pitch = 1 + (pitch - 1) * .4
    chain = (f"rubberband=tempo={tempo}:pitch={pitch}:formant=preserved:transients=crisp,"
             "highpass=f=170,equalizer=f=320:t=q:w=0.9:g=-4,equalizer=f=1500:t=q:w=1.1:g=2.5,equalizer=f=3000:t=q:w=0.9:g=5,"
             "asoftclip=type=atan:threshold=0.75,aecho=1:0.9:62|141:0.13|0.07,alimiter=limit=0.93:level=false")
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(p), "-af", chain, "-ar", "44100", "-ac", "1", "-c:a", "libvorbis", "-q:a", "5", str(to)], check=True)


def main():
    src = Path(sys.argv[1])
    jobs = [(p, OUT / p.relative_to(src)) for p in sorted(src.glob("*/[abc]/*.ogg")) if p.stem.rsplit("_", 1)[0] in PUSH]
    with ThreadPoolExecutor(6) as pool:
        list(pool.map(push, jobs))
    print("pushed", len(jobs))


if __name__ == "__main__":
    main()
