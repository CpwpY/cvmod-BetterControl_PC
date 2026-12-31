extends "res://Game/PlayerManager.gd"
## BetterControl_PC 0.2.0 — runtime subclass of the native PlayerManager (PC only).
##
## Extensions:
##  1) Mouse side buttons XBUTTON1/XBUTTON2 (8/9) are accepted while the native
##     key-rebinding UI is waiting; labels read 鼠标侧键1 / 鼠标侧键2.
##  2) Two custom actions are registered into InputMap and the native key page:
##       DownDash (default F): one-key down-dash, synthesizes native Down(team)+Dash(team).
##       UpperLift (default H): one-key lift/un-pass, synthesizes native Cancel(team) press ->
##                              HeavyAtk(team) press -> Cancel(team) release, and releases HeavyAtk
##                              when the hotkey is released. Player.input() chooses HighUnPass.
##     Both actions are driven ONLY through Input.parse_input_event(InputEventAction); no direct
##     atk_rpc / dash / velocity / cooldown / sync calls.
##  3) Persistence and reset use the native [KeyMap] section through PlayerManager
##     save_key_map()/load_key_map()/reset_key_map()/has_custom_binding() overrides.
##  4) DownDash keeps the 0.1.0 takeover policy generalized to its CURRENT binding:
##     in active gameplay only, the bound key (or mouse button 8/9) is temporarily masked
##     from native default bindings that conflict (Right1's F/G/D backup keys; PassBall1's
##     hidden X1 alias; etc.). All masks are restored outside gameplay, before saving, and
##     on shutdown. UpperLift never masks keyboard conflicts (native shared listening) but a
##     mouse X1/X2 binding also masks the conflicting default mouse alias so it works alone.

const BCPC_VERSION := "0.2.1"
const BCPC_DOWN_ACTION := "DownDash"
const BCPC_UP_ACTION := "UpperLift"
const BCPC_DOWN_DEFAULT_KEY: int = KEY_F
const BCPC_UP_DEFAULT_KEY: int = KEY_H
const BCPC_CUSTOM_ACTIONS: Array = ["DownDash", "UpperLift"]
const BCPC_ROW_LABELS := {
	"DownDash": "一键向下冲刺",
	"UpperLift": "一键上挑球",
}
const BCPC_HEADER_NAME := "BCPCExtensionHeader"
const BCPC_HEADER_TEXT := "扩展快捷键"
const BCPC_SIDE_LABELS := {
	MOUSE_BUTTON_XBUTTON1: "鼠标侧键1",
	MOUSE_BUTTON_XBUTTON2: "鼠标侧键2",
}

var bcpc_enabled: bool = false
var bcpc_policy: String = "takeover"
var bcpc_focus_ok: bool = true
var bcpc_context_active: bool = false
var bcpc_custom_installed: bool = false
var bcpc_seed_down_keycode: int = BCPC_DOWN_DEFAULT_KEY
var bcpc_seed_up_keycode: int = BCPC_UP_DEFAULT_KEY
var bcpc_down_active: bool = false
var bcpc_up_active: bool = false
var bcpc_down_held: bool = false
var bcpc_up_held: bool = false
var bcpc_down_suffix: String = "1"
var bcpc_up_suffix: String = "1"
var bcpc_down_held_event: InputEvent = null
var bcpc_up_held_event: InputEvent = null
var bcpc_masked_events: Dictionary = {}       # action -> Array[InputEvent] temporarily removed
var bcpc_safe_conflicts: Array = []
var bcpc_tick_counter: int = 0
var bcpc_last_status: String = ""
var bcpc_last_binding_sig: String = ""
var bcpc_watched_actions: Dictionary = {}     # actions whose events we mutated (for pressed-state heal)
var bcpc_manual_pressed: Dictionary = {}      # actions whose pressed state we restored with Input.action_press


# ============================ public API (Controller) ============================

func bcpc_setup_custom_actions(down_seed_keycode: int = BCPC_DOWN_DEFAULT_KEY, up_seed_keycode: int = BCPC_UP_DEFAULT_KEY) -> void:
	bcpc_seed_down_keycode = down_seed_keycode if down_seed_keycode != 0 else BCPC_DOWN_DEFAULT_KEY
	bcpc_seed_up_keycode = up_seed_keycode if up_seed_keycode != 0 else BCPC_UP_DEFAULT_KEY
	if bcpc_custom_installed:
		_bcpc_ensure_custom_rows()
		return
	_bcpc_register_custom_action(BCPC_DOWN_ACTION, BCPC_DOWN_DEFAULT_KEY, bcpc_seed_down_keycode)
	_bcpc_register_custom_action(BCPC_UP_ACTION, BCPC_UP_DEFAULT_KEY, bcpc_seed_up_keycode)
	bcpc_custom_installed = true
	_bcpc_register_setting_resolver()
	_bcpc_ensure_custom_rows()
	_bcpc_update_status()


func bcpc_configure(policy: String, enabled: bool) -> void:
	bcpc_release_all_hotkeys()
	bcpc_restore_all_masks()
	bcpc_enabled = enabled
	bcpc_policy = "safe" if policy == "safe" else "takeover"
	bcpc_context_active = false
	bcpc_down_active = false
	bcpc_up_active = false
	bcpc_safe_conflicts.clear()
	bcpc_tick_counter = 0
	bcpc_last_binding_sig = ""
	# Activation happens only in active gameplay via bcpc_tick().
	_bcpc_update_status()


func bcpc_shutdown() -> void:
	bcpc_enabled = false
	bcpc_release_all_hotkeys()
	bcpc_restore_all_masks()
	bcpc_context_active = false
	bcpc_down_active = false
	bcpc_up_active = false
	bcpc_safe_conflicts.clear()
	bcpc_last_binding_sig = ""
	if bcpc_custom_installed:
		_bcpc_teardown_custom_actions()
	bcpc_watched_actions.clear()
	bcpc_manual_pressed.clear()
	_bcpc_update_status()


func bcpc_set_focus(ok: bool) -> void:
	bcpc_focus_ok = ok
	bcpc_tick()


func bcpc_tick() -> void:
	if not bcpc_enabled:
		if bcpc_down_held or bcpc_up_held or not bcpc_masked_events.is_empty() or bcpc_context_active:
			bcpc_leave_context()
		return
	if bcpc_custom_installed:
		_bcpc_ensure_custom_rows()
	bcpc_tick_counter += 1
	var refresh_now: bool = bcpc_tick_counter >= 30
	if refresh_now:
		bcpc_tick_counter = 0
		bcpc_refresh_key_ui()
		# Only refresh masks while playing when the effective keymap actually changed.
		# Rebuilding masks unconditionally would erase/re-add Right1 events and wipe
		# Godot's pressed state for a held D/G move key (bug: D held + Space cancelled D).
		if bcpc_context_active and not is_changing_key:
			var sig := _bcpc_binding_signature()
			if sig != bcpc_last_binding_sig:
				bcpc_last_binding_sig = sig
				bcpc_recompute_conflicts()
	var context_ok: bool = bcpc_has_active_context()
	if context_ok:
		if not bcpc_context_active:
			bcpc_enter_context()
	else:
		if bcpc_context_active or bcpc_down_held or bcpc_up_held or not bcpc_masked_events.is_empty():
			bcpc_leave_context()
	_bcpc_heal_action_states()


# ============================ hotkey release helpers ============================

func bcpc_release_down_hotkey() -> void:
	if not bcpc_down_held:
		return
	var suffix: String = bcpc_down_suffix
	bcpc_down_held = false
	bcpc_down_suffix = "1"
	bcpc_down_held_event = null
	if InputMap.has_action("Dash" + suffix):
		bcpc_send_action("Dash" + suffix, false)
	if InputMap.has_action("Down" + suffix):
		bcpc_send_action("Down" + suffix, false)


func bcpc_release_up_hotkey() -> void:
	if not bcpc_up_held:
		return
	var suffix: String = bcpc_up_suffix
	bcpc_up_held = false
	bcpc_up_suffix = "1"
	bcpc_up_held_event = null
	# Cancel was already released immediately after the HeavyAtk press; only HeavyAtk is held.
	if InputMap.has_action("HeavyAtk" + suffix):
		bcpc_send_action("HeavyAtk" + suffix, false)


func bcpc_release_all_hotkeys() -> void:
	bcpc_release_down_hotkey()
	bcpc_release_up_hotkey()


func bcpc_release_hotkey() -> void:
	# Compatibility alias (0.1.0 name).
	bcpc_release_all_hotkeys()


# ============================ custom actions / native rows ============================

func _bcpc_make_key_event(code: int) -> InputEventKey:
	var e := InputEventKey.new()
	e.device = -1
	e.physical_keycode = code
	e.keycode = 0
	e.pressed = false
	e.echo = false
	return e


func _bcpc_signature_from_events(events: Array, joy: bool) -> Array:
	var out: Array = []
	for e in events:
		if joy:
			if e is InputEventJoypadButton or e is InputEventJoypadMotion:
				out.append(_event_signature(e))
		else:
			if e is InputEventKey or e is InputEventMouseButton or e is InputEventMouseMotion:
				out.append(_event_signature(e))
	out.sort()
	return out


func _bcpc_normalize_saved_events(value: Variant) -> Array:
	var out: Array = []
	if value is Array:
		for e in value:
			if e is InputEventKey or e is InputEventMouseButton:
				out.append(e)
	elif value is String:
		# Tolerate a key-name string if a transient row save was ever left behind.
		var code := OS.find_keycode_from_string(str(value).strip_edges())
		if code != 0:
			out.append(_bcpc_make_key_event(code))
	return out


func _bcpc_read_persisted_events(action: String) -> Array:
	var cfg: ConfigFile = null
	if is_instance_valid(ConfigManager):
		var c = ConfigManager.get("config")
		if c is ConfigFile:
			cfg = c
	if cfg == null:
		var t := ConfigFile.new()
		if t.load("user://config.ini") == OK:
			cfg = t
	if cfg != null and cfg.has_section_key("KeyMap", action):
		return _bcpc_normalize_saved_events(cfg.get_value("KeyMap", action, null))
	return []


func _bcpc_register_custom_action(action: String, factory_code: int, seed_code: int) -> void:
	if InputMap.has_action(action):
		InputMap.action_erase_events(action)
	else:
		InputMap.add_action(action)
	# Factory default is always F/H, regardless of config.json seed; native reset restores it.
	var def_ev := _bcpc_make_key_event(factory_code)
	_default_key_events[action] = [def_ev]
	_default_joy_events[action] = []
	_default_key_signatures[action] = _bcpc_signature_from_events([def_ev], false)
	_default_joy_signatures[action] = []
	# Initial active binding: saved native KeyMap entry wins; otherwise config.json seed.
	var active: Array = _bcpc_read_persisted_events(action)
	if active.is_empty():
		active = [_bcpc_make_key_event(seed_code if seed_code != 0 else factory_code)]
	for e in active:
		InputMap.action_add_event(action, e)


func _bcpc_register_setting_resolver() -> void:
	var table = SettingResolver.all()
	if not (table is Dictionary):
		return
	for action in BCPC_CUSTOM_ACTIONS:
		var setting_obj = SettingableKeyMap.new(self, action)
		setting_obj.key = action
		setting_obj.section = "KeyMap"
		setting_obj.default_value = ""
		table[action] = setting_obj


func _bcpc_ensure_custom_rows() -> void:
	if not bcpc_custom_installed or not is_instance_valid(GameCanvs):
		return
	var setting = GameCanvs.get("setting")
	if setting == null or not is_instance_valid(setting):
		return
	var pages = setting.get("setting_dic")
	if not (pages is Dictionary) or not pages.has("按键"):
		return
	var page = pages["按键"]
	if page == null or not is_instance_valid(page):
		return
	if page.get_node_or_null(BCPC_HEADER_NAME) == null:
		var label_scene := load("res://Scene/Setting/one_setting_label.tscn") as PackedScene
		if label_scene != null:
			var header = label_scene.instantiate()
			header.name = BCPC_HEADER_NAME
			header.set("text", BCPC_HEADER_TEXT)
			page.add_child(header)
	var key_scene := load("res://Scene/Setting/one_setting_key.tscn") as PackedScene
	if key_scene == null:
		return
	for action in BCPC_CUSTOM_ACTIONS:
		var existing = page.get_node_or_null(action)
		if existing != null:
			continue
		var setting_obj = SettingableKeyMap.new(self, action)
		setting_obj.key = action
		setting_obj.section = "KeyMap"
		setting_obj.default_value = ""
		var row = key_scene.instantiate()
		row.name = action
		row.set("text", str(BCPC_ROW_LABELS.get(action, action)))
		row.set("_setting", setting_obj)
		page.add_child(row)
	_bcpc_refresh_key_rows(page)


func _bcpc_remove_custom_rows() -> void:
	if not is_instance_valid(GameCanvs):
		return
	var setting = GameCanvs.get("setting")
	if setting == null or not is_instance_valid(setting):
		return
	var pages = setting.get("setting_dic")
	if not (pages is Dictionary) or not pages.has("按键"):
		return
	var page = pages["按键"]
	if page == null or not is_instance_valid(page):
		return
	for nm in [BCPC_HEADER_NAME, BCPC_DOWN_ACTION, BCPC_UP_ACTION]:
		var n = page.get_node_or_null(nm)
		if n != null:
			page.remove_child(n)
			n.queue_free()


func _bcpc_teardown_custom_actions() -> void:
	_bcpc_remove_custom_rows()
	var table = SettingResolver.all()
	if table is Dictionary:
		for action in BCPC_CUSTOM_ACTIONS:
			var s = table.get(action)
			if s != null and s is SettingableKeyMap and s.manager == self:
				table.erase(action)
	for action in BCPC_CUSTOM_ACTIONS:
		if InputMap.has_action(action):
			InputMap.erase_action(action)
		_default_key_events.erase(action)
		_default_key_signatures.erase(action)
		_default_joy_events.erase(action)
		_default_joy_signatures.erase(action)
	bcpc_custom_installed = false


func _bcpc_refresh_key_rows(node: Node) -> void:
	if node.get_script() != null and str(node.get_script().resource_path).ends_with("/one_setting_key.gd"):
		var b = node.get("button")
		if b != null and is_instance_valid(b):
			var txt: String = get_key_str(str(node.name))
			if b.text != txt:
				b.text = txt
	for c in node.get_children():
		_bcpc_refresh_key_rows(c)


func bcpc_refresh_key_ui() -> void:
	if is_changing_key or not is_instance_valid(GameCanvs):
		return
	if bcpc_custom_installed:
		_bcpc_ensure_custom_rows()
	var setting = GameCanvs.get("setting")
	if setting == null or not is_instance_valid(setting):
		return
	_bcpc_refresh_key_rows(setting)


# ============================ context / conflict management ============================

func bcpc_active_player():
	if not is_instance_valid(Game):
		return null
	var p = Game.cur_player
	if p != null and is_instance_valid(p) and p.state == Player.State.Player and not p.disabled:
		return p
	p = Game.get("cur_player_2p")
	if p != null and is_instance_valid(p) and p.state == Player.State.Player and not p.disabled:
		return p
	return null


func bcpc_has_active_context() -> bool:
	if not bcpc_enabled or not bcpc_focus_ok:
		return false
	if is_changing_key:
		return false
	if not is_instance_valid(Game):
		return false
	if not bool(Game.is_game_started) or bool(Game.is_stop):
		return false
	# fight_control hidden means title/home/menu overlay is showing, even if a
	# background match temporarily has state FIGHT and a local player pointer.
	if bool(Game.is_in_title):
		return false
	if bool(Game.is_in_setting) or bool(Game.in_replay_session):
		return false
	if Game.is_typing():
		return false
	if not is_instance_valid(GameCanvs) or int(GameCanvs.state) != int(GameCanvs.State.FIGHT):
		return false
	return bcpc_active_player() != null


func bcpc_current_suffix() -> String:
	var p = bcpc_active_player()
	if p == null:
		return ""
	var suffix := "1"
	var m = p.get("map")
	if m != null and bool(m.get("is_same_screen_fight")) and int(p.team_dir) == -1:
		suffix = "-1"
	if not InputMap.has_action("Down" + suffix) or not InputMap.has_action("Dash" + suffix):
		return ""
	return suffix


func bcpc_enter_context() -> void:
	bcpc_context_active = true
	bcpc_recompute_conflicts()


func bcpc_leave_context() -> void:
	bcpc_release_all_hotkeys()
	bcpc_restore_all_masks()
	bcpc_context_active = false
	bcpc_down_active = false
	bcpc_up_active = false
	bcpc_safe_conflicts.clear()
	bcpc_last_binding_sig = ""
	_bcpc_update_status()


func _bcpc_primary_hotkey_event(action: String) -> InputEvent:
	if not InputMap.has_action(action):
		return null
	for e in InputMap.action_get_events(action):
		if e is InputEventKey or e is InputEventMouseButton:
			return e
	return null


func _bcpc_key_codes_equal(a: InputEventKey, b: InputEventKey) -> bool:
	var ap := int(a.physical_keycode)
	var ak := int(a.keycode)
	var bp := int(b.physical_keycode)
	var bk := int(b.keycode)
	if ap != 0 and bp != 0:
		return ap == bp
	if ak != 0 and bk != 0:
		return ak == bk
	if ap != 0 and bk != 0:
		return ap == bk
	if ak != 0 and bp != 0:
		return ak == bp
	return false


func _bcpc_mods_equal(a, b) -> bool:
	return bool(a.ctrl_pressed) == bool(b.ctrl_pressed) \
		and bool(a.shift_pressed) == bool(b.shift_pressed) \
		and bool(a.alt_pressed) == bool(b.alt_pressed) \
		and bool(a.meta_pressed) == bool(b.meta_pressed)


func _bcpc_key_chord_equal(a: InputEventKey, b: InputEventKey) -> bool:
	return _bcpc_key_codes_equal(a, b) and _bcpc_mods_equal(a, b)


func _bcpc_mouse_chord_equal(a: InputEventMouseButton, b: InputEventMouseButton) -> bool:
	return a.button_index == b.button_index and _bcpc_mods_equal(a, b)


func _bcpc_event_chord_equal(a: InputEvent, b: InputEvent) -> bool:
	if a is InputEventKey and b is InputEventKey:
		return _bcpc_key_chord_equal(a as InputEventKey, b as InputEventKey)
	if a is InputEventMouseButton and b is InputEventMouseButton:
		return _bcpc_mouse_chord_equal(a as InputEventMouseButton, b as InputEventMouseButton)
	return false


func _bcpc_is_press_of(bound: InputEvent, event: InputEvent) -> bool:
	if bound == null or event == null:
		return false
	if bound is InputEventKey and event is InputEventKey:
		var k := event as InputEventKey
		if not k.pressed or k.echo:
			return false
		return _bcpc_key_chord_equal(bound as InputEventKey, k)
	if bound is InputEventMouseButton and event is InputEventMouseButton:
		var m := event as InputEventMouseButton
		if not m.pressed or m.canceled:
			return false
		return _bcpc_mouse_chord_equal(bound as InputEventMouseButton, m)
	return false


func _bcpc_is_release_of(bound: InputEvent, event: InputEvent) -> bool:
	if bound == null or event == null:
		return false
	if bound is InputEventKey and event is InputEventKey:
		var k := event as InputEventKey
		return (not k.pressed) and _bcpc_key_codes_equal(bound as InputEventKey, k)
	if bound is InputEventMouseButton and event is InputEventMouseButton:
		var m := event as InputEventMouseButton
		return (not m.pressed) and m.button_index == (bound as InputEventMouseButton).button_index
	return false


func _bcpc_effective_events(action: String) -> Array:
	var out: Array = []
	if InputMap.has_action(action):
		for e in InputMap.action_get_events(action):
			out.append(e)
	if bcpc_masked_events.has(action):
		for e in bcpc_masked_events[action]:
			out.append(e)
	return out


func _bcpc_effective_signature(action: String, joy: bool) -> Array:
	return _bcpc_signature_from_events(_bcpc_effective_events(action), joy)


func _bcpc_action_matches_default_signature(action: String) -> bool:
	if not _default_key_signatures.has(action):
		return false
	return _bcpc_effective_signature(action, false) == _default_key_signatures[action]


func _bcpc_find_matching_effective_event(action: String, target: InputEvent) -> InputEvent:
	for e in _bcpc_effective_events(action):
		if _bcpc_event_chord_equal(e, target):
			return e
	return null


func _bcpc_binding_signature() -> String:
	var parts: Array = []
	for action in InputMap.get_actions():
		var an := str(action)
		if an.begins_with("ui_"):
			continue
		parts.append(an + "=" + str(_bcpc_effective_signature(an, false)))
	return "|".join(parts)


func _bcpc_touch_action(action: String) -> void:
	if not action.is_empty():
		bcpc_watched_actions[action] = true


func _bcpc_event_has_modifiers(e) -> bool:
	return bool(e.ctrl_pressed) or bool(e.shift_pressed) or bool(e.alt_pressed) or bool(e.meta_pressed)


func _bcpc_event_physically_active(e: InputEvent) -> bool:
	# Only used to restore action pressed-state after our own InputMap mutations
	# (which make Godot forget currently held keys). Covers the native event types.
	if e is InputEventKey:
		var k := e as InputEventKey
		if _bcpc_event_has_modifiers(k):
			return false
		var code := int(k.physical_keycode)
		if code == 0:
			code = int(k.keycode)
		if code == 0:
			return false
		return Input.is_physical_key_pressed(code) or Input.is_key_pressed(code)
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if _bcpc_event_has_modifiers(mb):
			return false
		return Input.is_mouse_button_pressed(mb.button_index)
	if e is InputEventJoypadButton:
		var jb := e as InputEventJoypadButton
		if int(jb.device) >= 0:
			return Input.is_joy_button_pressed(int(jb.device), jb.button_index)
		for d in range(8):
			if Input.is_joy_button_pressed(d, jb.button_index):
				return true
		return false
	if e is InputEventJoypadMotion:
		var jm := e as InputEventJoypadMotion
		var devices: Array = [int(jm.device)] if int(jm.device) >= 0 else range(8)
		for d in devices:
			var axis := Input.get_joy_axis(d, jm.axis)
			if absf(axis) >= 0.2 and signf(axis) == signf(jm.axis_value):
				return true
		return false
	return false


func _bcpc_action_has_physically_active_event(action: String) -> bool:
	if not InputMap.has_action(action):
		return false
	# Only events still registered in InputMap contribute to the action's current state;
	# masked events (e.g. F while DownDash=F) must not re-press the native action.
	for e in InputMap.action_get_events(action):
		if _bcpc_event_physically_active(e):
			return true
	return false


func _bcpc_heal_action_states() -> void:
	if bcpc_watched_actions.is_empty():
		return
	for action in bcpc_watched_actions.keys():
		var an := str(action)
		if not InputMap.has_action(an):
			bcpc_manual_pressed.erase(an)
			continue
		var should_press := _bcpc_action_has_physically_active_event(an)
		var pressed := Input.is_action_pressed(an)
		if should_press:
			if not pressed:
				# Erasing/adding events clears Godot's Input action state for that action;
				# rebuild the held state from still-pressed physical keys/buttons so D/G
				# keep moving when F is masked/unmasked (and when another modifier key is pressed).
				Input.action_press(an, 1.0)
				bcpc_manual_pressed[an] = true
		else:
			if pressed:
				Input.action_release(an)
			bcpc_manual_pressed.erase(an)


func _bcpc_add_mouse_default_mask_targets(hot_event: InputEventMouseButton, desired: Array) -> void:
	for action in InputMap.get_actions():
		var an := str(action)
		if an.begins_with("ui_") or an == BCPC_DOWN_ACTION or an == BCPC_UP_ACTION:
			continue
		if not _bcpc_action_matches_default_signature(an):
			continue
		var defs: Array = _default_key_events.get(an, [])
		for de in defs:
			if de is InputEventMouseButton and _bcpc_mouse_chord_equal(de as InputEventMouseButton, hot_event):
				var target := _bcpc_find_matching_effective_event(an, de)
				if target != null:
					desired.append({"action": an, "event": target})


func _bcpc_find_native_conflicts(hot_event: InputEvent) -> Array:
	var conflicts: Array = []
	for action in InputMap.get_actions():
		var an := str(action)
		if an.begins_with("ui_") or an == BCPC_DOWN_ACTION or an == BCPC_UP_ACTION:
			continue
		for e in _bcpc_effective_events(an):
			if _bcpc_event_chord_equal(e, hot_event):
				if not conflicts.has(an):
					conflicts.append(an)
				break
	return conflicts


func _bcpc_reconcile_masks(desired: Array) -> void:
	# Diff-only reconciliation: only erase/add events whose masked state actually changed.
	# Unchanged masks are left untouched so Godot's Input action pressed-state survives
	# (holding D/G while pressing Space/F must not cancel movement).
	var want: Dictionary = {}
	for item in desired:
		var act := str(item.get("action", ""))
		var ev = item.get("event", null)
		if act.is_empty() or ev == null or not (ev is InputEvent):
			continue
		if not want.has(act):
			want[act] = []
		if not (want[act] as Array).has(ev):
			(want[act] as Array).append(ev)
	for action in bcpc_masked_events.keys():
		var an := str(action)
		var cur: Array = bcpc_masked_events[action]
		var keep: Array = []
		for e in cur:
			var wanted: bool = want.has(an) and (want[an] as Array).has(e)
			if wanted:
				keep.append(e)
			else:
				if InputMap.has_action(an) and not InputMap.action_has_event(an, e):
					InputMap.action_add_event(an, e)
				_bcpc_touch_action(an)
		if keep.is_empty():
			bcpc_masked_events.erase(action)
		else:
			bcpc_masked_events[action] = keep
	for action in want.keys():
		var an := str(action)
		for e in want[action]:
			if bcpc_masked_events.has(an) and (bcpc_masked_events[an] as Array).has(e):
				continue
			if InputMap.has_action(an) and InputMap.action_has_event(an, e):
				InputMap.action_erase_event(an, e)
				if not bcpc_masked_events.has(an):
					bcpc_masked_events[an] = []
				(bcpc_masked_events[an] as Array).append(e)
				_bcpc_touch_action(an)


func bcpc_recompute_conflicts() -> void:
	bcpc_down_active = false
	bcpc_up_active = false
	bcpc_safe_conflicts.clear()
	if not bcpc_enabled or not bcpc_custom_installed:
		bcpc_last_binding_sig = _bcpc_binding_signature()
		_bcpc_update_status()
		return
	var down_ev := _bcpc_primary_hotkey_event(BCPC_DOWN_ACTION)
	var up_ev := _bcpc_primary_hotkey_event(BCPC_UP_ACTION)
	if down_ev != null:
		if bcpc_policy == "safe":
			bcpc_safe_conflicts = _bcpc_find_native_conflicts(down_ev)
			bcpc_down_active = bcpc_safe_conflicts.is_empty()
		else:
			bcpc_down_active = true
	bcpc_up_active = up_ev != null
	var desired: Array = []
	# DownDash keyboard takeover: only Right1's factory-default key events.
	if bcpc_down_active and down_ev != null and bcpc_policy == "takeover" and down_ev is InputEventKey:
		if InputMap.has_action("Right1") and _bcpc_action_matches_default_signature("Right1"):
			for de in _default_key_events.get("Right1", []):
				if de is InputEventKey and _bcpc_key_chord_equal(de as InputEventKey, down_ev as InputEventKey):
					var target := _bcpc_find_matching_effective_event("Right1", de)
					if target != null:
						desired.append({"action": "Right1", "event": target})
	# Mouse X1/X2 claimed by either custom hotkey: mask conflicting factory-default native mouse
	# events (PassBall1's hidden X1 alias in 0.73.x) so the hotkey triggers alone.
	if bcpc_down_active and down_ev != null and down_ev is InputEventMouseButton:
		_bcpc_add_mouse_default_mask_targets(down_ev as InputEventMouseButton, desired)
	if bcpc_up_active and up_ev != null and up_ev is InputEventMouseButton:
		_bcpc_add_mouse_default_mask_targets(up_ev as InputEventMouseButton, desired)
	_bcpc_reconcile_masks(desired)
	_bcpc_heal_action_states()
	bcpc_last_binding_sig = _bcpc_binding_signature()
	_bcpc_update_status()


func bcpc_restore_all_masks() -> void:
	for action in bcpc_masked_events.keys():
		var an := str(action)
		var evs: Array = bcpc_masked_events[action]
		for e in evs:
			if e is InputEvent and InputMap.has_action(an) and not InputMap.action_has_event(an, e):
				InputMap.action_add_event(an, e)
		if not evs.is_empty():
			_bcpc_touch_action(an)
	bcpc_masked_events.clear()
	_bcpc_heal_action_states()


func _bcpc_hotkey_desc(action: String) -> String:
	if not InputMap.has_action(action):
		return "none"
	var s: String = get_key_str(action)
	return s if not s.is_empty() else "none"


func _bcpc_update_status() -> void:
	var summary := "version=%s enabled=%s policy=%s context=%s down=%s down_active=%s up=%s up_active=%s held_down=%s held_up=%s safe_conflicts=%s masked=%s" % [
		BCPC_VERSION, str(bcpc_enabled), bcpc_policy, str(bcpc_context_active),
		_bcpc_hotkey_desc(BCPC_DOWN_ACTION), str(bcpc_down_active),
		_bcpc_hotkey_desc(BCPC_UP_ACTION), str(bcpc_up_active),
		str(bcpc_down_held), str(bcpc_up_held), str(bcpc_safe_conflicts), str(bcpc_masked_events.keys())]
	if summary != bcpc_last_status:
		bcpc_last_status = summary
		print("[BetterControl_PC] status: ", summary)


# ============================ PlayerManager overrides ============================

func _input(event: InputEvent) -> void:
	if is_changing_key:
		if cur_is_joy:
			super._input(event)
			return
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and not mb.canceled and not mb.double_click:
				if mb.button_index == MOUSE_BUTTON_XBUTTON1 or mb.button_index == MOUSE_BUTTON_XBUTTON2:
					var clean := InputEventMouseButton.new()
					clean.device = -1
					clean.button_index = mb.button_index
					clean.pressed = true
					_change_event(clean)
					if is_inside_tree():
						var vp := get_viewport()
						if vp != null:
							vp.set_input_as_handled()
					return
			# Native keyboard rebinding ignores other mouse buttons, wheel, motion and releases.
			return
		super._input(event)
		return

	if bcpc_enabled and bcpc_custom_installed and (event is InputEventKey or event is InputEventMouseButton):
		if _bcpc_process_hotkeys(event):
			return
	super._input(event)


func _bcpc_process_hotkeys(event: InputEvent) -> bool:
	# Releases are always honoured, even if context changed on the same frame.
	if bcpc_down_held and bcpc_down_held_event != null and _bcpc_is_release_of(bcpc_down_held_event, event):
		bcpc_release_down_hotkey()
		return true
	if bcpc_up_held and bcpc_up_held_event != null and _bcpc_is_release_of(bcpc_up_held_event, event):
		bcpc_release_up_hotkey()
		return true
	if not bcpc_context_active or not bcpc_has_active_context():
		return false
	if not bcpc_down_active and not bcpc_up_active:
		return false
	var down_ev := _bcpc_primary_hotkey_event(BCPC_DOWN_ACTION)
	var up_ev := _bcpc_primary_hotkey_event(BCPC_UP_ACTION)
	# DownDash has priority if both custom actions are (mis)bound to the same key.
	if bcpc_down_active and down_ev != null and _bcpc_is_press_of(down_ev, event):
		if not bcpc_down_held:
			var suffix := bcpc_current_suffix()
			if suffix == "":
				return false
			bcpc_down_held = true
			bcpc_down_held_event = down_ev
			bcpc_down_suffix = suffix
			# Native logic: hold Down, then press Dash. Player.input decides everything.
			bcpc_send_action("Down" + suffix, true)
			bcpc_send_action("Dash" + suffix, true)
		return true
	if bcpc_up_active and up_ev != null and _bcpc_is_press_of(up_ev, event):
		if not bcpc_up_held:
			var suffix2 := bcpc_current_suffix()
			if suffix2 == "":
				return false
			if not InputMap.has_action("Cancel" + suffix2) or not InputMap.has_action("HeavyAtk" + suffix2):
				return false
			bcpc_up_held = true
			bcpc_up_held_event = up_ev
			bcpc_up_suffix = suffix2
			# Native Ctrl+U order: Cancel down -> HeavyAtk down (is_cancel=true => HighUnPass)
			# -> Cancel up immediately so holding the hotkey cannot turn later J/U presses into
			# HighPass/HighUnPass. HeavyAtk stays pressed until the hotkey is released.
			bcpc_send_action("Cancel" + suffix2, true)
			bcpc_send_action("HeavyAtk" + suffix2, true)
			bcpc_send_action("Cancel" + suffix2, false)
		return true
	return false


func bcpc_send_action(action_name: String, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action_name
	ev.pressed = pressed
	ev.strength = 1.0
	Input.parse_input_event(ev)


func get_key_str(keys: String) -> String:
	var events = InputMap.action_get_events(keys)
	for e in events:
		if e is InputEventKey:
			var k := e as InputEventKey
			var code := int(k.physical_keycode)
			if code == 0:
				code = int(k.keycode)
			return OS.get_keycode_string(code)
		if e is InputEventMouseButton:
			var mb := e as InputEventMouseButton
			if BCPC_SIDE_LABELS.has(mb.button_index):
				return str(BCPC_SIDE_LABELS[mb.button_index])
			return tr("UiMouseButton") % mb.button_index
	return ""


func begin_set_key_map(keys: String, is_joy: bool = false) -> void:
	# While the native key UI waits for input, hotkeys and masks are dropped so F / X1
	# etc. are available to the native rebind capture.
	bcpc_leave_context()
	super.begin_set_key_map(keys, is_joy)


func _change_event(event: InputEvent) -> void:
	if not cur_is_joy and bcpc_masked_events.has(cur_keys):
		# This action is being redefined by the user; old masked events must not be restored.
		bcpc_masked_events.erase(cur_keys)
	super._change_event(event)
	bcpc_last_binding_sig = ""
	if not cur_is_joy:
		_bcpc_touch_action(cur_keys)
		if bcpc_context_active and not is_changing_key:
			bcpc_recompute_conflicts()
		else:
			_bcpc_heal_action_states()


func reset_key_map() -> void:
	bcpc_release_all_hotkeys()
	bcpc_restore_all_masks()
	super.reset_key_map()
	bcpc_last_binding_sig = ""
	_bcpc_touch_action("Right1")
	_bcpc_touch_action("PassBall1")
	if bcpc_context_active and bcpc_enabled:
		bcpc_recompute_conflicts()
	else:
		_bcpc_heal_action_states()


func _bcpc_apply_custom_events_from_config(config: ConfigFile, use_seed_if_missing: bool = true) -> void:
	if not bcpc_custom_installed:
		return
	for action in BCPC_CUSTOM_ACTIONS:
		if not InputMap.has_action(action):
			continue
		var evs: Array = []
		if config != null and config.has_section_key("KeyMap", action):
			evs = _bcpc_normalize_saved_events(config.get_value("KeyMap", action, null))
		if evs.is_empty() and use_seed_if_missing:
			var seed_code: int = bcpc_seed_down_keycode if action == BCPC_DOWN_ACTION else bcpc_seed_up_keycode
			if seed_code == 0:
				seed_code = BCPC_DOWN_DEFAULT_KEY if action == BCPC_DOWN_ACTION else BCPC_UP_DEFAULT_KEY
			evs = [_bcpc_make_key_event(seed_code)]
		if evs.is_empty():
			continue
		for e in InputMap.action_get_events(action):
			if e is InputEventKey or e is InputEventMouseButton or e is InputEventMouseMotion:
				InputMap.action_erase_event(action, e)
		for e in evs:
			InputMap.action_add_event(action, e)


func load_key_map(config: ConfigFile) -> void:
	bcpc_release_all_hotkeys()
	bcpc_restore_all_masks()
	super.load_key_map(config)
	_bcpc_apply_custom_events_from_config(config, true)
	bcpc_last_binding_sig = ""
	_bcpc_touch_action("Right1")
	_bcpc_touch_action("PassBall1")
	if bcpc_context_active and bcpc_enabled:
		bcpc_recompute_conflicts()
	else:
		_bcpc_heal_action_states()


func save_key_map(config: ConfigFile) -> void:
	# Serialize the native [KeyMap] from logical effective events (live + still-masked
	# events) WITHOUT mutating InputMap: restoring/re-masking here would clear pressed
	# state for held movement keys (e.g. D while saving). Masks are never persisted.
	for team in ["1", "-1"]:
		for key in KeyMap:
			var keys: String = str(key) + team
			var keyboard_events: Array = []
			for e in _bcpc_effective_events(keys):
				if e is InputEventKey or e is InputEventMouseButton or e is InputEventMouseMotion:
					keyboard_events.append(e)
			config.set_value("KeyMap", keys, keyboard_events)
	if bcpc_custom_installed:
		for action in BCPC_CUSTOM_ACTIONS:
			if not InputMap.has_action(action):
				continue
			var events: Array = []
			for e in InputMap.action_get_events(action):
				if e is InputEventKey or e is InputEventMouseButton or e is InputEventMouseMotion:
					events.append(e)
			config.set_value("KeyMap", action, events)


func has_custom_binding() -> bool:
	# Compare logical effective events (live + masked) so active takeover masks do not
	# create false positives, and do not mutate InputMap/pressed state to answer.
	for action: String in _default_key_signatures:
		if _bcpc_effective_signature(action, false) != _default_key_signatures[action]:
			return true
		if _bcpc_effective_signature(action, true) != _default_joy_signatures.get(action, []):
			return true
	return false
