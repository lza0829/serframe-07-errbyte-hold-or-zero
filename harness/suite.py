from __future__ import annotations

import subprocess
from pathlib import Path

from harness import dual_slot, frame_table, rxwin, synth_parse, wave_parse

ROOT = Path(__file__).resolve().parents[1]
RUNS = ROOT / "data" / "runs"


def _run(script: str) -> tuple[bool, str]:
    path = ROOT / "scripts" / script
    RUNS.mkdir(parents=True, exist_ok=True)
    proc = subprocess.run(
        ["sh", str(path)],
        cwd=str(ROOT),
        capture_output=True,
        text=True,
        timeout=180,
    )
    text = ((proc.stdout or "") + chr(10) + (proc.stderr or "")).strip()
    return proc.returncode == 0, text


def catalog_view() -> dict:
    names = (ROOT / "data" / "fixtures" / "scenario_names.txt").read_text(
        encoding="utf-8"
    ).splitlines()
    return {
        "title": "线册首页",
        "summary": f"已装夹具 {len(names)} 套，覆盖回路、奇偶、节拍、断流、邻线与合装",
        "lines": [
            "本册主骨是异步成帧，不是队列满空，也不是行场像素窗。",
            "夹具只作现象样本；通关要仿真、综合晾单与页面对拍同时站住。",
        ],
        "table": {
            "headers": ["序号", "夹具"],
            "rows": [[str(i), n] for i, n in enumerate(names, 1)],
        },
        "ok": True,
    }


def run_tx_wave() -> dict:
    ok, log = _run("run_sim.sh")
    lines = [ln for ln in log.splitlines() if ln.strip()][-12:]
    return {
        "title": "发沿线拍",
        "summary": "发送沿与回路字节已对齐" if ok else "发沿线拍未过",
        "lines": lines or ["（无输出）"],
        "table": {
            "headers": ["项", "结果"],
            "rows": [["回路激励", "通过" if ok else "失败"], ["标记", wave_parse.sim_banner()]],
        },
        "ok": ok,
    }


def rx_view() -> dict:
    """收字成列：展示正常字节列 + 错窗（若已跑）读数，形态须紧贴所选口径。"""
    rows = frame_table.byte_rows()
    mode = rxwin.current_mode()
    label = rxwin.mode_label(mode)
    sim_ok = (RUNS / "sim.log").exists() and "TB_PASS" in (RUNS / "sim.log").read_text(
        encoding="utf-8", errors="replace"
    )
    ew_pass = rxwin.errwin_pass_mode()
    ew_same = ew_pass == mode and bool(ew_pass)
    err_rows = rxwin.errwin_rows() if rxwin.errwin_log() else []
    lines = [
        "成列只展示可读字节与过否，不甩原始结构包。",
        f"错窗收字口径：{label}（{mode}）。",
    ]
    if mode == "hold":
        lines.append("错窗读数须等于出错前最后一拍合法字节，不得清成零。")
    else:
        lines.append("错窗读数须归零，不得继续挂着旧的合法字节冒充本拍接收成功。")
    if ew_pass and not ew_same:
        lines.append(f"注意：错窗门禁上次按另一套口径（{ew_pass}）通过，须按当前口径重跑。")
    if not sim_ok:
        lines.append("回路对读尚未跑（不影响错窗口径判定，但通关并卷仍需它）。")
    table = {"headers": ["字节", "期望"], "rows": rows}
    if err_rows:
        table = {
            "headers": ["错窗成因", "收字成列读数", "判定"],
            "rows": err_rows,
        }
    # 收字成列对外过关只由“错窗形态紧贴所选口径”决定；回路对读单独在别的页核。
    ok = ew_same
    return {
        "title": "收字成列",
        "summary": (
            f"正常字节对齐，错窗按“{label}”展示"
            if ok
            else "请先按当前口径跑错窗门禁"
        ),
        "lines": lines,
        "table": table,
        "ok": ok,
    }


def edges_view() -> dict:
    mode = rxwin.current_mode()
    label = rxwin.mode_label(mode)
    shape = "保留末值" if mode == "hold" else "归零"
    return {
        "title": "起止格位",
        "summary": "起位拉低、止位拉高是成帧边界",
        "lines": [
            "起位必须能在线上看到一段低电平。",
            "止位回到高电平；毛刺命运由听边策略决定，题面不点名空桩。",
            f"起位采样出错当拍，收字成列按“{label}”口径处理（{shape}），不得改口。",
        ],
        "table": {
            "headers": ["格位", "对外观感"],
            "rows": [["起位", "拉低开帧"], ["数据位", "低位先出"], ["止位", "拉高收束"]],
        },
        "ok": True,
    }


def parity_view() -> dict:
    ok, log = _run("run_parity.sh")
    mode = rxwin.current_mode()
    label = rxwin.mode_label(mode)
    if mode == "hold":
        note = "出错当拍收字成列须保留出错前最后一拍合法字节（粘末好字），不清零。"
    else:
        note = "出错当拍收字成列须归零（对外驱零），不得挂旧字节冒充成功。"
    lines = [ln for ln in log.splitlines() if ln.strip()][-10:] or ["（无输出）"]
    lines.append(note)
    return {
        "title": "奇偶裁定",
        "summary": f"奇偶夹具已跑通，错窗口径：{label}" if ok else "奇偶裁定未过",
        "lines": lines,
        "table": {
            "headers": ["用例", "数据", "期望"],
            "rows": frame_table.parity_rows(),
        },
        "ok": ok,
    }


def baud_view() -> dict:
    ok, log = _run("run_baud.sh")
    return {
        "title": "节拍疏密",
        "summary": "节拍发生器吐沿正常" if ok else "节拍疏密未过",
        "lines": [ln for ln in log.splitlines() if ln.strip()][-8:] or ["（无输出）"],
        "ok": ok,
    }


def break_view() -> dict:
    ok, log = _run("run_break.sh")
    return {
        "title": "断流标记",
        "summary": "长拉低可记一记断流" if ok else "断流标记未过",
        "lines": [ln for ln in log.splitlines() if ln.strip()][-8:] or ["（无输出）"],
        "ok": ok,
    }


def loop_view() -> dict:
    return {
        "title": "回路对读",
        "summary": wave_parse.sim_banner(),
        "lines": [
            "发送线折回接收后，字节列必须对得上。",
            "对拍与发沿线拍、收字成列同边，缺一未完成。",
        ],
        "table": {"headers": ["序号", "夹具", "状态"], "rows": wave_parse.scenario_rows()},
        "ok": "已绿" in wave_parse.sim_banner(),
    }


def neighbor_view() -> dict:
    ok_n, log = _run("run_neighbor.sh")
    probe = dual_slot.probe_parallel()
    ok = ok_n and probe["ok"]
    return {
        "title": "邻线禁串",
        "summary": probe["note"] if ok else "邻线禁串未过",
        "lines": [
            f"甲槽：{' '.join(probe['a'])}",
            f"乙槽：{' '.join(probe['b'])}",
            *[ln for ln in log.splitlines() if ln.strip()][-6:],
        ],
        "table": {
            "headers": ["项", "结果"],
            "rows": [
                ["双线旁路激励", "通过" if ok_n else "失败"],
                ["双线程私有读", "分开" if probe["ok"] else "串改"],
            ],
        },
        "ok": ok,
    }


def run_synth() -> dict:
    ok, log = _run("run_synth.sh")
    status = synth_parse.synth_status()
    latch_hit = synth_parse.latch_hit(log) if log else status["latch_hit"]
    ok = ok and (not latch_hit) and ("SYNTH_PASS" in log)
    return {
        "title": "综合晾单",
        "summary": "未发现锁存器痕迹" if ok else "综合晾单未过",
        "lines": [ln for ln in log.splitlines() if ln.strip()][-10:] or status["lines"],
        "table": {
            "headers": ["项", "结果"],
            "rows": [
                ["综合脚本", "通过" if ok else "失败"],
                ["锁存器痕迹", "有" if latch_hit else "无"],
            ],
        },
        "ok": ok,
    }


def errwin_view() -> dict:
    """只读：展示最近一次错窗门禁的结果与读数，不重跑。"""
    mode = rxwin.current_mode()
    label = rxwin.mode_label(mode)
    ran = rxwin.errwin_ran_mode()
    passed = rxwin.errwin_pass_mode()
    ok = bool(passed) and passed == mode
    if not ran:
        summary = "尚未跑过错窗波形门"
    elif ok:
        summary = f"错窗收字门禁通过，口径：{label}"
    elif passed and passed != mode:
        summary = f"错窗门禁上次按另一套口径（{passed}）通过，须按当前口径重跑"
    else:
        summary = "错窗波形门未过"
    return {
        "title": "错窗波形门",
        "summary": summary,
        "lines": [
            f"当前口径：{label}（{mode}）。",
            "四类错因（奇偶、止位、起位、连续两拍）与干净对照须全部复现。",
            "错窗读数形态须紧贴当前口径，两档输出互斥不同。",
        ],
        "table": {
            "headers": ["错窗成因", "收字成列读数", "判定"],
            "rows": rxwin.errwin_rows(),
        },
        "ok": ok,
    }


def run_errwin_gate() -> dict:
    """错窗波形门：按当前策略跑 errwin 门禁，独立亮绿。"""
    mode = rxwin.current_mode()
    label = rxwin.mode_label(mode)
    ok, log = _run("run_errwin.sh")
    lines = [ln for ln in log.splitlines() if ln.strip()][-10:] or ["（无输出）"]
    return {
        "title": "错窗波形门",
        "summary": f"错窗收字门禁通过，口径：{label}" if ok else "错窗波形门未过",
        "lines": lines,
        "table": {
            "headers": ["项", "结果"],
            "rows": [
                ["错窗口径", f"{label}（{mode}）"],
                ["门禁", "通过" if ok else "失败"],
            ],
        },
        "ok": ok,
    }


def _page_consistent_with_policy() -> tuple[bool, str]:
    """收字页与提示页说法须一致：收字页形态、奇偶页/起止页提示都用同一口径。"""
    mode = rxwin.current_mode()
    label = rxwin.mode_label(mode)
    ew_pass = rxwin.errwin_pass_mode()
    if ew_pass != mode:
        return False, f"错窗门禁上次口径（{ew_pass or '未跑'}）与当前（{mode}）不符"
    # 收字页的错窗读数形态须贴当前口径
    rows = {r[0]: r for r in rxwin.errwin_rows()}
    want = {"hold": "保留末值", "zero": "归零"}[mode]
    expect = {
        "奇偶校验出错": "a5" if mode == "hold" else "00",
        "止位出错": "3c" if mode == "hold" else "00",
        "起位采样出错": "96" if mode == "hold" else "00",
    }
    for name, want_hex in expect.items():
        row = rows.get(name)
        if not row or row[1] != want_hex:
            return False, f"收字成列错窗读数不符“{want}”口径：{name}"
    # 提示页（奇偶裁定 / 起止格位）必须宣称同一口径，不得指向另一套
    other = "对外驱零" if mode == "hold" else "粘末好字"
    for page in (parity_view(), edges_view()):
        blob = page.get("summary", "") + " ".join(page.get("lines", []))
        if label not in blob:
            return False, f"{page.get('title')}页未宣称“{label}”口径"
        if other in blob:
            return False, f"{page.get('title')}页混入另一套“{other}”口径"
    return True, f"口径一致：{label}"


def run_suite() -> dict:
    a = run_tx_wave()
    b = run_synth()
    c = neighbor_view()
    d = run_errwin_gate()
    consistent, why = _page_consistent_with_policy()
    ok = bool(a.get("ok") and b.get("ok") and c.get("ok") and d.get("ok") and consistent)
    return {
        "title": "通关并卷",
        "summary": (
            "仿真、综合晾单、邻线禁串、错窗波形门同时站住，且页面口径一致"
            if ok
            else "通关并卷未齐"
        ),
        "lines": [
            f"发沿线拍：{'过' if a.get('ok') else '未过'}",
            f"综合晾单：{'过' if b.get('ok') else '未过'}",
            f"邻线禁串：{'过' if c.get('ok') else '未过'}",
            f"错窗波形门：{'过' if d.get('ok') else '未过'}",
            f"页面口径：{why}",
            "综合晾单与错窗波形门两道独立门禁均须可核验；缺任一页则整笔未完成。",
        ],
        "table": {
            "headers": ["合取项", "结果"],
            "rows": [
                ["发沿线拍", "过" if a.get("ok") else "未过"],
                ["综合晾单", "过" if b.get("ok") else "未过"],
                ["邻线禁串", "过" if c.get("ok") else "未过"],
                ["错窗波形门", "过" if d.get("ok") else "未过"],
                ["页面口径一致", "过" if consistent else "未过"],
            ],
        },
        "ok": ok,
    }


def guide_view() -> dict:
    mode = rxwin.current_mode()
    label = rxwin.mode_label(mode)
    return {
        "title": "入门说明",
        "summary": "串帧观测面使用约定",
        "lines": [
            "页面只展示中文摘要、表格与短备忘，不会弹出原始结构包。",
            "先看线册首页，再按需跑发沿线拍、奇偶裁定、节拍疏密、断流标记。",
            f"错窗收字口径当前为“{label}”；可在本页翻转口径，翻转后须重跑错窗波形门与通关并卷。",
            "通关并卷要求多页同时过关；综合晾单必须无锁存痕迹，错窗波形门须单独亮绿。",
            "菜单不用英文缩写或实验室速记词。",
        ],
        "ok": True,
    }
