class_name PoliceK9Unit
extends CharacterBody3D
## Taktischer Polizei-Spuerhund (ab Fahndungsstufe 3). Kann im Gefecht per
## Schuss- oder Nahkampftreffer ausgeschaltet werden.

var hp: float = 75.0
var dead: bool = false
var bite_cd: float = 0.0
var bark_cd: float = 1.5


func apply_hit(hit: Dictionary) -> void:
	if dead:
		return
	var dmg: float = float(hit.get("damage", 15.0))
	hp -= dmg
	var ad: Node = get_node_or_null("/root/AudioDirector")
	if ad != null and ad.has_method("play_at"):
		ad.call("play_at", &"dog_bark", global_position, 0.72, 1.35)
	if hp <= 0.0:
		dead = true
		collision_layer = 0
		collision_mask = 0
		rotation.z = 1.45
		set_meta(&"dead", true)
		var timer: SceneTreeTimer = get_tree().create_timer(3.0)
		var wr: WeakRef = weakref(self)
		timer.timeout.connect(func() -> void:
			var obj: Object = wr.get_ref()
			if obj is Node and is_instance_valid(obj):
				(obj as Node).queue_free())
