# 更新日志（BetterControl_PC）

## 0.2.0 — 2026-12-30

**适配改为 Steam PC《赛博排球》0.73.x；真机实测 0.73.1（0.73.0 的 PlayerManager / setting* / player 输入与攻击相关源码一致）。不再支持 0.72.x；0.1.0 原版已归档在 `mods/_archive/BetterControl_PC_0.1.0_20261223/`。**

### 新增：原生按键页两行自定义项（不新增窗口/面板）
- 复用原版「设置 → 操作 → 按键」页：在「玩家2」的 `Cancel-1` 之后追加原生样式标题「扩展快捷键」+ 两行**未修改的原生 `OneSettingKey` 场景**（`one_setting_key.tscn`/`one_setting_key.gd`），节点名 `DownDash`、`UpperLift`，标签「一键向下冲刺」「一键上挑球」。
- 通过 `SettingResolver` 注入两个 `SettingableKeyMap`（节 `KeyMap`），原生 `reset()/on_change_over/_refresh_rows/ResetKeys/取消/保存` 全链路生效；原生 34 个按键行不改。
- 两行都支持改绑任意键盘键（含 Ctrl/Shift/Alt 修饰组合，按完整修饰状态精确匹配）或鼠标侧键 X1/X2（显示「鼠标侧键1/2」）；左/右/中键、滚轮、移动、释放不捕获；取消/键盘↔侧键互换正常；改键完成的那次按键/释放不触发热键。
- 持久化：以 `InputEvent` 数组写入原生 `config.ini` 的 `[KeyMap] DownDash/UpperLift`；`save_key_map()` 在 resolver 字符串写入之后覆盖为事件数组；重载/重启/取消/原生重置正常；无 BOM。

### 新增：UpperLift 一键上挑球（默认 H）
- 核实 0.73.x 原版：`Cancel1`=物理 Ctrl(4194326)、`HeavyAtk1`=U(85)；`Cancel` 按下 → `is_cancel=true`；`HeavyAtk` 按下 → `atk_rpc(HighUnPass if is_cancel else Kill)`。默认 H 已遍历验证不占用任何原生 action。
- 一键触发经 `Input.parse_input_event(InputEventAction)` 依次合成：`Cancel(team)` 按下 → `HeavyAtk(team)` 按下 → `Cancel(team)` 立即释放；`HeavyAtk` 保持到热键松开再释放。`is_cancel` 不会在按住期间常驻 true，按住 H 时按 J/U 仍是 Normal(1)/Kill(2)。
- 由原生 `Player.input → atk_rpc → atk` 决定一切；不直接调 `atk_rpc/atk`、不改球/冷却/同步。真机对照原生 Ctrl+U：`on_player_atk` 均 HighUnPass(4)，`atk_dir=(1,-74.33334)`、strength 1.0、`cur_atk_value=14052064.7525787`、AtkCd 1.0、Shoot 状态一致，命中后 +5/+30 帧球速与位置数值**逐位相同**。
- 原生动画门/冷却/触球/后排规则全部继承：0.73 `back_row_count=1, line=50%` 时后排玩家在前场区空中按 H 与原生 Ctrl+U 同样被拦截（error 音、无动画/无 atk 事件/无冷却），后排线外空中则允许；后排规则不会绕过。
- 长按/echo/重复 press 不连发；松开/失焦/改键/设置/暂停/菜单/卸载清合成状态；支持 `-1` 分队（同屏 team2 发 `Cancel-1/HeavyAtk-1/Cancel-1`）。
- 冲突：默认 H 空闲；若改到原生占用的键盘键则原生动作与上挑球各自监听（实测绑 U 时原生 `HeavyAtk1` 先以 Kill(2) 起手，不应把 U 当上挑键）；改到鼠标 X1 时会屏蔽默认 `PassBall1` 的隐藏 X1 别名（详见下）；X2 空闲；原生 `PassBall1` 默认 X1 别名、`AtkDig1` 中键 3 的说明保留。

### 变更：DownDash 改为当前绑定键通用接管
- 默认仍 F；可在原生 UI 改到任意键盘键/X1/X2；去掉 0.1.0 写死 F keycode 的实现。
- 键盘绑定：仅当 DownDash 当前键是默认 `Right1` 的 D/F/G 且 Right1 仍为出厂签名时，在活跃游戏内临时从 Right1 移除**当前绑定键**（F→只屏蔽 F，D/G 仍右移；改 Q→不碰 Right1，F 回归原生右移；改 G→屏蔽 G，F/D 仍右移并验证 F 原生移动）。离开游戏/改键/保存/禁用/卸载立即归还；保存前还原，`config.ini` 的 Right1 始终 D/F/G；`has_custom_binding` 忽略临时 mask。
- 鼠标 X1/X2：若 DownDash 或 UpperLift 当前绑定到 X1，活跃游戏内临时屏蔽**出厂默认**的 `PassBall1` X1 别名（PassBall1 实时只剩 L；键盘 L 仍可原生传球），X1 只触发热键；X2 无原生默认绑定不屏蔽；离开/保存/卸载恢复 PassBall1 L+X1；用户自定义过的 PassBall1 不在此列（原生共享）。实测 DownDash=X1 按 X1 只冲刺不传球/不上挑；DownDash=X2 时 X1 仍是原生 PassBall1。
- 其它原生键盘冲突沿用原生各自监听；两行绑同一键时 DownDash 优先（README 提醒避免）。
- `safe` 策略泛化到当前绑定键：不 mask；DownDash 当前键与任何原生非 UI action 冲突时停用（F vs Right1、X1 vs PassBall1 等），空闲 Q/X2 启用；UpperLift 不受 safe 约束。旧 `down_dash_key` 仍作无原生存档时的初始种子；已保存的 `config.ini` 绑定优先；原生重置恢复出厂 F/H。

### 兼容 / 生命周期
- 与 `BetterPerfectBlock 0.2.0`、`BetterControls 1.2.0` 同时启用实测：三者控制器/设置均正常，F/H 可用，无 SCRIPT/Parse ERROR。
- `uninstall`/禁用：恢复原生 `PlayerManager.gd`、resolver 55 项、InputMap 无自定义 action、默认表 148 项、原生 34 行；移出两行与标题；保留 `config.ini` 里已有自定义数组（重装可恢复）；`apply_aux_features()` 重载后恢复绑定与热键。
- 0.73.1 真机全量回归见 `README.md` 第七节与 `mod_projects/BetterControl_PC_0.2.0_evidence/`；未做真实 GUI 截图（CUA 审批不可用）与物理鼠标硬件测试，如实标注。

## 0.1.0 — 2026-12-23

> 历史版本：仅适配 0.72.10；原版归档 `mods/_archive/BetterControl_PC_0.1.0_20261223/`。0.2.0 不兼容 0.72.x。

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
