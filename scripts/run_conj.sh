#!/bin/sh
# 并卷门：仿真 + 两道独立门禁（错窗波形门、综合晾单）+ 邻线禁串
set -e
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
"$ROOT/scripts/run_sim.sh"
"$ROOT/scripts/run_synth.sh"
"$ROOT/scripts/run_neighbor.sh"
"$ROOT/scripts/run_errwin.sh"
echo "CONJ_PASS" | tee "$ROOT/data/runs/conj.log"
