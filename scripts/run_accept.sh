#!/bin/sh
# 对外验收脚本：串起两道独立门禁与页面一致性，覆盖：
#  1) 四类错因 + 干净对照全部复现，错窗形态紧贴所选口径；
#  2) 页面一致：收字页/奇偶页/起止页/通关并卷同口径，说法不一时判失败；
#  3) 两道独立门禁（错窗波形门、综合晾单）均亮绿且可核验；
#  4) 切换口径后，奇偶出错与止位出错两样本的收字形态互换；
#  5) 冷启动（清运行目录、新进程）后仍遵循同一套口径。
set -e
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

fail() { echo "ACCEPT_FAIL $1"; exit 1; }

run_gate() {  # $1=mode
    sh scripts/run_errwin.sh "$1" > "data/runs/accept_errwin_$1.stdout" 2>&1 \
        || fail "errwin_$1"
    cp data/runs/errwin_run.log "data/runs/accept_errwin_$1.log"
    grep -q "ERRWIN_PASS mode=$1" "data/runs/accept_errwin_$1.stdout" \
        || fail "errwin_pass_$1"
    grep -q "ERRWIN_SWAP" "data/runs/errwin.log" \
        || fail "errwin_swap_$1"
}

echo "== 1. 默认口径（hold）四类错因复现 + 独立门禁"
printf 'hold\n' > policies/rxwin_policy.txt
run_gate hold
sh scripts/run_synth.sh > data/runs/accept_synth.log 2>&1 || fail synth
grep -q "SYNTH_PASS" data/runs/accept_synth.log || fail synth_pass

for c in parity stop start double; do
    grep -q "ERRWIN_OK $c" data/runs/accept_errwin_hold.log || fail "cause_$c"
done
grep -q "ERRWIN_CLEAN dout=c3" data/runs/accept_errwin_hold.log || fail clean

echo "== 2. 页面一致（hold）"
PYTHONPATH="$ROOT/backend:$ROOT" python3 - <<'PY' || fail page_hold
import sys
from harness import suite
ok, why = suite._page_consistent_with_policy()
print("page_hold", ok, why)
sys.exit(0 if ok else 1)
PY

echo "== 3. 切换口径到 zero，形态互换"
printf 'zero\n' > policies/rxwin_policy.txt
run_gate zero
sh scripts/run_synth.sh > data/runs/accept_synth_zero.log 2>&1 || fail synth_zero
grep -q "SYNTH_PASS" data/runs/accept_synth_zero.log || fail synth_pass_zero
grep -q "ERRWIN_SWAP parity 00<->a5 stop 00<->3c" data/runs/accept_errwin_zero.stdout \
    || fail swap_shape
PYTHONPATH="$ROOT/backend:$ROOT" python3 - <<'PY' || fail page_zero
import sys
from harness import suite
ok, why = suite._page_consistent_with_policy()
print("page_zero", ok, why)
sys.exit(0 if ok else 1)
PY

echo "== 4. 冷启动后重跑仍遵循同一套口径（zero）"
rm -rf data/runs/errwin*.log data/runs/errwin*.vvp
PYTHONPATH="$ROOT/backend:$ROOT" python3 - <<'PY' || fail cold
import sys
from harness import rxwin, suite
assert rxwin.current_mode() == "zero", rxwin.current_mode()
g = suite.run_errwin_gate()
assert g["ok"], g["summary"]
ok, why = suite._page_consistent_with_policy()
print("cold_zero", ok, why)
sys.exit(0 if ok else 1)
PY

echo "== 5. 再切回 hold，冷启动同样绿"
printf 'hold\n' > policies/rxwin_policy.txt
rm -rf data/runs/errwin*.log data/runs/errwin*.vvp
PYTHONPATH="$ROOT/backend:$ROOT" python3 - <<'PY' || fail cold_hold
import sys
from harness import rxwin, suite
assert rxwin.current_mode() == "hold", rxwin.current_mode()
g = suite.run_errwin_gate()
assert g["ok"], g["summary"]
ok, why = suite._page_consistent_with_policy()
print("cold_hold", ok, why)
sys.exit(0 if ok else 1)
PY

echo "ACCEPT_PASS"
