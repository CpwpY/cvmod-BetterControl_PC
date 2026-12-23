# BetterControl_PC · PC 键位扩展

**适配：Steam PC《赛博排球》0.72.10 ｜ 仅 Windows / PC ｜ 版本 0.1.0 ｜ 作者：CPY**

给 PC 版补上两项键盘/鼠标操作扩展，同时**不新增任何界面、不改原版布局、不直接改游戏源码文件**：

1. **鼠标侧键绑定**——复用原版「设置 → 操作 → 按键」改键界面，等待输入时支持鼠标侧键 **X1 / X2**（`XBUTTON1` / `XBUTTON2`），界面显示为「鼠标侧键1 / 鼠标侧键2」。
2. **一键向下冲刺**——默认按 **F**，合成原版 `Down + Dash` 两个逻辑动作，由游戏原生 `Player.input()` / `dash()` 自己判定；不直接改速度、冷却、体力或同步。

> 仅 PC。手机端 `BetterControls`、`BetterTraining`、`BetterReplay` 均未修改，也不是本 mod 的依赖。
> 兼容测试：与 `BetterPerfectBlock` 同时启用时加载、改键、F 下冲均正常。

---

## 一、鼠标侧键绑定

### 怎么用

1. 打开原版 **设置 → 操作 → 按键**。
2. 像原版一样点击某个动作右侧的按键按钮，进入等待改键状态（按钮高亮）。
3. 按一下鼠标侧键 **X1**（`button_index = 8`）或 **X2**（`button_index = 9`）。
4. 等待状态结束，原生按钮文字立即变为 **「鼠标侧键1」**或**「鼠标侧键2」**；点击保存后写入原版 `config.ini → [KeyMap]`。
5. 取消：再点一次当前正在改键的按钮（与原版相同）。重置：用原版「恢复默认」按钮。

### 捕获规则

| 输入 | 改键等待时的行为 |
|---|---|
| 鼠标 XBUTTON1（8）、XBUTTON2（9）且 `pressed == true` | 捕获，写入当前 action，触发原生 `on_change_over` 完成改键 |
| 侧键释放事件 | 忽略 |
| 左键(1) / 右键(2) / 中键(3) | 忽略（不会把点按钮自身误绑成左键/右键） |
| 滚轮上/下/左/右(4–7) | 忽略 |
| 鼠标移动、重复按下（`double_click`） | 忽略 |
| 键盘 / 手柄 | 完全沿用原版逻辑；手柄改键等待时（`cur_is_joy == true`）本扩展分支不介入 |

- 侧键事件走引擎输入管线 `Input.parse_input_event(InputEventMouseButton)` → `PlayerManager._input()`，并复用原生 `_change_event()`；只替换**当前 action** 的键盘/鼠标/鼠标移动事件，保留手柄事件，不重复添加。
- 冲突行为沿用原版：只清除当前 action 的键鼠事件，**不会解绑其它 action**。
- 键盘改侧键、侧键改键盘都干净替换，不会残留旧事件。
- `PlayerManager.get_key_str()` 返回：`鼠标侧键1` / `鼠标侧键2`；其它鼠标键仍返回原版 `鼠标N`。重载后行按钮文字也会刷新为友好名称。
- 持久化：原版 `ConfigManager.Save()` → `PlayerManager.save_key_map()` → `config.ini` 的 `[KeyMap]`；`ConfigManager.Load()` / 取消 / 重启 / 原生重置均正常；`has_custom_binding()` 忽略本 mod 对 F 的临时接管，不会误报“已自定义”。

### 0.72.10 默认 InputMap 的两个重要事实

- `FreeAtk` 默认鼠标左键(1)、`FreeDig` 默认鼠标右键(2)，本 mod **不改**它们，也不改其显示。
- 原版默认 `PassBall1` 除了 `L` 还带一个**隐藏的鼠标 X1（8）别名**（`get_key_str` 先看到键盘 `L`，所以界面只显示 `L`）；`AtkDig1` 默认除了 `I` 还有中键(3)。因为原版冲突策略是“各 action 各自保留监听”，例如把 X1 绑给其它动作后，按 X1 时可能同时触发该动作和原版 `PassBall1` 的隐藏 X1 别名。这属于原版共享键位行为，本 mod 不擅自删除其它动作的默认绑定；若不想双触发，可在原版按键界面把 `PassBall1` 重新绑到 `L`（会清除它的 X1 别名）。X2（9）默认没有任何动作绑定。

---

## 二、F 一键向下冲刺

### 怎么用

游戏中（真正在可操作状态、窗口有焦点）按 **F**：

- 依次通过 `Input.parse_input_event(InputEventAction)` 发送：
  1. `Down1`（或分队时的 `Down-1`）按下；
  2. `Dash1`（或 `Dash-1`）按下。
- 松开 F 时依次释放 `Dash`、`Down`。
- 之后完全交给原版 `Game._input()` → `Player.input()` → `dash()`：是否可冲刺、方向、力度、冷却、受击保护、完美拦网/普通冲刺等判定全部照旧。**本 mod 不直接修改玩家速度、位置、`can_dash`、冷却计时器，也不发送 RPC/强制位移。**

### 实测行为（Steam 0.72.10，真实 `game.exe --headless`，隔离 D 盘 appdata）

| 场景 | 原生 X+Shift（Down+Dash） | 本 mod 的 F | 结论 |
|---|---|---|---|
| 空中可冲刺（`can_dash=true`） | 触发 1 次 `on_player_dash`，方向 `(0,1)`，3 帧后 `vel=(0, -70.39778)`，`can_dash=false`，`is_down=true` | 完全相同：1 次 `(0,1)`，`vel=(0, -70.39778)`，`can_dash=false`，`is_down=true` | 等价 |
| 地面且 `can_dash=true`、未受击 | 原生 `dash()` 没有“必须空中”守卫：会触发 1 次 `(0,1)`、`vel.y=260.4167`、消耗 `can_dash` 并进入冷却；地面碰撞阻止实际下移 | 完全相同：1 次、`vel.y=260.4167`、`can_dash=false` | 等价，按官方真实行为 |
| `can_dash=false`（冷却/已消耗） | `dash()` 直接 return，不产生冲刺事件 | 同样不产生冲刺事件 | 不绕过冷却 |
| `is_knocked_back=true`（受击） | `dash()` 直接 return，`can_dash` 不被消耗 | 同样不产生冲刺事件，`can_dash` 保持 true | 不绕过受击保护 |
| 长按 F（约 30 帧，含按键重复 echo） | — | 只触发 1 次冲刺；重复按下被吞掉；`Down1/Dash1` 保持按下直到松开 | 不连发 |
| 松开 F | — | `Down1=false, Dash1=false, is_down=false` | 不卡键 |

> **关于“地面”：** 0.72.10 原生 `dash()` 的守卫只有 `is_knocked_back` 与 `can_dash`，没有 `is_on_floor()` 检查。因此“地面 + 可冲刺”时原生 X+Shift 本身就会触发一次向下冲刺尝试（消耗冷却、产生向下速度、被地面挡住），并不是本 mod 额外触发的；F 与原生完全一致。真正让冲刺不触发的是冷却/已消耗（`can_dash=false`）或受击（`is_knocked_back=true`）。

### 触发的状态条件（不抢 F 的场合）

只有同时满足以下条件，F 才作为一键下冲热键工作：

- PC 平台、mod 已启用；
- `Game.is_game_started == true` 且 `Game.is_stop == false`；
- `GameCanvs.state == GameCanvs.State.FIGHT`，且战斗界面已显示（`Game.is_in_title == false`；标题/主页覆盖层即使背后有演示对局也不接管）；
- 不在设置界面（`Game.is_in_setting == false`）、不在回放（`Game.in_replay_session == false`）；
- 不在输入框打字（`Game.is_typing() == false`，聊天框/LineEdit 等聚焦时让位）；
- 当前本地可操作玩家存在（`Game.cur_player`，其次 `cur_player_2p`），且 `state == Player.State.Player`、`disabled == false`；
- 没有处于改键等待（`PlayerManager.is_changing_key == false`）；
- 窗口焦点正常（失焦即释放并退出接管，重新聚焦后再接管）。

不满足时：F 热键不触发、不消费该按键；F 仍按原版绑定工作（例如在标题/设置/聊天框/手柄重绑时）。

### 逻辑动作与分队 / 换边

- 动作名与 `Player.input()` 实际读取的规则一致：默认 `team = "1"` → `Down1` + `Dash1`。
- 当同屏分队（`player.map.is_same_screen_fight == true` 且 `player.team_dir == -1`，即原生 `-1` 控制端）→ `Down-1` + `Dash-1`。已在真实 0.72.10 中把 team2 玩家设为本地控制并用 `is_same_screen_fight=true` 验证：F 按下只置位 `Down-1/Dash-1`，触发 team2 的 `(0,1)` 冲刺，且不碰 `Down1/Dash1`。
- 离线单机、主队 / 客队（由 `Game.cur_player` 指向）均按该玩家实际读取的动作名发送，不写死物理键码；玩家把 `Down` / `Dash` 改绑到其它键时，F 仍发送这两个逻辑动作。
- 若 `cur_player` 为空但 `cur_player_2p` 有效，会回退到 `cur_player_2p`。**同屏 2P 两人同时可操作时，F 只作用于主控制玩家 `cur_player`（通常是 1P）；2P 没有独立的 F 热键**（无法从同一个 F 区分是谁按的）。这是有意限制，不是冲突。

---

## 三、F 与原生键位的冲突：检测与策略

### 检测到的事实

Steam 0.72.10 默认 InputMap 中：

- `Right1` 的物理键包含 **D、F、G**（三个都是默认右移键；界面只显示第一个 `D`）；
- 系统 UI 动作 `ui_filedialog_find` 也绑定了 F（文件对话框查找）。

也就是说，**F 默认已经被右移 Right1 占用**。若直接无条件把 F 当下冲键，会悄悄让 F 失去右移功能。

### 默认策略：`takeover`（显式接管）

用户明确要求默认 F 一键下冲，因此 0.72.10 默认配置为 `"down_dash_key": "F"`, `"down_dash_conflict_policy": "takeover"`：

1. **只在真正游戏内（上述状态条件全部满足）才接管**：把 F 从原版默认绑定中临时移除，使按 F 只触发一键下冲。
   - 只处理**游戏操作动作**中、当前键鼠签名仍等于出厂默认且默认含 F 的动作（0.72.10 即 `Right1`）；`ui_filedialog_find` 等 `ui_*` 系统动作绝不改动。
   - `Right1` 的其余键 **D、G 仍可正常右移**；只有 F 这个备用右移键在游戏内被让给下冲。
   - 不写盘改 InputMap 配置；仅在内存中临时屏蔽。
2. **离开游戏状态立刻归还 F 给 Right1**并释放合成输入：打开设置、进入改键等待（`begin_set_key_map` 立即恢复）、聊天/输入框聚焦、暂停（`is_stop`）、菜单/结算/回放、失焦/窗口切换、切场景、回标题、重载 mod、禁用/卸载/删除 mod。
3. **回到游戏再接管**：回到 FIGHT 且本地玩家可操作时重新检测；如果 F 仍是默认 Right1 的 F，就再次临时屏蔽并启用热键。
4. **保存 KeyMap 不写入临时移除**：
   - `save_key_map()` 保存前先临时还原被屏蔽的 F，调用原生保存后再重新接管；因此在游戏内触发的保存/自动保存/退出保存，`config.ini` 里 `Right1` 仍是 `D、F、G` 三个键。
   - 在标题/设置中保存时本来就未接管，写入的同样是原始 Right1。
   - `reset_key_map()` 恢复默认后，回到游戏仍能重新接管；`has_custom_binding()` 忽略临时屏蔽，不会在只接管 F 时误报自定义。
5. **用户显式把 F 绑到其它动作时，热键让位**：
   - 改键等待期间 F 完全交给原生改键，可以正常把 F 绑给任何动作（包括把 Right1 自定义重绑成只有 F）。
   - 绑定完成后若检测到 F 存在于非默认绑定/非默认键鼠签名中（例如 `Skill1=F`、自定义 `Right1=F`、或把 `Down1/Dash1` 绑成 F），视为用户显式占用：F 热键**不接管、不屏蔽**，F 完全按用户新绑定原生工作（`Right1` 也保留 F）。
   - 之后把该动作改离 F，或使用原版恢复默认，并回到游戏，会重新评估并自动恢复接管。
   - 这样不会出现“刚用原生改键绑了 F 又被 mod 抢走”的情况。

### 可选策略：`safe`（冲突时不接管、只提示）

在 `config.json` 设 `"down_dash_conflict_policy": "safe"`：

- 不修改 InputMap 的任何动作，不屏蔽任何键。
- 只有当 `down_dash_key` **没有绑定到任何非 `ui_*` 动作**时才启用 F 下冲；只要有冲突（默认 F 与 Right1 冲突就是这样）热键自动禁用，F 保持原生右移/原生动作。
- 默认 F + `safe` ⇒ 热键禁用，但鼠标侧键绑定照常工作。若想启用：在原版按键界面把 `Right1` 改绑成不含 F 的键（例如只绑 D；注意原生改绑会替换该动作全部键鼠事件），或把 `down_dash_key` 改成空闲键（如 `H`），保存后回到游戏即可自动启用。
- 状态变化会打印到游戏日志（`[BetterControl_PC] status: ...`），不新增界面，也不弹窗打扰。

### 改了 F 冲突策略后如何恢复原生

- 关闭/禁用本 mod、卸载、删除 mod 文件夹，或直接退出游戏：接管只存在于内存，`PlayerManager` 恢复原版脚本，`Right1` 的 D/F/G 全部归还，F 恢复右移。
- 不需要删除或手改 `config.ini`；本 mod 不禁用、不删除任何原版配置。
- 本 mod 自身不创建 `user://` 存档文件（只读 mod 目录的 `config.json`）；卸载时无残留配置。

---

## 四、config.json 可调字段

位置：mod 安装目录 `BetterControl_PC/config.json`（例如 `%APPDATA%\Godot\app_userdata\Cyber Volleyball\mods\BetterControl_PC\config.json` 所在的用户 mod 目录）。修改后重启游戏，或在 mod 面板重新加载/重进让 aux 脚本重新读取。

| 字段 | 默认 | 说明 |
|---|---|---|
| `mod_name` | `"BetterControl_PC"` | 固定 mod 名（单数 Control，仅 PC） |
| `version` | `"0.1.0"` | 版本 |
| `author` | `"CPY"` | 作者署名 |
| `aux_script` | `"Controller.gd"` | ModLoader 启动时加载的控制器 |
| `down_dash_key` | `"F"` | 一键下冲热键（键盘键名，如 `"F"`、`"H"`、`"Space"` 等 Godot 键名；使用物理键匹配）。无效/空值回退 F。自定义键若与原版其它动作冲突，按同样规则检测：takeover 仅接管默认绑定；显式/自定义绑定则让位；`safe` 下禁用。 |
| `down_dash_conflict_policy` | `"takeover"` | `takeover`：默认 F 与 Right1 冲突时游戏内临时接管 F（D/G 仍右移）；`safe`：冲突时不接管、禁用热键。无效值回退 `takeover`。 |

其它文件与 `config.json` 里的中文字段（`display_name` / `description`）供 mod 市场显示，不影响行为。

---

## 五、实现方式（改了哪些函数）

不修改 `game.pck`、不覆盖 `Player/Actions/*.gd`、不使用会删除配置的清理脚本；仅通过 `aux_script` 在启动时对 `PlayerManager` autoload 做**可还原的运行时子类替换**，并在禁用/卸载/reset 时恢复原版脚本与全部原生状态（含出厂默认表、信号连接、难度/配件等设置值）。

- **`Controller.gd`**（`extends Node`，ModLoader aux 控制器）
  - `apply(root)`：PC 平台判断（`OS.get_name()` / `GameCanvs.is_mobile_app()`；Android/iOS/Web 直接跳过）、读取 `config.json`、延迟到 `PlayerManager` ready 后挂载补丁。
  - `_attach()` / `_attach_now()`：保存原生状态 → `set_script(PlayerManagerPatch.gd)` → 恢复原生状态 → `bcpc_configure(keycode, policy, enabled)`；连接 `Window.focus_exited/focus_entered`、`ConfigManager.on_config_loaded`；加载失败或 PlayerManager 已被其它第三方脚本接管时安全跳过。
  - `_process()`：每帧调用 `PlayerManager.bcpc_tick()` 做上下文检测/清理/定期刷新。
  - `reset()` / `uninstall(root)` / `_detach()`：释放合成输入、解除屏蔽、恢复原生 `PlayerManager.gd` 与原生状态；不删除原版键位配置；`uninstall` 只做恢复，不删存档。
- **`PlayerManagerPatch.gd`**（`extends "res://Game/PlayerManager.gd"`）
  - `_input(event)` 重写：改键等待时捕获 X1/X2；非改键时处理 F 热键；其余键盘/手柄事件 `super._input(event)` 交给原版。
  - `get_key_str(keys)` 重写：8→`鼠标侧键1`，9→`鼠标侧键2`，其它键保持原版格式。
  - `begin_set_key_map()` 重写：进入改键等待前先让出 F（释放并恢复屏蔽），保证原生键盘 F 可正常绑定。
  - `_change_event()` 重写：调用原版绑定逻辑；若当前 action 正被临时屏蔽则先丢弃旧屏蔽事件；必要时重算冲突。
  - `reset_key_map()` / `load_key_map(config)` / `save_key_map(config)` / `has_custom_binding()` 重写：
    - reset/load 清空并重算临时屏蔽；
    - save 前临时还原 F，保存后重新接管，保证不把接管写入 `config.ini`；
    - has_custom_binding 临时还原后比较原厂默认，再恢复接管。
  - 新增：`bcpc_configure`、`bcpc_shutdown`、`bcpc_set_focus`、`bcpc_tick`、`bcpc_has_active_context`、`bcpc_active_player`、`bcpc_current_suffix`、`bcpc_recompute_conflicts`、`bcpc_is_default_f_binding`、`bcpc_mask_action`、`bcpc_restore_all_masks`、`bcpc_release_hotkey`、`bcpc_handle_hotkey_key`、`bcpc_send_action`、`bcpc_refresh_key_ui` 等辅助方法。
  - 原版 `PlayerManager.gd` 文件本身未被修改；`reset()` 后恢复的脚本路径为 `res://Game/PlayerManager.gd`，`_default_*` 出厂默认表与原生信号连接保持可用。

---

## 六、实测证据摘要（真实 Steam PC 0.72.10）

- 运行环境：`D:\Steam\steamapps\common\Cyber Volleyball\game.exe`，日志打印 `version=0.72.10`；Godot 4.6.stable；**D 盘隔离 `APPDATA` / `LOCALAPPDATA`**（不改动真实用户数据）。
- 自动化测试均为真实游戏进程 `--headless --fixed-fps 60`，通过 mod 辅助探针走真实引擎入口：原生 `Game.start_game("Train")`、`LevelManager.load_new_player`、原生 `OneSettingKey._on_button_pressed()` / `on_change_over`、`Input.parse_input_event()`、`ConfigManager.Save()/Load()`、`PlayerManager.reset_key_map()`、`ModLoader.uninstall()` 等；逐项断言全部 PASS（0 失败）：
  1. 侧键绑定：`Skill1` 改绑 X1、`SoftAtk1` 改绑 X2；`get_key_str` 与原生按钮文本显示「鼠标侧键1/2」；InputMap 仅保留对应 `InputEventMouseButton(button_index=8/9)`，旧键盘事件被清除且无重复；左/右/中键、滚轮 4–7、鼠标移动、侧键释放全部被忽略；点击当前按钮取消不改变原绑定；原生重置恢复 `R`/`J`、无鼠标残留；手柄 `cur_is_joy` 分支仍可正常绑定手柄键、忽略鼠标侧键；X1/X2 原生触发 `Skill1`（`skill_use_seq +1`）与 `SoftAtk1`（进入普攻 `cur_atk_type` 并播放动画）；未绑定的 X2 不触发 `Skill1`。
  2. 持久化：`ConfigManager.Save()` 写入 `[KeyMap] Skill1=鼠标X1、SoftAtk1=鼠标X2`；重启同一 appdata 后绑定、友好显示、原生按钮文本、动作触发全部保留；`has_custom_binding()==true`。原生取消/重载路径 `ConfigManager.Load()` 丢弃未保存绑定并恢复 `R`。键盘→侧键→键盘 K 替换无残留；重置后 X1 不再触发 `Skill1`，默认 `R` 恢复触发。
  3. F 等价：见上表；空中和地面 `on_player_dash` 次数/方向/速度/`can_dash`/`is_down` 一致；冷却与受击不绕过；长按+echo 仅 1 次；松开 `Down1/Dash1/is_down` 全清。
  4. F 让位/恢复：标题/主页（`Game.is_in_title=true`、`fight_control` 未显示）不接管；设置打开、改键等待（按 F 可把 Skill1 绑为 F，期间 0 次冲刺）、LineEdit 聚焦打字、`is_stop` 暂停、`GameCanvs.state=MENU`、`Window.focus_exited` 信号：热键停用、F 归还 `Right1` 且不冲刺；关闭设置/恢复焦点/回 FIGHT 后重新接管。显式把 F 绑到 `Skill1` 后：热键让位、`Right1` 保留 F，F 原生触发 `Skill1` 而非下冲；重置默认后重新接管。`ui_filedialog_find` 的 F 未被修改。
  5. 保存/重置/卸载/重载：游戏内激活接管时 `ConfigManager.Save()` 仍把 `Right1` 写为 D/F/G；原生恢复按钮后 `has_custom_binding()==false`、配置 Right1 仍 D/F/G，回游戏重新接管；`ModLoader.uninstall()` 后 `PlayerManager` 回到 `res://Game/PlayerManager.gd`、Right1 恢复 D/F/G、F 不再是下冲热键；重启游戏以及调用 `ModLoader.apply_aux_features()` 重新加载 mod 后均恢复补丁、接管与 F 下冲（默认表仍完整）。
  6. 配置：`safe` 策略下默认 F 不屏蔽 Right1、热键禁用；把 Right1 原生改绑为只含 D 后热键自动启用；`down_dash_key="H"` + takeover 下 H 触发下冲、Right1 保留 D/F/G、F 保持原生右移；保存的 Right1 仍 D/F/G。
  7. 分队动作名：team2 本地玩家 + `is_same_screen_fight=true` → F 只置位 `Down-1/Dash-1`，触发 team2 `(0,1)` 冲刺，松开清空，不碰 `Down1/Dash1`。
  8. 共存：同时加载 `BetterPerfectBlock` 时，其控制器/设置注入正常、BPB 与 BetterControl_PC 同时 active；原生按键改绑 X1、X1 触发 Skill、F 下冲均正常；日志无 `SCRIPT ERROR` / `Parse Error`（仅游戏退出时既有资源未释放/测试手动清场的引擎提示，与本 mod 无关）。

> 最终回归共 **148 条 PASS 断言、0 条 FAIL**（含标题/主页覆盖层不接管的 `title_guard.py`）；原始日志、探针脚本副本与汇总表保存在 `D:\dsh-data\cybervolley-collection\_bcpc_lab\evidence\`（`TEST_SUMMARY.md`、各 `*.out` 日志）。发布包内只包含运行时必需文件与文档/封面。

### 未测项 / 已知限制（如实说明）

- **真实 GUI 交互/可视化验证未完成**：本机 CUA 访问游戏窗口的审批超时（`APP_ACCESS_TIMED_OUT`），因此没有做人工鼠标点击/真实窗口截图；所有行为验证来自真实 Steam 0.72.10 可执行文件的 headless 隔离实测。原生设置行文本、`on_change_over` 刷新、保存/重载流程是在真实游戏内调用原生脚本方法验证的，不是仅静态推断。
- **真实物理鼠标侧键硬件未测**：没有实际按物理 X1/X2；测试使用 `InputEventMouseButton(button_index=8/9, pressed=true)` 经 `Input.parse_input_event()` 走真实引擎输入管线。真实硬件产生的事件同为 `MOUSE_BUTTON_XBUTTON1/XBUTTON2`（8/9）。不同鼠标驱动把额外按键映射为 6/7 或键盘宏时不会被本 mod 当作侧键。
- **联机/同屏 2P 完整对局未端到端实测**：F 只发送原版本地动作，不碰网络层；`-1` 分队通过 headless 模拟验证，未开真实 2P/联机房间。同屏 2P 只有主控制玩家 `cur_player` 享有 F 热键。
- **移动端 / 手柄-only 未运行**：仅 PC；`Android/iOS/Web` 分支设计为不安装补丁；PC 上已验证手柄改键分支不受影响，未在手机安装本 mod 实测。手机请继续使用独立的 `BetterControls`。
- **其它游戏版本未测**：只针对 0.72.10。其它版本默认键位或 `PlayerManager` 结构变化可能需要适配。
- F 是键盘热键（不支持把鼠标侧键/手柄键设为 F 热键）；改装 F 到另一个**已被显式使用**的键会按文档让位；F 冲突状态只在日志/README/config 说明，不新增界面提示。
- 若用户把 F 显式绑给其它动作后想恢复 F 接管：请恢复默认或把该动作改离 F，并回到游戏；详细见上。

---

## 七、安装 / 卸载

- 安装：把 `BetterControl_PC` 文件夹（或市场安装的 `BetterControl_PC.zip`）放入用户 mod 目录；在游戏 mod 面板启用；ModLoader 在启动/应用 mod 时加载 `Controller.gd`。首次安装后若已进入游戏，重开游戏或在 mod 面板重新应用即可。
- 卸载/禁用：在 mod 面板关闭或删除 `BetterControl_PC`；本 mod 的 `reset()` / `uninstall()` 会立即释放合成输入并恢复 `PlayerManager` 与 Right1 的 F。无需清理任何用户配置；原版键位与存档不受影响。

---

*BetterControl_PC 0.1.0 · 2026-12-23 · 作者 CPY*
