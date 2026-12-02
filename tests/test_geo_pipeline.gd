extends GutTest
## Test der Stadt-Pipeline: WorldBuilder-Layout + LoD2-CityGML-Import + Fallback.


func test_world_layout_is_deterministic() -> void:
	var a: Array = WorldBuilder.get_parcels(3, 3)
	var b: Array = WorldBuilder.get_parcels(3, 3)
	assert_eq(a.size(), b.size(), "Parzellen sind deterministisch (gleiche Anzahl)")
	assert_gt(a.size(), 0, "Chunk 3,3 hat Gebaeude")


func test_streets_and_sidewalks_are_exclusive() -> void:
	for x in range(-300, 300, 37):
		var px: float = float(x)
		var z: float = 12.0
		if WorldBuilder.is_street(px, z):
			assert_false(WorldBuilder.is_sidewalk(px, z), "Strasse und Buergersteig schliessen sich aus")
		if WorldBuilder.is_river_only(px, z):
			assert_false(WorldBuilder.can_build_at(px, z), "Im Fluss wird nicht gebaut")


func test_river_and_bridges() -> void:
	var z: float = WorldBuilder.river_center_z(0.0)
	assert_true(WorldBuilder.is_river(0.0, z), "Flussmitte erkannt")
	var bridge_x: float = -WorldBuilder.get_chunk_size() * 2.0
	assert_true(WorldBuilder.is_on_bridge(bridge_x, WorldBuilder.river_center_z(bridge_x)),
		"An Hauptstrassenkreuzungen liegt eine Bruecke")
	assert_false(WorldBuilder.is_river_only(bridge_x, WorldBuilder.river_center_z(bridge_x)),
		"Auf der Bruecke ist kein Wasser")


func test_parcel_count_budget() -> void:
	var total: int = 0
	for cx in WorldBuilder.get_grid_dim():
		for cy in WorldBuilder.get_grid_dim():
			total += WorldBuilder.get_parcels(cx, cy).size()
	assert_gt(total, 100, "Stadt hat Substanz (> 100 Gebaeude im Startsektor)")
	assert_lt(total, 2500, "Gebaeudezahl bleibt low-end-tauglich (MultiMesh)")


func test_player_spawn_is_walkable() -> void:
	var spawn: Vector3 = WorldBuilder.player_spawn()
	assert_false(WorldBuilder.is_river_only(spawn.x, spawn.z), "Spawn liegt nicht im Wasser")
	assert_false(WorldBuilder.is_street(spawn.x, spawn.z), "Spawn liegt nicht auf der Fahrbahn")


# ------------------------------------------------------------------ LoD2
const SAMPLE_CITYGML := """<?xml version="1.0" encoding="UTF-8"?>
<core:CityModel xmlns:core="http://www.opengis.net/citygml/2.0" xmlns:bldg="http://www.opengis.net/citygml/building/2.0" xmlns:gml="http://www.opengis.net/gml">
  <core:cityObjectMember>
    <bldg:Building gml:id="DEBE0001">
      <bldg:lod2Solid>
        <gml:Solid>
          <gml:exterior>
            <gml:Polygon>
              <gml:posList srsDimension="3">392000.0 5820000.0 34.0 392020.0 5820000.0 34.0 392020.0 5820018.0 34.0 392000.0 5820018.0 34.0 392000.0 5820000.0 34.0</gml:posList>
            </gml:Polygon>
          </gml:exterior>
        </gml:Solid>
      </bldg:lod2Solid>
      <bldg:boundedBy>
        <gml:Envelope>
          <gml:lowerCorner>392000.0 5820000.0 34.0</gml:lowerCorner>
          <gml:upperCorner>392020.0 5820018.0 51.5</gml:upperCorner>
        </gml:Envelope>
      </bldg:boundedBy>
    </bldg:Building>
  </core:cityObjectMember>
</core:CityModel>"""


func test_citygml_parser_extracts_building() -> void:
	var buildings: Array[Dictionary] = GeoLod2Import.parse_lod2_citygml(SAMPLE_CITYGML)
	assert_gt(buildings.size(), 0, "LoD2-Building wird gefunden")
	if buildings.is_empty():
		return
	var b: Dictionary = buildings[0]
	assert_gt(float(b["roof_z"]), float(b["ground_z"]), "Dach liegt ueber dem Boden")
	var fp: PackedVector2Array = b["footprint"]
	assert_eq(fp.size(), 4, "Footprint hat 4 Ecken (Schlusspunkt entfernt)")


func test_footprint_simplification_limits_vertices() -> void:
	var fp := PackedVector2Array()
	for i in 60:
		var angle: float = float(i) / 60.0 * TAU
		fp.append(Vector2(cos(angle) * 10.0, sin(angle) * 10.0))
	var simplified: PackedVector2Array = GeoLod2Import.simplify_footprint(fp, 8)
	assert_lte(simplified.size(), 8, "Simplify reduziert auf <= 8 Ecken (war %d)" % simplified.size())
	assert_gte(simplified.size(), 3, "Es bleibt ein gueltiges Polygon")


func test_mesh_specs_from_lod2() -> void:
	var buildings: Array[Dictionary] = GeoLod2Import.parse_lod2_citygml(SAMPLE_CITYGML)
	var specs: Array[Dictionary] = GeoLod2Import.build_mesh_specs(buildings, Vector2(392000.0, 5820000.0))
	assert_eq(specs.size(), buildings.size(), "Jedes Gebaeude erzeugt eine Mesh-Spec")
	if specs.is_empty():
		return
	assert_gt(float(specs[0]["height"]), 4.0, "Hoehe wird aus lower/upperCorner abgeleitet")


func test_austrian_citygml_variant_is_ignored_gracefully() -> void:
	# Andere Namensraeume (AT/3DCityDB) -> Parser darf nicht crashen, nur leer liefern.
	var buildings: Array[Dictionary] = GeoLod2Import.parse_lod2_citygml("<root><foo/></root>")
	assert_eq(buildings.size(), 0, "Unbekanntes Format liefert leeres Ergebnis ohne Fehler")
