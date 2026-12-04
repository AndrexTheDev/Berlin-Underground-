class_name AnimProcedural
extends RefCounted
## Prozedurale Laufanimation fuer das 13-Knochen-Skelett aus
## `humanoid_actor.gd`.
##
## Warum es das ueberhaupt braucht: die CC0-Clips (Quaternius UAL1/UAL2) liegen
## **nicht im Repo** — das THIN-REPO-Protokoll verbietet die Binaerdateien, und
## in der Build-Sandbox gibt es keinen Netzzugang zu den Quell-CDN. Bis
## `tools/fetch_animations.py` gelaufen ist, wuerden die Figuren sonst als
## starre Gliederpuppen durch Berlin schieben.
##
## Hier wird **keine** Animation nachgebaut, sondern die *Bewegung* erzeugt:
## Rueckgrat-Neigung, Arme und Beine im Gegentakt, Becken-Heben. Zwei Figuren
## mit unterschiedlicher Phase laufen dadurch nicht im Gleichschritt — das ist
## bei gekauften Clips der teurere Teil (eigene Clip-Varianten pro NPC), hier
## kostet es nur eine Zahl.
##
## Sobald echte Clips vorhanden sind, wird dieser Pfad abgeschaltet
## (`HumanoidActor.use_skeletal_animation`), ohne dass die Zustandsmaschine
## etwas davon merkt: beide erzeugen dieselbe Ruhepose + Bewegung.

## Schwingungsfrequenz je Zustand (Schritte pro Sekunde).
const FREQ := {
	"idle": 0.0,
	"walk": 1.85,
	"run": 2.65,
	"sprint": 3.20,
	"crouch_walk": 1.30,
	"swim": 0.90,
	"work": 1.10,
	"hit": 0.0,
	"death": 0.0,
}

## Wie weit die Gliedmassen ausschlagen (Radiant). Laeuft ueber `amplitude`,
## damit ein Zustand wie "Kriechen" kleiner ausschlaegt als Sprint.
const AMPLITUDE := {
	"walk": 0.34,
	"run": 0.52,
	"sprint": 0.72,
	"crouch_walk": 0.26,
	"swim": 0.30,
	"work": 0.22,
}

## Neigung des Rueckgrats nach vorn (Radiant), je Zustand.
const LEAN := {
	"idle": 0.02,
	"walk": 0.06,
	"run": 0.14,
	"sprint": 0.24,
	"crouch_idle": 0.30,
	"crouch_walk": 0.34,
	"swim": 0.55,
	"work": 0.42,
}


## Aufsteh-Posen: `get_up` ist prozedural sonst nur ein stillstehendes Idle, weil
## die Rolle in `AMPLITUDE` fehlt. Die Figur kniet am Anfang (t = 0) und richtet
## sich bis t = 1 auf — Hocke, Rueckgrat nach vorn, Arme abgestuetzt.
## Wird von `HumanoidActor` ueber `_getup_t` gemischt.
static func get_up_pose(t: float) -> Dictionary:
	var k: float = clampf(t, 0.0, 1.0)
	# Weich auslaufende Kurve: haengt am Anfang laenger in der Hocke.
	var e: float = 1.0 - pow(1.0 - k, 2.2)
	var beuge: float = (1.0 - e) * 1.35
	var out: Dictionary = {}
	out[&"pelvis"] = Vector3(0.0, 0.0, 0.0)
	out[&"spine"] = Vector3(beuge * 0.45, 0.0, 0.0)
	out[&"chest"] = Vector3(beuge * 0.25, 0.0, 0.0)
	out[&"thigh_l"] = Vector3(-beuge * 0.85, 0.0, 0.0)
	out[&"thigh_r"] = Vector3(-beuge * 0.85, 0.0, 0.0)
	out[&"shin_l"] = Vector3(beuge * 1.25, 0.0, 0.0)
	out[&"shin_r"] = Vector3(beuge * 1.25, 0.0, 0.0)
	# Arme stuetzen zuerst am Boden ab und schwingen dann nach vorn.
	out[&"upperarm_l"] = Vector3(-beuge * 0.7, 0.0, -0.06 - beuge * 0.1)
	out[&"upperarm_r"] = Vector3(-beuge * 0.7, 0.0, 0.06 + beuge * 0.1)
	out[&"forearm_l"] = Vector3(-0.10 - beuge * 0.5, 0.0, 0.0)
	out[&"forearm_r"] = Vector3(-0.10 - beuge * 0.5, 0.0, 0.0)
	return out


## Winkel fuer eine Rolle zu einem Zeitpunkt.
## `phase` in Radiant (laeuft mit der Zeit, pro Figur versetzt).
## Rueckgabe: {bone_name: Vector3}, additive Drehung auf die Ruhepose.
static func pose(role: String, phase: float, speed_ratio: float = 1.0) -> Dictionary:
	var freq: float = float(FREQ.get(role, 1.6))
	var amp: float = float(AMPLITUDE.get(role, 0.30)) * clampf(speed_ratio, 0.0, 1.6)
	var lean: float = float(LEAN.get(role, 0.05))
	var out: Dictionary = {}

	# Rueckgrat beugt sich nach vorn; Arme und Beine gegenphasig.
	out[&"spine"] = Vector3(lean * 0.5, 0.0, 0.0)
	out[&"chest"] = Vector3(lean * 0.5, sin(phase * 0.5) * 0.03, 0.0)

	if freq <= 0.0 or amp <= 0.0:
		# Stehen: nur Atmen (Brust hebt sich leicht). Ohne das wirken die
		# Figuren auf Standbildern wie eingefroren.
		out[&"chest"] = Vector3(lean * 0.5 + sin(phase * 0.45) * 0.012, 0.0, 0.0)
		out[&"upperarm_l"] = Vector3(0.0, 0.0, -0.06)
		out[&"upperarm_r"] = Vector3(0.0, 0.0, 0.06)
		return out

	var swing: float = sin(phase)
	var gegen: float = sin(phase + PI)
	# Beine: Hueftgelenk vor/zurueck, Knie beugt nur beim Zuruecknehmen.
	out[&"thigh_l"] = Vector3(swing * amp, 0.0, 0.0)
	out[&"thigh_r"] = Vector3(gegen * amp, 0.0, 0.0)
	out[&"shin_l"] = Vector3(maxf(-swing, 0.0) * amp * 1.35, 0.0, 0.0)
	out[&"shin_r"] = Vector3(maxf(-gegen, 0.0) * amp * 1.35, 0.0, 0.0)
	# Arme im Gegentakt zu den Beinen (linker Arm mit rechtem Bein).
	out[&"upperarm_l"] = Vector3(gegen * amp * 0.8, 0.0, -0.06)
	out[&"upperarm_r"] = Vector3(swing * amp * 0.8, 0.0, 0.06)
	out[&"forearm_l"] = Vector3(-absf(gegen) * amp * 0.5 - 0.10, 0.0, 0.0)
	out[&"forearm_r"] = Vector3(-absf(swing) * amp * 0.5 - 0.10, 0.0, 0.0)
	# Becken hebt und senkt sich doppelt so schnell wie ein Schritt.
	out[&"pelvis"] = Vector3(0.0, 0.0, absf(sin(phase)) * 0.02 * amp / 0.34)
	return out


## Wie viel Phase pro Sekunde vergeht — die Schrittfrequenz skaliert mit dem
## Tempo, sonst "rollt" die Figur bei hoher Geschwindigkeit.
static func phase_step(role: String, delta: float, speed_ratio: float = 1.0) -> float:
	var freq: float = float(FREQ.get(role, 1.6))
	return TAU * freq * delta * clampf(0.6 + speed_ratio * 0.4, 0.4, 1.5)


## Blendet zwischen zwei Zustaenden: 0 = ganz `a`, 1 = ganz `b`. Fuer den
## Uebergang Walk -> Jog (das, was sonst ein BlendSpace2D macht).
static func blend(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var k: float = clampf(t, 0.0, 1.0)
	var out: Dictionary = {}
	for key: Variant in a.keys():
		var va: Vector3 = a[key]
		var vb: Vector3 = b.get(key, Vector3.ZERO)
		out[key] = va.lerp(vb, k)
	for key: Variant in b.keys():
		if not out.has(key):
			out[key] = (b[key] as Vector3) * k
	return out
