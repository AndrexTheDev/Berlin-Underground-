class_name WeaponStats
extends RefCounted
## Rechnet aus einer Basiswaffe + montierten Aufsaetzen die Endwerte.
##
## Bewusst eine reine Rechenklasse ohne Nodes: so ist sie headless testbar und
## `GameState` kann sie benutzen, ohne die Szene zu kennen. Die Aufsatzdaten
## kommen aus `data/weapons.json` (eine Quelle, siehe `WeaponDatabase`).
##
## Warum das ueberhaupt noetig ist: vorher standen die Waffenwerte direkt in
## `GameState.WEAPONS`, und ein Aufsatz haette sie an Ort und Stelle
## veraendert — nach dem Abnehmen waere der Originalwert weg gewesen. Hier
## wird die Basis nie angefasst, sondern bei jeder Abfrage neu gerechnet.

## Felder, die ein Aufsatz veraendern darf. Alles andere wird ignoriert, damit
## ein Tippfehler in einer JSON-Datei keine stillen Effekte hat.
const MOD_KEYS := [
	"damage", "recoil", "spread_deg", "handling", "cooldown",
	"ammo_bonus", "ads_fov_scale", "noise_radius",
]

## Grenzen, in die das Ergebnis geklemmt wird. Ein Stapel Aufsaetze darf keine
## Waffe mit 0 Schaden oder negativer Streuung erzeugen.
const MIN_DAMAGE := 1.0
const MIN_COOLDOWN := 0.05
const MIN_NOISE := 0.0


## Basiswerte einer Waffe inkl. Defaults fuer Felder, die nicht jede hat.
static func base_of(weapon: Dictionary) -> Dictionary:
	# Bevorzugt den gespeicherten Basis-Schnappschuss: `GameState.update_weapon()`
	# legt ihn beim ersten Aufsatz an. Ohne ihn liest `base_of()` die schon
	# veraenderten Werte, und zweimal Anwenden wuerde zweimal abziehen.
	var snap: Variant = weapon.get("base_snapshot", null)
	var src: Dictionary = weapon
	if snap is Dictionary and not (snap as Dictionary).is_empty():
		src = snap
	weapon = src
	return {
		"damage": float(weapon.get("damage", 10.0)),
		"cooldown": float(weapon.get("cooldown", 0.4)),
		"recoil": float(weapon.get("recoil", 1.0)),
		"spread_deg": float(weapon.get("spread_deg", 0.0)),
		"handling": float(weapon.get("handling", 1.0)),
		# Was der Schuss an Laerm macht: Radius in Metern, in dem die Polizei
		# ihn hoert. Ein Schalldaempfer setzt das auf 0.
		# ACHTUNG: `weapon.get("noise_radius", 60.0)` ist hier falsch, weil
		# `weapon` die LIVE-Waffe aus `GameState.WEAPONS` ist. Sobald die
		# Werkbank einmal `noise_radius` hineingeschrieben hat (auch beim
		# Laden eines Spielstands mit Daempfer), liefert `get()` diesen Wert
		# und der Aufsatz ist dauerhaft drin. Gemessen: die Pistole war ab
		# Spielstart lautlos (0.0), die Fahndung stieg bei keinem Schuss mehr.
		# Laerm ist deshalb ein Code-Wert in `GameState.DEFAULT_NOISE_RADIUS`.
		"noise_radius": float(weapon.get("base_noise_radius",
			GameState.DEFAULT_NOISE_RADIUS)),
		"ads_fov_scale": float(weapon.get("ads_fov_scale", 1.0)),
		"ammo_capacity": int(weapon.get("ammo_capacity", 1)),
	}


## Wendet alle Aufsaetze an. `attachments` ist die Liste der *Daten* (Dictionary
## aus `data/weapons.json`), nicht der montierten Meshes.
## Rueckgabe ist ein neues Dictionary — der Aufrufer kann es frei speichern.
static func apply(weapon: Dictionary, attachments: Array) -> Dictionary:
	var out: Dictionary = base_of(weapon)
	var capacity_factor: float = 1.0
	for entry: Variant in attachments:
		if not (entry is Dictionary):
			continue
		var mods: Variant = (entry as Dictionary).get("mods", {})
		if not (mods is Dictionary):
			continue
		for key: Variant in (mods as Dictionary).keys():
			var field: String = String(key)
			# Unbekannte Felder still ignorieren waere schlimmer als laut:
			# hier wird bewusst nur gelesen, was `MOD_KEYS` kennt. Ein Test
			# prueft, dass jede Aufsatz-Datei nur diese Felder benutzt.
			if not (field in MOD_KEYS):
				continue
			var value: float = float((mods as Dictionary)[key])
			if field == "ammo_bonus":
				capacity_factor += value
			elif field == "damage":
				out["damage"] = float(out["damage"]) + value
			elif field == "cooldown":
				out["cooldown"] = float(out["cooldown"]) + value
			elif field == "spread_deg":
				out["spread_deg"] = float(out["spread_deg"]) + value
			elif field == "recoil":
				out["recoil"] = float(out["recoil"]) * (1.0 + value)
			elif field == "handling":
				out["handling"] = float(out["handling"]) * (1.0 + value)
			elif field == "ads_fov_scale":
				out["ads_fov_scale"] = float(out["ads_fov_scale"]) * value
			elif field == "noise_radius":
				out["noise_radius"] = value
	out["ammo_capacity"] = int(round(float(out["ammo_capacity"]) * capacity_factor))
	# Klemmen: ein Aufsatz darf die Waffe nicht unbrauchbar machen.
	out["damage"] = maxf(float(out["damage"]), MIN_DAMAGE)
	out["cooldown"] = maxf(float(out["cooldown"]), MIN_COOLDOWN)
	out["noise_radius"] = maxf(float(out["noise_radius"]), MIN_NOISE)
	out["spread_deg"] = maxf(float(out["spread_deg"]), 0.0)
	out["recoil"] = maxf(float(out["recoil"]), 0.05)
	out["handling"] = maxf(float(out["handling"]), 0.05)
	out["ads_fov_scale"] = clampf(float(out["ads_fov_scale"]), 0.2, 2.0)
	out["ammo_capacity"] = maxi(int(out["ammo_capacity"]), 1)
	return out


## Wie sehr ein Aufsatz die Waffe veraendert — fuer die Werkbank-Anzeige
## ("+Schaden / -Rueckstoss"). Rueckgabe je Feld ein Delta, nur gesetzte Felder.
static func describe_mods(entry: Dictionary) -> Dictionary:
	var mods: Variant = entry.get("mods", {})
	if not (mods is Dictionary):
		return {}
	return (mods as Dictionary).duplicate()


## Nur zur Anzeige: eine Waffe aus Basis + Aufsaetzen als einzeilige Bilanz.
static func summary(weapon: Dictionary, attachments: Array) -> String:
	var s: Dictionary = apply(weapon, attachments)
	return "%s: %.0f Schaden, %.2f s, Rueckstoss %.2f, Laerm %.0f m" % [
		String(weapon.get("name", weapon.get("id", "?"))),
		float(s["damage"]), float(s["cooldown"]),
		float(s["recoil"]), float(s["noise_radius"]),
	]
