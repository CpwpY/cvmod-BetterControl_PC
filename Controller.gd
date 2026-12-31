extends Node
## BetterControl_PC 0.2.0 bootstrap: patches the native PlayerManager autoload with a
## runtime subclass (PlayerManagerPatch.gd), registers the two native custom key rows
## (DownDash / UpperLift) and keeps native config.ini persistence. PC only.

const TAG := "[BetterControl_PC]"
const VERSION := "0.2.1"
const PATCH_SCRIPT := "PlayerManagerPatch.gd"
const DEFAULT_DOWN_KEY := "F"
const DEFAULT_UP_KEY := "H"
const DEFAULT_POLICY := "takeover"

var _mod_root := ""
var _applied := false
var _patched := false
var _patch_script: Script
var _base_state: Dictionary = {}
var _down_seed_keycode: int = KEY_F
var _up_seed_keycode: int = KEY_H
var _policy := DEFAULT_POLICY
var _config_note := ""
var _focus_connected := false


func apply(root: String) -> void:
	_mod_root = root
	_applied = true
	if not _is_pc():
		print(TAG, " 非 PC 平台，跳过玩家输入补丁")
		set_process(false)
		return
	_load_config()
	_attach.call_deferred()


func reset() -> void:
	_applied = false
	set_process(false)
	if _focus_connected and is_inside_tree():
		var win := get_window()
		if win != null and win.focus_exited.is_connected(_on_focus_lost):
			win.focus_exited.disconnect(_on_focus_lost)
		if win != null and win.focus_entered.is_connected(_on_focus_gained):
			win.focus_entered.disconnect(_on_focus_gained)
	_focus_connected = false
	_detach()


func uninstall(_root: String) -> void:
	reset()


func _process(_delta: float) -> void:
	if not _patched:
		return
	var pm = PlayerManager
	if pm != null and is_instance_valid(pm) and pm.has_method("bcpc_tick"):
		pm.call("bcpc_tick")


func _is_pc() -> bool:
	var os_name := OS.get_name()
	if os_name in ["Android", "iOS", "Web"]:
		return false
	if is_instance_valid(GameCanvs) and GameCanvs.has_method("is_mobile_app"):
		if bool(GameCanvs.is_mobile_app()):
			return false
	return true


func _parse_key_name(parsed: Dictionary, field: String, fallback_name: String, fallback_code: int) -> int:
	var key_name := str(parsed.get(field, fallback_name)).strip_edges()
	var code := OS.find_keycode_from_string(key_name)
	if key_name.is_empty() or code == 0:
		_config_note += ("; " if not _config_note.is_empty() else "") + ("%s 无效（%s），使用默认 %s" % [field, key_name, fallback_name])
		return fallback_code
	return code


func _load_config() -> void:
	_down_seed_keycode = KEY_F
	_up_seed_keycode = KEY_H
	_policy = DEFAULT_POLICY
	_config_note = ""
	if _mod_root.is_empty():
		return
	var path := _mod_root.path_join("config.json")
	if not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		_config_note = "config.json 无法解析，使用默认 F/H/takeover"
		return
	_down_seed_keycode = _parse_key_name(parsed, "down_dash_key", DEFAULT_DOWN_KEY, KEY_F)
	_up_seed_keycode = _parse_key_name(parsed, "upper_lift_key", DEFAULT_UP_KEY, KEY_H)
	var pol := str(parsed.get("down_dash_conflict_policy", DEFAULT_POLICY)).strip_edges().to_lower()
	if pol != "safe" and pol != "takeover":
		_config_note += ("; " if not _config_note.is_empty() else "") + ("down_dash_conflict_policy 无效（%s），使用 takeover" % pol)
		pol = DEFAULT_POLICY
	_policy = pol


func _attach() -> void:
	var tree := get_tree()
	if tree == null:
		return
	# Wait until PlayerManager._ready() has populated its factory default tables.
	var tries := 0
	while tries < 180:
		if is_instance_valid(PlayerManager) and PlayerManager.is_node_ready():
			break
		await tree.process_frame
		tries += 1
	if not _applied or not is_instance_valid(PlayerManager):
		return
	_attach_now()


func _register_mod_actions() -> void:
	PlayerManager.call("bcpc_setup_custom_actions", _down_seed_keycode, _up_seed_keycode)
	PlayerManager.call("bcpc_configure", _policy, true)


func _attach_now() -> void:
	if _patched:
		_register_mod_actions()
		return
	if _mod_root.is_empty():
		return
	var script_path := _mod_root.path_join(PATCH_SCRIPT)
	if not FileAccess.file_exists(script_path):
		print(TAG, " 缺少 ", PATCH_SCRIPT)
		return
	var current_script = PlayerManager.get_script()
	var current_path := "" if current_script == null else str(current_script.resource_path)
	if current_path.ends_with("/BetterControl_PC/" + PATCH_SCRIPT):
		# Already patched by an earlier instance; reconfigure/re-register.
		_patch_script = current_script
		_patched = true
		_register_mod_actions()
		_connect_focus()
		set_process(true)
		_connect_config_signal()
		_refresh_key_ui_soon()
		return
	if current_path != "res://Game/PlayerManager.gd":
		print(TAG, " PlayerManager 已被其它脚本接管（", current_path, "），跳过以避免冲突")
		return
	_patch_script = load(script_path) as Script
	if _patch_script == null:
		print(TAG, " 无法加载 ", script_path)
		return
	_base_state = _capture_base_state()
	PlayerManager.set_script(_patch_script)
	_restore_base_state(_base_state)
	_patched = true
	_register_mod_actions()
	_connect_focus()
	set_process(true)
	_connect_config_signal()
	if PlayerManager.has_method("bcpc_refresh_key_ui"):
		PlayerManager.call("bcpc_refresh_key_ui")
	_refresh_key_ui_soon()
	print(TAG, " v", VERSION, " 已接管 PlayerManager 运行时补丁；down_dash_key seed=", OS.get_keycode_string(_down_seed_keycode), " upper_lift_key seed=", OS.get_keycode_string(_up_seed_keycode), " policy=", _policy, (" (" + _config_note + ")") if not _config_note.is_empty() else "")


func _connect_config_signal() -> void:
	if is_instance_valid(ConfigManager) and ConfigManager.has_signal("on_config_loaded"):
		if not ConfigManager.on_config_loaded.is_connected(_on_config_loaded):
			ConfigManager.on_config_loaded.connect(_on_config_loaded)


func _detach() -> void:
	if not _patched or not is_instance_valid(PlayerManager):
		_patched = false
		return
	var pm = PlayerManager
	if pm.has_method("bcpc_shutdown"):
		pm.call("bcpc_shutdown")
	# Capture current native state before swapping the script back, so defaults,
	# user bindings, current edit state and settings survive the reset.
	var state := _capture_base_state()
	var base_script := load("res://Game/PlayerManager.gd") as Script
	if base_script != null and pm.get_script() != base_script:
		pm.set_script(base_script)
		_restore_base_state(state)
	_patched = false
	_base_state = {}


func _capture_base_state() -> Dictionary:
	var pm = PlayerManager
	var keys := [
		"is_changing_key", "cur_key", "cur_is_joy", "team_index", "cur_keys",
		"AutoDefend", "AtkAreaModulateA",
		"SelfDifficulty", "EnemyDifficulty",
		"_default_key_events", "_default_joy_events",
		"_default_key_signatures", "_default_joy_signatures",
	]
	var out := {}
	for k in keys:
		out[k] = pm.get(k)
	# 0.73.2 split AccessoryAlpha into SelfAccessoryAlpha / OtherAccessoryAlpha and
	# turned the old name into a compatibility setter that overwrites both. Detect
	# at runtime: preserve the two independent values on 0.73.2, and the single
	# legacy value on 0.73.1. Never write through the compatibility setter on 0.73.2.
	if _has_property(pm, "SelfAccessoryAlpha") and _has_property(pm, "OtherAccessoryAlpha"):
		out["SelfAccessoryAlpha"] = pm.get("SelfAccessoryAlpha")
		out["OtherAccessoryAlpha"] = pm.get("OtherAccessoryAlpha")
	elif _has_property(pm, "AccessoryAlpha"):
		out["AccessoryAlpha"] = pm.get("AccessoryAlpha")
	return out


func _has_property(obj: Object, property_name: String) -> bool:
	if obj == null:
		return false
	for info in obj.get_property_list():
		if str(info.get("name", "")) == property_name:
			return true
	return false


func _restore_base_state(state: Dictionary) -> void:
	var pm = PlayerManager
	if state.is_empty():
		return
	# Avoid harmless duplicate settings signals during the swap.
	pm.set_block_signals(true)
	for k in state.keys():
		pm.set(k, state[k])
	pm.set_block_signals(false)


func _connect_focus() -> void:
	if _focus_connected or not is_inside_tree():
		return
	var win := get_window()
	if win == null:
		return
	if not win.focus_exited.is_connected(_on_focus_lost):
		win.focus_exited.connect(_on_focus_lost)
	if not win.focus_entered.is_connected(_on_focus_gained):
		win.focus_entered.connect(_on_focus_gained)
	_focus_connected = true


func _on_focus_lost() -> void:
	if _patched and is_instance_valid(PlayerManager) and PlayerManager.has_method("bcpc_set_focus"):
		PlayerManager.call("bcpc_set_focus", false)


func _on_focus_gained() -> void:
	if _patched and is_instance_valid(PlayerManager) and PlayerManager.has_method("bcpc_set_focus"):
		PlayerManager.call("bcpc_set_focus", true)


func _on_config_loaded() -> void:
	if _patched and is_instance_valid(PlayerManager) and PlayerManager.has_method("bcpc_refresh_key_ui"):
		PlayerManager.call("bcpc_refresh_key_ui")


func _refresh_key_ui_soon() -> void:
	# ConfigManager.Load is async; refresh once now and again when it finishes, plus
	# periodically while in game via bcpc_tick (which refreshes the native rows).
	var tree := get_tree()
	if tree == null:
		return
	for i in 3:
		await tree.process_frame
	if _patched and is_instance_valid(PlayerManager) and PlayerManager.has_method("bcpc_refresh_key_ui"):
		PlayerManager.call("bcpc_refresh_key_ui")
