extends GutTest
## Tag/Nacht-Zyklus (Roadmap 3.2) mit Sky3D (MIT).
##
## Geprueft wird, dass das Addon nur dann greift, wenn es soll — und dass
## unsere Environment-Werte (AgX, Nebel, Mobile-Abschaltungen) dabei NICHT
## stillschweigend durch die Addon-Defaults ersetzt werden.

func test_addon_wird_erkannt() -> void:
	assert_true(WorldEnvironmentSetup.sky3d_available(), "Sky3D liegt im Repo")


func test_ohne_addon_bleibt_der_statische_himmel() -> void:
	# Standard ist `use_day_cycle = false`: Produktion und Tests bleiben
	# getrennt, und der Renderer-Test (Knoten "Sun") funktioniert weiter.
	var holder := Node3D.new()
	add_child_autofree(holder)
	WorldEnvironmentSetup.build_into(holder)
	await get_tree().process_frame
	assert_not_null(holder.get_node_or_null("WorldEnvironment"), "WorldEnvironment gebaut")
	assert_not_null(holder.get_node_or_null("Sun"), "eigene Sonne gebaut")


func test_tag_nacht_mit_addon() -> void:
	var holder := Node3D.new()
	add_child_autofree(holder)
	var node: Node = WorldEnvironmentSetup.build_into(holder, true)
	await get_tree().process_frame
	assert_not_null(node, "Sky3D instanziiert")
	if node == null:
		return
	# Der Knoten heisst "WorldEnvironment": Sky3D ERBT davon, und der Rest des
	# Projekts sucht ihn unter diesem Namen.
	assert_eq(node.name, &"WorldEnvironment", "Knotenname bleibt kompatibel")
	assert_true(node.is_in_group(&"sky3d"), "in der Gruppe fuer das HUD")
	# Berlin, nicht der Addon-Standard (16 N / 108 O). Der Wert liegt auf dem
	# KIND-Knoten `TimeOfDay`: `Sky3D.get("latitude")` ist null (gemessen) und
	# liess die Sonne mit dem Addon-Standard laufen.
	var tod: Node = node.get_node_or_null("TimeOfDay")
	assert_not_null(tod, "TimeOfDay-Knoten vorhanden")
	if tod != null:
		var lat: float = tod.get("latitude")
		assert_almost_eq(rad_to_deg(lat), 52.52, 0.1, "Breite Berlin")
		var utc: float = tod.get("utc")
		assert_almost_eq(utc, 1.0, 0.01, "UTC +1 (MEZ)")
	node.set("current_time", 12.0)
	for i in 5:
		await get_tree().process_frame
	assert_true(bool(node.call("is_day")), "12:00 ist Tag")
	node.set("current_time", 23.0)
	for i in 5:
		await get_tree().process_frame
	assert_false(bool(node.call("is_day")), "23:00 ist Nacht")


func test_environment_werte_bleiben_erhalten() -> void:
	var holder := Node3D.new()
	add_child_autofree(holder)
	var node: Node = WorldEnvironmentSetup.build_into(holder, true)
	await get_tree().process_frame
	if node == null:
		return
	var env: Environment = node.get("environment")
	assert_not_null(env, "Environment vorhanden")
	if env == null:
		return
	# Ohne `overlay_settings()` wuerde hier der Addon-Default stehen.
	assert_eq(env.tonemap_mode, Environment.TONE_MAPPER_AGX, "AgX bleibt")
	assert_true(env.fog_enabled, "Nebel bleibt")
	assert_almost_eq(env.fog_density, 0.0028, 0.0005, "Nebeldichte aus dem Projekt")
