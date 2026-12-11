#!/bin/sh
# 错窗收字门禁：按 policies/rxwin_policy.txt 单一来源选择口径，跑四类错因 + 干净对照，
# 并核对错窗形态与所选口径一致；同时在同一样本上核验“保留末值 / 归零”互斥不同。
# 用法：run_errwin.sh [hold|zero]
set -e
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/data/runs"
mkdir -p "$OUT"
cd "$ROOT"

POLICY_FILE="$ROOT/policies/rxwin_policy.txt"

# 命令行可临时覆盖口径（不写回策略文件），否则以策略文件为准
if [ -n "$1" ]; then
    MODE="$1"
else
    MODE="$(tr -d '[:space:]' < "$POLICY_FILE")"
fi

case "$MODE" in
    hold) DEFS="" ;;
    zero) DEFS="-DSF_WIN_ZERO" ;;
    *) echo "ERRWIN_FAIL bad_policy=$MODE" | tee "$OUT/errwin.log"; exit 1 ;;
esac

echo "ERRWIN_POLICY $MODE" | tee "$OUT/errwin.log"

RTL="rtl/baud_gen.v rtl/parity_unit.v rtl/uart_tx.v rtl/uart_rx.v rtl/break_watch.v rtl/mid_pulse.v rtl/sticky_err.v rtl/dual_lane.v rtl/batch_lane.v rtl/uart_top.v"

run_mode() {
    # $1=hold|zero  $2=日志文件
    case "$1" in
        hold) D="" ;;
        zero) D="-DSF_WIN_ZERO" ;;
    esac
    iverilog -g2012 -I rtl $D -o "$OUT/errwin_$1.vvp" $RTL tb/tb_errwin.v
    vvp "$OUT/errwin_$1.vvp" > "$2" 2>&1
}

# ---- 主口径跑一遍，写正式日志 ----
run_mode "$MODE" "$OUT/errwin_run.log"
cat "$OUT/errwin_run.log" >> "$OUT/errwin.log"

grep -q "TB_PASS errwin" "$OUT/errwin_run.log"
grep -q "ERRWIN_CLEAN dout=c3" "$OUT/errwin_run.log"
for cause in parity stop start double; do
    grep -q "ERRWIN_OK $cause" "$OUT/errwin_run.log" || {
        echo "ERRWIN_FAIL missing_$cause" | tee -a "$OUT/errwin.log"; exit 1; }
done
if [ "$MODE" = "hold" ]; then
    grep -q "ERRWIN_OK parity dout=a5"  "$OUT/errwin_run.log" || { echo "ERRWIN_FAIL shape_parity" | tee -a "$OUT/errwin.log"; exit 1; }
    grep -q "ERRWIN_OK stop dout=3c"    "$OUT/errwin_run.log" || { echo "ERRWIN_FAIL shape_stop"   | tee -a "$OUT/errwin.log"; exit 1; }
    grep -q "ERRWIN_OK start dout=96"   "$OUT/errwin_run.log" || { echo "ERRWIN_FAIL shape_start"  | tee -a "$OUT/errwin.log"; exit 1; }
    grep -q "ERRWIN_OK double1 dout=5a" "$OUT/errwin_run.log" || { echo "ERRWIN_FAIL shape_double" | tee -a "$OUT/errwin.log"; exit 1; }
else
    grep -q "ERRWIN_OK parity dout=00"  "$OUT/errwin_run.log" || { echo "ERRWIN_FAIL shape_parity" | tee -a "$OUT/errwin.log"; exit 1; }
    grep -q "ERRWIN_OK stop dout=00"    "$OUT/errwin_run.log" || { echo "ERRWIN_FAIL shape_stop"   | tee -a "$OUT/errwin.log"; exit 1; }
    grep -q "ERRWIN_OK start dout=00"   "$OUT/errwin_run.log" || { echo "ERRWIN_FAIL shape_start"  | tee -a "$OUT/errwin.log"; exit 1; }
    grep -q "ERRWIN_OK double1 dout=00" "$OUT/errwin_run.log" || { echo "ERRWIN_FAIL shape_double" | tee -a "$OUT/errwin.log"; exit 1; }
fi
grep -q "ERRWIN_OK neighbor dout=77" "$OUT/errwin_run.log" || { echo "ERRWIN_FAIL neighbor" | tee -a "$OUT/errwin.log"; exit 1; }

# 粘灯旁路钩须与口径同源，不得直通未生效
if [ "$MODE" = "hold" ]; then
    grep -q "ERRWIN_OK sticky hold kept" "$OUT/errwin_run.log" || { echo "ERRWIN_FAIL sticky_hold" | tee -a "$OUT/errwin.log"; exit 1; }
else
    grep -q "ERRWIN_OK sticky zero dropped" "$OUT/errwin_run.log" || { echo "ERRWIN_FAIL sticky_zero" | tee -a "$OUT/errwin.log"; exit 1; }
fi

# ---- 互斥不同：同一份必错样本，另一面口径下奇偶/止位错窗读数必须不同 ----
OTHER=zero; [ "$MODE" = "zero" ] && OTHER=hold
run_mode "$OTHER" "$OUT/errwin_other.log"
par_self=$(grep "ERRWIN_OK parity dout=" "$OUT/errwin_run.log" | head -1 | sed 's/.*dout=\([0-9a-fA-F]*\).*/\1/')
par_othr=$(grep "ERRWIN_OK parity dout=" "$OUT/errwin_other.log" | head -1 | sed 's/.*dout=\([0-9a-fA-F]*\).*/\1/')
stp_self=$(grep "ERRWIN_OK stop dout=" "$OUT/errwin_run.log" | head -1 | sed 's/.*dout=\([0-9a-fA-F]*\).*/\1/')
stp_othr=$(grep "ERRWIN_OK stop dout=" "$OUT/errwin_other.log" | head -1 | sed 's/.*dout=\([0-9a-fA-F]*\).*/\1/')
if [ -z "$par_self" ] || [ -z "$par_othr" ] || [ -z "$stp_self" ] || [ -z "$stp_othr" ]; then
    echo "ERRWIN_FAIL missing_swap" | tee -a "$OUT/errwin.log"; exit 1
fi
[ "$par_self" != "$par_othr" ] || { echo "ERRWIN_FAIL parity_not_exclusive" | tee -a "$OUT/errwin.log"; exit 1; }
[ "$stp_self" != "$stp_othr" ] || { echo "ERRWIN_FAIL stop_not_exclusive" | tee -a "$OUT/errwin.log"; exit 1; }
echo "ERRWIN_SWAP parity $par_self<->$par_othr stop $stp_self<->$stp_othr" | tee -a "$OUT/errwin.log"

echo "ERRWIN_PASS mode=$MODE" | tee -a "$OUT/errwin.log"
