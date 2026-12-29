# BetterControl_PC · PC 键位扩展

**版本 0.2.0 ｜ 适配：Steam PC《赛博排球》0.73.x（真机实测 0.73.1；0.73.0 的输入/按键/设置相关源码与 0.73.1 一致）｜ 仅 PC ｜ 作者：CPY**

> 0.2.0 只面向 **0.73.x**，不再兼容 0.72.x；0.72.10 的 0.1.0 原版保留在 `mods/_archive/BetterControl_PC_0.1.0_20261223/`。
> 本机 Steam 实际运行日志为 `version=0.73.1`，因此下文真机数字全部来自 **0.73.1**；没有伪称在 0.73.0 运行过。

在**不新增独立窗口/面板、不改游戏原文件**的前提下，复用了原版「设置 → 操作 → 按键」界面，把两项 PC 快捷键扩展做成与原生按键完全相同的行：

1. **一键向下冲刺 `DownDash`（默认 F）**——按一次合成原版 `Down + Dash` 两个逻辑动作，由原生 `Player.input()/dash()` 判定。
2. **一键上挑球 `UpperLift`（默认 H）**——按一次走原生 `Cancel + HeavyAtk` 的 `is_cancel` 分支得到 `AtkType.HighUnPass`，即原版 PC 的 **Ctrl+U** 上挑球；完整受原生冷却/动画/触球/后排规则/网络同步约束。

两行都可以像原生按键一样改绑：**任意键盘键**（含带 Ctrl/Shift/Alt 修饰键组合）或 **鼠标侧键 X1 / X2**；按钮显示「鼠标侧键1 / 鼠标侧键2」。

---

## 一、两行在原生 UI 的哪里？

打开 **设置 → 操作 → 按键**，滚动到页面最下方（「玩家2」的 `Cancel-1` 之后）：

```
玩家1
恢复默认（原生 ResetKeys）
Left1 ... Cancel1（原生 18 行，原样未动）
玩家2
Left-1 ... Cancel-1（原生 16 行，原样未动）
━━━━━━━━━━━━━━━━━━━━
扩展快捷键                 ← 原生 one_setting_label 样式的标题
一键向下冲刺      [ F ]    ← 节点名 DownDash，原生 OneSettingKey
一键上挑球        [ H ]    ← 节点名 UpperLift，原生 OneSettingKey
```

- 两行是**真正的原生 `OneSettingKey` 节点**（实例化自 `res://Scene/Setting/one_setting_key.tscn`，脚本仍是原版 `one_setting_key.gd`），不是自绘按钮。原生 34 个按键行（玩家1 18 + 玩家2 16）全部保留、顺序与行为不变。
- 自定义 action 注册进 `SettingResolver`（`SettingableKeyMap`），所以原生行能正常显示键名、点击改键、响应 `on_change_over`、`reset()`、原生「恢复默认」按钮 `ResetBindingButton` 的 `_refresh_rows()`、取消/保存，以及 `ConfigManager.Save/Load`。
- 没有额外弹窗、没有独立设置页、没有自建面板；只是在原生按键页末尾追加了一个原生样式标题和两行。

### 默认键

| 行/动作 | 默认键 | 说明 |
|---|---|---|
| `DownDash` 一键向下冲刺 | **F** | 与原版 F 下冲一致；0.73.0/0.73.1 默认 `Right1` 物理键是 D、F、G，F 原本是右移备用键（见冲突策略） |
| `UpperLift` 一键上挑球 | **H** | 已逐项核对 0.73.x 全部原生动作：H 不占用任何原版键盘/鼠标/手柄绑定（原生重击 `HeavyAtk1`=U，取消 `Cancel1`=Ctrl；H 空闲） |

> 原生默认键参考（0.73.x `project.godot`）：`Left1=A`、`Right1=D/F/G`、`Down1=X`、`Up1=W`、`Jump1=Space`、`Defend1=S`、`Dash1=Left Shift`、`Skill1=R`、`SoftAtk1=J`、`HeavyAtk1=U`、`DefendDig1=K`、`AtkDig1=I`(+鼠标中键3)、`PassBall1=L`(+隐藏鼠标 X1/button8)、`DropBall1=O`、`Cancel1=Ctrl`、`ChangePlayer1=Tab`；Player2 使用方向键/小键盘等。`FreeAtk`=鼠标左键1、`FreeDig`=鼠标右键2。

---

## 二、怎么改键（两行都适用）

1. 打开原版 **设置 → 操作 → 按键**，点击某行的按键按钮（高亮进入等待改键）。
2. 按一下想要的键：任意键盘键，或鼠标侧键 **X1**（`button_index=8`）/ **X2**（`9`）。
3. 改键完成，原生按钮文字立即更新：
   - 键盘键：`Q`、`K`、`H`…（原生 `OS.get_keycode_string()`；带修饰键的绑定按钮仍只显示主键名，这是原版 `get_key_str` 的显示方式，但热键按完整修饰状态精确匹配）。
   - 鼠标侧键：**鼠标侧键1** / **鼠标侧键2**；其它鼠标键保持原版 `鼠标N`。
4. 点原版保存/取消或直接回游戏；绑定在等待时**不会触发**对应热键（DownDash/UpperLift 先让位给原生改键捕获，包括刚绑定完成的那次按键/鼠标释放也不会误触发冲刺或上挑）。

捕获规则（与 0.1.0 相同并覆盖两行）：

| 输入 | 改键等待时 |
|---|---|
| 任意键盘键（含带 Ctrl/Shift/Alt 组合） | 捕获，替换该行（仅清除该 action 的键鼠事件） |
| 鼠标 XBUTTON1(8) / XBUTTON2(9) 且 `pressed=true` | 捕获，显示鼠标侧键1/2 |
| 左键(1)、右键(2)、中键(3)、滚轮(4–7) | 忽略（不会把点按钮自身误绑成左键/右键） |
| 鼠标移动、侧键释放、重复双击 | 忽略 |
| 手柄 | 仍按原版手柄分支（`cur_is_joy`）处理，不受本 mod 影响 |

- 再点一次当前改键按钮 = 取消等待（同原版），原绑定不变。
- 原生「恢复默认 / ResetKeys」按钮会把**两行一起恢复**：`DownDash → F`、`UpperLift → H`，按钮文字刷新并保存。
- 原生「取消」/ `ConfigManager.Load()` 会丢弃未保存的改键并刷新两行文字。

### 存储（原生存档）

两行以真正的 `InputEvent` 数组写入原版 `user://config.ini` 的 **`[KeyMap]`** 段，键名就是 `DownDash`、`UpperLift`：

```ini
[KeyMap]
DownDash=[Object(InputEventMouseButton,..."button_index":9...)]
UpperLift=[Object(InputEventKey,..."physical_keycode":81...)]
Right1=[...D、F、G...]      # 原样，不会被临时接管污染
PassBall1=[...L、鼠标X1...] # 原样，不会被临时接管污染
```

- `ConfigManager.Save()` 先让 resolver 里的设置项写一遍（原生 `SettingableKeyMap` 会写当前显示字符串），随后 `PlayerManager.save_key_map()` 的 0.2.0 实现把 `DownDash/UpperLift` **覆盖为 InputEvent 数组**，所以 `config.ini` 最终一定是事件数组，不是字符串，且无 BOM。
- 原生 `PlayerManager.load_key_map()` 只管 15 个原生枚举；我们额外加载 `DownDash/UpperLift`；原生存档里没有这两项时用 `config.json` 的默认/迁移键播种。
- 重启游戏/重载存档/取消后：两行绑定保留并显示友好名称；原生 34 行的自定义（包括用 X1/X2 改绑原生行）照常保存/加载。
- **`config.json` 不再保存用户实际绑定**：它只保留三个默认/策略字段；一旦在原生 UI 改过并保存（或执行过原生重置），`config.ini` 就是准绳，修改 `config.json` 不会覆盖已保存的绑定。
- `has_custom_binding()` 会计入两个自定义 action：默认 F/H 时返回 false；改到 Q/X1/X2 或由 config seed 播种成非 F/H 时返回 true；临时接管 mask 不计入。

---

## 三、DownDash 一键向下冲刺

### 原理与实测

按下绑定的键/侧键时，通过 `Input.parse_input_event(InputEventAction)` 依次发送 `Down(team)` 按下、`Dash(team)` 按下；松开时发送 `Dash` 释放、`Down` 释放。之后完全交给原版 `Game._input()` → `Player.input()` → `dash()`。**不直接写速度/坐标/`can_dash`/冷却计时，也不发 RPC。**

在真实 Steam **0.73.1** 对局（Train 场景，headless 真实输入管线）中与原生 `X+Shift` 对比：

| 场景 | 原生 X+Shift | DownDash（默认 F） |
|---|---|---|
| 空中可冲刺（`can_dash=true`） | 1 次 `on_player_dash`，方向 `(0,1)`，3 帧后 `vel=(0,-70.39778)`，`dy=-18.2472839`，`can_dash=false`，`is_down=true`，DashCD 剩余 `0.9666667` | 数值完全一致 |
| 地面且 `can_dash=true`、未受击 | 原生 `dash()` 没有“必须空中”守卫：1 次冲刺尝试，方向 `(0,1)`，`vel=(0,260.4167)`，`can_dash=false`，DashCD 开始计时；地面碰撞阻止实际下移 | 数值完全一致 |
| `can_dash=false`（冷却/已消耗） | 不产生冲刺 | 不产生冲刺；不绕过冷却 |
| `is_knocked_back=true`（受击） | `dash()` 直接返回，`can_dash` 不被消耗 | 同样不产生冲刺，`can_dash` 保持 true |
| 按住约 100 帧，期间发键重复 echo 与重复 press | — | 仅第一次产生 1 次冲刺；不连发；Down1/Dash1 保持按下直到松开 |
| 松开 | — | `Down1=false, Dash1=false, is_down=false`，不卡键 |

> **关于“地面不能下冲”**：0.73.x 原生 `dash()` 的守卫仍只有 `is_knocked_back` 与 `can_dash`，没有 `is_on_floor()` 检查；地面+可冲刺时原生 X+Shift 本身就会触发一次向下冲刺尝试（消耗冷却、产生向下速度、被地面挡住）。DownDash 与原生一致，不额外特判。真正阻止冲刺的是冷却/已消耗或受击。
> 长按不连发由两处保证：① 热键只在首次 press 合成一次，echo/重复 press 被吞；② 即使合成多次，原生动画/冷却门也会拒绝。

### 对当前绑定键的接管（takeover，默认策略）

0.2.0 不再把 F 写死，而是**看 DownDash 当前绑定的事件**：

- **键盘绑定**：如果当前按下的是原版 `Right1` 的出厂默认键之一（0.73.x 为 D、F、G），且 `Right1` 仍是出厂默认绑定（D/F/G），那么仅在活跃游戏内，把**该键**从 `Right1` 的默认事件中临时移除：
  - DownDash=F（默认）→ 暂时从 Right1 屏蔽 F；**D、G 仍右移**；游戏内按 F 只下冲，不再右移。实测按住 F 时 `Input.is_action_pressed("Right1")==false`、横向位移为 0，同时冲刺方向 `(0,1)`。
  - DownDash=G → 暂时屏蔽 G；实测 Right1 实时只剩 D、F；按 G 只下冲、不右移；F 仍原生右移。
  - DownDash=D 同理屏蔽 D（不推荐：会拿走主右移键；README 建议用 F 或空闲键）。
  - DownDash=Q（空闲键）→ **不修改 Right1**，Right1 保持 D/F/G；按 F 恢复原生右移，按 Q 才下冲。实测 F 位移 +7.0006px、0 次冲刺。
  - DownDash 绑到带修饰键的组合（如 Shift+H）→ 不是默认 Right1 的普通 F/D/G 事件，不屏蔽 Right1；普通 F 保持原生右移，纯 H 不触发，Shift+H 才下冲（且松开即使 Shift 先抬起也能正确释放）。实测纯 Shift+F 也不会误触默认 F 下冲。
- **鼠标侧键绑定 X1/X2**：
  - `DownDash=X1` 或 `UpperLift=X1`：0.73.x 原生 `PassBall1` 自带隐藏的 X1 别名；只要某个自定义热键当前绑定在 X1，活跃游戏内就临时把 X1 从**仍为出厂默认的** `PassBall1` 中屏蔽（`PassBall=[L]`，键盘 L 仍可传球），于是 X1 只触发该热键。实测 DownDash=X1 时按 X1 只产生 `(0,1)` 下冲、不触发模仿 PassBall、不触发 UpperLift；松开/保存/进设置/禁用后 `PassBall1` 恢复 L+X1。
  - 若 `PassBall1` 已被用户改成非出厂签名（例如只绑 X1 或改到 X2），按原生“各自监听”处理，不自动屏蔽。
  - `DownDash=X2`：原生没有动作默认绑定 X2，不需要任何 mask；实测 X2 只触发下冲，X1 仍是原生 PassBall1。
- **其它键盘冲突**：只对 `Right1` 的默认 D/F/G 备用键做接管。DownDash 若绑到其它原生已占用键盘键（例如 U=HeavyAtk1、L=PassBall1）不会被屏蔽，原生动作与 DownDash 各自监听（会同时发生）；README 建议选 F（默认）、空闲键（Q、H 等，但 H 默认分配给 UpperLift，二者不要撞）或 X2；X1 由本 mod 单独处理 PassBall1 隐藏别名。
- **不写回原生存档**：mask 只存在于运行时内存。`save_key_map()` 保存前先临时还原所有 mask，保存后若仍在游戏内再重新接管；因此活跃游戏内触发的 `ConfigManager.Save()` 写入的仍是 `Right1=D/F/G`、`PassBall1=L+X1`。`has_custom_binding()` 也会先临时还原再比较。
- **何时归还**：离开活跃游戏上下文立即释放并还原——打开设置、改键等待、聊天/输入框、暂停（`Game.is_stop`）、菜单/结算、回放、失焦/窗口切换、切场景、标题/主页覆盖层（`Game.is_in_title==true`，即使背后有演示对局）、禁用/卸载/重载 mod。回到可操作战斗界面再重新计算/接管。实测标题/主页覆盖层下 Right1 D/F/G 与 PassBall1 L+X1 完整、F/H 均不触发。
- 若 `UpperLift` 与 `DownDash` 绑到**同一个键**：DownDash 优先接管该按键，UpperLift 不会触发；请给两行分配不同键。
- 临时 mask 的对象全是原生事件的实时副本；卸载/禁用时完全清除。

### `safe` 冲突策略（`down_dash_conflict_policy: "safe"`）

- **不修改、不屏蔽任何原生绑定**；只有当 DownDash 当前绑定的按键/鼠标键**不匹配任何原生非 UI action 的当前绑定**时才启用下冲，否则自动禁用（状态日志 `down_active=false` 且 `safe_conflicts=[...]`），该键保持原版行为。
- 实测（0.73.1）：
  - 默认 F → 冲突 `["Right1"]`，DownDash 停用，F 正常右移、不冲刺；UpperLift H 不受影响仍可上挑。
  - DownDash=Q（空闲）→ `down_active=true`、无 mask、无冲突；Q 下冲。
  - DownDash=X1 → 与默认 PassBall1 冲突 → 停用、不 mask，X1 正常触发原生 PassBall1、不冲刺。
  - DownDash=X2（空闲）→ `down_active=true`，X2 下冲。
  - 再改回 F → 又停用。
- `safe` 只约束 DownDash；UpperLift 始终可用（其鼠标 X1/X2 规则见下）。
- 状态变化只打印到游戏日志（`[BetterControl_PC] status: ...`），无新增 UI 提示。

---

## 四、UpperLift 一键上挑球（原版 Ctrl+U）

### 原版机制（0.73.0 / 0.73.1 实核）

- `Cancel1` 默认物理键 = `KEY_CTRL`（4194326）；`HeavyAtk1` 默认 = `U`（85）。
- `player.gd::input(event)`：`Cancel` 按下 → `cancel_jump(); is_cancel=true`；`Cancel` 释放 → `is_cancel=false`；`HeavyAtk` 按下 → `atk_rpc(AtkType.HighUnPass if is_cancel else AtkType.Kill)`。
- `atk_rpc` → `atk(HighUnPass)`：受 `is_back_row_attack_blocked()`、`animation_player.is_playing()` 等原生门约束；`on_atk_enter(ball)` → `atk_add_force()` 发射 `on_player_atk(type,...)`、启动 `%AtkCd`、把球置为 `Shoot` 等全部原样。

### 0.2.0 的合成顺序

当 UpperLift 被按下（首次非 echo press）且活跃游戏上下文成立时，通过 `Input.parse_input_event(InputEventAction)` 依次发送：

1. `Cancel(team)` **按下**；
2. `HeavyAtk(team)` **按下**（此刻 `is_cancel==true` → 原生选择 `AtkType.HighUnPass`）；
3. `Cancel(team)` **立即释放**（`is_cancel` 立刻回到 false）；
4. `HeavyAtk(team)` 保持按下直到热键松开；松开时发送 `HeavyAtk(team)` 释放。

> 为什么第 3 步立刻释放 Cancel：如果按住热键期间 `Cancel1` 一直保持按下，那么期间再按原版 J/U 会变成 HighPass/HighUnPass（原版按住 Ctrl 的副作用）。立即释放 Cancel 后，按住 UpperLift 期间按 J 仍是 Normal(1)、按 U 仍是 Kill(2)；松开热键只释放 HeavyAtk，不残留任何状态。

- **不直接调用 `atk_rpc` / `atk` / 改球/改冷却/发 RPC**：全部由原生 `Player.input(event)` 读到这两个 `InputEventAction` 后执行；因此冷却、动画、触球条件、后排规则、主机/客机同步、PerfectBlock 等逻辑完全走官方路径。
- 动作名随当前控制玩家原生规则：`Game.cur_player`（其次 `cur_player_2p`）；普通队伍用 `Cancel1/HeavyAtk1`；同屏 `team_dir==-1` 控制端用 `Cancel-1/HeavyAtk-1`（已实测）。
- 长按/echo/重复 press 不重复触发；动画/冷却/球权条件由原生守门。焦点丢失、打开设置、改键等待、打字、暂停、菜单、回标题、卸载等会释放合成的 HeavyAtk（Cancel 早已释放）。

### 真实 0.73.1 对照实测（H 默认键 vs 原生 Ctrl+U）

在同一 Train 对局、同一站位（MainAtker，x=-300 地面）、同一颗球/同一帧碰撞条件下：

| 项目 | 原生按住 Ctrl 再按 U | 一键 UpperLift（H） |
|---|---|---|
| `on_player_atk` 次数 | 1 | 1 |
| `type` | **HighUnPass = 4** | **HighUnPass = 4** |
| `is_custom_atk_dir` / `atk_dir` / `atk_strength` | false / `(1.0,-74.33334)` / 1.0 | 完全相同 |
| `cur_atk_value` | `14052064.7525787` | 完全相同 |
| `AtkCd` 起步 | `is_atk_cd=true`，`wait_time=1.0`，触发时剩余 `1.0` | 完全相同 |
| 球状态/归属/击球者 | 球进入 `Shoot(3)`；`ball.shooter=MainAtker` | 相同 |
| 命中后 +5 physics frames 球速/位置 | `vel=(15.75194,-1064.325)`，`pos=(-299.2124,-120.8125)` | **逐位相同**（差值 0.0） |
| 命中后 +30 physics frames 球速/位置 | `vel=(18.899,-540.1447)`，`pos=(-291.337,-479.3662)` | **逐位相同**（差值 0.0） |
| 命中后 +30 帧冷却 | `is_atk_cd=true`，剩余 `0.5` | 相同 |
| 按住热键时 `is_cancel` / `Cancel1` / `HeavyAtk1` | 原生 Ctrl 按住时 `is_cancel=true`、`Cancel1=true`（原生行为） | 触发后立即 `is_cancel=false`、`Cancel1=false`、`HeavyAtk1=true` |
| 松开后 | Ctrl/U 释放，`Cancel1/HeavyAtk1` 均 false | H 释放，`HeavyAtk1=false`、`is_cancel=false` |

其他实测：

- **按住 H 期间再按 J**：`cur_atk_type=Normal(1)`，不是 HighPass(3)；**再按 U**：`cur_atk_type=Kill(2)`，不是 HighUnPass(4)；期间 `is_cancel=false`。证明 Cancel 被立即释放，不污染普通 U/J。
- **长按/echo**：H 按住 100 帧并穿插 echo 与重复 press，只命中 1 次；松开后 `HeavyAtk1=false, Cancel1=false, is_cancel=false`。
- **原生动画门**：上挑命中并启动动画后，再按一次 H 不会重启/多命中（`atk_events` 仍 1，`is_atk_cd=true`）。
- **0.73 后排规则**：设置 `back_row_count=1, back_row_line_percent=50`，让 team1 后排 SecondAtker 作为当前控制玩家、在前场区空中（`is_back_row_attack_blocked()==true`）时：
  - 原生 Ctrl+U：`SoundManager.error` 播放，无动画、无 `on_player_atk`、无 `AtkCd`、`cur_atk_type=0`；
  - UpperLift H：**同样被原生拦截**（error 音、无动画、无 `on_player_atk`、无冷却、type=0），松开 H 仍清掉合成状态；
  - 同一后排玩家改到后排线以外空中（`blocked==false`）时，H 正常启动 `HighUnPass(4)` 动画。说明 UpperLift 不是绕过后排规则，而是进入同一条原生 `atk_rpc → is_back_row_attack_blocked()` 分支。
- 其他原生门（非进攻区域/无球/动画中/触球限制）由原生代码判断；本 mod 不额外添加或跳过规则。

### UpperLift 的冲突语义

- **默认 H 与所有原生按键无冲突**（已遍历全部原生 action 验证）。
- 若用户把 UpperLift 改绑到**原生键盘键**（例如 U、J、Ctrl、L 等）：原生 action 与 UpperLift 各自监听同一个键，原版动作也会触发；例如实测把 UpperLift 设为 U 后按 U，原生 `HeavyAtk1` 先以 `Kill(2)` 起手（动画已占，随后合成 HighUnPass 被原生动画门拒绝），所以结果不是上挑球。**请避开原版已占用的键盘键**：默认 H、空闲键（如 Q? 若 DownDash 没用；或 F 如果 DownDash 已移走；推荐 H 或 X1/X2/空闲键）。
- 若把 UpperLift 改绑到 **鼠标 X1**：本 mod 会自动在活跃游戏内临时屏蔽**出厂默认**的 `PassBall1` X1 别名（见 DownDash 鼠标规则），所以默认配置下 X1 将只触发上挑球；松开/离开/保存/卸载后 `PassBall1` 恢复 L+X1。实测 UpperLift=X1 时按 X1 得到 HighUnPass(4)，`PassBall1` 未被触发；键盘 L 仍可触发原生 PassBall1。
- 若把 UpperLift 改绑到 **鼠标 X2**：X2 没有原版默认动作，不需要 mask；实测重启后仍保留、X2 触发上挑球，X1 仍是原生 PassBall1。
- 若用户已把 `PassBall1` 改得面目全非（非出厂签名），不再自动屏蔽它的 X1，按原生共享处理；且把 X1 绑给**其它原生动作行**（不是两个自定义热键）仍可能同时触发 PassBall1 的默认 X1——如需纯单键，请先在原生按键页把 `PassBall1` 改绑到 L（会清除其 X1 别名）。
- 两行不要绑同一个键（DownDash 优先）。

---

## 五、config.json（只放默认与策略）

位置：`<用户 mod 目录>/BetterControl_PC/config.json`。修改后重启游戏（或重载 mod）生效。

| 字段 | 默认 | 说明 |
|---|---|---|
| `mod_name` | `"BetterControl_PC"` | 固定 mod 名（单数 Control，仅 PC） |
| `version` | `"0.2.0"` | 版本 |
| `author` | `"CPY"` | 作者 |
| `aux_script` | `"Controller.gd"` | ModLoader 启动加载的控制器 |
| `down_dash_key` | `"F"` | DownDash 的**初始播种默认**（键盘键名）。仅当原生存档 `config.ini` 的 `[KeyMap] DownDash` **不存在/为空/无法解析**时使用；已保存的原生绑定优先。兼容 0.1.0：旧 config.json 的该字段会作为升级后首次绑定种子（若旧值 Q 而存档无 DownDash → DownDash 初始 Q，F 保持原生右移）。无效/空值回退 F。 |
| `upper_lift_key` | `"H"` | UpperLift 的初始播种默认（键盘键名）；同上，仅无原生存档记录时使用。无效/空值回退 H。老 0.1.0 配置没有此字段时默认 H。 |
| `down_dash_conflict_policy` | `"takeover"` | DownDash 冲突策略：`takeover`=按第三节在当前绑定键与默认 Right1/鼠标别名冲突时游戏内临时接管；`safe`=不 mask，冲突时停用 DownDash。无效值回退 `takeover`。 |

- **原生恢复默认**：`ResetKeys` 把两行恢复为**内置出厂值** `DownDash=F`、`UpperLift=H`（不是 config.json 里的种子值）；之后 `config.ini` 保存 F/H。若曾用 config.json 播种自定义默认，按原生重置会回到 F/H。
- 想重新让 config.json 的默认值生效：在原生 UI 改到目标键保存即可；或手动移除 `config.ini` 中 `DownDash`/`UpperLift` 两项后重启（不建议手改，优先用原生 UI）。
- `display_name` / `description` 仅市场展示用。

---

## 六、实现（改了哪些函数 / 生命周期）

不修改 `game.pck`、不覆盖 `Player/Actions/*.gd`、不修改 0.73 源工程或 C 盘用户目录。仅两个运行脚本 + 文档/封面：

- **`Controller.gd`**（`extends Node`，ModLoader `aux_script`）
  - `apply(root)`：PC 判断（Android/iOS/Web 跳过）、读 config（`down_dash_key`/`upper_lift_key` 种子、`down_dash_conflict_policy`）、延迟到 PlayerManager ready 后挂载。
  - `_attach_now()`：保存原生状态 → `set_script(PlayerManagerPatch.gd)` → 恢复状态 → `bcpc_setup_custom_actions(seed_down, seed_up)` → `bcpc_configure(policy,true)`；连接 root Window `focus_exited/focus_entered`、`ConfigManager.on_config_loaded`；刷新原生按键行。
  - `_process`：每帧 `bcpc_tick()`；`reset()/uninstall()/ _detach()` 调 `bcpc_shutdown()` 后恢复 `res://Game/PlayerManager.gd` 与原生状态。
- **`PlayerManagerPatch.gd`**（`extends "res://Game/PlayerManager.gd"`）
  - **自定义 action/默认表**：`bcpc_setup_custom_actions()` 创建 `DownDash`/`UpperLift` InputMap action、出厂事件 F/H、注册 `_default_key_events/_default_joy_events/_default_key_signatures/_default_joy_signatures`（让原生 `reset_key_map()` 与 `has_custom_binding()` 自动覆盖两项）、从 `ConfigManager.config`/config.ini 读取已保存事件或应用 config seed、注入 `SettingResolver` 的 `SettingableKeyMap` 并插入原生行。
  - **原生 UI 行**：`_bcpc_ensure_custom_rows()` 实例化 `one_setting_label.tscn` 标题与两行 `one_setting_key.tscn`（节点名 `DownDash`/`UpperLift`，中文标签，`_setting` 为原生 `SettingableKeyMap`），追加到「按键」VBox 末尾。
  - **覆盖**：`_input`（改键等待捕获 X1/X2；非等待时处理两热键；其余交 super）、`get_key_str`（鼠标侧键1/2；其它鼠标沿用 `tr("UiMouseButton")`）、`begin_set_key_map`（先让位/还原 mask）、`_change_event`（丢弃被改绑 action 的旧 mask 记录）、`reset_key_map`、`load_key_map`（原生 + 自定义事件）、`save_key_map`（还原 mask → 原生保存 → 写自定义事件数组 → 活跃时重新接管）、`has_custom_binding`（临时还原 mask 后按扩展默认表比较）。
  - **新增热键/冲突辅助**：`bcpc_configure`、`bcpc_shutdown`、`bcpc_tick`、`bcpc_has_active_context`、`bcpc_current_suffix`、`bcpc_recompute_conflicts`、`_bcpc_process_hotkeys`、`bcpc_send_action`、`bcpc_release_down_hotkey`、`bcpc_release_up_hotkey`、`bcpc_release_all_hotkeys`、`bcpc_restore_all_masks`、`_bcpc_add_mask`、`_bcpc_register_custom_action`、`_bcpc_register_setting_resolver`、`_bcpc_ensure_custom_rows`、`_bcpc_teardown_custom_actions`、`bcpc_refresh_key_ui` 等。
  - **撤下**：`bcpc_shutdown()` 释放合成输入、还原所有 mask、移出原生行/标题、从 resolver 表移除两项、从 InputMap 删除两个自定义 action、从扩展默认表移除两项；之后 Controller 捕获并恢复纯原生状态（实测默认表从 150 回到 148、resolver 从 57 回到 55、原生 34 行完好）。重新 enable/apply 时从 config.ini 已保存的数组恢复绑定。
- 侧键改键链与 0.1.0 相同：`InputEventMouseButton(8/9,pressed=true)` → 干净事件 → 原生 `_change_event()` → `on_change_over`；左/右/中键/滚轮/移动/释放忽略。
- 原始 `PlayerManager.gd`、`setting.gd`、`setting_resolver.gd`、`one_setting_key.gd`、`reset_binding_button.gd` 等文件一个字节都没改。

---

## 七、实测环境与证据

- 可执行文件：`D:/Steam/steamapps/common/Cyber Volleyball/game.exe`（Steam PC）；真机日志 `version=0.73.1`（Godot 4.6.stable，Vulkan/Forward+）。**实测版本是 0.73.1**。
- 版本说明：Steam 当前实际已是 0.73.1；我们用 GDRE 从真实 `game.pck` 恢复了 `D:/dsh-data/apk-lift/cybervolley0731` 并与 `cybervolley0730` 对比：只有 `Game.gd` version、`player.gd` 的 `jump(ignore_cd)` 可选参数、MainAtker/SubAtker/action_node 的 AI 改动与 Steam 库差异；**`PlayerManager.gd`、`setting.gd`、`setting.tscn`、`setting_resolver.gd`、`one_setting_key.gd`、`reset_binding_button.gd`、`project.godot`、`player.gd` 的 input/atk/Cancel/HeavyAtk 分支、默认键位均与 0.73.0 相同**。因此 0.2.0 按 0.73.x 实现；真机数字只声称 0.73.1，0.73.0 由源码同源核对支撑。
- 测试方式：真实游戏 exe `--headless --fixed-fps 60`，**D 盘隔离 `APPDATA` / `LOCALAPPDATA`**（不碰真实用户数据）。探针是独立测试 mod，通过真实 `Game.start_game("Train")`、`LevelManager.load_new_player`、原生 `OneSettingKey._on_button_pressed()/on_change_over()`、`ResetBindingButton._on_pressed()`、`Input.parse_input_event`、`ConfigManager.Save()/Load()`、`ModLoader.uninstall()/apply_aux_features()` 驱动；F/H 是经真实输入管线注入的 `InputEventKey`，鼠标 X1/X2 是真实引擎入口的 `InputEventMouseButton(8/9)`，Ctrl+U 对照是真实 `InputEventKey(Ctrl)`+`U`。
- 实测全部 PASS（0 FAIL），覆盖：
  1. 原生按键页 34 原生行 + 标题 + 2 自定义行；两行 `OneSettingKey`、原生脚本、标签「一键向下冲刺/一键上挑球」、按钮 F/H、尺寸=原生行；`SettingResolver` 57 项；无 BOM。
  2. 改键：键盘 Q/K/F/H、鼠标 X1/X2 捕获、忽略左右中键/滚轮/移动/释放、取消、键盘↔侧键干净替换、原生 Skill1 行仍可绑 X2；改键完成的那次 X1 按下不触发冲刺；原始行文字刷新。
  3. 持久化：保存/重启/重载/取消未保存改键/原生 ResetKeys；`config.ini` 自定义项是 InputEvent 数组；原生 Right1、PassBall1 不被污染；重启后 X1/X2 均保留。
  4. 升级/种子：旧式 config.json 仅 `down_dash_key:"Q"` → DownDash=Q、UpperLift=H、F 仍原生右移；config seeds Q/K → Q/K，重置→F/H；已保存的 X2/H 覆盖 config seeds Q/K（原生存档优先）。
  5. DownDash：原生等价（见第三节）、冷却/受击守卫、长按/echo、松开、D/G/F/X1/X2/G 接管、保存时还原、`safe` 全链路、修饰键 Shift+H（纯 H/Shift+F 不误触发、shift 改变仍能释放）。
  6. UpperLift：Ctrl+U 等价数值（见第四节）、长按/echo、动画门、按住时 J/U 正常、后排规则拦截/后排线外允许、X1/X2 绑定、重启保留、关闭/失焦/打字/暂停/菜单/标题覆盖层不误触且状态释放。
  7. 上下文：标题/主页覆盖层（fight_control 隐藏但 state=FIGHT、本地玩家）不接管；设置、LineEdit 打字、`is_stop`、MENU、真实 Window `focus_exited/entered` 均释放/归还/恢复；游戏内程序化改键等待时 H 被原生捕获而不触发上挑；两热键长按/按住期间失焦均清 Down/Dash/HeavyAtk/Cancel/is_cancel。
  8. 分队：team2 作为 `cur_player`，离线（`same_screen=false`）按原生规则发 `Down1/Dash1`、`Cancel1/HeavyAtk1`；同屏 `team_dir==-1` 发 `Down-1/Dash-1`、`Cancel-1/HeavyAtk-1/Cancel-1`，分别触发 team2 的冲刺 `(0,1)` 与 HighUnPass(4)，不碰 team1 动作。
  9. 共存：与 `BetterPerfectBlock 0.2.0`、`BetterControls 1.2.0` 同时加载：BPB 设置/控制器 active、BC 控制器启动并挂 UI；两行仍在、默认值完好；F 下冲、H 上挑均工作；无 SCRIPT/Parse ERROR。
  10. 生命周期：`ModLoader.uninstall()` 后恢复原生 `res://Game/PlayerManager.gd`、resolver 55、InputMap 无自定义 action、默认表 148、原生 34 行完好、Right1/PassBall1 还原、F 不再下冲、H 不再上挑；原生保存仍保留 config.ini 里的自定义数组；`ModLoader.apply_aux_features()` 重载后从存档恢复 Q/X1 绑定、行文字、resolver、默认表，回游戏重新接管并 Q 下冲/X1 上挑均正常。
- 可复现证据保存在开发工作区：`D:/dsh-data/cybervolley-collection/_bcpc_073_lab/`（各测试子目录的 `game.out`、`policy_config.out` 等与 `.py` 探针）；最终结果汇总写入 `mod_projects/BetterControl_PC_0.2.0_evidence/` 与 `mod_projects/controls-agent.md`、`AUTONOMOUS_LOG_2026-12-18.md`。发布包只含运行时文件与文档/封面，不含探针/日志。

---

## 八、已知限制 / 未测项（如实）

- **真实 GUI 可视化/人工点击未做**：CUA 访问游戏窗口需要审批，本委派会话的审批不可用/前次审批超时（`APP_APPROVAL_UNAVAILABLE`、`APP_ACCESS_TIMED_OUT`）；因此没有真实窗口截图或 CUA 点击录像。两行 UI 的证据来自**真实 0.73.1 游戏内原生场景树**（原生 `OneSettingKey` 实例、按钮文字/标签、可见性、布局尺寸、原生 `ResetKeys` 点击流程、`SettingResolver`/`ConfigManager` 原生方法）。
- **真实物理鼠标侧键硬件未测**：X1/X2 用 `InputEventMouseButton(button_index=8/9, pressed=true)` 经 `Input.parse_input_event()` 注入；引擎实际动作匹配/屏蔽已在真实游戏里验证，但没有实体侧键按压样本。若鼠标驱动把侧键映射成键盘宏（而不是 XBUTTON1/2），本 mod 只能按普通键盘宏处理，无法识别为侧键。
- **0.73.0 未单独运行**：本机 Steam 已是 0.73.1；0.73.0 仅做源码对比（输入/按键/设置相关文件相同，见第七节）。0.2.0 不支持 0.72.x。
- **真实联机/同屏 2P 房间未端到端**：`-1` 分队用 headless 模拟 team2 本地玩家覆盖；未开联机房间验证主机/客机同步；F/H 只走原版本地 input 路径，未改网络代码。
- **Android/iOS 未运行本 mod**：PC only；非 PC 平台 `Controller.apply()` 直接跳过不安装补丁；手机端继续用独立 `BetterControls`（本次已与其 1.2.0 在 PC 同载确认无加载冲突，但未修改/测试其手机 UI）。
- **原生键盘键冲突**：UpperLift 若绑到原生已占用键盘键，原生动作也会监听（如绑 U 实测先触发原生 Kill(2)，不是 HighUnPass）；README 已说明如何避开（用默认 H、空闲键或 X1/X2）。DownDash 只对 Right1 的 D/F/G 默认键及鼠标 X1/X2 的默认别名做接管；其它原生占用键不接管。两行绑同一个键时 DownDash 优先；不建议。
- 带修饰键的绑定：原生行按钮只显示主键名（原版 `get_key_str` 行为），但热键按完整修饰状态精确匹配；例如 Shift+H 绑定后纯 H 不触发。本版本已实测 DownDash 的 Shift+H/Shift+F；UpperLift 使用同一匹配函数，未单独再跑修饰键用例。
- 取配置种子：如果原生存档已经保存过 `DownDash`/`UpperLift`，再改 config.json 的默认键不会立即覆盖，必须在原生 UI 改或移除对应存档项；这是有意的“原生存档优先”。
- 测试退出时的 `Unable to start the timer...`/resource leak 是手动搭 Train 场景/引擎退出常规提示，与 mod 无关；所有最终日志无 SCRIPT ERROR / Parse ERROR。

---

## 九、升级 / 安装 / 卸载

- **0.1.0 备份**：`D:/dsh-data/apk-lift/mods/_archive/BetterControl_PC_0.1.0_20261223/` 及同名 `.zip`（0.1.0 原样保留，未动）。
- **从 0.1.0 升级**：用 0.2.0 文件夹/zip 覆盖安装后重启游戏。原 `config.ini` 的原生键位（包括鼠标侧键绑定）保留；`[KeyMap]` 中没有 `DownDash/UpperLift`，首次加载会用旧 `config.json` 的 `down_dash_key` 作为 DownDash 种子（默认 F），UpperLift 默认 H；开机即可在按键页底部看到两行。旧版 F 的运行时接管逻辑被 0.2.0 的当前绑定键通用逻辑取代。
- **安装**：把 `BetterControl_PC` 文件夹（或市场安装的 zip）放入用户 mod 目录，在游戏 mod 面板启用；重启/重载后生效。
- **卸载/禁用**：在 mod 面板关闭/删除，或 `ModLoader.uninstall()`；`bcpc_shutdown()` 会释放合成输入、移除两行/标题、resolver 项、InputMap 自定义 action 与默认扩展，并恢复原生 PlayerManager 与原生键位。原生存档中已有的 `DownDash/UpperLift` 两个 KeyMap 条目不会被删除（无害保留，便于重装恢复）；如需彻底清除可手动从 `config.ini` 的 `[KeyMap]` 删掉这两行。

---

*BetterControl_PC 0.2.0 · 2026-12-30 · 作者 CPY · 真机实测 Steam PC 0.73.1；0.73.0 输入/按键源码一致*
