class_name BodyStatusSystem
extends RefCounted
## Koerperzustand: Ausdauer, spuerbare Bein-/Arm-/Torso-Verletzungen, Blutung,
## Kälte-/Wetterdruck sowie Drogenrausch (Stimulans, Beruhigung, Alkohol/Party)
## inkl. spielbarem Comedown/Kater.

const DATA_PATH := "res://data/substances.json"

var substances_catalog: Dictionary = {}

var stamina: float = 100.0
var max_stamina: float = 100.0
var leg_injury: float = 0.0      ## 0..1 -> Humpeln & leichtes Tempo-Minus
var arm_injury: float = 0.0      ## 0..1 -> leichtes Streu-/Schwankungs-Minus
var bleeding: float = 0.0        ## 0..1 -> moderater HP-Tick (nie One-Shot)
var cold_exposure: float = 0.0   ## 0..1 -> Ausdauer-Regen bei schlechtem Wetter

var stim_level: float = 0.0      ## 0..1: Tempo, Ausdauer, Aggression (Koka / Pep)
var calm_level: float = 0.0      ## 0..1: Schmerzdaempfung, Ruhigere Hand
var alc_level: float = 0.0       ## 0..1: Mut/Schmerzdaempfung vs. Sicht/Aim
var tobacco_level: float = 0.0   ## 0..1: Nikotin-Fokus & leichte Beruhigung
var weed_level: float = 0.0      ## 0..1: Cannabis-Gelassenheit & gruengoldene Sicht
var ecstasy_level: float = 0.0   ## 0..1: MDMA/Party-Neon-Energie & Ausdauer
var hangover: float = 0.0        ## 0..1: sanfter Kater nach starkem Rausch
var _peak_intox: float = 0.0


func _init() -> void:
	load_catalog()
	reset()


func load_catalog(path: String = DATA_PATH) -> bool:
	substances_catalog.clear()
	if not FileAccess.file_exists(path):
		return false
	var text: String = FileAccess.get_file_as_string(path)
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return false
	var root: Dictionary = json.data as Dictionary
	for raw_s: Variant in root.get("substances", []):
		if not (raw_s is Dictionary):
			continue
		var s: Dictionary = (raw_s as Dictionary).duplicate(true)
		var sid: String = String(s.get("id", ""))
		if not sid.is_empty():
			substances_catalog[sid] = s
	return not substances_catalog.is_empty()


func reset() -> void:
	stamina = 100.0
	max_stamina = 100.0
	leg_injury = 0.0
	arm_injury = 0.0
	bleeding = 0.0
	cold_exposure = 0.0
	stim_level = 0.0
	calm_level = 0.0
	alc_level = 0.0
	tobacco_level = 0.0
	weed_level = 0.0
	ecstasy_level = 0.0
	hangover = 0.0
	_peak_intox = 0.0


func substance_def(sub_id: String) -> Dictionary:
	return substances_catalog.get(sub_id, {})


func apply_hit_zone(zone: String, damage: float, armor_ratio: float = 0.0) -> void:
	var eff: float = maxf(damage * (1.0 - clampf(armor_ratio, 0.0, 0.35)), 0.0)
	match zone:
		"leg":
			leg_injury = clampf(leg_injury + eff / 95.0, 0.0, 1.0)
		"arm":
			arm_injury = clampf(arm_injury + eff / 90.0, 0.0, 1.0)
		"head":
			arm_injury = clampf(arm_injury + eff / 130.0, 0.0, 1.0)
			bleeding = clampf(bleeding + eff / 120.0, 0.0, 0.85)
		_:
			bleeding = clampf(bleeding + eff / 160.0, 0.0, 0.75)


func use_substance(sub_id: String) -> Dictionary:
	var def: Dictionary = substances_catalog.get(sub_id, {})
	if def.is_empty():
		return {"ok": false, "heal": 0.0}
	var cat: String = String(def.get("category", "medical"))
	var heal: float = float(def.get("heal_hp", 0.0))
	if bool(def.get("stop_bleeding", false)):
		bleeding = 0.0
	leg_injury = maxf(0.0, leg_injury - float(def.get("cure_limp", 0.0)))
	arm_injury = maxf(0.0, arm_injury - float(def.get("cure_arm", 0.0)))
	stamina = clampf(stamina + float(def.get("stamina_restore", 0.0)), 0.0, max_stamina)
	hangover = maxf(0.0, hangover - float(def.get("reduce_comedown", 0.0)))
	var peak: Dictionary = def.get("peak_effects", {})
	var pain_sup: float = float(peak.get("pain_suppression", 0.0))
	match cat:
		"tobacco":
			tobacco_level = clampf(tobacco_level + 0.55, 0.0, 1.0)
			calm_level = clampf(calm_level + maxf(pain_sup, 0.18), 0.0, 1.0)
		"cannabis":
			weed_level = clampf(weed_level + 0.72, 0.0, 1.0)
			calm_level = clampf(calm_level + maxf(pain_sup, 0.35), 0.0, 1.0)
		"stimulant":
			var st_add: float = 0.85 if sub_id == "cocaine_line" else 0.70
			stim_level = clampf(stim_level + st_add, 0.0, 1.0)
			calm_level = clampf(calm_level + pain_sup * 0.35, 0.0, 1.0)
		"downer":
			calm_level = clampf(calm_level + maxf(pain_sup, 0.65), 0.0, 1.0)
		"ecstasy":
			ecstasy_level = clampf(ecstasy_level + 0.78, 0.0, 1.0)
			stim_level = clampf(stim_level + 0.25, 0.0, 1.0)
			calm_level = clampf(calm_level + pain_sup * 0.35, 0.0, 1.0)
		"alcohol_party":
			var chroma: float = float(peak.get("shader_chroma", 0.35))
			alc_level = clampf(alc_level + maxf(chroma * 0.85, 0.28), 0.0, 1.0)
			if float(peak.get("speed_mult", 1.0)) > 1.02:
				stim_level = clampf(stim_level + 0.30, 0.0, 1.0)
			calm_level = clampf(calm_level + pain_sup * 0.4, 0.0, 1.0)
	_peak_intox = maxf(_peak_intox, maxf(stim_level, maxf(alc_level, maxf(ecstasy_level, maxf(weed_level * 0.65, calm_level)))))
	return {
		"ok": true,
		"id": sub_id,
		"category": cat,
		"heal": heal,
		"name": String(def.get("name", sub_id)),
		"anim": String(def.get("anim", "")),
		"sound": String(def.get("sound", "")),
		"inhale_sound": String(def.get("inhale_sound", "")),
		"cough_chance": float(def.get("cough_chance", 0.0)),
		"smoke_puff": bool(def.get("smoke_puff", false)),
	}


func rest_in_safehouse() -> void:
	stamina = max_stamina
	leg_injury = 0.0
	arm_injury = 0.0
	bleeding = 0.0
	cold_exposure = 0.0
	hangover = 0.0
	stim_level = 0.0
	calm_level = 0.0
	alc_level = 0.0
	tobacco_level = 0.0
	weed_level = 0.0
	ecstasy_level = 0.0
	_peak_intox = 0.0


func tick(delta: float, is_sprinting: bool, weather_cold: float,
		weather_resist: float) -> Dictionary:
	if is_sprinting:
		var drain: float = 16.0 * (1.0 - 0.38 * maxf(stim_level, ecstasy_level))
		stamina = maxf(0.0, stamina - drain * delta)
	else:
		var cold_pen: float = clampf(weather_cold * (1.0 - weather_resist), 0.0, 0.8)
		cold_exposure = lerpf(cold_exposure, cold_pen, minf(delta * 0.4, 1.0))
		var regen: float = (13.0 + 7.5 * maxf(stim_level, ecstasy_level * 0.8)) * (1.0 - 0.35 * cold_exposure)
		regen *= (1.0 - 0.25 * hangover)
		stamina = minf(max_stamina, stamina + regen * delta)

	# Langsame Selbstheilung kleiner Wunden (kein Frust-Permanent-Debuff)
	leg_injury = maxf(0.0, leg_injury - 0.008 * delta)
	arm_injury = maxf(0.0, arm_injury - 0.008 * delta)
	bleeding = maxf(0.0, bleeding - 0.015 * delta)

	# Rausch klingt natuerlich ab und geht bei hohem Peak kurz in Kater ueber
	var prev_intox: float = maxf(stim_level, maxf(alc_level, ecstasy_level))
	stim_level = maxf(0.0, stim_level - 0.012 * delta)
	calm_level = maxf(0.0, calm_level - 0.014 * delta)
	alc_level = maxf(0.0, alc_level - 0.010 * delta)
	tobacco_level = maxf(0.0, tobacco_level - 0.022 * delta)
	weed_level = maxf(0.0, weed_level - 0.009 * delta)
	ecstasy_level = maxf(0.0, ecstasy_level - 0.011 * delta)
	var cur_intox: float = maxf(stim_level, maxf(alc_level, ecstasy_level))
	if prev_intox >= 0.45 and cur_intox < 0.45 and _peak_intox >= 0.60:
		hangover = clampf(hangover + 0.35 * _peak_intox, 0.0, 0.65)
		_peak_intox = 0.0
	hangover = maxf(0.0, hangover - 0.009 * delta)

	var bleed_hp_loss: float = bleeding * 1.4 * delta * (1.0 - 0.35 * calm_level)
	return {"bleed_hp_loss": bleed_hp_loss}


func speed_multiplier() -> float:
	var pain_suppression: float = clampf(stim_level * 0.75 + calm_level * 0.55 + ecstasy_level * 0.45, 0.0, 0.85)
	var leg_pen: float = leg_injury * 0.28 * (1.0 - pain_suppression)
	var mult: float = 1.0 - leg_pen + stim_level * 0.20 + ecstasy_level * 0.08 - weed_level * 0.06 - hangover * 0.08
	return clampf(mult, 0.72, 1.24)


func melee_damage_multiplier() -> float:
	return clampf(1.0 + stim_level * 0.32 + ecstasy_level * 0.15 + alc_level * 0.14 - arm_injury * 0.18 - hangover * 0.10, 0.75, 1.48)


func aim_spread_rad() -> float:
	var base: float = arm_injury * 0.045 + alc_level * 0.038 + stim_level * 0.012 + ecstasy_level * 0.014 + hangover * 0.015
	return maxf(0.0, base - calm_level * 0.025 - tobacco_level * 0.008 - weed_level * 0.010)


func damage_taken_multiplier() -> float:
	return clampf(1.0 - calm_level * 0.22 - alc_level * 0.12 - ecstasy_level * 0.12, 0.70, 1.0)


func is_exhausted() -> bool:
	return stamina < 8.0


func to_dict() -> Dictionary:
	return {
		"stamina": stamina,
		"leg_injury": leg_injury,
		"arm_injury": arm_injury,
		"bleeding": bleeding,
		"stim_level": stim_level,
		"calm_level": calm_level,
		"alc_level": alc_level,
		"tobacco_level": tobacco_level,
		"weed_level": weed_level,
		"ecstasy_level": ecstasy_level,
		"hangover": hangover,
	}


func from_dict(raw: Variant) -> void:
	reset()
	if not (raw is Dictionary):
		return
	var d: Dictionary = raw as Dictionary
	stamina = clampf(float(d.get("stamina", 100.0)), 0.0, max_stamina)
	leg_injury = clampf(float(d.get("leg_injury", 0.0)), 0.0, 1.0)
	arm_injury = clampf(float(d.get("arm_injury", 0.0)), 0.0, 1.0)
	bleeding = clampf(float(d.get("bleeding", 0.0)), 0.0, 1.0)
	stim_level = clampf(float(d.get("stim_level", 0.0)), 0.0, 1.0)
	calm_level = clampf(float(d.get("calm_level", 0.0)), 0.0, 1.0)
	alc_level = clampf(float(d.get("alc_level", 0.0)), 0.0, 1.0)
	tobacco_level = clampf(float(d.get("tobacco_level", 0.0)), 0.0, 1.0)
	weed_level = clampf(float(d.get("weed_level", 0.0)), 0.0, 1.0)
	ecstasy_level = clampf(float(d.get("ecstasy_level", 0.0)), 0.0, 1.0)
	hangover = clampf(float(d.get("hangover", 0.0)), 0.0, 1.0)
