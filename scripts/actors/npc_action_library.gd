class_name NpcActionLibrary
extends RefCounted
## Public facade for action metadata and procedural NPC poses.

const ActionData := preload("res://scripts/actors/npc_action_data.gd")
const ActionEvaluator := preload("res://scripts/actors/npc_action_evaluator.gd")
const ACTIONS: Dictionary = ActionData.ACTIONS


static func all_action_ids() -> Array[String]:
	var out: Array[String] = []
	for key: Variant in ACTIONS.keys():
		out.append(String(key))
	out.sort()
	return out


static func has_action(action_id: String) -> bool:
	return ACTIONS.has(action_id)


static func actions_in_category(category: String) -> Array[String]:
	var out: Array[String] = []
	for key: Variant in ACTIONS.keys():
		var action: Dictionary = ACTIONS[key] as Dictionary
		if String(action.get("cat", "")) == category:
			out.append(String(key))
	out.sort()
	return out


static func meta(action_id: String) -> Dictionary:
	return (ACTIONS.get(action_id, ACTIONS["idle_relaxed"]) as Dictionary).duplicate()


## Calculate the full action pose through the extracted evaluator.
static func evaluate(action_id: String, t: float, phase: float = 0.0,
		aux: float = 0.0) -> Dictionary:
	return ActionEvaluator.evaluate(action_id, t, phase, aux)
