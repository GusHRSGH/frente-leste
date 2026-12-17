#!/usr/bin/env bash
# Regression test: runs seeded AI-vs-AI battles headless.
# Usage: GODOT=/path/to/godot tools/run_tests.sh [seeds] [seconds]
# Fails (exit 1) on any script error. Prints win/draw rate and battle lengths.
set -u
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
SEEDS="${1:-8}"
SECONDS_LIMIT="${2:-480}"
"$GODOT" --headless --path . --import >/dev/null 2>&1
fail=0; wins_g=0; wins_s=0; draws=0; total_len=0
for seed in $(seq 1 "$SEEDS"); do
  out=$(timeout 600 "$GODOT" --headless --path . --fixed-fps 30 -- --autobattle --seconds="$SECONDS_LIMIT" --seed="$seed" --weather=$(( seed % 3 + 1 )) 2>&1 \
        | grep -v 'Parameter "m" is null\|mesh_storage.h')
  if echo "$out" | grep -qE "SCRIPT ERROR|Parse Error|Invalid call|Invalid access|Invalid get|Invalid set"; then
    echo "seed $seed: SCRIPT ERROR"; echo "$out" | grep -E -A2 "SCRIPT ERROR|Invalid" | head -10; fail=1; continue
  fi
  len=$(echo "$out" | sed -n 's/.*SUMMARY (\([0-9]*\) s simulated).*/\1/p')
  winner=$(echo "$out" | sed -n 's/^winner: //p')
  [ -z "$len" ] && { echo "seed $seed: no summary (crash?)"; fail=1; continue; }
  total_len=$((total_len + len))
  case "$winner" in
    Wehrmacht) wins_g=$((wins_g+1));;
    "Red Army") wins_s=$((wins_s+1));;
    *) draws=$((draws+1));;
  esac
  extra=$(echo "$out" | grep -E "cover while" | sed 's/time in cover while enemy known: /cover /' | tr -s ' ' | tr '\n' ' ')
  echo "seed $seed: ${len}s  winner: $winner  | $extra"
done
echo "---- Wehrmacht $wins_g | Red Army $wins_s | draws $draws | avg length $((total_len / SEEDS))s"
# Close-assault smoke test: a lone tank parked in front of the Soviet platoon.
out=$(timeout 600 "$GODOT" --headless --path . --fixed-fps 30 -- --autobattle --seconds=150 --seed=1 --test-at 2>&1 \
      | grep -v 'Parameter "m" is null\|mesh_storage.h')
if echo "$out" | grep -qE "SCRIPT ERROR|Parse Error|Invalid call|Invalid access|Invalid get|Invalid set"; then
  echo "test-at: SCRIPT ERROR"; fail=1
else
  echo "test-at: $(echo "$out" | grep -c 'goes after') hunts, $(echo "$out" | grep -c 'throws a') AT throws | $(echo "$out" | grep 'Pz 38(t) #211 ' | tail -1 | tr -s ' ')"
fi
# Menu options smoke test: difficulty, squad count, playing the Soviets.
for extra in "--difficulty=0 --squads=1" "--difficulty=2 --squads=2" "--play-soviet --difficulty=2"; do
  out=$(timeout 600 "$GODOT" --headless --path . --fixed-fps 30 -- --autobattle --seconds=200 --seed=7 $extra 2>&1 \
        | grep -v 'Parameter "m" is null\|mesh_storage.h')
  if echo "$out" | grep -qE "SCRIPT ERROR|Parse Error|Invalid call|Invalid access|Invalid get|Invalid set"; then
    echo "$extra: SCRIPT ERROR"; fail=1
  else
    echo "$extra: winner $(echo "$out" | sed -n 's/^winner: //p')"
  fi
done
exit $fail
