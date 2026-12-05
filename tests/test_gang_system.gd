extends GutTest
## Abnahme fuer die Gang-Rekrutierung (`GangSystem`).
##
## Vorher gab es keine Rekrutierung — `grep -rEi "\bcrew|\brecruit|\brekrut|
## \bgang_member"` lieferte im ganzen Projekt 0 Treffer. Diese Datei haelt die
## drei Zusagen fest, die der Auftrag nennt:
##   1. hoechstens drei Mitglieder,
##   2. Rekrutieren kostet Geld und scheitert ohne Deckung,
##   3. die Mitglieder folgen dem Spieler wirklich (Bewegungsbefehl gesetzt).

var _root: Node3D
var _gang: GangSystem
var _player: PlayerController


func before_each() -> void:
	GameState.reset_session()
	_root = Node3D.new()
	add_child_autofree(_root)
	_player = PlayerController.new()
	_root.add_child(_player)
	_player.global_position = Vector3(0, 1, 0)
	_gang = GangSystem.new()
	_root.add_child(_gang)
	_gang.setup(_player, _root)


func after_each() -> void:
	GameState.reset_session()


# ------------------------------------------------------------- Rekrutieren
func test_rekrutieren_kostet_geld() -> void:
	GameState.money = 5000
	var vorher: int = GameState.money
	assert_true(_gang.recruit(), "mit genug Geld klappt es")
	assert_eq(GameState.money, vorher - GangSystem.COST, "Preis wird abgebucht")
	assert_eq(_gang.members.size(), 1, "ein Mitglied")
	assert_gt(_gang.members[0]["actor"].get_instance_id(), 0,
		"Mitglied hat einen echten Koerper in der Welt")


func test_ohne_geld_keine_rekrutierung() -> void:
	GameState.money = 10
	assert_false(_gang.recruit(), "ohne Deckung kein Mitglied")
	assert_eq(_gang.members.size(), 0, "Gang bleibt leer")
	assert_true(_gang.recruit_blocker().contains("Geld"),
		"Absage nennt den Grund")


func test_hoechstens_drei_mitglieder() -> void:
	GameState.money = 100000
	for i: int in 3:
		assert_true(_gang.recruit(), "Mitglied %d klappt" % (i + 1))
	assert_eq(_gang.members.size(), 3, "drei ist die Obergrenze")
	assert_false(_gang.recruit(), "das vierte wird abgelehnt")
	assert_eq(_gang.members.size(), 3, "die Gang bleibt bei drei")
	assert_true(_gang.recruit_blocker().contains("voll"),
		"Absage nennt die volle Gang")


func test_roster_meldet_hp_und_kills() -> void:
	GameState.money = 5000
	_gang.recruit()
	var rows: Array = _gang.roster()
	assert_eq(rows.size(), 1, "ein Eintrag")
	assert_true(rows[0].has("name") and rows[0].has("health") and rows[0].has("kills"),
		"Name, Leben und Abschuesse stehen im Bericht")
	assert_eq(String(rows[0]["name"]), GangSystem.NAMES[0],
		"erster Name aus der Liste")


# ------------------------------------------------------------------ Folgen
func test_mitglieder_folgen_dem_spieler() -> void:
	GameState.money = 5000
	_gang.recruit()
	var actor: HumanoidActor = _gang.members[0]["actor"]
	# Spieler weit weg: das Mitglied soll laufen.
	_player.global_position = actor.global_position + Vector3(18, 0, 0)
	_gang.tick(0.016)
	assert_true(actor.has_nav_direction(),
		"Mitglied hat einen Bewegungsbefehl zum Spieler")


func test_zu_weite_mitglieder_werden_nachgezogen() -> void:
	GameState.money = 5000
	_gang.recruit()
	var actor: HumanoidActor = _gang.members[0]["actor"]
	_player.global_position = actor.global_position + Vector3(200, 0, 200)
	_gang.tick(0.016)
	assert_lt(actor.global_position.distance_to(_player.global_position),
		GangSystem.TELEPORT_DISTANCE + 1.0,
		"Mitglied wird nachgezogen statt verloren zu gehen")


# -------------------------------------------------------------- Verluste
func test_entlassen_raeumt_alle_mitglieder() -> void:
	GameState.money = 5000
	_gang.recruit()
	_gang.recruit()
	_gang.dismiss_all()
	assert_eq(_gang.members.size(), 0, "niemand mehr in der Gang")


func test_kampf_nur_bei_fahndung() -> void:
	GameState.money = 5000
	_gang.recruit()
	var guard := HumanoidActor.new()
	guard.is_police = true
	guard.max_health = 100.0
	guard.health = 100.0
	_root.add_child(guard)
	guard.global_position = _player.global_position + Vector3(4, 0, 0)
	# Keine Fahndung: nicht schiessen. Ohne diese Regel zog die Gang den
	# Spieler ungefragt in jede Verfolgung.
	GameState.set_wanted(0)
	var vorher: float = guard.health
	for i: int in 10:
		_gang.tick(0.1)
	assert_almost_eq(guard.health, vorher, 0.01,
		"ohne Fahndung wird nicht geschossen")
	# Mit Fahndung: nach ein paar Sekunden muss Schaden ankommen.
	GameState.set_wanted(2)
	for i: int in 30:
		_gang.tick(0.1)
	assert_lt(guard.health, vorher, "mit Fahndung schiesst die Gang mit")
