class_name SimlishVoice
extends RefCounted
## Prozedurales Simlish-Dialog- & Sprachsynthese-System mit integrierter
## Klartext-Uebersetzung fuer Sprechblasen, Untertitel & Cutscenes.
##
## Liefert:
##   1. Rein phonetische Simlish-Saetze (`text`, fuer Audio & `is_pure_simlish()`)
##      zusammen mit klaren deutschen Uebersetzungen (`translation`), damit der
##      Spieler in Sprechblasen und Untertiteln genau versteht, was gesagt wird.
##   2. Echte prozedurale Formant-Sprachsynthese (`AudioStreamWAV`, 2-Formant-Vokal-
##      Filter + Konsonanten-Bursts + Intonationskurve je Emotion/Geschlecht).

const RATE: int = 22050

const MOODS: Array[String] = [
	"neutral", "chat", "happy", "flirt", "angry", "fear",
	"panic", "police", "shop", "drunk", "disgust", "hurt",
	"cheer", "mission", "whisper", "argument",
	"high", "hostage", "threat", "deal", "taunt", "cop_taunt",
	"driver_rage", "transit_announce",
]

## Rein kuenstliche Phonetik-Silben (keine deutschen/englischen Woerter)
const SYLLABLES_OPEN: Array[String] = [
	"sul", "dag", "flib", "noob", "chum", "veesh", "badoo", "snarg",
	"kree", "plom", "mik", "zoor", "gloop", "narf", "shoo", "yibs",
	"blorf", "kadoo", "targa", "vlarp", "zib", "quib", "poot", "snib",
	"glonk", "fwee", "brab", "morf", "kaza", "drim", "toba", "wib",
]

const SYLLABLES_EXCITED: Array[String] = [
	"zibby", "shabadoo", "fleep", "kreeza", "vloob", "badda", "nooboo",
	"snarby", "chibba", "yabbo", "klonk", "dweeble", "frizbo", "boogah",
]

const SYLLABLES_ANGRY: Array[String] = [
	"gronk", "snarg", "blarf", "krazz", "drob", "zarg", "bork", "murk",
	"frab", "skree", "trank", "glarb", "vrak", "knorf", "sparg", "brag",
]

const SYLLABLES_DRUNK: Array[String] = [
	"bloo", "hupp", "gloop", "shlub", "murb", "zwoob", "flob", "narb",
	"bloob", "plorf", "wubba", "snoob", "drub", "sloo",
]

## Sicherheitsliste haeufiger realer Woerter, die niemals in Simlish vorkommen duerfen
const REAL_WORD_GUARD: Array[String] = [
	"hallo", "hey", "was", "nicht", "hier", "bitte", "danke", "polizei", "geld",
	"auto", "stop", "stopp", "hilfe", "berlin", "club", "bier", "mission",
	"hello", "what", "please", "thank", "police", "money", "help", "run", "walk",
	"gut", "ja", "nein", "yes", "no", "ok", "okay", "ey", "mann", "frau",
]

const TRANSLATIONS_DE: Dictionary = {
	"neutral": [
		"Alles ruhig auf der Straße.",
		"Wieder eine lange Nacht in Berlin.",
		"Halt bloß die Augen offen im Kiez.",
		"Keine Ahnung, was hier gleich abgeht.",
	],
	"chat": [
		"Hast du gehört, was gestern am Kotti los war?",
		"Die Bullen fahren heute wieder Streife ohne Ende.",
		"Wenn du Geld brauchst, frag mal beim Hehler nach.",
		"Schräges Viertel — aber hier läuft immer was.",
	],
	"greet": [
		"Na, alles fit bei dir im Kiez?",
		"Hey! Halt den Kopf unten heute Nacht.",
		"Tagchen — schau bloß nach vorn in der Gasse.",
		"Willkommen im Untergrund von Berlin.",
	],
	"chill": [
		"Ganz entspannt — hier beißt doch heute kein Fisch.",
		"Kein Stress, wir halten einfach die Stellung.",
		"Lass uns erst mal eine rauchen und abwarten.",
		"Ruhig Blut, der Abend ist noch jung.",
	],
	"happy": [
		"Endlich stimmt die Kasse mal wieder!",
		"Heute läuft's richtig rund im Viertel!",
		"Geiler Abend — so kann es weitergehen!",
		"Läuft bei uns — die Straße gehört uns!",
	],
	"laugh": [
		"Haha, selten so gelacht im ganzen Kiez!",
		"Heh — schau dir den Trottel da drüben an!",
		"Hahaha, der Witz war echt unter aller Sau!",
		"Köstlich — mach das noch mal!",
	],
	"cheer": [
		"Stark durchgezogen! Respekt!",
		"Auf uns — der Coup hat gesessen!",
		"So macht man Geschäfte in Berlin!",
		"Saubere Arbeit, weiter so!",
	],
	"flirt": [
		"Kommst du später noch mit in den Club?",
		"Gefällt mir, wie abgebrüht du auftrittst.",
		"Hey Süßer — allein unterwegs heute Nacht?",
		"Sag Bescheid, wenn du Gesellschaft suchst.",
	],
	"angry": [
		"Verpiss dich sofort aus meinem Weg!",
		"Willst du aufs Maul oder was?!",
		"Noch ein Schritt und es setzt was!",
		"Mach mich nicht an, du Penner!",
	],
	"argument": [
		"Das war abgemacht — rück die Kohle raus!",
		"Erzähl mir keinen Scheiß, ich war dabei!",
		"Wenn du mich verarschst, knallt's gleich!",
		"Lass den Mist oder wir klären das draußen!",
	],
	"threat": [
		"Beweg dich nicht — sonst drück ich ab!",
		"Halt die Klappe und mach keinen Ärger!",
		"Du hast genau drei Sekunden zum Abhauen.",
		"Noch ein Wort und ich zieh dich ab!",
	],
	"fear": [
		"Oh verdammt, bitte tu mir nichts!",
		"Geh weg — ich will keinen Ärger!",
		"Lass mich laufen, ich hab nichts gesehen!",
		"Mein Gott, der dreht komplett durch!",
	],
	"panic": [
		"Scheiße — da schießt jemand! Weg hier!",
		"Lauft um euer Leben! Ruft die Polizei!",
		"Nicht abdrücken — Hilfe, bitte!",
		"Deckung! Der ist völlig irre!",
	],
	"hostage": [
		"Nicht schießen! Ich tu alles, was du sagst!",
		"Bitte — ich hab Familie, lass mich gehen!",
		"Die Bullen sind draußen — drück bloß nicht ab!",
		"Ich halt still, nimm mich nicht mit!",
	],
	"surrender": [
		"Hände sind oben — ich geb auf!",
		"Nicht schießen, ich bin unbewaffnet!",
		"Okay, okay — ich leg mich auf den Boden!",
		"Schon gut, ich mach keine Dummheiten!",
	],
	"police": [
		"Polizeikontrolle — sofort stehen bleiben!",
		"Waffe fallen lassen und Hände hoch!",
		"Keinen Schritt weiter — hier spricht die Polizei!",
		"Zurückweichen! Lass die Zivilperson los!",
	],
	"alarm": [
		"Achtung — der zieht eine Knarre!",
		"Verdammt, Hinterhalt! Passt auf!",
		"Alle in Deckung — Schüsse voraus!",
		"Schnell, holt Verstärkung!",
	],
	"shop": [
		"Was darf's sein — Fusel, Kippen oder Heißware?",
		"Nur Bares, keine dummen Fragen am Tresen.",
		"Gute Qualität frisch aus dem Hinterzimmer.",
		"Mach schnell, vor der Tür fahren Streifen.",
	],
	"deal": [
		"Sauberes Koks — gib die Scheine rüber.",
		"Ware gegen Bargeld, dann verschwind hier.",
		"Nicht so laut — die Zivilfahnder lauern überall.",
		"Nimm das Paket und sieh zu, dass du abhaust.",
	],
	"angler": [
		"Psst — sonst verscheuchst du noch den Zander aus der Spree!",
		"Hier beißen heute eher alte Fahrräder als Fische…",
		"Ein Bier und die Angel am Ufer — bester Platz in Berlin.",
		"Ruhig Blut da oben, am Wasser gilt Feierabend.",
	],
	"mission": [
		"Der Auftrag steht — vermassel die Übergabe nicht.",
		"Treffpunkt ist markiert, mach keinen Fehler.",
		"Wenn das klappt, gibt's fettes Schwarzgeld.",
		"Hör zu: geh hart rein und lass keine Zeugen.",
	],
	"question": [
		"Hast du das Paket und das Geld dabei?",
		"Wer schickt dich überhaupt hierher?",
		"Weißt du, worauf du dich da einlässt?",
		"Bist du sauber oder klebt Blut an dir?",
	],
	"whisper": [
		"Psst… bleib tief, die Bullen patrouillieren.",
		"Kein Laut — der Hehler wartet im Hinterhof.",
		"Leise… niemand darf diesen Deal mitkriegen.",
		"Sprich leiser, hier hängen Kameras.",
	],
	"drunk": [
		"Hicks… noch einen Wodka auf den Kiez!",
		"Warum schwankt der Bürgersteig denn so?!",
		"Ich bin gar nicht voll… nur gut dabei!",
		"Prost, Kumpel — morgen wird nüchtern bereut.",
	],
	"high": [
		"Alter… die Lichter hier ziehen komplett nach.",
		"Der Stoff ballert anders heute Nacht, Mann.",
		"Alles schimmert lila… gib noch einen Zug.",
		"Mein Puls rast — geiler Trip!",
	],
	"drink": [
		"Auf eine schmutzige Nacht in Berlin — Prost!",
		"Barkeeper, schenk noch mal ordentlich ein!",
		"Der Fusel brennt richtig gut im Hals.",
		"Trink aus, gleich geht's auf die Tanzfläche!",
	],
	"music": [
		"Der Bass reißt hier die ganze Bude ab!",
		"130 BPM — genau dafür lebt die Stadt!",
		"Dreh die Anlage noch weiter auf!",
		"Diese Nacht hört niemals auf!",
	],
	"disgust": [
		"Boah, wie widerlich ist das denn?!",
		"Pfui Teufel — such dir gefälligst ein Klo!",
		"Ekelhaft! Hast du gar keinen Anstand?!",
		"Bah — mach das bloß woanders!",
	],
	"hurt": [
		"Verdammt, das blutet wie Sau!",
		"Autsch — mein Bein! Du Schwein!",
		"Scheiße… das hat mich voll erwischt!",
		"Hilfe… ich kipp gleich um!",
	],
	"pain": [
		"Agh — verflucht, das tut höllisch weh!",
		"Lass ab von mir, verdammt!",
		"Urgh — ich brauch sofort einen Verband!",
		"Verdammter Mistkerl…!",
	],
	"phone": [
		"Ja? Lieferung hängt noch im Tunnel fest — ruf zurück.",
		"Hör zu, mach den Preis klar und triff mich am Alex.",
		"Keine Namen am Telefon! Nur Bargeld!",
		"Bin gleich da — halt den Hintereingang offen.",
	],
	"surprise": [
		"Was zum Teufel war das denn gerade?!",
		"Whoa — damit hab ich echt nicht gerechnet!",
		"Heilige Scheiße, schau dir das an!",
		"Im Ernst jetzt?!",
	],
	"taunt": [
		"Da haste meinen Mittelfinger, du Flachpfeife!",
		"Fick dich doch selbst, du elender Penner!",
		"Verpiss dich aus meinem Viertel, du Opfer!",
		"Schau genau hin — und jetzt verzieh dich!",
	],
	"cop_taunt": [
		"Fangt mich doch, ihr Bullenschweine!",
		"Steckt euch euer Blaulicht sonst wohin!",
		"Große Klappe, nichts dahinter — typisch Polizei!",
		"Ihr kriegt mich nie im Leben, ihr Amateure!",
	],
	"driver_rage": [
		"Ey, haste dein Gehirn in der Garage vergessen?!",
		"Fass mein Auto nich an, du Vollpfosten!",
		"Fahr weiter oder ich steig gleich aus, Kollege!",
		"Bist du blind?! Die Ampel steht auf Grün!",
	],
	"transit_announce": [
		"Zurückbleiben bitte — Türen schließen selbsttätig!",
		"Nächster Halt in wenigen Sekunden — bitte aussteigen!",
		"Endstation erreicht, alles aussteigen!",
		"Einstieg freigegeben — gute Fahrt durch Berlin!",
	],
}

const MOOD_META := {
	"neutral": {"icon": "💬", "color": Color(0.96, 0.96, 0.93), "border": Color(0.28, 0.30, 0.34)},
	"chat": {"icon": "💬", "color": Color(0.96, 0.96, 0.94), "border": Color(0.26, 0.42, 0.56)},
	"greet": {"icon": "💬", "color": Color(0.96, 0.98, 0.92), "border": Color(0.28, 0.56, 0.44)},
	"chill": {"icon": "💬", "color": Color(0.95, 0.97, 0.95), "border": Color(0.32, 0.52, 0.48)},
	"happy": {"icon": "♪", "color": Color(0.98, 0.97, 0.86), "border": Color(0.24, 0.68, 0.38)},
	"laugh": {"icon": "😄", "color": Color(0.99, 0.97, 0.86), "border": Color(0.30, 0.72, 0.36)},
	"flirt": {"icon": "♥", "color": Color(1.0, 0.92, 0.95), "border": Color(0.86, 0.24, 0.48)},
	"angry": {"icon": "💢", "color": Color(1.0, 0.91, 0.89), "border": Color(0.86, 0.20, 0.16)},
	"argument": {"icon": "⚡", "color": Color(1.0, 0.92, 0.88), "border": Color(0.92, 0.32, 0.14)},
	"fear": {"icon": "!", "color": Color(1.0, 0.95, 0.85), "border": Color(0.90, 0.55, 0.12)},
	"panic": {"icon": "!!", "color": Color(1.0, 0.88, 0.86), "border": Color(0.96, 0.18, 0.14)},
	"surrender": {"icon": "🙌", "color": Color(1.0, 0.94, 0.88), "border": Color(0.88, 0.48, 0.16)},
	"police": {"icon": "★", "color": Color(0.90, 0.95, 1.0), "border": Color(0.16, 0.38, 0.88)},
	"alarm": {"icon": "‼", "color": Color(1.0, 0.88, 0.84), "border": Color(0.92, 0.20, 0.14)},
	"shop": {"icon": "◈", "color": Color(0.97, 0.96, 0.88), "border": Color(0.82, 0.62, 0.14)},
	"drunk": {"icon": "≈", "color": Color(0.95, 0.97, 0.88), "border": Color(0.45, 0.68, 0.22)},
	"drink": {"icon": "🍺", "color": Color(0.98, 0.96, 0.86), "border": Color(0.76, 0.54, 0.14)},
	"music": {"icon": "♫", "color": Color(0.96, 0.92, 1.0), "border": Color(0.56, 0.28, 0.86)},
	"disgust": {"icon": "✖", "color": Color(0.95, 0.98, 0.90), "border": Color(0.55, 0.65, 0.14)},
	"hurt": {"icon": "✚", "color": Color(1.0, 0.88, 0.88), "border": Color(0.88, 0.14, 0.18)},
	"pain": {"icon": "✚", "color": Color(1.0, 0.88, 0.88), "border": Color(0.88, 0.14, 0.18)},
	"cheer": {"icon": "★", "color": Color(1.0, 0.98, 0.86), "border": Color(0.94, 0.68, 0.12)},
	"mission": {"icon": "◆", "color": Color(1.0, 0.96, 0.84), "border": Color(0.92, 0.64, 0.10)},
	"question": {"icon": "?", "color": Color(0.94, 0.96, 1.0), "border": Color(0.32, 0.52, 0.82)},
	"surprise": {"icon": "?!", "color": Color(1.0, 0.96, 0.86), "border": Color(0.88, 0.56, 0.14)},
	"phone": {"icon": "☎", "color": Color(0.92, 0.96, 0.98), "border": Color(0.28, 0.54, 0.72)},
	"whisper": {"icon": "…", "color": Color(0.92, 0.93, 0.97), "border": Color(0.42, 0.44, 0.64)},
	"high": {"icon": "☁", "color": Color(0.90, 0.98, 0.88), "border": Color(0.32, 0.72, 0.36)},
	"hostage": {"icon": "‼", "color": Color(1.0, 0.86, 0.86), "border": Color(0.92, 0.14, 0.18)},
	"threat": {"icon": "☠", "color": Color(1.0, 0.88, 0.84), "border": Color(0.78, 0.12, 0.10)},
	"deal": {"icon": "◈", "color": Color(0.96, 0.94, 0.84), "border": Color(0.78, 0.56, 0.12)},
	"angler": {"icon": "🎣", "color": Color(0.90, 0.97, 0.96), "border": Color(0.24, 0.58, 0.56)},
	"taunt": {"icon": "🖕", "color": Color(1.0, 0.88, 0.84), "border": Color(0.92, 0.24, 0.14)},
	"cop_taunt": {"icon": "🖕", "color": Color(0.94, 0.90, 1.0), "border": Color(0.22, 0.42, 0.94)},
}

## Vokalformanten (F1, F2 in Hz) fuer a, e, i, o, u
const VOWEL_FORMANTS: Array = [
	[730.0, 1090.0],
	[530.0, 1840.0],
	[300.0, 2290.0],
	[570.0, 840.0],
	[330.0, 870.0],
]


static func translate_mood(seed_val: int, mood: String = "chat", _context: String = "") -> String:
	var list: Array = TRANSLATIONS_DE.get(mood, TRANSLATIONS_DE["neutral"]) as Array
	if list.is_empty():
		list = TRANSLATIONS_DE["neutral"] as Array
	var idx: int = int(abs(seed_val * 2654435761 + mood.hash())) % list.size()
	return String(list[idx])


static func generate_utterance(seed_val: int, mood: String = "chat") -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = abs(seed_val) * 31337 + mood.hash() + 17
	var pool: Array[String] = SYLLABLES_OPEN
	if mood in ["angry", "argument", "police", "disgust", "threat", "alarm", "taunt", "cop_taunt"]:
		pool = SYLLABLES_ANGRY
	elif mood in ["happy", "cheer", "flirt", "shop", "mission", "music", "drink", "greet"]:
		pool = SYLLABLES_EXCITED
	elif mood in ["drunk", "high"]:
		pool = SYLLABLES_DRUNK

	var word_count: int = 3 + (rng.randi() % 3)
	if mood in ["hurt", "pain", "fear", "panic", "hostage"]:
		word_count = 2 + (rng.randi() % 2)
	var parts: Array[String] = []
	for i: int in range(word_count):
		var s1: String = pool[rng.randi() % pool.size()]
		if rng.randf() < 0.42:
			var s2: String = SYLLABLES_OPEN[rng.randi() % SYLLABLES_OPEN.size()]
			var word: String = s1 + ("-" if rng.randf() < 0.45 else "") + s2
			parts.append(word)
		else:
			parts.append(s1)

	var line: String = " ".join(parts)
	if line.length() > 0:
		line = line.substr(0, 1).to_upper() + line.substr(1)
	var suffix: String = "."
	if mood in ["angry", "police", "panic", "hurt", "pain", "disgust", "threat", "hostage", "alarm", "taunt", "cop_taunt"]:
		suffix = "!" if rng.randf() < 0.7 else "?!"
	elif mood in ["chat", "shop", "mission", "whisper", "question", "deal"]:
		suffix = "?" if rng.randf() < 0.48 else "!"
	elif mood in ["happy", "cheer", "flirt", "music", "drink"]:
		suffix = "!"
	elif mood in ["drunk", "high"]:
		suffix = "...!"
	line += suffix

	var translation: String = translate_mood(seed_val, mood)
	var meta: Dictionary = MOOD_META.get(mood, MOOD_META["neutral"]) as Dictionary
	var dur: float = clampf(2.0 + float(translation.length()) * 0.045, 2.2, 4.2)
	return {
		"text": line,
		"translation": translation,
		"display": translation,
		"icon": String(meta.get("icon", "💬")),
		"color": meta.get("color", Color.WHITE),
		"border": meta.get("border", Color.DARK_GRAY),
		"mood": mood,
		"duration": dur,
	}


static func is_pure_simlish(text: String) -> bool:
	var clean: String = text.to_lower()
	for ch: String in ["!", "?", ".", ",", "-", "…", ":"]:
		clean = clean.replace(ch, " ")
	for tok: String in clean.split(" ", false):
		if REAL_WORD_GUARD.has(tok):
			return false
	return not clean.strip_edges().is_empty()


## Formant-basierte Simlish-Sprachsynthese (0.55 - 1.05 s)
static func synth_voice_clip(seed_val: int, mood: String = "chat",
		base_f0: float = 155.0) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = abs(seed_val) * 7919 + mood.hash()
	var syl_count: int = 3 + (rng.randi() % 3)
	if mood in ["hurt", "pain", "fear", "hostage"]:
		syl_count = 2 + (rng.randi() % 2)
	var syl_len: float = 0.145
	if mood in ["angry", "panic", "police", "threat", "alarm"]:
		syl_len = 0.115
	elif mood in ["drunk", "high"]:
		syl_len = 0.195

	var dur: float = float(syl_count) * syl_len + 0.08
	var n: int = int(dur * float(RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)

	var glottis_ph: float = 0.0
	var f1_ph: float = 0.0
	var f2_ph: float = 0.0
	var pitch_mul: float = 1.0
	if mood in ["fear", "panic", "happy", "flirt", "hostage", "surprise"]:
		pitch_mul = 1.24
	elif mood in ["angry", "police", "drunk", "threat"]:
		pitch_mul = 0.84

	for s_idx: int in range(syl_count):
		var t0: float = float(s_idx) * syl_len
		var i0: int = int(t0 * float(RATE))
		var i1: int = mini(int((t0 + syl_len * 0.92) * float(RATE)), n)
		var vf: Array = VOWEL_FORMANTS[rng.randi() % VOWEL_FORMANTS.size()]
		var f1: float = float(vf[0])
		var f2: float = float(vf[1])
		var is_fricative: bool = rng.randf() < 0.38
		var syl_f0: float = base_f0 * pitch_mul * rng.randf_range(0.88, 1.18)
		if s_idx == syl_count - 1 and mood in ["chat", "shop", "mission", "question"]:
			syl_f0 *= 1.25
		elif s_idx == syl_count - 1 and mood in ["angry", "police", "threat"]:
			syl_f0 *= 0.82

		for i: int in range(i0, i1):
			var lt: float = float(i - i0) / float(RATE)
			var dur_s: float = maxf(float(i1 - i0) / float(RATE), 0.02)
			var k: float = lt / dur_s
			var env: float = sin(k * PI) * (1.0 - 0.15 * k)
			var f0_now: float = syl_f0 * (1.0 + 0.08 * sin(TAU * 4.5 * lt))
			if mood in ["drunk", "high"]:
				f0_now *= 1.0 - 0.18 * k
			glottis_ph += f0_now / float(RATE)
			f1_ph += f1 / float(RATE)
			f2_ph += f2 / float(RATE)

			var cons: float = 0.0
			if lt < 0.026:
				var c_amp: float = 0.55 if is_fricative else 0.72 * exp(-lt * 140.0)
				cons = rng.randf_range(-1.0, 1.0) * c_amp
			var pulse: float = 0.65 + 0.35 * sin(TAU * glottis_ph)
			var v_sig: float = (sin(TAU * f1_ph) * 0.55 + sin(TAU * f2_ph) * 0.25) * pulse
			buf[i] = clampf((cons + v_sig * (1.0 - clampf(0.02 - lt, 0.0, 0.02) * 30.0)) * env * 0.68, -1.0, 1.0)

	var data := PackedByteArray()
	data.resize(n * 2)
	for i: int in range(n):
		data.encode_s16(i * 2, clampi(int(buf[i] * 32767.0), -32767, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	return wav


static func build_voice_bank(streams: Dictionary) -> void:
	var bank_moods: Array[String] = [
		"neutral", "chat", "happy", "angry", "fear", "police",
		"drunk", "hurt", "high", "hostage", "threat", "deal",
	]
	for m: String in bank_moods:
		for reg: int in range(3):
			var f0: float = 115.0 if reg == 0 else (160.0 if reg == 1 else 215.0)
			var key := StringName("simlish_%s_%d" % [m, reg])
			streams[key] = synth_voice_clip(reg * 101 + m.hash(), m, f0)
		streams[StringName("simlish_%s" % m)] = streams[StringName("simlish_%s_1" % m)]
	streams[&"voice_comment"] = streams[&"simlish_angry_1"]
