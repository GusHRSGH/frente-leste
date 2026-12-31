"""Build data/soldier_chats.json from tools/soldier_chats.txt tools/soldier_stories.txt
and tools/soldier_combat.txt, and check it.

    python tools/soldier_chats.py            build and count
    python tools/soldier_chats.py --sample 8 also print random chats, to read them over
"""
import json, math, random, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
EVENTS = {"hurt", "ace", "flag", "tank", "start"}  # something has happened, or is about to
WHEN = {"", "rain", "DAWN", "DAY", "DUSK", "NIGHT", "after", "fallen"} | EVENTS
COMBAT = {"contact", "hit", "reload", "pain", "casualty", "medic", "medic_answer", "fear", "panic", "low_ammo", "tank", "grenade_in", "grenade_out", "retreat",
          "pinned", "flank", "fight", "tree", "advance", "water", "tank_dead", "quiet"}
LONGEST = 125  # characters: more than that does not fit the bubble

topics, seen = [], {}
read = lambda f: [(f"{f} {n}", t) for n, t in enumerate((ROOT / "tools" / f).read_text(encoding="utf-8").splitlines(), 1)]
for n, raw in read("soldier_chats.txt") + read("soldier_stories.txt") + read("soldier_combat.txt"):
    line = raw.strip()
    if not line or line.startswith("#"):
        continue
    if line.startswith("="):
        side, _, when = line[1:].strip().partition(" ")
        if "combat" in n:
            assert side in ("both", "de", "ru") and when in COMBAT, f"line {n}: {line}"
            topics.append({"side": side, "when": when, "turns": [], "who": [], "kind": "combat"})
            continue
        story = when.startswith("story")
        when = when[5:].strip() if story else when
        assert side in ("both", "de", "ru") and when in WHEN, f"line {n}: {line}"
        topics.append({"side": side, "when": when, "turns": [], "who": [], "kind": "story" if story else "event" if when in EVENTS or "stories" in n else "talk"})
        continue
    marked = line[0] in "<>"
    assert marked == ("stories" in n or "combat" in n), f"line {n}: who says this?"
    topics[-1]["who"].append("><".index(line[0]) if marked else len(topics[-1]["who"]) % 2)
    line = line.lstrip("<> ")
    turn = [t.strip() for t in line.split("|")]
    fight = topics[-1]["kind"] == "combat"
    for t in turn:
        assert not fight or len(t) <= 62, f"line {n}: too long for a fight: {t}"
        assert fight or "{where}" not in t, f"line {n}: {{where}} outside a fight"
        t = t.replace("{where}", "")
        assert t and len(t) <= LONGEST, f"line {n}: too long or empty: {t}"
        assert t.replace("{mate}", "").replace("{home}", "").replace("{fallen}", "").count("{") == 0, f"line {n}: {t}"
        assert "{fallen}" not in t or topics[-1]["when"] == "fallen", f"line {n}: {{fallen}} outside a 'fallen' chat"
    assert len(set(turn)) == len(turn), f"line {n}: the same version twice"
    for t in turn:
        if len(t.split()) > 3:
            seen.setdefault(t.lower(), []).append(n)
    topics[-1]["turns"].append(turn)
assert all(len(t["turns"]) >= 2 or t["kind"] == "combat" for t in topics)
assert {t["when"] for t in topics if t["kind"] == "combat"} == COMBAT
for t, where in seen.items():
    if len(where) > 1:
        print("repeated on lines", where, ":", t)

count = lambda side: sum(math.prod(len(v) for v in t["turns"]) for t in topics if t["side"] in side)
lines = sum(len(v) for t in topics for v in t["turns"])
print(", ".join(f"{sum(t['kind'] == k for t in topics)} {k}" for k in ("talk", "event", "story", "combat")))
print(f"{len(topics)} subjects, {lines} lines, {count(('both', 'de', 'ru'))} different chats"
      f" (German side {count(('both', 'de'))}, Soviet side {count(('both', 'ru'))})")
out = {side: [{k: t[k] for k in ("when", "kind", "who", "turns")} for t in topics if t["side"] in ("both", side)] for side in ("de", "ru")}
(ROOT / "data/soldier_chats.json").write_text(json.dumps(out, ensure_ascii=False, separators=(",", ":")), encoding="utf-8", newline="\n")
if "--sample" in sys.argv:
    for t in random.sample(topics, int(sys.argv[sys.argv.index("--sample") + 1])):
        print(f"\n[{t['side']} {t['when']}]")
        for i, v in enumerate(t["turns"]):
            print("  AB"[2 + t["who"][i]], random.choice(v))
