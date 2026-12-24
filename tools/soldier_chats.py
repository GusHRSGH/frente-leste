"""Build data/soldier_chats.json from tools/soldier_chats.txt and check it.

    python tools/soldier_chats.py            build and count
    python tools/soldier_chats.py --sample 8 also print random chats, to read them over
"""
import json, math, random, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
WHEN = {"", "rain", "DAWN", "DAY", "DUSK", "NIGHT", "after", "fallen"}
LONGEST = 95  # characters: more than that does not fit the bubble

topics, seen = [], {}
for n, raw in enumerate((ROOT / "tools/soldier_chats.txt").read_text(encoding="utf-8").splitlines(), 1):
    line = raw.strip()
    if not line or line.startswith("#"):
        continue
    if line.startswith("="):
        side, _, when = line[1:].strip().partition(" ")
        assert side in ("both", "de", "ru") and when in WHEN, f"line {n}: {line}"
        topics.append({"side": side, "when": when, "turns": []})
        continue
    turn = [t.strip() for t in line.split("|")]
    for t in turn:
        assert t and len(t) <= LONGEST, f"line {n}: too long or empty: {t}"
        assert t.replace("{mate}", "").replace("{home}", "").replace("{fallen}", "").count("{") == 0, f"line {n}: {t}"
        assert "{fallen}" not in t or topics[-1]["when"] == "fallen", f"line {n}: {{fallen}} outside a 'fallen' chat"
    assert len(set(turn)) == len(turn), f"line {n}: the same version twice"
    for t in turn:
        if len(t.split()) > 3:
            seen.setdefault(t.lower(), []).append(n)
    topics[-1]["turns"].append(turn)
assert all(len(t["turns"]) >= 2 for t in topics)
for t, where in seen.items():
    if len(where) > 1:
        print("repeated on lines", where, ":", t)

count = lambda side: sum(math.prod(len(v) for v in t["turns"]) for t in topics if t["side"] in side)
lines = sum(len(v) for t in topics for v in t["turns"])
print(f"{len(topics)} subjects, {lines} lines, {count(('both', 'de', 'ru'))} different chats"
      f" (German side {count(('both', 'de'))}, Soviet side {count(('both', 'ru'))})")
out = {side: [{"when": t["when"], "turns": t["turns"]} for t in topics if t["side"] in ("both", side)] for side in ("de", "ru")}
(ROOT / "data/soldier_chats.json").write_text(json.dumps(out, ensure_ascii=False, separators=(",", ":")), encoding="utf-8", newline="\n")
if "--sample" in sys.argv:
    for t in random.sample(topics, int(sys.argv[sys.argv.index("--sample") + 1])):
        print(f"\n[{t['side']} {t['when']}]")
        for i, v in enumerate(t["turns"]):
            print("  AB"[2 + i % 2], random.choice(v))
