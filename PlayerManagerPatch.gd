extends "res://Game/PlayerManager.gd"
## BetterControl_PC — runtime subclass of the native PlayerManager.
##
## Only two PC-specific extensions:
##  1) In key-rebinding mode (is_changing_key && not cur_is_joy), accept additional
##     mouse buttons: XBUTTON1 / XBUTTON2 (button_index 8 / 9), through the native
##     _change_event() path. get_key_str() shows readable 鼠标侧键1 / 鼠标侧键2.
##  2) One-key down-dash hotkey (default F): synthesizes the native logical actions
##     Down(team)+Dash(team) with InputEventAction via Input.parse_input_event.
##     It never changes velocity/cooldowns directly; the native Player.input/dash()
##     decides everything. F is already a default Right1 alias in 0.72.10, so while
##     the hotkey is active (takeover policy, gameplay only) F is temporarily masked
##     from default gameplay actions; all masks are restored whenever the player is
##     in settings/chat/rebinding/menus/unfocused or the mod is disabled.

const BCPC_SIDE_LABELS := {
	MOUSE_BUTTON_XBUTTON1: "鼠标侧键1",
	MOUSE_BUTTON_XBUTTON2: "鼠标侧键2",
}

var bcpc_enabled: bool = false
var bcpc_keycode: int = KEY_F
var bcpc_policy: String = "takeover"
var bcpc_focus_ok: bool = true
var bcpc_context_active: bool = false
var bcpc_hotkey_active: bool = false
var bcpc_hotkey_held: bool = false
var bcpc_hotkey_suffix: String = "1"
var bcpc_masked_events: Dictionary = {}       # action -> Array[InputEvent] temporarily removed
var bcpc_explicit_conflicts: Array = []
var bcpc_tick_counter: int = 0
var bcpc_last_status: String = ""


# ============================ public API (Controller) ============================

func bcpc_configure(key_code: int, policy: String, enabled: bool) -> void:
	bcpc_release_hotkey()
	bcpc_restore_all_masks()
	bcpc_enabled = enabled
	bcpc_keycode = key_code
	bcpc_policy = "safe" if policy == "safe" else "takeover"
	bcpc_context_active = false
	bcpc_hotkey_active = false
	bcpc_explicit_conflicts.clear()
	bcpc_tick_counter = 0
	# Do not activate immediately here; bcpc_tick() activates only in active gameplay.
	bcpc_update_status()


func bcpc_shutdown() -> void:
	bcpc_enabled = false
	bcpc_context_active = false
	bcpc_hotkey_active = false
	bcpc_release_hotkey()
	bcpc_restore_all_masks()
	bcpc_explicit_conflicts.clear()
	bcpc_update_status()


func bcpc_set_focus(ok: bool) -> void:
	bcpc_focus_ok = ok
	bcpc_tick()


func bcpc_tick() -> void:
	if not bcpc_enabled:
		if bcpc_hotkey_held or not bcpc_masked_events.is_empty() or bcpc_hotkey_active:
			bcpc_leave_context()
		return
	bcpc_tick_counter += 1
	var refresh_now: bool = bcpc_tick_counter >= 30
	if refresh_now:
		bcpc_tick_counter = 0
		# Periodic native key-row text refresh (also picks up late ConfigManager load).
		bcpc_refresh_key_ui()
	var context_ok: bool = bcpc_has_active_context()
	if context_ok:
		if not bcpc_context_active:
			bcpc_enter_context()
		elif refresh_now and not is_changing_key:
			# Cheap periodic refresh in case another mod changes InputMap while playing.
			bcpc_recompute_conflicts()
	else:
		if bcpc_context_active or bcpc_hotkey_held or not bcpc_masked_events.is_empty() or bcpc_hotkey_active:
			bcpc_leave_context()


func bcpc_release_hotkey() -> void:
	if not bcpc_hotkey_held:
		return
	var suffix: String = bcpc_hotkey_suffix
	bcpc_hotkey_held = false
	bcpc_hotkey_suffix = "1"
	var dash_action := "Dash" + suffix
	var down_action := "Down" + suffix
	if InputMap.has_action(dash_action):
		bcpc_send_action(dash_action, false)
	if InputMap.has_action(down_action):
		bcpc_send_action(down_action, false)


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
	bcpc_explicit_conflicts.clear()
	bcpc_recompute_conflicts()


func bcpc_leave_context() -> void:
	bcpc_release_hotkey()
	bcpc_restore_all_masks()
	bcpc_context_active = false
	bcpc_hotkey_active = false
	bcpc_explicit_conflicts.clear()
	bcpc_update_status()


func bcpc_recompute_conflicts() -> void:
	bcpc_hotkey_active = false
	bcpc_explicit_conflicts.clear()
	if not bcpc_enabled or bcpc_keycode == 0:
		bcpc_restore_all_masks()
		bcpc_update_status()
		return
	# Live gameplay actions currently containing the hotkey (our masked actions have no F live).
	var live_with_f: Array = []
	for action in InputMap.get_actions():
		var an := str(action)
		if an.begins_with("ui_"):
			continue
		if bcpc_action_has_key(an, bcpc_keycode):
			live_with_f.append(an)
	# An action bound to F whose current keyboard/mouse signature differs from the
	# factory default (or an action that never had F by default) is an explicit user
	# binding: the hotkey must yield and F stays native there.
	for an in live_with_f:
		if not bcpc_is_default_f_binding(an):
			bcpc_explicit_conflicts.append(an)
	if bcpc_policy == "takeover" and bcpc_explicit_conflicts.is_empty():
		for an in live_with_f:
			if bcpc_is_default_f_binding(an):
				bcpc_mask_action(an)
		bcpc_hotkey_active = true
	elif bcpc_policy == "safe" and live_with_f.is_empty() and bcpc_explicit_conflicts.is_empty():
		# Safe policy: never mask; only activate when F is free of all gameplay actions.
		bcpc_hotkey_active = true
	else:
		# Conflict (explicit binding or safe policy): keep F fully native.
		bcpc_restore_all_masks()
		bcpc_hotkey_active = false
	bcpc_update_status()


func bcpc_is_default_f_binding(action: String) -> bool:
	if not _default_key_signatures.has(action):
		return false
	if _signatures(action, false) != _default_key_signatures[action]:
		return false
	var default_evs: Array = _default_key_events.get(action, [])
	for e in default_evs:
		if e is InputEventKey and bcpc_key_event_matches(e, bcpc_keycode):
			return true
	return false


func bcpc_action_has_key(action: String, keycode: int) -> bool:
	if keycode == 0:
		return false
	for e in InputMap.action_get_events(action):
		if e is InputEventKey and bcpc_key_event_matches(e, keycode):
			return true
	return false


func bcpc_key_event_matches(event: InputEventKey, keycode: int) -> bool:
	if event == null or keycode == 0:
		return false
	return int(event.physical_keycode) == keycode or int(event.keycode) == keycode


func bcpc_mask_action(action: String) -> void:
	if bcpc_masked_events.has(action):
		return
	var removed: Array = []
	for e in InputMap.action_get_events(action):
		if e is InputEventKey and bcpc_key_event_matches(e, bcpc_keycode):
			removed.append(e)
	if removed.is_empty():
		return
	for e in removed:
		InputMap.action_erase_event(action, e)
	bcpc_masked_events[action] = removed


func bcpc_restore_all_masks() -> void:
	for action in bcpc_masked_events.keys():
		var evs: Array = bcpc_masked_events[action]
		for e in evs:
			if e is InputEvent and not InputMap.action_has_event(action, e):
				InputMap.action_add_event(action, e)
	bcpc_masked_events.clear()


func bcpc_update_status() -> void:
	var summary := "enabled=%s policy=%s key=%s context=%s hotkey=%s explicit=%s masked=%s" % [
		str(bcpc_enabled), bcpc_policy, OS.get_keycode_string(bcpc_keycode),
		str(bcpc_context_active), str(bcpc_hotkey_active), str(bcpc_explicit_conflicts), str(bcpc_masked_events.keys())]
	if summary != bcpc_last_status:
		bcpc_last_status = summary
		print("[BetterControl_PC] status: ", summary)


func bcpc_refresh_key_ui() -> void:
	# The native key rows are initialized before our runtime patch exists; refresh
	# only their native button text (val_getter -> get_key_str) so saved side-button
	# bindings immediately read 鼠标侧键1/2 after startup/reload. No new controls.
	if is_changing_key or not is_instance_valid(GameCanvs):
		return
	var setting = GameCanvs.get("setting")
	if setting == null or not is_instance_valid(setting):
		return
	_bcpc_refresh_key_rows(setting)


func _bcpc_refresh_key_rows(node: Node) -> void:
	if node.get_script() != null and str(node.get_script().resource_path).ends_with("/one_setting_key.gd"):
		var b = node.get("button")
		if b != null and is_instance_valid(b):
			var txt: String = get_key_str(str(node.name))
			if b.text != txt:
				b.text = txt
	for c in node.get_children():
		_bcpc_refresh_key_rows(c)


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
			# Native key rebinding ignores all non-keyboard input; keep that for
			# other mouse buttons, wheel, mouse motion and releases.
			return
		super._input(event)
		return

	if bcpc_hotkey_active and event is InputEventKey:
		var k := event as InputEventKey
		if bcpc_key_event_matches(k, bcpc_keycode):
			bcpc_handle_hotkey_key(k)
			return
	super._input(event)


func bcpc_handle_hotkey_key(k: InputEventKey) -> void:
	if not bcpc_key_event_matches(k, bcpc_keycode):
		return
	if bcpc_hotkey_held:
		if k.pressed:
			# OS auto-repeat / duplicate press: consume, never send a second dash.
			bcpc_consume_event()
			return
		bcpc_release_hotkey()
		bcpc_consume_event()
		return
	if not k.pressed:
		return
	if k.echo:
		return
	if k.ctrl_pressed or k.alt_pressed or k.meta_pressed:
		return
	if not bcpc_hotkey_active or not bcpc_context_active or not bcpc_has_active_context():
		return
	var suffix := bcpc_current_suffix()
	if suffix == "":
		return
	bcpc_hotkey_held = true
	bcpc_hotkey_suffix = suffix
	# Down first, then Dash: equivalent to holding native Down then pressing Dash.
	bcpc_send_action("Down" + suffix, true)
	bcpc_send_action("Dash" + suffix, true)
	bcpc_consume_event()


func bcpc_send_action(action_name: String, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action_name
	ev.pressed = pressed
	ev.strength = 1.0
	Input.parse_input_event(ev)


func bcpc_consume_event() -> void:
	if is_inside_tree():
		var vp := get_viewport()
		if vp != null:
			vp.set_input_as_handled()


func get_key_str(keys: String) -> String:
	var events = InputMap.action_get_events(keys)
	for e in events:
		if e is InputEventKey:
			return OS.get_keycode_string(e.physical_keycode)
		if e is InputEventMouseButton:
			var mb := e as InputEventMouseButton
			if BCPC_SIDE_LABELS.has(mb.button_index):
				return str(BCPC_SIDE_LABELS[mb.button_index])
			return "鼠标" + str(mb.button_index)
	return ""


func begin_set_key_map(keys: String, is_joy: bool = false) -> void:
	# While the native key UI waits for input, F must be free for native keyboard
	# binding: drop the hotkey and temporarily restore any masked gameplay events.
	bcpc_leave_context()
	super.begin_set_key_map(keys, is_joy)


func _change_event(event: InputEvent) -> void:
	if not cur_is_joy and bcpc_masked_events.has(cur_keys):
		# This action is being redefined by the user; old masked defaults must not
		# be restored over the new binding.
		bcpc_masked_events.erase(cur_keys)
	super._change_event(event)
	if not cur_is_joy and bcpc_context_active and not is_changing_key:
		bcpc_recompute_conflicts()


func reset_key_map() -> void:
	bcpc_release_hotkey()
	bcpc_restore_all_masks()
	super.reset_key_map()
	if bcpc_context_active and bcpc_enabled:
		bcpc_recompute_conflicts()


func load_key_map(config: ConfigFile) -> void:
	bcpc_release_hotkey()
	bcpc_restore_all_masks()
	super.load_key_map(config)
	if bcpc_context_active and bcpc_enabled:
		bcpc_recompute_conflicts()


func save_key_map(config: ConfigFile) -> void:
	if bcpc_masked_events.is_empty():
		super.save_key_map(config)
		return
	# Never persist the temporary F takeover into the native KeyMap.
	bcpc_restore_all_masks()
	super.save_key_map(config)
	if bcpc_context_active and bcpc_enabled:
		bcpc_recompute_conflicts()


func has_custom_binding() -> bool:
	if bcpc_masked_events.is_empty():
		return super.has_custom_binding()
	bcpc_restore_all_masks()
	var result: bool = super.has_custom_binding()
	if bcpc_context_active and bcpc_enabled:
		bcpc_recompute_conflicts()
	return result
