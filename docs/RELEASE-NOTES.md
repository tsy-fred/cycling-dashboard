# 原生版验收与交付

以下保留当时的记录，仅供追溯。文中的“当前”、待办、路径和验证结论限于记录时点。接续工作请从项目入口核对现状。

- 2026-10-11：45 项 Swift + 5 项 Python 测试、真实 FIT 只读解析、debug/release 构建及 release 签名校验通过。已实际验收时间线/连续切换详情、默认淡色地图、固定保养区、图表高度/缺失值、全局设置和 AI 空状态布局。已实际验收工具栏排序、更多菜单、AI 未保存草稿/还原及保养重新计时确认；未保存凭证、修改个人记录或调用真实 AI。首次拖入/连续换文件仍待专项验收；完整审查见 docs/BASELINE_REVIEW.md。

## AI 分析分支

- `feature/ai-analyze` 位于独立 worktree `~/orca/workspaces/cycling-dashboard/ai`，提交 `3c1758e` 已合并至 main；后续以主线为准，实现说明见 `docs/AI_ANALYSIS.md`。
- 请求取消及过期结果隔离、保留对话的失败重试、传感器五等分缺失值处理、模型列表配置隔离和目标主机提示均已合入。0.4.1 另修复删除记录后的旧分析范围、半截输出被当作完整回复、钥匙串更新先删除旧凭证的问题。AI 自动测试使用模拟响应，尚未调用真实服务验收。

## 当前版本

- 0.4.1（build 7）基准候选，本地提交 `912253b`（包含基准审查 `62667ad` 和地图联动 `decc2de`），基于 main 的 0.4.0（`9e52c00` / 本地标签 `v0.4.0`）修复；2026-10-11 经用户授权已推送至 origin/main（`912253b`），未推送标签或创建 GitHub Release。
- Apple Silicon release app：`CyclingDashboard/.build/release/CyclingDashboard.app`，已通过 `codesign --verify --deep --strict`。
