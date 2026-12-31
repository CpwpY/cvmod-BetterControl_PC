# 更新日志（BetterControl_PC）

## 0.2.1 — 2026-12-31

**适配 0.73.1 / 0.73.2；修复用户报告的 P0「按住 D 再按 Space 蓄力跳时 D 输入被取消」，并修复 0.73.2 拆分装饰透明度后 mod 生命周期把 Self/Other 两值合并的问题。0.73.1 行为回归（247 项）全部复跑通过；0.2.1 没有改变任何既有接管语义（F/G/Q/X1/X2/safe/UpperLift）。**

### 修复（P0）：按住 D 时按 Space，D 的移动被取消
- **根因**：Godot 在 `InputMap.action_erase_event()/action_add_event()` 修改某 action 的事件表时会清空该 action 的当前按压状态；即使物理 D 仍按住、D 仍在 `Right1` 事件表里，`Input.is_action_pressed("Right1")` 也会变 `false`、`Input.get_axis("Left1","Right1")` 变 `0`，引擎不会从仍按着的物理键自动重建。0.2.0 的 `bcpc_tick()` 每 30 tick 调 `refresh_now → bcpc_recompute_conflicts()`，后者先 `bcpc_restore_all_masks()`（把 F 加回 `Right1`）再 `_bcpc_add_mask("Right1", F)`（把 F 再擦除）。玩家按住 D 约半秒后，第 1 次周期重建就擦掉 `Right1` 的按住状态；再按 Space 时原生 `Player.input()` 读到 `move_dir=0`，蓄力跳起手但没有移动。真实 0.73.1 + 0.2.0 归档复现：D 按住至 tick 24 时 `Right1_pressed=true→false`、`axis=1→0`，tick 30/40 仍 false；Space 按下后 `move_dir=0, vx=0`；无 mod 原生基线全程 `true/1`。只在装了带 Right1 mask 的 0.2.x 上出现。
- **修法**：
  1. `bcpc_tick()` 每 30 tick 只刷新 UI 并比较**有效键位签名**（所有非 `ui_` action 的 live + masked 事件、当前 DownDash/UpperLift 绑定、策略）；签名未变绝不再动 `InputMap`。仅进入/离开上下文、改键/读档/重置等导致签名变化时才重算；`_change_event` 即时清签名并 touch 被改 action。
  2. `bcpc_recompute_conflicts()` 不再先全量 `restore_all_masks()`；新 `_bcpc_reconcile_masks(desired)` 做 **diff-only 对账**，只对 desired 与当前 `bcpc_masked_events` 有差异的 action 执行 erase/add，已在 mask 中的 F 不会被周期性擦掉重加。离开上下文/卸载仍恢复全部 mask。
  3. 新增按压状态修复 `_bcpc_heal_action_states()`：凡确实动过事件表之后（进入上下文、暂停/失焦恢复、改键/读档/重置、保存等），按 live `InputMap` 事件的物理键/鼠标键/手柄轴判断是否仍按住（`Input.is_physical_key_pressed` / `Input.is_mouse_button_pressed`）；若引擎把 action 的 pressed 清掉则 `Input.action_press(action, 1.0)` 补回并记入 `bcpc_manual_pressed`；若无 live 物理事件却仍手动 pressed 则 `Input.action_release()`。因此“先按住 D 再进入对局/暂停后恢复/失焦后恢复”、D+G 松开一个剩另一个、重新 mask 等边角也能保持 `Right1`，物理松开后正常释放。F 已被 mask 不在 live 事件里，不会被当作 `Right1` 的物理按下；单独按 F 不会让 `Right1` pressed。
  4. `save_key_map()` 重写为不 restore/re-mask live `InputMap`：按 `_bcpc_effective_events()`（live + 仍被临时 mask 的事件）过滤写原生 `[KeyMap]` 数组，再写 `DownDash/UpperLift` 数组；写盘期间 D 的按住状态不动、`Right1` 事件表不动（F 不落盘）。`has_custom_binding()` 改为直接比较有效事件签名与默认表，同样不改 live `InputMap`。`reset_key_map()/load_key_map()` 保留先释放/恢复 mask → super → 自定义加载 → touch Right1/PassBall1 → 按上下文重算或修复。
- **验证**：真实 Steam 0.73.1 D/Space 回归 **38 PASS / 0 FAIL**；0.73.2 本地工程 D/Space 套件 **40 PASS / 0 FAIL**。D 按住跨 10/30/35/60/65/90/120 帧（4+ 个刷新窗口）始终 `Right1 pressed=true / axis=1 / move_dir=1` 并向右加速；D+Space 时 `move_dir=1, axis=1, jump_press=true` 且再持续 30 帧保持；松 Space 只清跳跃、松 D 才归零、再按恢复；D+G+Space、D 松剩 G、G+Space、D+F（一次下冲且移动不断）、暂停/失焦/恢复、保存 while D held（存档 `Right1=[D,F,G]`、`PassBall1=[L,X1]`、F 不落盘）、F 单独仍只 `(0,1)` 下冲不右移，均通过。

### 修复：0.73.2 拆分装饰透明度后，禁用/重载/卸载把 Self/Other 两值合并
- 0.73.2 的 `PlayerManager` 把单一 `AccessoryAlpha` 拆成 `SelfAccessoryAlpha` 与 `OtherAccessoryAlpha`，旧名成为会同时写两值的兼容 setter；`ConfigManager` 会把旧 `[PlayerManager] AccessoryAlpha` 迁移到两个新键。0.2.0 的 `Controller._capture_base_state()` 按旧名捕获、`_restore_base_state()` 用旧名回写，导致 0.73.2 上 disable/re-apply/uninstall 时 Self 被 Other 覆盖（实测 0.35/0.8 → 0.8/0.8；0.25/0.9 → 0.9/0.9）。
- 0.2.1 的 `Controller` 运行时用 `_has_property()` 检测：若同时存在 `SelfAccessoryAlpha` 与 `OtherAccessoryAlpha`，分别捕获、分别恢复两项（仍 `set_block_signals(true)`，不经过兼容 setter、不触发 `AccessoryAlphaChanged`）；只有旧 `AccessoryAlpha` 的 0.73.1 继续捕获/恢复旧单值。
- **验证**：0.73.2 隔离工程 fresh 18 / prefill 9 / legacy 10 / mixed 9，共 **46 PASS / 0 FAIL**：运行中设 0.35/0.8 与 0.25/0.9、存档预填 Self/Other、仅旧 `AccessoryAlpha=0.42` 迁移、旧键与已存 Self 混合；`ConfigManager.Save/Load`、mod 禁用（`reset_aux_features`→原生脚本恢复）、re-apply、uninstall、再 apply 全程两值分别保持，旧 getter 仍返回 Other。真实 0.73.1 旧值探针 **22 PASS / 0 FAIL**：只有单一 `AccessoryAlpha`，旧值在 attach/disable/re-apply/uninstall 全程保持，保存仍写旧单键、不产生 Self/Other 键。

### 版本 / 兼容说明
- `config.json.version`、`Controller.VERSION`、`PlayerManagerPatch.BCPC_VERSION`、状态日志统一为 `0.2.1`；`config.json.description` 更新说明 0.73.1 真机 + 0.73.2 本地工程验证与两处修复。
- 0.73.2 静态核对（`evidence_0732/static_0731_vs_0732_check.json`）：`PlayerManager` 的输入/改键/保存/重置相关函数、`LevelManager.gd`、`ModLoader.gd`、原生按键行脚本与 `setting.tscn` 按键页、`setting_resolver._key_map`、`Player.input/atk/atk_rpc/caculate_shooot_dir` 与 0.73.1 哈希相同；0.73.2 差异为 Accessory 拆分、ConfigManager 迁移、显示页 Self/Other 行与格挡/后排区等改动。
- 0.73.2 隔离工程（`_bcpc_073_lab/project0732`，Godot 4.6 headless）最终：透明度 46 PASS、原生 UI 两阶段重启 19+17 PASS、gameplay 20 PASS、D/Space 40 PASS、smoke 状态/加载正常，合计 **142 PASS / 0 FAIL**。各日志仅有无 mod 基线也存在的工具主场景原生启动错误（带占位 5 条 / 无占位 6 条 `LevelManager.load_new_player` 越界与 `GameFlow` tutorial `label Nil`），无新增 SCRIPT ERROR/Parse Error；非 Steam 0.73.2 真机 exe。
- 真实 Steam 0.73.1 最终回归：沿用 14 项 **247 PASS / 0 FAIL** + legacy alpha 22 PASS + D/Space 38 PASS = **307 PASS / 0 FAIL / 0 SCRIPT ERROR / 0 Parse Error**；证据在 `_bcpc_073_lab/evidence_0731_021/` 与 `mod_projects/BetterControl_PC_0.2.1_evidence/`。0.2.0 原版保留在 `mods/_archive/BetterControl_PC_0.2.0_20261230/`。
- 未做真实 GUI 截图/人工点击、实体物理鼠标侧键与实体键盘自动化、真实联机房间端到端、0.73.0 单独运行；详见 README 第八节。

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
