# Kirino Go → Roblox (`--!strict` Luau / Rojo + Built-in Studio MCP) 定制开发施工指令（自动生成 · 零幻觉）

## 一、项目权威事实（已通过 Kirino Go E01–E04 数学校验 · 0 报错）
- 项目名称：`nexo`（实体：36 条 [character, puzzle, relic]｜战斗机制：4 条｜剧情节点：4 个｜已穷举状态：5）
- 初始数值 / 好感度：`combo_peak=0, gates_broken=0`
- 绑定引擎工程：`/home/antigravity/roman0102/nexo-roblox/default.project.json`
- Roblox Luau 数据层：已自动同步 `KirinoTypes.luau`、`KirinoDB.luau`（全表 `table.freeze()`）、`KirinoServerGuard.luau` 与 `KIRINO_ROBLOX_SKILL.md`（工程：`Rojo (Nexo)`）
- 数据同步目录：已由 Kirino Go 一键同步就绪（Roblox 挂载到 `ReplicatedStorage.KirinoData`（服务端 `require(ReplicatedStorage.KirinoData.KirinoDB)` + `KirinoServerGuard`，严禁客户端篡改数值/经济））。

## 二、创作者立项访谈定稿（Grill-Me Blueprint）
- **游戏类型**：`action_roguelike`
- **标杆参考游戏**：`Temple Run / Evade / 99 Nights in the Forest`
- **镜头与视角**：`third_person_3d` → 推荐参数：焦距 `38mm`、俯角 `-14°`、光圈 `F4`
- **角色呈现与美术路线**：`stylized_3d_model` → 贴图滤波：`Trilinear (smooth PBR / Cel-shaded)`｜Mipmaps：`开启`｜材质方案：`Stylized3DCelMaterial (SkeletalMesh + WeaponSocket)`
- **战斗 / 核心循环**：`realtime_action`
- **地图与关卡规模**：`connected_zones`
- **推荐 GameMode 骨架**：`AKirinoActionGameMode (Real-Time Top-Down + Relic Mechanics + Wave Spawner)`
- 创作者补充说明：Dark neon ancient temple ruins (deep indigo night sky, glowing obsidian 3-lane track, element-colored laser CAPTCHA gates, blazing Shadow Titan pursuer, clean de-spreadsheet HUD with 3-to-5-link rune swipe pad and post-run mistake review).

## 三、开发与质量硬红线（严禁草率）
1. **严禁硬编码任何剧情台词、好感度、装备/Boss 数值**：必须直接读取 Kirino Go 同步好的数据表（Roblox `ReplicatedStorage.KirinoData.KirinoDB` + `KirinoServerGuard`（所有伤害/经济/抽卡结算必须在 `ServerScriptService` 服务端权威执行，Rojo 管 `.luau` 脚本，Studio Built-in MCP 管场景与 Playtest）），保证后续在 Kirino Go 修改后可一键热更。
2. **后台严密、前台克制（去数据地狱）**：数值结算 100% 严格按 Kirino 数据执行，前端 UI 默认保持干净直觉，硬核公式按需展开。
3. **严禁用纯色方块/白模充当正式场景**：按 `connected_zones` 规模先规划清晰的玩家动线、视线引导和地标，使用统一风格的资产与光影。
4. **交付前强制通过 Kirino Go E05 质检门禁**：
   - 写完代码、同步数据、或打包独立发行版后，必须执行以下命令（或调用 MCP `kirino_audit_engine`），确保全部检查项 **PASS（0 FAIL）** 才可交付：
   ```bash
   kirino audit-engine "/home/antigravity/roman0102/nexo-roblox/nexo.kirino" --roblox "/home/antigravity/roman0102/nexo-roblox/default.project.json"
   ```
