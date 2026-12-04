---
name: kirino-rule-guard
description: Single-source-of-truth game rules & E01-E05 compiler guard for TapTap Maker (Maker MCP), Cocos Creator, and TypeScript/Web games powered by Kirino Go.
---

# Kirino Go × TapTap 制造 / TypeScript 规则守护 Skill

本项目 (`nexo`) 的所有角色属性、技能/卡牌数值、元素相克倍率、连招规则与多结局剧情节点均由 **Kirino Go 确定性编译器** 统一验证并生成至本目录：
- `kirino.db.ts`（零配置 ESM 强类型数据库 + 查询函数）
- `kirino.types.ts`（字面量联合类型 `KirinoEntityId` / `KirinoStoryNodeId`）
- `kirino.data.json`（完整 JSON 真源，共 36 个实体、4 条连招、4 个剧情节点、4 条属性克制）

## 给 AI Agent（TapTap 制造 Maker MCP / Claude Code / Codex / Cursor）的硬性纪律
1. **严禁在玩法代码里硬编码数值与剧情**：永远从 `./kirino.db` 导入 `KIRINO_DB`、`getEntity()`、`getElementMultiplier()`、`getStoryNode()`，禁止手写魔数伤害或杜撰不存在的道具 ID。
2. **改数值走 Kirino Go，不手改生成文件**：需要调整技能伤害、卡牌费用、掉率或隐藏结局条件时，先调用 `kirino_set_entity_field` / `kirino_verify`（或 `kirino verify`）确认 **E01 预算红线 / E03 egglog 防无限环 / E04 BFS 防死锁 0 错误**，再运行 `kirino_sync_engine` 刷新本目录。
3. **前端“去数据地狱”原则**：后台严格按 `KIRINO_DB` 精准结算，但玩家界面保持清爽直观（隐藏冗余公式，仅在悬停或详情弹窗按需展开）。
4. **发布 TapTap / Web 构建前执行 E05 门禁**：
   ```bash
   kirino audit-engine <project.kirino> --ts <本项目根目录> --build-dir <dist 构建输出目录>
   ```
   确认 Pre-Sync + TS 工程预检 + 包体健康检查全部 PASS 后再通过 Maker MCP 或 CLI 发布。
