# 《Nexo》本机 Roblox Studio 开箱试玩、内置 MCP 精修 & E05 满绿签收指南

本手册专为**第一次上手 Roblox Studio** 与 **Kirino Go v0.5.0 × Roblox 双 MCP 工作流**设计。按照下面 4 步，最快 **5 分钟**就能在你的 Windows / macOS 电脑上实机跑起《Nexo》，完成 11/11 全绿 E05 终审并录制短视频宣传素材！

---

## 第一步：安装 Roblox Studio 并直接双击试玩（3 分钟）

1. 前往官方创作者页面免费下载 **Roblox Studio**（仅几百 MB，支持 Windows / macOS）：  
   👉 https://create.roblox.com
2. 注册/登录一个免费 Roblox 账号并启动 Studio。
3. **免装 Rojo 直接开箱试玩**：
   - 直接双击打开交付包里的 **`build/Nexo.rbxl`**（或在 Studio 菜单点 `File -> Open from File...` 选择 `Nexo.rbxl`）。
   - 按 **`F5`**（或点击顶部蓝色 **`▶ Play`** 按钮）即可直接进入暗夜霓虹神殿大厅！
4. **实机体验清单**：
   - 在底部大厅卡片中点击切换 **3 套知识题库**：`上海初一英语语法 (18题)` / `TOEFL 高频词链 (4题)` / `上海话魔都生存考 (4题)`；
   - 点击 **🔮 圣物工坊**，用初始 120 符文币试买 `语源护盾`（扣 100），再点拆解（返还 70 币 + 1 星尘，直观感受 E03 防刷金）；
   - 点击 **▶ 开始逃亡**：
     - 键盘 **`A / D`** 或 **`◀ / ▶`** 切 3 条跑道吃金币、躲红色激光栏，**`Space`** 跳跃；
     - 接近激光门自动进入**子弹时间**，底部弹出 **3~5 节点验证码连线盘**，**按住鼠标左键一笔划拖过正确词块**（或依次点击），躲开陷阱词块 → **轰碎大门 + FOV 极速冲刺 + 冲击波震退暗影巨兽！**
     - 跑完查看自动生成的 **📖 逃亡错题回放卡**。
5. **体验多人同场竞速（可选，免装玩家 App）**：
   - 在 Studio 顶部切到 **`Test`** 标签页 → 选择 `Local Server` + `2 Players` → 点击 **`Start`**，即可在本机弹出 2 个联机窗口，看到两个玩家在霓虹桥上同场并跑！

---

## 第二步：保存实机 `playtest.log`，把 E05 从 10/11 刷成 11/11 全绿 PASS

目前云端已通过全部 **10 项静态、编译与包体检查（0 FAIL）**，仅剩最后 1 项需由你本机 Roblox Studio 实机跑一遍输出日志来真实签收：

1. 在 Roblox Studio 打开 **`View -> Output`** 面板；
2. 按 **`F5` Play** 跑通一局（建议确认 Output 中出现绿/白日志：  
   `[NexoServer] Boot verified — KirinoDB entities=36 mechanics=4 story=4 packs=3 (0 missing references)`  
   `[NexoClient] RunnerController ready ...`  
   `[NexoClient] NexoHud ready ...`  
   且 **0 条红色报错**）；
3. 全选复制 Output 面板内容，保存为 `build/playtest.log`；
4. 在项目根目录运行官方 E05 体检：
   ```bash
   kirino audit-engine ./nexo.kirino --roblox ./default.project.json --build-dir ./build
   ```
   预期结果：**`11 PASS · 0 WARN · 0 FAIL`**！

---

## 第三步：进阶双 MCP 联调（Rojo 管代码 + Roblox Studio 官方内置 MCP 管 3D 场景精修）

当你准备把 Beta 进一步打磨成可正式 Publish 上线的公开版（加更精致的 3D 建筑/模型、定制音效、甚至上架 Roblox 平台）时，开启官方双 MCP：

1. **开启 Roblox Studio 官方内置 MCP Server**：
   - 打开 `Nexo.rbxl` → 右侧打开 **Assistant** 面板 → 点击右上角 **`...`** → **Manage MCP Servers** → 开启 **`Enable Studio as MCP server`** → 点击 **Copy MCP config**。
2. **接入 Kirino Go 9 工具 MCP Server**（放在同一个 `mcpServers` 配置里）：
   ```bash
   # Claude Code
   claude mcp add kirino-go -- kirino mcp --project "/你的路径/nexo-roblox/nexo.kirino"
   ```
3. **启动 Rojo 实时热同步**（安装 Rojo CLI + Studio Rojo 插件后）：
   ```bash
   rojo serve
   ```
   在 Studio 中点 Rojo 插件 **Connect**，从此你改 `nexo.kirino/*.toml` → `kirino sync-engine --engine roblox` 会 1 秒热更新到 Studio！

### 可直接发给本机 Codex / Claude Code（连上双 MCP）的「M2 场景与视听精修指令」

```text
请配合当前已连接的 Kirino Go MCP 与 Roblox Studio 官方内置 MCP，对《Nexo》进行 M2 视听与场景精修（严格遵守分工：所有 `.luau` 脚本通过磁盘 + Rojo 维护，3D 场景/光照/音效与 Playtest 截图通过 Studio 内置 MCP 操作）：

【硬红线】
1. 绝不手改 `src/KirinoData/*.luau`，任何题目/圣物/数值修改必须走 `nexo.kirino/` + `kirino_verify` + `kirino_sync_engine`。
2. `src/client/*.client.luau` 严禁引用 `KirinoServerGuard` 或修改只读 `KirinoDB`。

【M2 精修目标】
1. **3D 视觉升级**：在 Studio 中优化 `Lighting`（微调 Bloom/Sky/星云感），强化 3D 暗影巨兽的动态压迫感，在每道激光门上方增加漂浮旋转的符文全息环，在终极第 4 段「星穹语源圣殿」加入金色星环隧道特效。
2. **爽感音效闭环**：接入 Roblox Creator Store 免费 CC0/官方合规音效（连线节点清脆音阶升调 `Do-Re-Mi-Fa-Sol`、破门玻璃碎裂 + 冲击波轰鸣、巨兽低吼、暗夜合成器跑酷 BGM）。
3. **录屏与发布准备**：在 Studio 中跑一局完整实机 Playtest，保存无报错 Output 到 `build/playtest.log`，拍摄 3 张 1920x1080 高光截图（① 大厅 3 题库切换 ② 子弹时间 5 连线激光门 ③ 破门冲击波震退暗影巨兽），最后运行 `kirino audit-engine ./nexo.kirino --roblox ./default.project.json --build-dir ./build` 拿到 11/11 全绿 E05 终审！
```

---

## 第四步：短视频/社区营销 30 秒高光演示套路（直接可拍！）

1. **前 5 秒强反差开场**：直接切实机画面——暗夜霓虹神殿里巨兽狂追，激光门升起上海初一英语易错题 **`[If it]` `[rains]` `[will rain]` `[tomorrow,]` `[I will]` `[stay home]`**，故意连错一次 `will rain` 被巨兽扑脸吓一跳，第二遍一笔划对 `rains` 轰碎大门极速冲刺！
2. **中段 10 秒跨学科反转**：回到大厅 1 秒把题库从 **「上海初一英语语法」** 切到 **「上海话魔都生存考」** 或 **「TOEFL 词链」**，演示下一秒激光门变成 `搿只 → 生煎馒头 → 味道 → 老灵额 → 呀！`！
3. **收尾 10 秒 Kirino Go 硬核卖点**：切回 Kirino Go 桌面版/终端，把 `dismantle_relic_refund` 从 `70` 改成 `110`，不到 10ms 立刻弹出 **`E03 刷金永动机拦截`**；切回 `70` 一键同步 Roblox + 展示 **E05 11/11 全绿终审**！
