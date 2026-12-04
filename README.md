# Nexo — 通用知识连线逃亡（Roblox × Kirino Go v0.5.0 官方标杆 Beta）

![Nexo Key Art](art/nexo-keyart-16x9.jpg)

> **把任何题库变成「神庙逃亡」里的救命验证码！**  
> **Nexo** 是一款基于 **Kirino Go v0.5.0（E01–E05 确定性规则编译器）× Roblox（`--!strict` Luau + Rojo + Studio 官方内置 MCP）** 打造的暗夜霓虹 3 跑道逃亡游戏 Beta。
>
> 角色在浮空霓虹神殿中全自动狂奔，背后烈焰暗影巨兽步步紧逼；接近元素激光门时自动触发**子弹时间**，底部弹出带**陷阱干扰项**的 **3~5 节点验证码连线盘**——一笔划对即轰碎大门、触发 FOV 极速冲刺与冲击波震退巨兽；划错即减速、巨兽扑近，并在局后生成**「逃亡错题回放卡」**。

---

## 核心亮点

- **🔌 通用知识库引擎（零改 Luau 秒切任何学科）**：所有题目与选项均定义在 [`nexo.kirino/entities/puzzles.toml`](nexo.kirino/entities/puzzles.toml)，大厅会自动扫描 `KirinoDB` 渲染全部可用题库。Beta 默认内置 **3 套一键切换实机题库**：
  1. **主推完整战役 · 上海初一英语语法（18 题）**：覆盖牛津/沪教版初一高频易错考点（三单、There be、介词搭配、What/How 感叹句、`look forward to + ing`、`would rather`、现在完成时 `been/gone` & `since/for`、`if` 主将从现、过去被动语态、宾语从句陈述语序、`too...to`、`not only...but also`），从 **3 连线 → 4 连线 → 5 连线 Boss 门**逐级升级；
  2. **跨库演示 A · TOEFL 高频词链（4 题）**：3~5 连线学术同义词与句型；
  3. **跨库演示 B · 上海话魔都生存考（4 题）**：3~5 连线地道沪语表达（`谢谢 → 侬 → 再会`、`搿只 → 生煎馒头 → 味道 → 老灵额 → 呀！`）。
- **🔒 Kirino Go v0.5.0 五引擎硬门禁（E01–E05）**：
  - **E01 预算与防膨胀**：[`constitution.toml`](nexo.kirino/constitution.toml) 锁死 26 道题与 6 件跑酷圣物的加速/震退/奖励上限；
  - **E02 元素克制矩阵**：4 种霓虹元素（⚡雷电 / ❄️霜晶 / 🔥烈焰 / ✨星穹）破盾克制优先级 0 冲突；
  - **E03 `egglog` 防刷金证明**：[`mechanics/rules.toml`](nexo.kirino/mechanics/rules.toml) 证明圣物工坊「购买 → 拆解返还 70% + 1 星尘」绝无无限刷金永动机；
  - **E04 BFS 可达性证明**：[`story/arcs.toml`](nexo.kirino/story/arcs.toml) 证明 3 段神殿常规逃脱 + 集齐「星穹语源圣印」解锁隐藏第 4 段「**星穹语源圣殿 · 真结局**」100% 可达；
  - **E05 官方 Roblox 交付体检 + `KirinoServerGuard` 反外挂**：服务端发题洗牌 + 校验连线顺序与 Nonce 防重放，客户端只读冻结 `KirinoDB.luau`（0 客户端反作弊违规）。
- **⚡ 100% 程序化暗夜霓虹 3D 场景（63 KB `.rbxl` 开箱即玩）**：零外部私有 Asset ID，双击 [`build/Nexo.rbxl`](build/Nexo.rbxl) 在 Roblox Studio 按 **F5** 即可畅玩单人或多人联机。

---

## 工程验证基线

| 验证项 | 实测结果 |
|---|---|
| **Kirino Go E01–E04 编译** (`kirino verify --strict`) | **PASS · 0 errors · 0 warnings · ~6.5 ms**（36 实体 · 4 机制 · 4 剧情节点 / 5 状态） |
| **Luau 字节码编译** (`luau-compile`) | **9 / 9 `.luau` 文件全部 0 语法错误** |
| **无头 Luau VM 单元测试** (`python3 tests/verify_luau_runtime.py`) | **27 / 27 PASS**（验证冻结 DB、26 题子集完整性、ServerGuard 反作弊、E02 克制、E03 拆解防刷金） |
| **Rojo 编译产物** (`rojo build`) | **`build/Nexo.rbxl`（63 KB / 0.06 MiB）** |
| **Kirino Go 官方 E05 体检** ([`E05-Nexo-Delivery-Report.md`](E05-Nexo-Delivery-Report.md)) | **10 PASS · 1 WARN（待本机 Studio 实机 Playtest 保存 `playtest.log`）· 0 FAIL** |
| **便携规则包** | [`nexo.kpack`](nexo.kpack)（10 KB，SHA-256 校验，可直接导入 Kirino Go Desktop） |

---

## 3 分钟快速上手（首次接触 Roblox 也能立刻跑起来）

详细图文级步骤与 Studio 内置 MCP 精修指令请直接查看 **[`docs/Nexo_Roblox_Studio_Quickstart_And_MCP_Guide.md`](docs/Nexo_Roblox_Studio_Quickstart_And_MCP_Guide.md)**：

1. 安装免费桌面软件 **Roblox Studio**（Windows / macOS）：https://create.roblox.com
2. 双击打开本仓库中的 **[`build/Nexo.rbxl`](build/Nexo.rbxl)**；
3. 按 **`F5`（或点击顶栏 ▶ Play）**，直接进入暗夜霓虹大厅：
   - 切换题库（上海初一英语 / TOEFL / 上海话）
   - 点 **🔮 圣物工坊** 试用 E03 防刷金买/拆圣物
   - 点 **▶ 开始逃亡**：`A/D` 或方向键换 3 跑道，`Space` 跳低障，遇激光门**按住拖拽一笔划连线或依次点击**破门加速！

---

## 60 秒扩展任意新学科题库（零改 Luau 代码）

```bash
# 1. 在 nexo.kirino/entities/puzzles.toml 追加新的 [[puzzle]]（自定义 pack_id / pack_label / nodes / answer_chain）
# 2. 毫秒级 E01-E04 严格校验
kirino verify ./nexo.kirino --strict --format agent

# 3. 一键重新同步冻结 KirinoDB.luau（自动维护 default.project.json）
kirino sync-engine ./nexo.kirino --engine roblox --target ./default.project.json

# 4. 重新编译 .rbxl 或用 `rojo serve` 实时热重载进 Roblox Studio
rojo build default.project.json -o build/Nexo.rbxl
```

---

## 目录结构

```text
nexo-roblox/
├── nexo.kirino/                     # Kirino Go 单一规则与题库真源（36 实体 / 3 套知识库）
├── nexo.kpack                       # SHA-256 校验便携样板包（可直接导入 Kirino Go 桌面版）
├── default.project.json             # Rojo 7 工程配置（Kirino Go 自动挂载 ReplicatedStorage.KirinoData）
├── src/
│   ├── KirinoData/                  # Kirino Go 自动生成的 --!strict 冻结 DB / ServerGuard / Skill
│   ├── shared/NexoConfig.luau       # 共享主题色、动态题库发现与纯连线校验器
│   ├── server/
│   │   ├── NexoLogic.luau           # 纯服务端规则/连线判分/E03 圣物经济逻辑
│   │   ├── WorldBuilder.luau        # 100% 程序化暗夜霓虹古遗迹 3 跑道世界生成器
│   │   └── GameServer.server.luau   # 服务端权威逃亡循环、防重放/限流、隐藏第 4 段解锁
│   └── client/
│       ├── RunnerController.client.luau # 60fps 3 跑道逃亡、追击镜头 FOV、3D 暗影巨兽与碎门 VFX
│       └── NexoHud.client.luau      # 去数据地狱暗夜霓虹 HUD、3~5 节点一笔划验证码连线盘、错题本
├── build/Nexo.rbxl                  # 编译好的开箱即玩 Roblox 工程文件（63 KB）
├── tests/verify_luau_runtime.py     # 27 项无头 Luau VM 自动化单元测试
├── art/nexo-keyart-16x9.jpg         # 16:9 宣传主视觉封面图
├── docs/Nexo_Roblox_Studio_Quickstart_And_MCP_Guide.md  # 本机开箱、MCP 精修与录屏指南
└── E05-Nexo-Delivery-Report.md      # 官方 Kirino Go E05 三阶段交付体检报告
```
