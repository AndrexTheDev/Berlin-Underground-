class_name RadioDirector
extends RefCounted
## Prozedurales Berliner Autoradio (3 synthetische Sender + 1 MP3-Ordner-Sender).
##
## Sender:
##   0 — Aus
##   1 — 90er Berlin Underground (Boom-Bap HipHop ~92 BPM, Swing-Hats, Rhodes-Stabs, Sub-Bass, Scratch)
##   2 — Berlin Techno 130 BPM (2000er Ostgut/Tresor 130 BPM, 909-Kick, 303-Acid-Filter, Delay-Stabs)
##   3 — Kreuzberg Dancehall (Reggae/Dancehall ~96 BPM, One-Drop/Dembow, Offbeat-Skank, Dub-Bass)
##   4 — Kiez-Tape (MP3-Ordner: scannt user://radio_mp3/, ./radio_mp3/ & res://assets/audio/radio_mp3/)

const RATE: int = 22050
const TAB_SIZE: int = 2048
const DEFAULT_USER_MP3_DIR: String = "user://radio_mp3"
const DEFAULT_ASSET_MP3_DIR: String = "res://assets/audio/radio_mp3"

const STATIONS: Array[String] = [
	"Aus",
	"90er Berlin Underground",
	"Berlin Techno 130 BPM",
	"Kreuzberg Dancehall",
	"Kiez-Tape (MP3-Ordner)",
]

const STATION_KEYS: Array[StringName] = [
	&"",
	&"radio_hiphop",
	&"radio_techno2k",
	&"radio_reggae",
	&"radio_mp3_idle",
]

var custom_mp3_dir: String = ""
var scan_dirs: PackedStringArray = PackedStringArray()
var mp3_paths: Array[String] = []
var mp3_files: PackedStringArray = PackedStringArray():
	get:
		return PackedStringArray(mp3_paths) if not mp3_paths.is_empty() else mp3_files
	set(val):
		mp3_files = val
		mp3_paths.clear()
		for p: String in val:
			mp3_paths.append(p)
var mp3_index: int = 0
var _streams: Dictionary = {}
var _synth := RadioSynthBank.new()


func build_all_streams() -> Dictionary:
	_streams.clear()
	_streams[&"radio_hiphop"] = _synth.synth_90s_berlin_hiphop()
	_streams[&"radio_techno2k"] = _synth.synth_2000s_berlin_techno_130()
	_streams[&"radio_reggae"] = _synth.synth_reggae_dancehall()
	_streams[&"radio_mp3_idle"] = _synth.synth_pirate_tape_interlude()
	# Abwaertskompatible & semantische Aliase
	_streams[&"radio_techno"] = _streams[&"radio_techno2k"]
	_streams[&"radio_kiez"] = _streams[&"radio_hiphop"]
	_streams[&"radio_underground"] = _streams[&"radio_hiphop"]
	_streams[&"radio_dancehall"] = _streams[&"radio_reggae"]
	ensure_mp3_folder_ready()
	refresh_mp3_folder()
	return _streams


func build_procedural_streams() -> Dictionary:
	return build_all_streams()


func get_stream(key: StringName) -> AudioStream:
	return _streams.get(key, null) as AudioStream


## --------------------------------------------------------- MP3-Ordner-Scanner & Playlist
func ensure_mp3_folder_ready() -> void:
	var da := DirAccess.open("user://")
	if da != null and not da.dir_exists("radio_mp3"):
		da.make_dir_recursive("radio_mp3")
	var readme_path: String = DEFAULT_USER_MP3_DIR + "/README.txt"
	if not FileAccess.file_exists(readme_path):
		var f := FileAccess.open(readme_path, FileAccess.WRITE)
		if f != null:
			f.store_string(
				"Lege eigene .mp3-Dateien in diesen Ordner, um sie im Autoradio auf Sender 4\n"
				+ "'Kiez-Tape (MP3-Ordner)' im Spiel abzuspielen.\n"
			)
			f.close()


func set_custom_mp3_dir(dir_path: String) -> int:
	custom_mp3_dir = dir_path.strip_edges()
	return refresh_mp3_folder()


func refresh_mp3_folder() -> int:
	mp3_paths.clear()
	var dirs: Array[String] = []
	if not scan_dirs.is_empty():
		for sd: String in scan_dirs:
			if not sd.is_empty():
				dirs.append(sd)
	else:
		if not custom_mp3_dir.is_empty():
			dirs.append(custom_mp3_dir)
		dirs.append(DEFAULT_USER_MP3_DIR)
		dirs.append("./radio_mp3")
		dirs.append(DEFAULT_ASSET_MP3_DIR)

	var seen: Dictionary = {}
	for dpath: String in dirs:
		var da := DirAccess.open(dpath)
		if da == null:
			continue
		var files: PackedStringArray = da.get_files()
		var sorted: Array[String] = []
		for fn: String in files:
			if fn.to_lower().ends_with(".mp3"):
				sorted.append(fn)
		sorted.sort()
		for fn: String in sorted:
			var full: String = dpath.path_join(fn) if not dpath.ends_with("/") else (dpath + fn)
			if not seen.has(full):
				seen[full] = true
				mp3_paths.append(full)
	if mp3_paths.is_empty():
		mp3_index = 0
	else:
		mp3_index = clampi(mp3_index, 0, mp3_paths.size() - 1)
	return mp3_paths.size()


func mp3_count() -> int:
	return mp3_paths.size()


func current_mp3_path() -> String:
	if mp3_paths.is_empty():
		return ""
	return mp3_paths[clampi(mp3_index, 0, mp3_paths.size() - 1)]


func current_mp3_title() -> String:
	if mp3_paths.is_empty():
		return ""
	return current_mp3_path().get_file().get_basename()


func current_track_label() -> String:
	if mp3_paths.is_empty():
		return "0 MP3s in user://radio_mp3/"
	return current_mp3_title()


func mp3_status_label() -> String:
	if mp3_paths.is_empty():
		return "Kiez-Tape: Ordner leer (user://radio_mp3/)"
	return "Kiez-Tape (%d/%d): %s" % [mp3_index + 1, mp3_paths.size(), current_mp3_title()]


func next_mp3() -> AudioStream:
	if mp3_paths.is_empty():
		return mp3_fallback_stream()
	mp3_index = (mp3_index + 1) % mp3_paths.size()
	var s: AudioStream = current_mp3_stream()
	return s if s != null else mp3_fallback_stream()


func prev_mp3() -> AudioStream:
	if mp3_paths.is_empty():
		return mp3_fallback_stream()
	mp3_index = (mp3_index - 1 + mp3_paths.size()) % mp3_paths.size()
	var s: AudioStream = current_mp3_stream()
	return s if s != null else mp3_fallback_stream()


func mp3_fallback_stream() -> AudioStream:
	if not _streams.has(&"radio_mp3_idle"):
		_streams[&"radio_mp3_idle"] = _synth.synth_pirate_tape_interlude()
	return get_stream(&"radio_mp3_idle")


func current_mp3_stream() -> AudioStream:
	if mp3_paths.is_empty():
		return null
	var path: String = current_mp3_path()
	var stream: AudioStreamMP3 = load_mp3_from_path(path)
	if stream != null:
		stream.loop = mp3_paths.size() == 1
		return stream
	return null


static func load_mp3_from_path(path: String) -> AudioStreamMP3:
	if path.is_empty() or not FileAccess.file_exists(path):
		return null
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return null
	var mp3 := AudioStreamMP3.new()
	mp3.data = bytes
	return mp3


func stream_for_station(station_idx: int) -> AudioStream:
	if station_idx == 4:
		if mp3_paths.is_empty():
			refresh_mp3_folder()
		var s: AudioStream = current_mp3_stream()
		return s if s != null else mp3_fallback_stream()
	if station_idx >= 1 and station_idx < STATION_KEYS.size():
		return get_stream(STATION_KEYS[station_idx])
	return null


func station_display_name(station_idx: int) -> String:
	var idx: int = clampi(station_idx, 0, STATIONS.size() - 1)
	if idx == 4:
		if mp3_paths.is_empty():
			return "Kiez-Tape (0 MP3s)"
		return "Kiez-Tape · %s" % current_track_label()
	return STATIONS[idx]
