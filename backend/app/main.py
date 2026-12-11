"""串帧控制面：只回 title/summary/lines/table/report，禁止把原始结构包甩给页面。"""

from __future__ import annotations

from typing import Any

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from harness import suite

app = FastAPI(title="串帧", version="0.1.0")
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)


def ui_only(payload: dict) -> dict:
    out: dict[str, Any] = {
        "title": payload.get("title") or "",
        "summary": payload.get("summary") or "",
        "lines": list(payload.get("lines") or []),
    }
    if payload.get("table") is not None:
        out["table"] = payload["table"]
    if payload.get("report"):
        out["report"] = payload["report"]
    if "ok" in payload:
        out["ok"] = bool(payload["ok"])
    return out


@app.get("/api/health")
def health():
    return ui_only(
        {
            "title": "健康",
            "summary": "串帧控制面可用",
            "lines": ["异步成帧观测就绪"],
            "ok": True,
        }
    )


@app.get("/api/catalog")
def api_catalog():
    return ui_only(suite.catalog_view())


@app.post("/api/txwave")
def api_txwave():
    return ui_only(suite.run_tx_wave())


@app.get("/api/rxbytes")
def api_rxbytes():
    return ui_only(suite.rx_view())


@app.get("/api/errwin")
def api_errwin_read():
    """只读：读最近一次错窗门禁结果，不重跑。"""
    return ui_only(suite.errwin_view())


@app.post("/api/errwin")
def api_errwin_run():
    return ui_only(suite.run_errwin_gate())


@app.get("/api/rxwin")
def api_rxwin_get():
    from harness import rxwin

    mode = rxwin.current_mode()
    return ui_only(
        {
            "title": "错窗口径",
            "summary": f"当前口径：{rxwin.mode_label(mode)}（{mode}）",
            "lines": [
                "hold = 粘末好字：出错当拍保留出错前最后一拍合法字节。",
                "zero = 对外驱零：出错当拍收字成列归零。",
                "切换后须按新口径重跑错窗门禁与通关并卷。",
            ],
            "table": {
                "headers": ["口径", "说明"],
                "rows": [
                    ["hold", "粘末好字（保留末值）"],
                    ["zero", "对外驱零（归零）"],
                ],
            },
            "ok": True,
        }
    )


@app.post("/api/rxwin/{mode}")
def api_rxwin_set(mode: str):
    from harness import rxwin

    try:
        rxwin.set_mode(mode)
    except ValueError as exc:
        return ui_only(
            {"title": "错窗口径", "summary": str(exc), "lines": [], "ok": False}
        )
    return ui_only(
        {
            "title": "错窗口径",
            "summary": f"已切换到：{rxwin.mode_label(mode)}",
            "lines": ["请重跑错窗门禁与通关并卷，页面才会按新口径亮绿。"],
            "ok": True,
        }
    )


@app.get("/api/edges")
def api_edges():
    return ui_only(suite.edges_view())


@app.post("/api/parity")
def api_parity():
    return ui_only(suite.parity_view())


@app.post("/api/baud")
def api_baud():
    return ui_only(suite.baud_view())


@app.post("/api/break")
def api_break():
    return ui_only(suite.break_view())


@app.get("/api/loop")
def api_loop():
    return ui_only(suite.loop_view())


@app.post("/api/neighbor")
def api_neighbor():
    return ui_only(suite.neighbor_view())


@app.post("/api/synth")
def api_synth():
    return ui_only(suite.run_synth())


@app.post("/api/suite")
def api_suite():
    return ui_only(suite.run_suite())


@app.get("/api/guide")
def api_guide():
    return ui_only(suite.guide_view())
