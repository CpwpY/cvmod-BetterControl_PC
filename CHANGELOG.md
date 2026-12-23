# 更新日志（BetterControl_PC）

## 0.1.0 — 2026-12-23

首个版本。仅 PC，适配 Steam《赛博排球》**0.72.10**；不改手机端 `BetterControls`，不改 `BetterTraining` / `BetterReplay`。

### 新增：鼠标侧键绑定
- 复用原版「设置 → 操作 → 按键」界面，不新增控件/布局。
- 改键等待时捕获鼠标侧键 `XBUTTON1`(8) / `XBUTTON2`(9) 的 `pressed=true` 事件，经 `Input.parse_input_event` 走真实输入管线并由 `PlayerManager` 原生 `_change_event()` 完成绑定。
- 忽略左/右/中键、滚轮、移动、释放与重复事件；点击当前改键按钮取消的行为同原版；`cur_is_joy` 手柄分支不介入。
- 原生按钮与 `get_key_str()` 显示为「鼠标侧键1 / 鼠标侧键2」；重启/重载后按钮文字自动刷新为友好名称。
- 使用原版 `KeyMap` 存档：保存、重载、取消、原生恢复默认、键盘↔侧键互改、`has_custom_binding()` 均正常。
- 键盘改侧键/侧键改键盘干净替换，无旧事件残留或重复；冲突沿用原版（不会解绑其它 action）。

### 新增：F 一键向下冲刺
- 默认 `down_dash_key: "F"`；按下 F 通过 `InputEventAction` 依次合成 `Down1 → Dash1`（同屏 `-1` 控制端为 `Down-1 → Dash-1`），松开时释放 `Dash → Down`；由原版 `Player.input()` / `dash()` 判定，不直接改速度/冷却/体力/同步。
- 一次按下只触发一次冲刺；按住/按键重复不连发；按住期间保持 Down 状态；松开、失焦、打开设置、改键等待、聊天打字、暂停/菜单、切场景、退出/禁用/卸载时清理合成输入。
- 仅在实际可操作的游戏状态启用；与原生键盘、鼠标左/右键、手柄分支并存。
- 标题/主页覆盖层（`Game.is_in_title == true`，战斗界面未显示）不接管；即使背景存在演示对局也不会在菜单抢 F。
- **F 冲突检测**：0.72.10 默认 `Right1` 物理键为 D、F、G（F 是右移备用键），`ui_filedialog_find` 也用了 F。默认策略 `takeover`：只在游戏内临时从默认 `Right1` 屏蔽 F（D、G 仍右移，系统 UI 动作不动）；设置/改键/聊天/菜单/失焦/切场景/回后台/禁用/卸载时立即恢复 F 给 Right1；保存 KeyMap 前先还原、保存后重新接管，不把临时移除写进 `config.ini`；原生恢复默认后回游戏会重新接管。若用户显式把 F 绑到其它动作，热键让位给原生绑定。
- 可选 `down_dash_conflict_policy: "safe"`：不修改任何动作；有冲突时禁用热键（默认 F 与 Right1 冲突即禁用）；把 Right1 改绑离 F 或改用空闲键后自动启用。默认热点键可改 `down_dash_key`（如 `"H"`）。

### 兼容 / 限制
- 与 `BetterPerfectBlock` 同时启用实测通过（其设置注入/控制器正常，侧键改绑与 F 下冲均可用）。
- 真实 Steam 0.72.10 `game.exe` + D 盘隔离 appdata 的 headless 实测覆盖全部核心行为；**真实 GUI 可视化/人工点击验证未完成（CUA 审批超时）**；**真实物理鼠标侧键硬件未测**（用 `InputEventMouseButton` X1/X2 经 `Input.parse_input_event` 验证）。
- 地面且 `can_dash=true` 时原版 `dash()` 本身会触发向下冲刺尝试（消耗冷却/产生向下速度，被地面挡住）；F 与原生 X+Shift 一致，未额外特判。`can_dash=false` 或 `is_knocked_back=true` 时 F 不冲刺。
- 原版默认 `PassBall1` 自带隐藏的鼠标 X1(8) 别名、`AtkDig1` 自带中键(3)；绑定 X1 到其它动作时遵循原版共享行为，可能同时触发 PassBall，README 已说明处理办法。
- 同屏 2P 两人同时可操作时 F 仅作用于主控制玩家 `cur_player`；未做真实联机/2P 房间端到端测试；未在 Android/iOS 上运行本 mod（设计为 PC only，移动端直接跳过安装补丁）。

### 文件
- `config.json`、`Controller.gd`、`PlayerManagerPatch.gd`、`README.md`、`CHANGELOG.md`、`cover.png`。
- 原版 `PlayerManager.gd` 文件未改动；运行时子类可还原，禁用/卸载恢复原版脚本、默认表与状态；不创建用户存档，不删除原版键位/配置。
