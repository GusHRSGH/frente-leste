"""Run the campaign and battle regressions with Godot 4.3."""
import argparse
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
ERROR = re.compile(r"ERROR:|Parse Error|Compile Error|Invalid (call|access|get|set)|^FAIL(?: |$)", re.M)
SUMMARY = re.compile(r"^==== AUTOBATTLE SUMMARY \((\d+) s simulated\) ====$", re.M)
WINNER = re.compile(r"^winner: (Wehrmacht|Red Army|none \(time limit\))$", re.M)
# Godot 4.3's dummy renderer reports this pair when freeing meshes.
DUMMY_MESH = re.compile(
    r'^ERROR: Parameter "m" is null\.\n'
    r'   at: mesh_get_surface_count \(servers/rendering/dummy/storage/mesh_storage\.h:120\)$', re.M)


def validate(code, output, marker=None, *, headless_battle=False):
    if code:
        raise ValueError(f"exit {code}")
    if headless_battle:
        output = DUMMY_MESH.sub("", output)
    error = ERROR.search(output)
    if error:
        raise ValueError(output[error.start():][:600])
    if marker and marker not in output.splitlines():
        raise ValueError(f"missing {marker}")


def battle_result(output):
    times = SUMMARY.findall(output)
    winners = WINNER.findall(output)
    if len(times) != 1 or len(winners) != 1 or int(times[0]) == 0:
        raise ValueError("expected one completed battle with a known result")
    return int(times[0]), winners[0]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("seeds", nargs="?", type=int, default=8)
    parser.add_argument("seconds", nargs="?", type=int, default=480)
    parser.add_argument("--gpu", action="store_true")
    args = parser.parse_args()
    if min(args.seeds, args.seconds) < 1:
        parser.error("seeds and seconds must be positive")
    engine = os.environ.get("GODOT", "godot")
    display = [] if args.gpu else ["--headless"]

    def run(label, *options, marker=None):
        print(label, flush=True)
        result = subprocess.run([engine, "--path", ".", *options], cwd=ROOT,
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                encoding="utf-8", errors="replace", timeout=600)
        output = result.stdout
        try:
            validate(result.returncode, output, marker,
                     headless_battle=not args.gpu and "--autobattle" in options)
            if args.gpu and "--import" not in options and "Using Device" not in output:
                raise ValueError("no GPU reported")
        except ValueError:
            print(output[-1200:], file=sys.stderr)
            raise
        return output

    run("Import", "--headless", "--import")
    if args.gpu:
        with tempfile.TemporaryDirectory() as directory:
            for page in ("home", "skirmish"):
                run(page, "--quit-after", "600", "--", "--menu-table",
                    f"--menu-page={page}", f"--menu-shot={Path(directory).as_posix()}")
                image = Path(directory) / f"menu_{page}.png"
                if not image.is_file() or not image.stat().st_size:
                    raise ValueError(f"missing {page} screenshot")
        run("Soldier camera", "--fixed-fps", "90", "--script", "res://scripts/qa/walk_camera.gd",
            "--", "--as-soldier", "--map=sandbox_flat", "--seed=1", marker="WALK PASS")
    for script, marker in [("front", "ALL PASS"), ("career", "CAREERS PASS")]:
        run(script, *display, "--script", f"res://scripts/qa/{script}_smoke.gd", marker=marker)
        print(marker)

    def battle(seed, seconds, *flags):
        output = run(f"seed {seed} {flags}", *display, "--fixed-fps", "30", "--",
                     "--autobattle", f"--seconds={seconds}", f"--seed={seed}", *flags)
        duration, winner = battle_result(output)
        print(f"{duration}s winner: {winner}")
        return duration, winner

    results = [battle(i, args.seconds, f"--weather={i % 3 + 1}") for i in range(1, args.seeds + 1)]
    winners = [w for _, w in results]
    for team in ("Wehrmacht", "Red Army", "none (time limit)"):
        print(team, winners.count(team))
    print("avg length", sum(t for t, _ in results) // args.seeds)
    battle(1, 150, "--test-at")
    battle(7, 200, "--difficulty=0", "--squads=1")
    battle(7, 200, "--difficulty=2", "--squads=2")
    battle(7, 200, "--play-soviet", "--difficulty=2")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, subprocess.TimeoutExpired) as error:
        sys.exit(f"FAILED: {error}")
