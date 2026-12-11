from __future__ import annotations
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
POLICY_FILE = ROOT / "policies" / "rxwin_policy.txt"
RUNS = ROOT / "data" / "runs"

# 口径的唯一来源：policy 文件
MODE_LABEL = {"hold": "粘末好字", "zero": "对外驱零"}


def current_mode() -> str:
    try:
        mode = POLICY_FILE.read_text(encoding="utf-8").strip()
    except FileNotFoundError:
        return "hold"
    return mode if mode in MODE_LABEL else "hold"


def set_mode(mode: str) -> str:
    if mode not in MODE_LABEL:
        raise ValueError(f"unknown mode: {mode}")
    POLICY_FILE.write_text(mode + "\n", encoding="utf-8")
    return mode


def mode_label(mode: str) -> str:
    return MODE_LABEL.get(mode, mode)


def errwin_log() -> str:
    p = RUNS / "errwin.log"
    if not p.exists():
        return ""
    return p.read_text(encoding="utf-8", errors="replace")


def errwin_ran_mode() -> str:
    """最近一次错窗门禁实际用的口径（来自日志）。"""
    for ln in errwin_log().splitlines():
        if ln.startswith("ERRWIN_POLICY "):
            return ln.split(None, 1)[1].strip()
    return ""


def errwin_pass_mode() -> str:
    """最近一次错窗门禁通过时的口径；未通过返回空串。"""
    log = errwin_log()
    if "ERRWIN_PASS mode=" not in log:
        return ""
    for ln in log.splitlines():
        if ln.startswith("ERRWIN_PASS mode="):
            return ln.split("=", 1)[1].strip()
    return ""


def errwin_rows() -> list[list[str]]:
    """把错窗门禁日志折成表格行：成因 · 收字成列 · 判定。"""
    want = [
        ("parity", "奇偶校验出错"),
        ("stop", "止位出错"),
        ("start", "起位采样出错"),
        ("double1", "连续两拍出错（第一拍）"),
        ("double2", "连续两拍出错（第二拍）"),
        ("neighbor", "邻签无错对照"),
    ]
    seen = {}
    sticky_row = None
    for ln in errwin_log().splitlines():
        if ln.startswith("ERRWIN_OK ") or ln.startswith("ERRWIN_FAIL "):
            parts = ln.split()
            status = "OK" if parts[0] == "ERRWIN_OK" else "FAIL"
            tag = parts[1]
            got = ""
            for tok in parts[2:]:
                if tok.startswith("dout="):
                    got = tok.split("=", 1)[1]
            if tag == "sticky":
                word = "保灯" if "hold kept" in ln else ("落灯" if "zero dropped" in ln else "")
                sticky_row = ["粘灯旁路钩", word or "—", "过" if status == "OK" else "失败"]
            else:
                seen[tag] = (status, got)
    rows = []
    for key, name in want:
        status, got = seen.get(key, ("待跑", ""))
        rows.append([name, got or "—", "过" if status == "OK" else ("失败" if status == "FAIL" else "待跑")])
    if sticky_row:
        rows.append(sticky_row)
    # 干净对照单列
    for ln in errwin_log().splitlines():
        if ln.startswith("ERRWIN_CLEAN"):
            got = ""
            for tok in ln.split():
                if tok.startswith("dout="):
                    got = tok.split("=", 1)[1]
            rows.insert(0, ["干净无错对照", got or "—", "过"])
            break
    return rows
