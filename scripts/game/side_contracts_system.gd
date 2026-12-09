class_name SideContractsSystem
extends RefCounted
## Ab-18 Berliner Untergrund-Nebenauftraege ("Kiez-Deals & Auftragsjobs"):
## Drogenkurier, Schutzgeld/Pruegel-Exempel, Geisel-Standoff, Hehler-Beute
## und Waffen-Raubzuege — speicherbar & direkt im Kiez-Menue [K] annehmbar.

const CONTRACTS: Array[Dictionary] = [
	{
		"id": "sc_koka_drop",
		"title": "Weißes Gold am Kotti",
		"briefing": "Besorg oder probier Koks/Pep und knacke nebenbei zwei Gegner mit Fäusten.",
		"kind": "substance_or_brawl",
		"target": 2,
		"reward_clean": 450,
		"reward_dirty": 300,
		"faction": "arab_clan",
	},
	{
		"id": "sc_schutzgeld_pruegel",
		"title": "Schutzgeld-Exempel",
		"briefing": "Prügle drei Straßen-Gegner oder Wachen nieder (Nahkampf/Clinch).",
		"kind": "melee_ko",
		"target": 3,
		"reward_clean": 520,
		"reward_dirty": 400,
		"faction": "arab_clan",
	},
	{
		"id": "sc_geisel_druck",
		"title": "Nervenkrieg mit den Bullen",
		"briefing": "Nimm eine Geisel als Schutzschild ([O]) und bring sie anschließend heil weg oder durch.",
		"kind": "hostage",
		"target": 1,
		"reward_clean": 680,
		"reward_dirty": 500,
		"faction": "linksautonome",
	},
	{
		"id": "sc_rausch_kurier",
		"title": "Nachtschicht im Nebel",
		"briefing": "Zünd einen Joint an, zieh eine Kippe und bleib auf MDMA oder Schnaps im Spiel.",
		"kind": "consume_any",
		"target": 2,
		"reward_clean": 380,
		"reward_dirty": 220,
		"faction": "linksautonome",
	},
	{
		"id": "sc_verstecke_pluendern",
		"title": "Keller-Razzia",
		"briefing": "Knack zwei Kisten oder Verstecke im Kiez und schaff Heißware weg.",
		"kind": "loot_container",
		"target": 2,
		"reward_clean": 490,
		"reward_dirty": 350,
		"faction": "neo_nazis",
	},
	{
		"id": "sc_waffen_raub",
		"title": "Blei für die Straße",
		"briefing": "Schalt vier bewaffnete Ziele aus — ob mit Pistole, Flasche oder Machete.",
		"kind": "kill",
		"target": 4,
		"reward_clean": 750,
		"reward_dirty": 550,
		"faction": "neo_nazis",
	},
]

var active_id: String = ""
var progress: int = 0
var completed_ids: Dictionary = {}


func reset() -> void:
	active_id = ""
	progress = 0
	completed_ids.clear()


func all_contracts() -> Array[Dictionary]:
	return CONTRACTS.duplicate(true)


func contract_def(cid: String) -> Dictionary:
	for c: Dictionary in CONTRACTS:
		if String(c.get("id", "")) == cid:
			return c
	return {}


func start_contract(cid: String) -> bool:
	var c: Dictionary = contract_def(cid)
	if c.is_empty():
		return false
	active_id = cid
	progress = 0
	return true


func record_event(kind: String, amount: int = 1) -> Dictionary:
	if active_id.is_empty() or amount <= 0:
		return {"completed": false}
	var c: Dictionary = contract_def(active_id)
	if c.is_empty():
		return {"completed": false}
	var c_kind: String = String(c.get("kind", ""))
	var matches: bool = c_kind == kind or (c_kind == "substance_or_brawl" and kind in ["consume_any", "melee_ko"])
	if not matches:
		return {"completed": false}
	progress += amount
	var target: int = int(c.get("target", 1))
	if progress < target:
		return {"completed": false, "progress": progress, "target": target}
	var finished_id: String = active_id
	completed_ids[finished_id] = int(completed_ids.get(finished_id, 0)) + 1
	active_id = ""
	progress = 0
	return {
		"completed": true,
		"id": finished_id,
		"title": String(c.get("title", finished_id)),
		"reward_clean": int(c.get("reward_clean", 400)),
		"reward_dirty": int(c.get("reward_dirty", 200)),
		"faction": String(c.get("faction", "")),
	}


func to_dict() -> Dictionary:
	return {
		"active_id": active_id,
		"progress": progress,
		"completed_ids": completed_ids.duplicate(true),
	}


func from_dict(raw: Variant) -> void:
	reset()
	if not (raw is Dictionary):
		return
	var d: Dictionary = raw as Dictionary
	active_id = String(d.get("active_id", ""))
	progress = maxi(0, int(d.get("progress", 0)))
	var comp: Variant = d.get("completed_ids", {})
	if comp is Dictionary:
		for k: Variant in (comp as Dictionary).keys():
			completed_ids[String(k)] = int((comp as Dictionary)[k])
