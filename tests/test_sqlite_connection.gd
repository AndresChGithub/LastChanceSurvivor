extends "res://tests/test_case.gd"
## Verifies the project is really wired up to SQLite through DatabaseManager:
## accounts, worlds, and per-world progress.
## Every write test uses its own throwaway .db file, never the real save file.

const MANAGER_SCRIPT = "res://Scripts/Backend/DatabaseManager.gd"
const PASSWORD = "Password1"
const EXPECTED_TABLES = ["players", "worlds", "world_players", "world_terrain_changes"]
const PLAYER_COLUMNS = ["id", "player_uid", "username", "password_hash", "password_salt", "role"]
const WORLD_PLAYER_COLUMNS = [
	"world_id", "player_uid", "level", "coins", "score",
	"pos_x", "pos_y", "wood", "stone", "fiber",
	"knife", "axe", "string", "bow", "pickaxe", "hoe",
	"health", "hunger", "inventory_layout", "meat", "death_count", "run_ended",
	"items_gathered", "items_crafted", "enemies_killed", "damage_taken", "damage_dealt", "food_eaten", "survival_seconds", "run_seconds", "longest_run_seconds",
]

var tree: SceneTree
var test_db_path: String
var manager: Node


func before_each() -> void:
	test_db_path = "user://test_%d_%d.db" % [Time.get_ticks_usec(), randi()]


func after_each() -> void:
	_close_manager()
	var file := ProjectSettings.globalize_path(test_db_path)
	if FileAccess.file_exists(file):
		DirAccess.remove_absolute(file)


func _open_manager() -> Node:
	var node: Node = load(MANAGER_SCRIPT).new()
	node.db_path = test_db_path
	tree.root.add_child(node)  # triggers _ready(), which opens the DB
	return node


func _close_manager() -> void:
	if is_instance_valid(manager):
		tree.root.remove_child(manager)  # _exit_tree() closes the DB
		manager.free()
	manager = null


## Closes the connection completely, then opens a brand new one on the same file.
func _reopen_manager() -> void:
	_close_manager()
	manager = _open_manager()


func _column_names(table: String) -> Array[String]:
	var names: Array[String] = []
	manager.db.query("PRAGMA table_info(%s);" % table)
	for row in manager.db.query_result:
		names.append(str(row["name"]))
	return names


func _count(sql: String, bindings: Array = []) -> int:
	manager.db.query_with_bindings(sql, bindings)
	return int(manager.db.query_result[0].values()[0])


func _register_and_login(username: String) -> bool:
	return manager.register_account(username, PASSWORD) and manager.login_account(username, PASSWORD)


# --- Is SQLite hooked up at all? ---------------------------------------------

func test_sqlite_extension_is_loaded() -> void:
	check(ClassDB.class_exists("SQLite"), "godot-sqlite GDExtension did not load (SQLite class missing)")


func test_database_manager_is_registered_as_autoload() -> void:
	check(ProjectSettings.has_setting("autoload/DatabaseManager"),
		"DatabaseManager is not in Project Settings > Autoload")
	var live: Node = tree.root.get_node_or_null("DatabaseManager")
	check(live != null, "DatabaseManager autoload node missing from the scene tree")
	if live:
		check(live.get_script().resource_path == MANAGER_SCRIPT,
			"autoload points at the wrong script: " + live.get_script().resource_path)
		check(live.database_ready, "the game's DatabaseManager autoload failed to open its database")


func test_opens_database_and_creates_file_on_disk() -> void:
	manager = _open_manager()
	check(manager.database_ready, "database_ready should be true after _ready()")
	check(FileAccess.file_exists(ProjectSettings.globalize_path(test_db_path)),
		"no .db file was written to disk")


func test_all_tables_are_created() -> void:
	manager = _open_manager()
	for table in EXPECTED_TABLES:
		check_eq(_count("SELECT COUNT(*) FROM sqlite_master WHERE type = 'table' AND name = ?;", [table]),
			1, "table '%s' exists" % table)


func test_tables_have_expected_columns() -> void:
	manager = _open_manager()
	var players := _column_names("players")
	for column in PLAYER_COLUMNS:
		check(column in players, "players table is missing column '%s'" % column)
	var world_players := _column_names("world_players")
	for column in WORLD_PLAYER_COLUMNS:
		check(column in world_players, "world_players table is missing column '%s'" % column)


# --- Registering accounts ----------------------------------------------------

func test_register_account_inserts_row_with_uid() -> void:
	manager = _open_manager()
	check(manager.register_account("alice", PASSWORD), "register_account('alice') returned false")
	var row: Dictionary = manager.get_player("alice")
	check(not row.is_empty(), "alice not found after register_account")
	if not row.is_empty():
		check_eq(row["username"], "alice", "username")
		check_eq(str(row["player_uid"]).length(), 32, "player_uid is 16 random bytes in hex")
		check_eq(manager.get_player_by_uid(str(row["player_uid"]))["username"], "alice",
			"lookup by uid finds the same player")


func test_passwords_are_hashed_and_salted() -> void:
	manager = _open_manager()
	manager.register_account("erin", PASSWORD)
	manager.register_account("frank", PASSWORD)
	manager.db.query("SELECT username, password_hash, password_salt FROM players ORDER BY username;")
	var rows: Array = manager.db.query_result
	check_eq(rows.size(), 2, "both accounts stored")
	if rows.size() == 2:
		for row in rows:
			check(not str(row["password_hash"]).contains(PASSWORD),
				"%s's password is stored in plain text" % row["username"])
		check(rows[0]["password_salt"] != rows[1]["password_salt"], "each account gets its own salt")
		check(rows[0]["password_hash"] != rows[1]["password_hash"],
			"same password should hash differently for different accounts")


func test_duplicate_username_is_rejected() -> void:
	manager = _open_manager()
	check(manager.register_account("bob", PASSWORD), "first register should succeed")
	check(not manager.register_account("bob", PASSWORD), "second register with same name should fail")
	check_eq(manager.last_error, "That username is already taken.", "duplicate name message")
	check(not manager.register_account("  bob  ", PASSWORD), "same name with extra spaces should fail")
	check_eq(_count("SELECT COUNT(*) FROM players WHERE username = 'bob';"), 1, "rows for 'bob'")


func test_blank_username_is_rejected() -> void:
	manager = _open_manager()
	check(not manager.register_account("", PASSWORD), "empty username should fail")
	check(not manager.register_account("    ", PASSWORD), "whitespace-only username should fail")
	check_eq(_count("SELECT COUNT(*) FROM players;"), 0, "no rows written")


func test_weak_password_is_rejected_by_the_database_layer() -> void:
	# The signup screen checks too, but the database must not trust the UI.
	manager = _open_manager()
	check(not manager.register_account("gina", "short"), "short password should fail")
	check(not manager.register_account("gina", "nocapitals1"), "password without a capital should fail")
	check_eq(_count("SELECT COUNT(*) FROM players;"), 0, "no rows written")


func test_username_is_stored_literally_not_run_as_sql() -> void:
	manager = _open_manager()
	var sneaky := "x'); DROP TABLE players; --"
	check(manager.register_account(sneaky, PASSWORD), "register with quote characters should succeed")
	check(not manager.get_player(sneaky).is_empty(), "username with quotes should round-trip")
	check(manager.db.query("SELECT COUNT(*) FROM players;"), "players table should still exist")


# --- Logging in and out ------------------------------------------------------

func test_login_unknown_user_fails() -> void:
	manager = _open_manager()
	check(not manager.login_account("nobody", PASSWORD), "login for a missing user should fail")
	check(manager.current_account == null, "current_account should stay null")
	check(not manager.is_signed_in(), "should not be signed in")


func test_login_wrong_password_fails() -> void:
	manager = _open_manager()
	manager.register_account("hank", PASSWORD)
	check(not manager.login_account("hank", "WrongPassword1"), "wrong password should fail")
	check_eq(manager.last_error, "Incorrect username or password.", "same message as unknown user")
	check(manager.current_account == null, "current_account should stay null")


func test_login_correct_password_signs_in() -> void:
	manager = _open_manager()
	manager.register_account("ivy", PASSWORD)
	check(manager.login_account("  ivy  ", PASSWORD), "login should succeed (username is trimmed)")
	check(manager.is_signed_in(), "is_signed_in() after login")
	if manager.current_account:
		check_eq(manager.current_account.username, "ivy", "current_account username")
	check_eq(manager.get_current_player_uid(), str(manager.get_player("ivy")["player_uid"]),
		"current uid matches the stored uid")
	check_eq(manager.current_world_id, "", "login does not enter a world")
	check_eq(_count("SELECT COUNT(*) FROM worlds;"), 0, "login creates no test world")
	check_eq(manager.get_owned_worlds().size(), 0, "new account has no worlds")


func test_sign_out_clears_session() -> void:
	manager = _open_manager()
	_register_and_login("jack")
	manager.sign_out()
	check(not manager.is_signed_in(), "is_signed_in() after sign_out")
	check(manager.current_account == null, "current_account cleared")
	check_eq(manager.current_world_id, "", "current world cleared")
	check(not manager.save_current_account(), "saving with nobody signed in should fail")


func test_rename_account() -> void:
	manager = _open_manager()
	manager.register_account("taken", PASSWORD)
	_register_and_login("kate")
	check(not manager.rename_current_account("taken"), "renaming to a taken name should fail")
	check_eq(manager.last_error, "That username is already taken.", "taken name message")
	check(manager.rename_current_account("katherine"), "renaming to a free name should succeed")
	check_eq(manager.current_account.username, "katherine", "current_account updated")
	manager.sign_out()
	check(not manager.login_account("kate", PASSWORD), "old name should no longer log in")
	check(manager.login_account("katherine", PASSWORD), "new name logs in with the same password")


# --- Data actually persists --------------------------------------------------

func test_progress_survives_closing_and_reopening_database() -> void:
	manager = _open_manager()
	check(_register_and_login("carol"), "register and login")
	var world_id: String = manager.create_world("Carol world", 1)
	check(manager.enter_world(world_id), "enter world")
	manager.current_account.score = 120
	manager.current_account.position = Vector2i(15, -7)
	manager.current_account.item_dict["wood"] = 30
	manager.current_account.item_dict["fiber"] = 4
	check(manager.save_current_account(), "save_current_account returned false")

	_reopen_manager()

	check(manager.login_account("carol", PASSWORD), "carol should still log in after reopening")
	check(manager.enter_world(world_id), "reopen saved world")
	var account = manager.current_account
	if account:
		check_eq(account.score, 120, "score after reopen")
		check_eq(account.position, Vector2i(15, -7), "position after reopen")
		check_eq(account.item_dict["wood"], 30, "wood after reopen")
		check_eq(account.item_dict["fiber"], 4, "fiber after reopen")
		check_eq(account.item_dict["stone"], 0, "stone after reopen")


func test_unsaved_changes_are_not_written() -> void:
	manager = _open_manager()
	_register_and_login("dave")
	var world_id: String = manager.create_world("Dave world", 2)
	check(manager.enter_world(world_id), "enter world")
	manager.current_account.score = 999  # never saved
	manager.sign_out()
	manager.login_account("dave", PASSWORD)
	check(manager.enter_world(world_id), "reopen world")
	check_eq(manager.current_account.score, 0, "unsaved score should not persist")


func test_broken_terrain_survives_reopening() -> void:
	manager = _open_manager()
	_register_and_login("lena")
	var world_id: String = manager.create_world("Lena world", 3)
	check(manager.enter_world(world_id), "enter world")
	var spot := Vector2i(300, -420)
	manager.mark_terrain_broken(spot)
	check(manager.is_terrain_broken(spot), "marked terrain is broken right away")
	check(manager.save_current_account(), "save")

	_reopen_manager()
	manager.login_account("lena", PASSWORD)
	check(manager.enter_world(world_id), "reopen world")
	check(manager.is_terrain_broken(spot), "broken terrain remembered after reopen")
	check(not manager.is_terrain_broken(Vector2i(301, -420)), "neighbouring spot not broken")


# --- Worlds ------------------------------------------------------------------

func test_create_world_requires_sign_in_and_name() -> void:
	manager = _open_manager()
	check_eq(manager.create_world("Nope", 1), "", "creating a world while signed out should fail")
	_register_and_login("mia")
	check_eq(manager.create_world("   ", 1), "", "blank world name should fail")
	check_eq(manager.get_owned_worlds().size(), 0, "no worlds created")


func test_created_world_is_listed_and_dev_world_is_hidden() -> void:
	manager = _open_manager()
	_register_and_login("ned")
	var uid: String = manager.get_current_player_uid()
	var legacy_id: String = "dev_" + uid
	check(manager.db.query_with_bindings("INSERT INTO worlds (world_id, owner_uid, world_name, seed, is_development) VALUES (?, ?, ?, ?, 1);", [legacy_id, uid, "Development World", 1]), "simulate old test world")
	check(not manager.enter_world(legacy_id), "legacy world cannot be entered")
	check_eq(_count("SELECT COUNT(*) FROM worlds;"), 1, "old record preserved")
	var world_id: String = manager.create_world("  Island  ", 98765)
	check(not world_id.is_empty(), "create_world returned an id")

	var worlds: Array[Dictionary] = manager.get_owned_worlds()
	check_eq(worlds.size(), 1, "only the created world is listed (dev world hidden)")
	if worlds.size() == 1:
		check_eq(worlds[0]["world_id"], world_id, "listed world id")
		check_eq(worlds[0]["world_name"], "Island", "world name is trimmed")
		check_eq(int(worlds[0]["seed"]), 98765, "world seed stored")


func test_entering_world_uses_its_seed() -> void:
	manager = _open_manager()
	_register_and_login("olga")
	var world_id: String = manager.create_world("Seeded", 424242)
	check(manager.enter_world(world_id), "enter_world")
	check_eq(manager.get_current_world_seed(), 424242, "current seed is the world's seed")
	check_eq(manager.current_world_id, world_id, "current world id")


func test_progress_is_separate_per_world() -> void:
	manager = _open_manager()
	_register_and_login("pete")
	var world_a: String = manager.create_world("A", 1)
	var world_b: String = manager.create_world("B", 2)

	manager.enter_world(world_a)
	manager.current_account.item_dict["wood"] = 50
	manager.mark_terrain_broken(Vector2i(10, 10))
	check(manager.save_current_account(), "save world A")

	manager.enter_world(world_b)
	check_eq(manager.current_account.item_dict["wood"], 0, "world B starts with no wood")
	check(not manager.is_terrain_broken(Vector2i(10, 10)), "world A's broken terrain not in world B")

	_reopen_manager()
	manager.login_account("pete", PASSWORD)
	manager.enter_world(world_a)
	check_eq(manager.current_account.item_dict["wood"], 50, "world A keeps its wood after reopen")
	check(manager.is_terrain_broken(Vector2i(10, 10)), "world A keeps its broken terrain")


func test_switching_worlds_saves_the_previous_world() -> void:
	manager = _open_manager()
	_register_and_login("quinn")
	var world_a: String = manager.create_world("A", 1)
	var world_b: String = manager.create_world("B", 2)

	manager.enter_world(world_a)
	manager.current_account.item_dict["stone"] = 7  # not saved by hand
	manager.enter_world(world_b)
	manager.enter_world(world_a)
	check_eq(manager.current_account.item_dict["stone"], 7, "progress kept when hopping between worlds")


func test_cannot_enter_another_players_world() -> void:
	manager = _open_manager()
	_register_and_login("rita")
	var ritas_world: String = manager.create_world("Rita's", 5)
	manager.sign_out()

	_register_and_login("sam")
	check(not manager.enter_world(ritas_world), "sam should not be able to load rita's world")
	check_eq(manager.last_error, "This world does not belong to the current account.", "error message")
	check(manager.current_world_id != ritas_world, "sam did not end up in rita's world")


func test_crafted_items_persist_in_the_correct_world() -> void:
	manager = _open_manager()
	check(_register_and_login("crafter"), "register and login")
	var world_a: String = manager.create_world("A", 1)
	var world_b: String = manager.create_world("B", 2)
	check(manager.enter_world(world_a), "enter A")
	var inventory: Dictionary = manager.current_account.item_dict
	inventory["wood"] = 5
	inventory["stone"] = 8
	inventory["fiber"] = 3
	var crafting := preload("res://Scripts/Inventory/crafting.gd").new()
	check(crafting.craft("knife", inventory), "craft a knife")
	for item in ["axe", "string", "bow", "pickaxe", "hoe"]:
		inventory[item] = 2
	check(manager.save_current_account(), "save crafted inventory")
	check(manager.enter_world(world_b), "enter B")
	for item in ["knife", "axe", "string", "bow", "pickaxe", "hoe"]:
		check_eq(manager.current_account.item_dict[item], 0, "no crafted items in B: " + item)
	_reopen_manager()
	check(manager.login_account("crafter", PASSWORD), "log back in")
	check(manager.enter_world(world_a), "reenter A")
	check_eq(manager.current_account.item_dict["knife"], 1, "knife persisted")
	check_eq(manager.current_account.item_dict["wood"], 0, "spent wood persisted")
	check_eq(manager.current_account.item_dict["stone"], 0, "spent stone persisted")
	check_eq(manager.current_account.item_dict["fiber"], 0, "spent fiber persisted")
	for item in ["axe", "string", "bow", "pickaxe", "hoe"]:
		check_eq(manager.current_account.item_dict[item], 2, "item persisted: " + item)


func test_crafting_columns_migrate_existing_world() -> void:
	manager = _open_manager()
	check(_register_and_login("migration"), "register and login")
	var world_id: String = manager.create_world("Old world", 99)
	check(manager.enter_world(world_id), "enter old world")
	manager.current_account.item_dict["wood"] = 12
	check(manager.save_current_account(), "save old wood")
	# Simulate a save from before crafting was added.
	for item in ["knife", "axe", "string", "bow", "pickaxe", "hoe"]:
		check(manager.db.query("ALTER TABLE world_players DROP COLUMN %s;" % item), "remove crafting column: " + item)
	_reopen_manager()
	check(manager.database_ready, "database reopened with migration")
	check(manager.login_account("migration", PASSWORD), "existing account works")
	check(manager.enter_world(world_id), "existing world works")
	check_eq(manager.current_account.item_dict["wood"], 12, "old wood preserved")
	for item in ["knife", "axe", "string", "bow", "pickaxe", "hoe"]:
		check_eq(manager.current_account.item_dict[item], 0, "migrated item starts at zero: " + item)


func test_survival_stats_persist_per_world() -> void:
	manager = _open_manager()
	check(_register_and_login("survivor"), "register and login")
	var world_a: String = manager.create_world("A", 1)
	var world_b: String = manager.create_world("B", 2)
	check(manager.enter_world(world_a), "enter A")
	manager.current_account.survival.take_damage(32)
	manager.current_account.survival.reduce_hunger(41)
	manager.current_account.item_dict["knife"] = 2
	check(manager.save_current_account(), "save survival stats")
	check(manager.enter_world(world_b), "enter B")
	check_eq(manager.current_account.survival.health, 100, "B health starts full")
	check_eq(manager.current_account.survival.hunger, 100, "B hunger starts full")
	_reopen_manager()
	check(manager.login_account("survivor", PASSWORD), "log in after reopening")
	check(manager.enter_world(world_a), "return to A")
	check_eq(manager.current_account.survival.health, 68, "A health persisted")
	check_eq(manager.current_account.survival.hunger, 59, "A hunger persisted")
	check_eq(manager.current_account.item_dict["knife"], 2, "A crafted items preserved")


func test_survival_migration_preserves_existing_inventory() -> void:
	manager = _open_manager()
	check(_register_and_login("old_survivor"), "register and login")
	var world_id: String = manager.create_world("Old world", 99)
	check(manager.enter_world(world_id), "enter old world")
	manager.current_account.item_dict["wood"] = 12
	manager.current_account.item_dict["knife"] = 3
	check(manager.save_current_account(), "save existing items")
	for column in ["health", "hunger"]:
		check(manager.db.query("ALTER TABLE world_players DROP COLUMN %s;" % column), "remove column: " + column)
	_reopen_manager()
	check(manager.database_ready, "database reopened with migration")
	check(manager.login_account("old_survivor", PASSWORD), "old account works")
	check(manager.enter_world(world_id), "old world works")
	check_eq(manager.current_account.item_dict["wood"], 12, "wood preserved")
	check_eq(manager.current_account.item_dict["knife"], 3, "crafted knife preserved")
	check_eq(manager.current_account.survival.health, 100, "migrated health starts full")
	check_eq(manager.current_account.survival.hunger, 100, "migrated hunger starts full")


func test_inventory_layout_persists_per_world() -> void:
	manager = _open_manager()
	check(_register_and_login("slot_mover"), "register and login")
	var world_a: String = manager.create_world("A", 1)
	var world_b: String = manager.create_world("B", 2)
	check(manager.enter_world(world_a), "enter A")
	manager.current_account.item_dict["wood"] = 9
	manager.current_account.inventory_layout.resize(18)
	manager.current_account.inventory_layout[17] = "wood"
	check(manager.save_current_account(), "save layout")
	check(manager.enter_world(world_b), "enter B")
	check_eq(manager.current_account.inventory_layout.size(), 0, "B has no saved layout")
	_reopen_manager()
	check(manager.login_account("slot_mover", PASSWORD), "log back in")
	check(manager.enter_world(world_a), "return to A")
	check_eq(manager.current_account.inventory_layout.size(), 18, "layout length")
	check_eq(manager.current_account.inventory_layout[17], "wood", "moved wood persisted")
	check_eq(manager.current_account.item_dict["wood"], 9, "quantity persisted")


func test_inventory_layout_migration() -> void:
	manager = _open_manager()
	check(_register_and_login("old_layout"), "register and login")
	var world_id: String = manager.create_world("Old world", 99)
	check(manager.enter_world(world_id), "enter old world")
	manager.current_account.item_dict["knife"] = 3
	check(manager.save_current_account(), "save old inventory")
	check(manager.db.query("ALTER TABLE world_players DROP COLUMN inventory_layout;"), "simulate old schema")
	_reopen_manager()
	check(manager.database_ready, "layout migration succeeded")
	check(manager.login_account("old_layout", PASSWORD), "existing account works")
	check(manager.enter_world(world_id), "existing world loads")
	check_eq(manager.current_account.inventory_layout.size(), 0, "old layout defaults empty")
	check_eq(manager.current_account.item_dict["knife"], 3, "old inventory preserved")


func test_run_data_migrates_and_preserves_existing_items() -> void:
	manager = _open_manager()
	check(_register_and_login("old_run"), "register and login")
	var world_id: String = manager.create_world("Old world", 99)
	check(manager.enter_world(world_id), "enter old world")
	manager.current_account.item_dict["knife"] = 2
	manager.current_account.survival.health = 77
	check(manager.save_current_account(), "save old data")
	for column in ["meat", "death_count", "run_ended"]:
		check(manager.db.query("ALTER TABLE world_players DROP COLUMN %s;" % column), "simulate old schema")
	_reopen_manager()
	check(manager.database_ready, "migration succeeded")
	check(manager.login_account("old_run", PASSWORD), "login after migration")
	check(manager.enter_world(world_id), "enter old world again")
	check_eq(manager.current_account.item_dict["knife"], 2, "knife preserved")
	check_eq(manager.current_account.survival.health, 77, "health preserved")
	check_eq(manager.current_account.item_dict["meat"], 0, "meat defaults to zero")
	check_eq(manager.current_account.death_count, 0, "deaths default to zero")
	check(not manager.current_account.run_ended, "existing run stays active")


func test_meat_and_death_are_saved_per_world() -> void:
	manager = _open_manager()
	check(_register_and_login("run_test"), "register and login")
	var world_a: String = manager.create_world("A", 1)
	var world_b: String = manager.create_world("B", 2)
	check(manager.enter_world(world_b), "enter B")
	manager.current_account.item_dict["wood"] = 8
	manager.current_account.item_dict["meat"] = 4
	check(manager.enter_world(world_a), "enter A and save B")
	manager.current_account.item_dict["meat"] = 3
	manager.current_account.item_dict["knife"] = 1
	manager.current_account.position = Vector2i(123, 456)
	manager.current_account.score = 42
	manager.current_account.inventory_layout.append("meat")
	manager.current_account.survival.hunger = 33
	manager.mark_terrain_broken(Vector2i(300, 400))
	check(manager.save_current_account(), "save live run")
	_reopen_manager()
	check(manager.login_account("run_test", PASSWORD), "login again")
	check(manager.enter_world(world_a), "reenter A")
	check_eq(manager.current_account.item_dict["meat"], 3, "meat persisted")
	manager.current_account.end_run()
	manager.current_account.end_run()
	check_eq(manager.current_account.death_count, 1, "death counted only once")
	check(manager.save_current_account(), "save death immediately")
	_reopen_manager()
	check(manager.login_account("run_test", PASSWORD), "login after death")
	check(manager.enter_world(world_a), "reenter dead world")
	var account = manager.current_account
	check(account.run_ended, "dead state persisted")
	check_eq(account.survival.health, 0, "cannot avoid death by reopening")
	check_eq(account.death_count, 1, "death count persisted")
	check_eq(account.position, Vector2i.ZERO, "position reset")
	check_eq(account.score, 0, "run score reset")
	check_eq(account.inventory_layout.size(), 0, "slot arrangement reset")
	for item in account.item_dict:
		check_eq(account.item_dict[item], 0, "lost item: " + item)
	check(manager.is_terrain_broken(Vector2i(300, 400)), "world terrain retained")
	account.start_run()
	check(not account.run_ended, "new run active")
	check_eq(account.survival.health, 100, "new run health restored")
	check_eq(account.survival.hunger, 100, "new run hunger restored")
	check(manager.save_current_account(), "save restart")
	check(manager.enter_world(world_b), "enter unaffected world")
	check_eq(account.item_dict["wood"], 8, "other world's wood retained")
	check_eq(account.item_dict["meat"], 4, "other world's meat retained")
	check_eq(account.death_count, 0, "other world's death count unaffected")
	check(manager.enter_world(world_a), "return to restarted world")
	check(not account.run_ended, "restart persisted")
	check_eq(account.death_count, 1, "death count retained across runs")


func test_profile_totals_and_death_persistence() -> void:
	manager = _open_manager()
	check(_register_and_login("profile_owner"), "register and login")
	var world_a: String = manager.create_world("A", 1)
	var world_b: String = manager.create_world("B", 2)
	check(manager.enter_world(world_a), "enter A")
	var account = manager.current_account
	account.items_gathered = 8
	account.items_crafted = 2
	account.enemies_killed = 3
	account.damage_taken = 60
	account.damage_dealt = 90
	account.food_eaten = 1
	account.record_survival_time(12.5)
	account.end_run()
	check_eq(account.run_seconds, 0.0, "death resets current run time")
	check_eq(account.longest_run_seconds, 12.5, "record survives death")
	check_eq(account.items_gathered, 8, "gathered total survives death")
	account.start_run()
	account.record_survival_time(5.5)
	check(manager.enter_world(world_b), "switch and save A")
	check_eq(account.items_gathered, 0, "world B has independent stats")
	account.items_gathered = 4
	account.record_survival_time(20.0)
	check(manager.save_current_account(), "save B")
	_reopen_manager()
	check(manager.login_account("profile_owner", PASSWORD), "login after reopen")
	var profile: Dictionary = manager.get_current_profile()
	check_eq(int(profile.get("deaths", -1)), 1, "existing death included")
	check_eq(int(profile.get("items_gathered", -1)), 12, "total across worlds")
	check_eq(int(profile.get("items_crafted", -1)), 2, "crafted total")
	check_eq(int(profile.get("enemies_killed", -1)), 3, "kills total")
	check_eq(int(profile.get("damage_taken", -1)), 60, "damage taken total")
	check_eq(int(profile.get("damage_dealt", -1)), 90, "damage dealt total")
	check_eq(int(profile.get("food_eaten", -1)), 1, "food total")
	check_eq(float(profile.get("survival_seconds", -1)), 38.0, "total alive seconds")
	check_eq(float(profile.get("longest_run_seconds", -1)), 20.0, "longest, not sum")
	check_eq(int(profile.get("worlds_created", -1)), 2, "hidden world excluded from count")
	check(manager.enter_world(world_a), "resume A")
	check_eq(manager.current_account.run_seconds, 5.5, "run time continues across sessions")
	manager.current_account.record_survival_time(8.0)
	check_eq(manager.current_account.longest_run_seconds, 13.5, "resumed run can beat record")
	check(manager.save_current_account(), "save resumed run")
	manager.sign_out()
	check(manager.get_current_profile().is_empty(), "signed-out profile blocked")
	check(_register_and_login("other_player"), "second account")
	profile = manager.get_current_profile()
	check_eq(int(profile.get("items_gathered", -1)), 0, "other account has no first player stats")
	check_eq(int(profile.get("deaths", -1)), 0, "deaths isolated")


func test_profile_columns_migrate_old_world() -> void:
	manager = _open_manager()
	check(_register_and_login("old_profile"), "register and login")
	var world_id: String = manager.create_world("Old", 5)
	check(manager.enter_world(world_id), "enter world")
	manager.current_account.item_dict["wood"] = 19
	manager.current_account.death_count = 4
	manager.current_account.survival.health = 75
	check(manager.save_current_account(), "save old progress")
	for column in ["items_gathered", "items_crafted", "enemies_killed", "damage_taken", "damage_dealt", "food_eaten", "survival_seconds", "run_seconds", "longest_run_seconds"]:
		check(manager.db.query("ALTER TABLE world_players DROP COLUMN %s;" % column), "simulate old schema")
	_reopen_manager()
	check(manager.database_ready, "migration succeeds")
	check(manager.login_account("old_profile", PASSWORD), "login")
	check(manager.enter_world(world_id), "load old world")
	check_eq(manager.current_account.item_dict["wood"], 19, "inventory preserved")
	check_eq(manager.current_account.survival.health, 75, "health preserved")
	var profile: Dictionary = manager.get_current_profile()
	check_eq(int(profile.get("deaths", -1)), 4, "old deaths preserved")
	check_eq(int(profile.get("items_gathered", -1)), 0, "new stat begins at zero")
	check_eq(float(profile.get("survival_seconds", -1)), 0.0, "new time begins at zero")


# Provision the admin directly in the disposable database, like the local tool.
func _promote_test_admin(username: String) -> void:
	check(manager.db.query_with_bindings("UPDATE players SET role = 'admin' WHERE username = ?;", [username]), "provision test admin")


func test_admin_role_migration_preserves_account_and_progress() -> void:
	manager = _open_manager()
	check(_register_and_login("old_player"), "register old player")
	var world: String = manager.create_world("Old world", 9)
	check(manager.enter_world(world), "enter world")
	manager.current_account.item_dict["wood"] = 11
	check(manager.save_current_account(), "save world")
	check(manager.db.query("ALTER TABLE players DROP COLUMN role;"), "simulate old schema")
	_reopen_manager()
	check(manager.database_ready, "role migration succeeded")
	check(manager.login_account("old_player", PASSWORD), "old credentials work")
	check_eq(manager.current_player.get("role"), "player", "existing account defaults to player")
	check(manager.enter_world(world), "load existing world")
	check_eq(manager.current_account.item_dict["wood"], 11, "existing resources retained")


func test_admin_methods_deny_regular_and_signed_out_accounts() -> void:
	manager = _open_manager()
	check(_register_and_login("regular"), "register and login")
	var regular_world: String = manager.create_world("Regular world", 6)
	check(manager.enter_world(regular_world), "enter world")
	var uid: String = manager.get_current_player_uid()
	var world: String = manager.current_world_id
	check(not manager.is_admin(), "regular account cannot administer")
	check(manager.admin_list_accounts().is_empty(), "cannot list accounts")
	check(manager.admin_get_profile(uid).is_empty(), "cannot use admin profile query")
	check(manager.admin_list_worlds(uid).is_empty(), "cannot use admin world query")
	check(not manager.admin_rename_account(uid, "new_name"), "cannot use admin rename")
	check(not manager.admin_set_resources(uid, world, 10, 20, 30, 40), "cannot edit resources")
	manager.current_player["role"] = "admin"
	check(not manager.is_admin(), "changing cached role does not grant access")
	manager.sign_out()
	check(manager.admin_list_accounts().is_empty(), "signed-out user cannot list accounts")
	check(not manager.admin_set_resources(uid, world, 1, 2, 3, 4), "signed-out user cannot edit resources")


func test_admin_can_read_and_edit_only_selected_saved_world() -> void:
	manager = _open_manager()
	check(_register_and_login("survivor"), "register survivor")
	var uid: String = manager.get_current_player_uid()
	var a: String = manager.create_world("A", 1)
	var b: String = manager.create_world("B", 2)
	var unvisited: String = manager.create_world("Unvisited", 3)
	check(manager.enter_world(a), "enter A")
	manager.current_account.item_dict["wood"] = 7
	manager.current_account.items_gathered = 7
	check(manager.enter_world(b), "enter B and save A")
	manager.current_account.item_dict["wood"] = 9
	check(manager.save_current_account(), "save B")
	manager.sign_out()
	check(_register_and_login("administrator"), "register administrator")
	_promote_test_admin("administrator")
	check(manager.login_account("administrator", PASSWORD), "admin login")
	check(manager.is_admin(), "admin role is recognized")
	var admin_world: String = manager.create_world("Admin world", 4)
	check(manager.enter_world(admin_world), "enter admin world")
	var accounts: Array = manager.admin_list_accounts()
	check_eq(accounts.size(), 2, "admin sees both accounts")
	for account in accounts:
		check(not account.has("password_hash") and not account.has("password_salt"), "no credential data exposed")
	var profile: Dictionary = manager.admin_get_profile(uid)
	check_eq(int(profile.get("items_gathered", -1)), 7, "admin sees survivor totals")
	check_eq(int(profile.get("worlds_created", -1)), 3, "created world count")
	check_eq(manager.admin_list_worlds(uid).size(), 3, "includes unvisited real worlds only")
	check(not manager.admin_set_resources(uid, unvisited, 1, 2, 3, 4), "cannot edit unvisited world")
	check(not manager.admin_set_resources(uid, a, -1, 0, 0, 0), "negative resource rejected")
	check(not manager.admin_set_resources(uid, manager.current_world_id, 1, 2, 3, 4), "mismatched owner rejected")
	check(not manager.admin_rename_account(uid, "administrator"), "duplicate username rejected")
	check(manager.admin_rename_account(uid, "renamed"), "admin renames survivor")
	check(manager.admin_set_resources(uid, a, 21, 22, 23, 24), "admin edits A")
	_reopen_manager()
	check(manager.login_account("renamed", PASSWORD), "renamed account still logs in")
	check(manager.enter_world(a), "load edited world")
	check_eq(manager.current_account.item_dict["wood"], 21, "edited wood persisted")
	check_eq(manager.current_account.item_dict["stone"], 22, "edited stone persisted")
	check_eq(manager.current_account.item_dict["fiber"], 23, "edited fiber persisted")
	check_eq(manager.current_account.item_dict["meat"], 24, "edited meat persisted")
	check_eq(manager.current_account.items_gathered, 7, "lifetime stats not inflated")
	check(manager.enter_world(b), "load unrelated world")
	check_eq(manager.current_account.item_dict["wood"], 9, "B unchanged")


func test_admin_edit_own_session_and_revocation() -> void:
	manager = _open_manager()
	check(_register_and_login("owner"), "register owner")
	_promote_test_admin("owner")
	check(manager.login_account("owner", PASSWORD), "admin logs in")
	var owned_world: String = manager.create_world("Own world", 5)
	check(manager.enter_world(owned_world), "enter own world")
	var uid: String = manager.get_current_player_uid()
	var world: String = manager.current_world_id
	check(manager.admin_set_resources(uid, world, 5, 6, 7, 8), "edit active own world")
	check_eq(manager.current_account.item_dict["wood"], 5, "active session updated")
	check(manager.admin_rename_account(uid, "new_owner"), "rename self")
	check_eq(manager.current_account.username, "new_owner", "active username updated")
	check(manager.save_current_account(), "save active session")
	check(manager.reload_current_account(), "reload active save")
	check_eq(manager.current_account.item_dict["meat"], 8, "own save not overwritten")
	manager.current_account.end_run()
	check(manager.save_current_account(), "save dead run")
	check(not manager.admin_set_resources(uid, world, 1, 2, 3, 4), "cannot refill dead run")
	check(manager.db.query_with_bindings("UPDATE players SET role = 'player' WHERE player_uid = ?;", [uid]), "revoke role")
	check(not manager.is_admin(), "permission revoked without re-login")
	check(manager.admin_list_accounts().is_empty(), "revoked role cannot read accounts")
