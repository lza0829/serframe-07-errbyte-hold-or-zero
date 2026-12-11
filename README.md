# 串帧（serframe）

异步串行成帧观测底座。主骨：起止位成帧 · 节拍疏密 · 奇偶裁定 · 错窗收字 · 断流 → 仿真过 ∧ 综合无锁存 ∧ 错窗波形门 ∧ 页面对拍。

```bash
docker compose up -d --build
```

观测 http://127.0.0.1:8000 · API http://127.0.0.1:13000

## 错窗收字口径

奇偶校验出错、止位出错、起位采样出错、连续两拍出错这四类错窗，收字成列只有两种口径，二选一、全程不改口：

- `hold` 粘末好字：出错当拍保留出错前最后一拍合法字节，不得清零。
- `zero` 对外驱零：出错当拍收字成列归零，不得挂旧字节冒充成功。

口径只有一个来源：`policies/rxwin_policy.txt`（内容为 `hold` 或 `zero`）。正常无错帧一律写回本拍字节，与此无关。

切换后须按新口径重跑：

```bash
sh scripts/run_errwin.sh          # 按 rxwin_policy.txt 跑错窗波形门
sh scripts/run_accept.sh          # 对外验收：两档互换、冷启动、页面一致
```

`scripts/run_errwin.sh hold|zero` 可临时按指定口径跑，不改写策略文件。
