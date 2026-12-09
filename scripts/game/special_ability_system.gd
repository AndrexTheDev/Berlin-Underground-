class_name SpecialAbilitySystem
extends Node
## GTA-5-Spezialfaehigkeit ("Zeitlupe") mit drei kontextabhaengigen Modi:
##   * `sharpshooter` (Michael-Stil, zu Fuss mit Waffe): starke Zeitlupe (0.34x),
##     +35% Feuerschaden, leichtes Zoom-FOV (-6 Grad) & kuehler Cyan-Look.
##   * `driver_focus` (Franklin-Stil, im Fahrzeug): Zeitlupe (0.42x),
##     praezisere Lenkung/Grip & smaragdgruener Fokus-Look.
##   * `kiez_rage` (Trevor-Stil, zu Fuss ohne Schusswaffe / Nahkampf):
##     Zeitlupe (0.48x), +85% Nahkampfschaden & 55% Schadensreduktion,
##     warm-oranger Adrenalin-Look.
##
## Arbeitet mit `unscaled_dt`, damit die Steuerung & Ein-/Ausblendung der
## Zeitlupe trotz gedrosseltem `Engine.time_scale` reaktionsschnell bleibt.

signal ability_toggled(active: bool, mode: String)
signal energy_changed(energy: float, max_energy: float)

const MODE_CONFIG := {
	"sharpshooter": {
		"label": "Scharfschützen-Fokus",
		"time_scale": 0.34,
		"drain": 13.5,
		"dmg_firearm": 1.35,
		"dmg_melee": 1.10,
		"dmg_taken": 0.90,
		"fov_delta": -6.0,
		"steer_mult": 1.0,
		"color": Color(0.24, 0.78, 0.98),
	},
	"driver_focus": {
		"label": "Fahrer-Fokus",
		"time_scale": 0.42,
		"drain": 12.0,
		"dmg_firearm": 1.15,
		"dmg_melee": 1.0,
		"dmg_taken": 0.85,
		"fov_delta": -4.0,
		"steer_mult": 1.45,
		"color": Color(0.25, 0.92, 0.54),
	},
	"kiez_rage": {
		"label": "Kiez-Wut",
		"time_scale": 0.48,
		"drain": 14.5,
		"dmg_firearm": 1.15,
		"dmg_melee": 1.85,
		"dmg_taken": 0.45,
		"fov_delta": -3.5,
		"steer_mult": 1.0,
		"color": Color(0.98, 0.56, 0.18),
	},
}

var player: Node3D = null
var active: bool = false
var energy: float = 100.0
var max_energy: float = 100.0
var min_activation_energy: float = 12.0
var regen_rate: float = 4.5
var blend: float = 0.0
var active_mode: String = "sharpshooter"
var manage_engine_time: bool = true


func setup(owner_player: Node3D) -> void:
	player = owner_player
	energy = max_energy


func _exit_tree() -> void:
	deactivate(true)


func resolve_mode() -> String:
	if player != null and is_instance_valid(player):
		if player.get("current_vehicle") != null:
			return "driver_focus"
	var w: Dictionary = GameState.current_weapon() if GameState != null else {}
	if bool(w.get("melee", true)) or String(w.get("id", "fists")) == "fists":
		return "kiez_rage"
	return "sharpshooter"


func toggle() -> bool:
	if active:
		deactivate(false)
		return false
	return activate()


func activate() -> bool:
	if active:
		return true
	if energy < min_activation_energy:
		return false
	active_mode = resolve_mode()
	active = true
	if player != null and is_instance_valid(player) and player.is_inside_tree():
		AudioDirector.play_at(&"slowmo_enter", player.global_position, 0.55, 1.0)
	ability_toggled.emit(true, active_mode)
	return true


func deactivate(immediate: bool = false) -> void:
	var was_active: bool = active
	active = false
	if immediate:
		blend = 0.0
		if manage_engine_time:
			Engine.time_scale = 1.0
		if AudioDirector != null and AudioDirector.has_method("set_time_scale_fx"):
			AudioDirector.call("set_time_scale_fx", 1.0)
	elif was_active and player != null and is_instance_valid(player) and player.is_inside_tree():
		AudioDirector.play_at(&"slowmo_exit", player.global_position, 0.45, 1.0)
	if was_active:
		ability_toggled.emit(false, active_mode)


func add_energy(amount: float) -> void:
	if amount <= 0.0:
		return
	var next_val: float = clampf(energy + amount, 0.0, max_energy)
	if not is_equal_approx(next_val, energy):
		energy = next_val
		energy_changed.emit(energy, max_energy)


var _last_ts_applied: float = 1.0


func _process(delta: float) -> void:
	if not active and blend <= 0.001 and energy >= max_energy and is_equal_approx(_last_ts_applied, 1.0):
		return
	var cur_ts: float = maxf(Engine.time_scale, 0.05)
	var unscaled_dt: float = clampf(delta / cur_ts, 0.001, 0.1)
	step(unscaled_dt)


## Deterministischer Tick (auch direkt in Headless-Tests aufrufbar).
func step(unscaled_dt: float) -> void:
	var dt: float = clampf(unscaled_dt, 0.0, 0.25)
	if active:
		active_mode = resolve_mode()
		var cfg: Dictionary = MODE_CONFIG.get(active_mode, MODE_CONFIG["sharpshooter"])
		energy = maxf(0.0, energy - float(cfg.get("drain", 13.5)) * dt)
		blend = minf(1.0, blend + dt * 5.2)
		if energy <= 0.05:
			energy = 0.0
			deactivate(false)
	else:
		blend = maxf(0.0, blend - dt * 5.8)
		var prev_e: float = energy
		var driving_bonus: float = 0.0
		if player != null and is_instance_valid(player) and player.get("current_vehicle") != null:
			var veh: Variant = player.get("current_vehicle")
			if veh is Node and float((veh as Node).get("speed_kmh")) > 55.0:
				driving_bonus = 3.5
		energy = minf(max_energy, energy + (regen_rate + driving_bonus) * dt)
		if not is_equal_approx(energy, prev_e):
			energy_changed.emit(energy, max_energy)
	if active:
		energy_changed.emit(energy, max_energy)

	var target_ts: float = 1.0
	if blend > 0.001:
		var cfg: Dictionary = MODE_CONFIG.get(active_mode, MODE_CONFIG["sharpshooter"])
		target_ts = lerpf(1.0, float(cfg.get("time_scale", 0.35)), blend)
	if not is_equal_approx(target_ts, _last_ts_applied):
		_last_ts_applied = target_ts
		if manage_engine_time:
			Engine.time_scale = target_ts
		if AudioDirector != null and AudioDirector.has_method("set_time_scale_fx"):
			AudioDirector.call("set_time_scale_fx", target_ts)


func current_config() -> Dictionary:
	return MODE_CONFIG.get(active_mode, MODE_CONFIG["sharpshooter"]) as Dictionary


func mode_label() -> String:
	return String(current_config().get("label", "Fokus"))


func tint_color() -> Color:
	return current_config().get("color", Color(0.24, 0.78, 0.98)) as Color


func fov_offset() -> float:
	return float(current_config().get("fov_delta", -5.0)) * blend


func damage_multiplier(is_melee: bool) -> float:
	if blend <= 0.02:
		return 1.0
	var key: String = "dmg_melee" if is_melee else "dmg_firearm"
	return lerpf(1.0, float(current_config().get(key, 1.0)), blend)


func incoming_damage_multiplier() -> float:
	if blend <= 0.02:
		return 1.0
	return lerpf(1.0, float(current_config().get("dmg_taken", 1.0)), blend)


func driving_steer_multiplier() -> float:
	if blend <= 0.02:
		return 1.0
	return lerpf(1.0, float(current_config().get("steer_mult", 1.0)), blend)
