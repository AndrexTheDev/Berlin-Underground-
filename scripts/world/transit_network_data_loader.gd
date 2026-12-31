class_name TransitNetworkDataLoader
extends RefCounted
## Laedt und validiert die Transitnetz-Daten aus einer Projektdatei.


static func load_data(data_path: String) -> Dictionary:
	if not ResourceLoader.exists(data_path):
		return {}
	var file := FileAccess.open(data_path, FileAccess.READ)
	if file == null:
		return {}
	var json_text: String = file.get_as_text()
	file.close()
	var parser := JSON.new()
	if parser.parse(json_text) != OK:
		return {}
	var parsed: Variant = parser.data
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}
