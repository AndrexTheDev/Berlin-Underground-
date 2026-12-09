class_name HeatTracker
extends RefCounted
## Kiez-Fahndungs- & Zeugen-Gedaechtnis: verbindet Kleidungssignatur,
## Tatort-Bezirk, Verhuellung, Fahrzeugwechsel und Safehouse-Abtauchen.

const BASE_DECAY_PER_SEC: float = 1.65
const SAFEHOUSE_DECAY_PER_SEC: float = 14.0

var heat_points: float = 0.0                ## 0..100
var wanted_outfit_sig: String = ""
var last_crime_district: String = ""
var last_vehicle_plate: String = ""
var is_spotted: bool = false
var witness_delay_timer: float = 0.0


func reset() -> void:
	heat_points = 0.0
	wanted_outfit_sig = ""
	last_crime_district = ""
	last_vehicle_plate = ""
	is_spotted = false
	witness_delay_timer = 0.0


func stars_for_heat(points: float = -1.0) -> int:
	var h: float = heat_points if points < 0.0 else points
	if h >= 85.0:
		return 5
	if h >= 62.0:
		return 4
	if h >= 42.0:
		return 3
	if h >= 22.0:
		return 2
	if h >= 7.0:
		return 1
	return 0


func report_crime(severity: float, district: String, outfit_sig: String,
		masked: bool, vehicle_plate: String = "") -> int:
	var gain: float = clampf(severity, 1.0, 45.0)
	if masked:
		gain *= 0.65
	heat_points = clampf(heat_points + gain, 0.0, 100.0)
	wanted_outfit_sig = outfit_sig
	last_crime_district = district
	if not vehicle_plate.is_empty():
		last_vehicle_plate = vehicle_plate
	is_spotted = true
	witness_delay_timer = 1.8 if masked else 0.4
	return stars_for_heat()


func notify_outfit_changed(new_sig: String, out_of_sight: bool,
		concealment: float = 0.0) -> bool:
	if wanted_outfit_sig.is_empty() or new_sig == wanted_outfit_sig:
		return false
	if not out_of_sight:
		return false
	var drop: float = 18.0 + 18.0 * clampf(concealment, 0.0, 0.85)
	heat_points = maxf(0.0, heat_points - drop)
	wanted_outfit_sig = new_sig
	return true


func notify_vehicle_swapped(new_plate: String, out_of_sight: bool) -> bool:
	if last_vehicle_plate.is_empty() or new_plate == last_vehicle_plate:
		return false
	if not out_of_sight:
		return false
	last_vehicle_plate = new_plate
	heat_points = maxf(0.0, heat_points - 14.0)
	return true


func cool_down_in_safehouse(concealment: float = 0.0) -> void:
	heat_points = 0.0
	is_spotted = false
	wanted_outfit_sig = ""
	last_vehicle_plate = ""
	if concealment > 0.0:
		pass


func tick(delta: float, spotted_now: bool, current_district: String,
		outfit_sig: String, concealment: float, inside_safehouse: bool,
		wanted_level_override: int = -1) -> int:
	if wanted_level_override > 0 and stars_for_heat() < wanted_level_override:
		heat_points = maxf(heat_points, float(wanted_level_override) * 16.0)
	is_spotted = spotted_now
	witness_delay_timer = maxf(0.0, witness_delay_timer - delta)
	if spotted_now:
		return stars_for_heat()
	var mult: float = 1.0 + clampf(concealment, 0.0, 0.85)
	if not last_crime_district.is_empty() and current_district != last_crime_district:
		mult += 0.65
	if not wanted_outfit_sig.is_empty() and outfit_sig != wanted_outfit_sig:
		mult += 0.55
	var rate: float = SAFEHOUSE_DECAY_PER_SEC if inside_safehouse else BASE_DECAY_PER_SEC
	heat_points = maxf(0.0, heat_points - rate * mult * delta)
	if heat_points <= 0.1:
		heat_points = 0.0
		wanted_outfit_sig = ""
		last_crime_district = ""
		last_vehicle_plate = ""
	return stars_for_heat()


func to_dict() -> Dictionary:
	return {
		"heat_points": heat_points,
		"wanted_outfit_sig": wanted_outfit_sig,
		"last_crime_district": last_crime_district,
		"last_vehicle_plate": last_vehicle_plate,
	}


func from_dict(raw: Variant) -> void:
	reset()
	if not (raw is Dictionary):
		return
	var d: Dictionary = raw as Dictionary
	heat_points = clampf(float(d.get("heat_points", 0.0)), 0.0, 100.0)
	wanted_outfit_sig = String(d.get("wanted_outfit_sig", ""))
	last_crime_district = String(d.get("last_crime_district", ""))
	last_vehicle_plate = String(d.get("last_vehicle_plate", ""))
