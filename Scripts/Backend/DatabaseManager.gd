extends Node

# DatabaseManager autoload: handles accounts, world saves and admin access.
# Account UIDs stay the same even when usernames change.
# Login selects an account; entering a world loads its separate progress.

@export var db_path: String = "user://last_chance_survivor.db"

var db: SQLite
var database_ready: bool = false
var last_error: String = ""
var current_player: Dictionary = {}
var current_account: Game_Data.User_Account = null
var current_world_id: String = ""
var current_world_seed: int = 1234


func _ready() -> void:
	db = SQLite.new()
	db.path = db_path

	if not db.open_db():
		last_error = "Could not open the database."
		push_error(last_error + " " + db.error_message)
		return

	if not _prepare_tables():
		db.close_db()
		return

	database_ready = true
	print("Database opened: ", ProjectSettings.globalize_path(db_path))


func _prepare_tables() -> bool:
	# Create missing tables, then add newer columns to existing saves.
	if not db.query("PRAGMA foreign_keys = ON;"):
		last_error = "Could not enable database foreign keys."
		return false

	# Account identity, world ownership, per-world player progress and harvested objects.
	var statements = [
		"""
		CREATE TABLE IF NOT EXISTS players (
			id INTEGER PRIMARY KEY AUTOINCREMENT,
			player_uid TEXT NOT NULL UNIQUE,
			username TEXT NOT NULL UNIQUE,
			password_hash TEXT NOT NULL,
			password_salt TEXT NOT NULL,
			role TEXT NOT NULL DEFAULT 'player' CHECK(role IN ('player', 'admin'))
		);
		""",
		"""
		CREATE TABLE IF NOT EXISTS worlds (
			world_id TEXT PRIMARY KEY,
			owner_uid TEXT NOT NULL REFERENCES players(player_uid),
			world_name TEXT NOT NULL,
			seed INTEGER NOT NULL,
			is_development INTEGER NOT NULL DEFAULT 0,
			created_at INTEGER NOT NULL DEFAULT (strftime('%s', 'now'))
		);
		""",
		"""
		CREATE TABLE IF NOT EXISTS world_players (
			world_id TEXT NOT NULL REFERENCES worlds(world_id) ON DELETE CASCADE,
			player_uid TEXT NOT NULL,
			level INTEGER NOT NULL DEFAULT 1,
			coins INTEGER NOT NULL DEFAULT 0,
			score INTEGER NOT NULL DEFAULT 0,
			pos_x INTEGER NOT NULL DEFAULT 0,
			pos_y INTEGER NOT NULL DEFAULT 0,
			wood INTEGER NOT NULL DEFAULT 0,
			stone INTEGER NOT NULL DEFAULT 0,
			fiber INTEGER NOT NULL DEFAULT 0,
			knife INTEGER NOT NULL DEFAULT 0,
			axe INTEGER NOT NULL DEFAULT 0,
			string INTEGER NOT NULL DEFAULT 0,
			bow INTEGER NOT NULL DEFAULT 0,
			pickaxe INTEGER NOT NULL DEFAULT 0,
			hoe INTEGER NOT NULL DEFAULT 0,
			health INTEGER NOT NULL DEFAULT 100,
			hunger INTEGER NOT NULL DEFAULT 100,
			meat INTEGER NOT NULL DEFAULT 0,
			death_count INTEGER NOT NULL DEFAULT 0,
			run_ended INTEGER NOT NULL DEFAULT 0,
			items_gathered INTEGER NOT NULL DEFAULT 0,
			items_crafted INTEGER NOT NULL DEFAULT 0,
			enemies_killed INTEGER NOT NULL DEFAULT 0,
			damage_taken INTEGER NOT NULL DEFAULT 0,
			damage_dealt INTEGER NOT NULL DEFAULT 0,
			food_eaten INTEGER NOT NULL DEFAULT 0,
			survival_seconds REAL NOT NULL DEFAULT 0,
			run_seconds REAL NOT NULL DEFAULT 0,
			longest_run_seconds REAL NOT NULL DEFAULT 0,
			inventory_layout TEXT NOT NULL DEFAULT '[]',
			PRIMARY KEY (world_id, player_uid)
		);
		""",
		"""
		CREATE TABLE IF NOT EXISTS world_terrain_changes (
			world_id TEXT NOT NULL REFERENCES worlds(world_id) ON DELETE CASCADE,
			terrain_key TEXT NOT NULL,
			pos_x INTEGER NOT NULL,
			pos_y INTEGER NOT NULL,
			PRIMARY KEY (world_id, terrain_key)
		);
		"""
	]

	for sql in statements:
		if not db.query(sql):
			last_error = "Could not prepare database tables."
			push_error(last_error + " " + db.error_message)
			return false

	# CREATE TABLE IF NOT EXISTS does not update existing table schemas.
	return _ensure_crafting_columns() and _ensure_survival_columns() and _ensure_inventory_layout_column() and _ensure_run_columns() and _ensure_profile_columns() and _ensure_role_column()


func _ensure_crafting_columns() -> bool:
	if not db.query("PRAGMA table_info(world_players);"):
		last_error = "Could not inspect world inventory."
		return false

	var columns: Array[String] = []
	for row in db.query_result:
		columns.append(str(row["name"]))

	# Old saves start with zero of each newly added item.
	for column in ["knife", "axe", "string", "bow", "pickaxe", "hoe"]:
		if column in columns:
			continue
		if not db.query("ALTER TABLE world_players ADD COLUMN %s INTEGER NOT NULL DEFAULT 0;" % column):
			last_error = "Could not update world inventory."
			push_error(last_error + " " + db.error_message)
			return false
	return true


# Older saves start with full health and hunger.
func _ensure_survival_columns() -> bool:
	if not db.query("PRAGMA table_info(world_players);"):
		last_error = "Could not inspect survival stats."
		return false

	var columns: Array[String] = []
	for row in db.query_result:
		columns.append(str(row["name"]))

	for column in ["health", "hunger"]:
		if column in columns:
			continue
		if not db.query("ALTER TABLE world_players ADD COLUMN %s INTEGER NOT NULL DEFAULT 100;" % column):
			last_error = "Could not update survival stats."
			push_error(last_error + " " + db.error_message)
			return false
	return true


# Slot order is saved separately from item quantities as a JSON array.
func _ensure_inventory_layout_column() -> bool:
	if not db.query("PRAGMA table_info(world_players);"):
		last_error = "Could not inspect inventory layout."
		return false
	for row in db.query_result:
		if str(row["name"]) == "inventory_layout":
			return true
	if not db.query("ALTER TABLE world_players ADD COLUMN inventory_layout TEXT NOT NULL DEFAULT '[]';"):
		last_error = "Could not update inventory layout."
		push_error(last_error + " " + db.error_message)
		return false
	return true


func _ensure_run_columns() -> bool:
	if not db.query("PRAGMA table_info(world_players);"):
		last_error = "Could not inspect run data."
		return false
	var columns: Array[String] = []
	for row in db.query_result:
		columns.append(str(row["name"]))
	for column in ["meat", "death_count", "run_ended"]:
		if column not in columns:
			if not db.query("ALTER TABLE world_players ADD COLUMN %s INTEGER NOT NULL DEFAULT 0;" % column):
				last_error = "Could not update run data."
				push_error(last_error + " " + db.error_message)
				return false
	return true


func _ensure_profile_columns() -> bool:
	if not db.query("PRAGMA table_info(world_players);"):
		last_error = "Could not inspect profile statistics."
		return false
	var columns: Array[String] = []
	for row in db.query_result:
		columns.append(str(row["name"]))
	var counters = ["items_gathered", "items_crafted", "enemies_killed", "damage_taken", "damage_dealt", "food_eaten"]
	var durations = ["survival_seconds", "run_seconds", "longest_run_seconds"]
	for column in counters + durations:
		if column in columns:
			continue
		var column_type: String = "INTEGER" if column in counters else "REAL"
		if not db.query("ALTER TABLE world_players ADD COLUMN %s %s NOT NULL DEFAULT 0;" % [column, column_type]):
			last_error = "Could not update profile statistics."
			push_error(last_error + " " + db.error_message)
			return false
	return true


# Existing accounts and new registrations default to regular players.
func _ensure_role_column() -> bool:
	if not db.query("PRAGMA table_info(players);"):
		last_error = "Could not inspect account roles."
		return false
	for row in db.query_result:
		if str(row["name"]) == "role":
			return true
	if not db.query("ALTER TABLE players ADD COLUMN role TEXT NOT NULL DEFAULT 'player' CHECK(role IN ('player', 'admin'));"):
		last_error = "Could not add account roles."
		return false
	return true


# Lifetime totals include old testing saves, but the world count excludes them.
func get_current_profile() -> Dictionary:
	last_error = ""
	if not database_ready or not is_signed_in():
		last_error = "Sign in to view your profile."
		return {}
	return _profile_for(current_player)


func _profile_for(account: Dictionary) -> Dictionary:
	var uid: String = str(account["player_uid"])
	var sql = """
		SELECT COALESCE(SUM(death_count), 0) AS deaths,
			COALESCE(SUM(items_gathered), 0) AS items_gathered,
			COALESCE(SUM(items_crafted), 0) AS items_crafted,
			COALESCE(SUM(enemies_killed), 0) AS enemies_killed,
			COALESCE(SUM(damage_taken), 0) AS damage_taken,
			COALESCE(SUM(damage_dealt), 0) AS damage_dealt,
			COALESCE(SUM(food_eaten), 0) AS food_eaten,
			COALESCE(SUM(survival_seconds), 0) AS survival_seconds,
			COALESCE(MAX(longest_run_seconds), 0) AS longest_run_seconds
		FROM world_players WHERE player_uid = ?;
	"""
	if not db.query_with_bindings(sql, [uid]):
		last_error = "Could not load profile statistics."
		return {}
	# Copy the result before the next query replaces it.
	var profile: Dictionary = db.query_result[0].duplicate(true)
	var world_sql = "SELECT COUNT(*) AS worlds_created FROM worlds WHERE owner_uid = ? AND is_development = 0;"
	if not db.query_with_bindings(world_sql, [uid]):
		last_error = "Could not load the world count."
		return {}
	profile["worlds_created"] = int(db.query_result[0]["worlds_created"])
	profile["username"] = account["username"]
	profile["account_id"] = account["id"]
	return profile


func check_password(password: String) -> String:
	if password.length() < 8:
		return "passwords must be at least 8 characters"
	if password.to_lower() == password:
		return "password must contain a capital letter"
	return "good"


func register_account(username: String, password: String) -> bool:
	last_error = ""
	username = username.strip_edges()

	if not database_ready:
		last_error = "Database is not ready."
		return false
	if username.is_empty():
		last_error = "Enter a username."
		return false
	if check_password(password) != "good":
		last_error = check_password(password)
		return false

	# Generate a permanent account ID and a separate password salt.
	var uid: String = Crypto.new().generate_random_bytes(16).hex_encode()
	var salt: String = Crypto.new().generate_random_bytes(16).hex_encode()
	var password_hash: String = _hash_password(password, salt)
	var sql = "INSERT OR IGNORE INTO players (player_uid, username, password_hash, password_salt) VALUES (?, ?, ?, ?);"

	if not db.query_with_bindings(sql, [uid, username, password_hash, salt]):
		last_error = "Could not create account."
		push_error(last_error + " " + db.error_message)
		return false

	# INSERT OR IGNORE can succeed without inserting a duplicate username.
	if not db.query("SELECT changes() AS inserted;"):
		last_error = "Could not verify account creation."
		return false
	if db.query_result.is_empty() or int(db.query_result[0]["inserted"]) == 0:
		last_error = "That username is already taken."
		return false

	return true


func login_account(username: String, password: String) -> bool:
	sign_out()
	last_error = "Incorrect username or password."

	if not database_ready:
		last_error = "Database is not ready."
		return false

	var sql = "SELECT password_hash, password_salt FROM players WHERE username = ?;"
	if not db.query_with_bindings(sql, [username.strip_edges()]):
		last_error = "Could not check login details."
		return false
	if db.query_result.is_empty():
		return false

	var saved_hash: String = str(db.query_result[0]["password_hash"])
	var salt: String = str(db.query_result[0]["password_salt"])
	var typed_hash: String = _hash_password(password, salt)
	if not Crypto.new().constant_time_compare(saved_hash.hex_decode(), typed_hash.hex_decode()):
		return false

	current_player = get_player(username)
	if current_player.is_empty():
		last_error = "Could not load account."
		return false

	# World-specific progress is loaded only after world selection.
	current_account = Game_Data.User_Account.new(str(current_player["username"]), "")

	last_error = ""
	return true


func get_player(username: String) -> Dictionary:
	if not database_ready:
		return {}
	var sql = "SELECT id, player_uid, username, role FROM players WHERE username = ?;"
	if not db.query_with_bindings(sql, [username.strip_edges()]):
		push_error("Player lookup failed: " + db.error_message)
		return {}
	if db.query_result.is_empty():
		return {}
	return db.query_result[0].duplicate(true)


func get_player_by_uid(player_uid: String) -> Dictionary:
	if not database_ready or player_uid.is_empty():
		return {}
	var sql = "SELECT id, player_uid, username, role FROM players WHERE player_uid = ?;"
	if not db.query_with_bindings(sql, [player_uid]):
		push_error("Player UID lookup failed: " + db.error_message)
		return {}
	if db.query_result.is_empty():
		return {}
	return db.query_result[0].duplicate(true)


func get_current_player_uid() -> String:
	return str(current_player.get("player_uid", ""))


func is_signed_in() -> bool:
	return current_account != null and not current_player.is_empty()


func rename_current_account(new_username: String) -> bool:
	last_error = ""
	if not database_ready or not is_signed_in():
		last_error = "Sign in before changing your username."
		return false

	new_username = new_username.strip_edges()
	if new_username.is_empty():
		last_error = "Enter a username."
		return false
	if new_username == str(current_player["username"]):
		return true

	var sql = "UPDATE OR IGNORE players SET username = ? WHERE player_uid = ?;"
	if not db.query_with_bindings(sql, [new_username, get_current_player_uid()]):
		last_error = "Could not change username."
		return false
	if not db.query("SELECT changes() AS updated;"):
		last_error = "Could not verify username change."
		return false
	if db.query_result.is_empty() or int(db.query_result[0]["updated"]) == 0:
		last_error = "That username is already taken."
		return false

	current_account.username = new_username
	current_player = get_player_by_uid(get_current_player_uid())
	return not current_player.is_empty()


func create_world(world_name: String, seed: int) -> String:
	# Create a world without entering it.
	last_error = ""
	if not database_ready or not is_signed_in():
		last_error = "Sign in before creating a world."
		return ""
	world_name = world_name.strip_edges()
	if world_name.is_empty():
		last_error = "Enter a world name."
		return ""

	var world_id: String = Crypto.new().generate_random_bytes(16).hex_encode()
	var sql = "INSERT INTO worlds (world_id, owner_uid, world_name, seed) VALUES (?, ?, ?, ?);"
	if not db.query_with_bindings(sql, [world_id, get_current_player_uid(), world_name, seed]):
		last_error = "Could not create world."
		push_error(last_error + " " + db.error_message)
		return ""
	return world_id


func get_owned_worlds() -> Array[Dictionary]:
	# Keep legacy development saves out of the normal world list.
	var worlds: Array[Dictionary] = []
	if not database_ready or not is_signed_in():
		return worlds
	var sql = "SELECT world_id, world_name, seed, created_at FROM worlds WHERE owner_uid = ? AND is_development = 0 ORDER BY created_at DESC;"
	if not db.query_with_bindings(sql, [get_current_player_uid()]):
		push_error("Could not list worlds: " + db.error_message)
		return worlds
	for row in db.query_result:
		worlds.append(row.duplicate(true))
	return worlds


func enter_world(world_id: String) -> bool:
	# Check ownership before loading a local world.
	last_error = ""
	if not database_ready or not is_signed_in():
		last_error = "Sign in before loading a world."
		return false

	var sql = "SELECT world_id, seed FROM worlds WHERE world_id = ? AND owner_uid = ? AND is_development = 0;"
	if not db.query_with_bindings(sql, [world_id, get_current_player_uid()]):
		last_error = "Could not look up world."
		return false
	if db.query_result.is_empty():
		last_error = "This world does not belong to the current account."
		return false
	var world_seed: int = int(db.query_result[0]["seed"])

	# Save the previous world before switching.
	if not current_world_id.is_empty() and current_world_id != world_id:
		if not save_current_account():
			return false

	# A new world gets a default player record on its first visit.
	var membership_sql = "INSERT OR IGNORE INTO world_players (world_id, player_uid) VALUES (?, ?);"
	if not db.query_with_bindings(membership_sql, [world_id, get_current_player_uid()]):
		last_error = "Could not prepare player for world."
		return false

	var progress_sql = "SELECT score, pos_x, pos_y, wood, stone, fiber, knife, axe, string, bow, pickaxe, hoe, health, hunger, inventory_layout, meat, death_count, run_ended, items_gathered, items_crafted, enemies_killed, damage_taken, damage_dealt, food_eaten, survival_seconds, run_seconds, longest_run_seconds FROM world_players WHERE world_id = ? AND player_uid = ?;"
	if not db.query_with_bindings(progress_sql, [world_id, get_current_player_uid()]):
		last_error = "Could not load player progress."
		return false
	if db.query_result.is_empty():
		last_error = "Player progress is missing."
		return false
	var progress: Dictionary = db.query_result[0].duplicate(true)

	var terrain_sql = "SELECT pos_x, pos_y FROM world_terrain_changes WHERE world_id = ?;"
	if not db.query_with_bindings(terrain_sql, [world_id]):
		last_error = "Could not load harvested terrain."
		return false
	var terrain_rows: Array = db.query_result.duplicate(true)

	# Only switch the active world after all required records have loaded.
	if current_world_id != world_id:
		_clear_chunk_caches()
	current_world_id = world_id
	current_world_seed = world_seed
	current_account.score = int(progress["score"])
	current_account.death_count = int(progress["death_count"])
	current_account.items_gathered = int(progress["items_gathered"])
	current_account.items_crafted = int(progress["items_crafted"])
	current_account.enemies_killed = int(progress["enemies_killed"])
	current_account.damage_taken = int(progress["damage_taken"])
	current_account.damage_dealt = int(progress["damage_dealt"])
	current_account.food_eaten = int(progress["food_eaten"])
	current_account.survival_seconds = float(progress["survival_seconds"])
	current_account.run_seconds = float(progress["run_seconds"])
	current_account.longest_run_seconds = float(progress["longest_run_seconds"])
	current_account.run_ended = int(progress["run_ended"]) != 0
	current_account.survival.reset_timers()
	current_account.survival.health = int(progress["health"])
	current_account.survival.hunger = int(progress["hunger"])
	current_account.inventory_layout.clear()
	# Limit loaded slot data to the inventory's 18 slots.
	var saved_layout: Variant = JSON.parse_string(str(progress["inventory_layout"]))
	if saved_layout is Array:
		for item in saved_layout:
			if current_account.inventory_layout.size() >= 18:
				break
			current_account.inventory_layout.append(str(item) if item is String else "")
	current_account.position = Vector2i(int(progress["pos_x"]), int(progress["pos_y"]))
	current_account.item_dict["wood"] = int(progress["wood"])
	current_account.item_dict["stone"] = int(progress["stone"])
	current_account.item_dict["fiber"] = int(progress["fiber"])
	current_account.item_dict["knife"] = int(progress["knife"])
	current_account.item_dict["axe"] = int(progress["axe"])
	current_account.item_dict["string"] = int(progress["string"])
	current_account.item_dict["bow"] = int(progress["bow"])
	current_account.item_dict["pickaxe"] = int(progress["pickaxe"])
	current_account.item_dict["hoe"] = int(progress["hoe"])
	current_account.item_dict["meat"] = int(progress["meat"])
	current_account.broken_terrain.clear()
	for row in terrain_rows:
		var pos = Vector2i(int(row["pos_x"]), int(row["pos_y"]))
		current_account.broken_terrain[pos] = true

	return true


func get_current_world_seed() -> int:
	return current_world_seed


func save_current_account() -> bool:
	# Save progress to the current account's active world.
	last_error = ""
	if not database_ready or not is_signed_in() or current_world_id.is_empty():
		last_error = "No signed-in player and world to save."
		return false

	# Save player progress and harvested terrain together, or roll both back.
	if not db.query("BEGIN TRANSACTION;"):
		last_error = "Could not begin saving."
		return false

	var sql = """
		UPDATE world_players SET score = ?, pos_x = ?, pos_y = ?,
			wood = ?, stone = ?, fiber = ?, knife = ?, axe = ?, string = ?,
			bow = ?, pickaxe = ?, hoe = ?, health = ?, hunger = ?, inventory_layout = ?, meat = ?, death_count = ?, run_ended = ?,
			items_gathered = ?, items_crafted = ?, enemies_killed = ?, damage_taken = ?, damage_dealt = ?, food_eaten = ?, survival_seconds = ?, run_seconds = ?, longest_run_seconds = ? WHERE world_id = ? AND player_uid = ?;
	"""
	# The values must follow the same order as the SQL placeholders.
	var values = [
		current_account.score,
		current_account.position.x,
		current_account.position.y,
		current_account.item_dict.get("wood", 0),
		current_account.item_dict.get("stone", 0),
		current_account.item_dict.get("fiber", 0),
		current_account.item_dict.get("knife", 0),
		current_account.item_dict.get("axe", 0),
		current_account.item_dict.get("string", 0),
		current_account.item_dict.get("bow", 0),
		current_account.item_dict.get("pickaxe", 0),
		current_account.item_dict.get("hoe", 0),
		current_account.survival.health,
		current_account.survival.hunger,
		JSON.stringify(current_account.inventory_layout),
		current_account.item_dict.get("meat", 0),
		current_account.death_count,
		int(current_account.run_ended),
		current_account.items_gathered,
		current_account.items_crafted,
		current_account.enemies_killed,
		current_account.damage_taken,
		current_account.damage_dealt,
		current_account.food_eaten,
		current_account.survival_seconds,
		current_account.run_seconds,
		current_account.longest_run_seconds,
		current_world_id,
		get_current_player_uid()
	]
	if not db.query_with_bindings(sql, values):
		db.query("ROLLBACK;")
		last_error = "Could not save player progress."
		push_error(last_error + " " + db.error_message)
		return false

	var terrain_sql = "INSERT OR IGNORE INTO world_terrain_changes (world_id, terrain_key, pos_x, pos_y) VALUES (?, ?, ?, ?);"
	for pos in current_account.broken_terrain:
		if not db.query_with_bindings(terrain_sql, [current_world_id, _terrain_key(pos), pos.x, pos.y]):
			db.query("ROLLBACK;")
			last_error = "Could not save harvested terrain."
			push_error(last_error + " " + db.error_message)
			return false

	if not db.query("COMMIT;"):
		db.query("ROLLBACK;")
		last_error = "Could not finish saving."
		return false

	return true


func reload_current_account() -> bool:
	if not is_signed_in() or current_world_id.is_empty():
		return false
	return enter_world(current_world_id)


func is_terrain_broken(world_pos: Vector2i) -> bool:
	return current_account != null and current_account.broken_terrain.has(world_pos)


func mark_terrain_broken(world_pos: Vector2i) -> void:
	# Saved to world_terrain_changes when save_current_account() runs.
	if current_account != null and not current_world_id.is_empty():
		current_account.broken_terrain[world_pos] = true


func _terrain_key(world_pos: Vector2i) -> String:
	# Use world coordinates as the persistent key for harvested objects.
	return "pos:%d:%d" % [world_pos.x, world_pos.y]


# Clear session state. Callers must save active progress before signing out.
func sign_out() -> void:
	current_player = {}
	current_account = null
	current_world_id = ""
	current_world_seed = Game_Data.seed
	_clear_chunk_caches()


func _clear_chunk_caches() -> void:
	# The world scene itself must still be reloaded when entering another world.
	Game_Data.loaded_chunks.clear()
	Game_Data.rendered_chunks.clear()


func _hash_password(password: String, salt: String) -> String:
	# Salted SHA-256 is used for this local prototype, not production authentication.
	return (salt + ":" + password).sha256_text()


func _exit_tree() -> void:
	if db != null and database_ready:
		db.close_db()


# Read the current role from SQLite rather than trusting the menu or cached session.
func is_admin() -> bool:
	if not database_ready or not is_signed_in():
		return false
	var account := get_player_by_uid(get_current_player_uid())
	return str(account.get("role", "player")) == "admin"


func _require_admin() -> bool:
	last_error = ""
	if not is_admin():
		last_error = "Administrator access required."
		return false
	return true


func admin_list_accounts() -> Array[Dictionary]:
	var accounts: Array[Dictionary] = []
	if not _require_admin():
		return accounts
	if not db.query("SELECT id, player_uid, username, role FROM players ORDER BY username COLLATE NOCASE, id;"):
		last_error = "Could not list accounts."
		return accounts
	for row in db.query_result:
		accounts.append(row.duplicate(true))
	return accounts


func admin_get_profile(uid: String) -> Dictionary:
	if not _require_admin():
		return {}
	var account := get_player_by_uid(uid)
	if account.is_empty():
		last_error = "Account not found."
		return {}
	var profile := _profile_for(account)
	if not profile.is_empty():
		profile["role"] = account["role"]
	return profile


func admin_list_worlds(uid: String) -> Array[Dictionary]:
	var worlds: Array[Dictionary] = []
	if not _require_admin():
		return worlds
	var sql = """
		SELECT w.world_id, w.world_name, w.seed, w.is_development,
			p.player_uid IS NOT NULL AS has_save, p.wood, p.stone, p.fiber,
			p.meat, p.death_count, p.run_ended, p.health
		FROM worlds w LEFT JOIN world_players p
			ON p.world_id = w.world_id AND p.player_uid = w.owner_uid
		WHERE w.owner_uid = ? AND w.is_development = 0 ORDER BY w.created_at DESC;
	"""
	if not db.query_with_bindings(sql, [uid]):
		last_error = "Could not load worlds."
		return worlds
	for row in db.query_result:
		worlds.append(row.duplicate(true))
	return worlds


func admin_rename_account(uid: String, new_username: String) -> bool:
	if not _require_admin():
		return false
	new_username = new_username.strip_edges()
	if new_username.is_empty():
		last_error = "Enter a username."
		return false
	var account := get_player_by_uid(uid)
	if account.is_empty():
		last_error = "Account not found."
		return false
	if new_username == str(account["username"]):
		return true
	var sql = "UPDATE OR IGNORE players SET username = ? WHERE player_uid = ?;"
	if not db.query_with_bindings(sql, [new_username, uid]):
		last_error = "Could not rename account."
		return false
	if not db.query("SELECT changes() AS updated;"):
		last_error = "Could not verify username change."
		return false
	if int(db.query_result[0]["updated"]) != 1:
		last_error = "That username is already taken."
		return false
	if uid == get_current_player_uid():
		current_player["username"] = new_username
		current_account.username = new_username
	return true


func admin_set_resources(uid: String, world_id: String, wood: int, stone: int, fiber: int, meat: int) -> bool:
	if not _require_admin():
		return false
	for amount in [wood, stone, fiber, meat]:
		if amount < 0 or amount > 999999:
			last_error = "Resource amounts must be between 0 and 999999."
			return false
	# Only edit living saves owned by the selected player; do not restore dead runs.
	var sql = """
		UPDATE world_players SET wood = ?, stone = ?, fiber = ?, meat = ?
		WHERE world_id = ? AND player_uid = ? AND run_ended = 0 AND health > 0
		AND EXISTS (SELECT 1 FROM worlds WHERE world_id = ? AND owner_uid = ? AND is_development = 0);
	"""
	if not db.query_with_bindings(sql, [wood, stone, fiber, meat, world_id, uid, world_id, uid]):
		last_error = "Could not update resources."
		return false
	if not db.query("SELECT changes() AS updated;"):
		last_error = "Could not verify resource update."
		return false
	if int(db.query_result[0]["updated"]) != 1:
		last_error = "Select an existing, living save owned by this player."
		return false
	# Update the in-memory copy too if the admin is editing their active save.
	if uid == get_current_player_uid() and world_id == current_world_id:
		current_account.item_dict["wood"] = wood
		current_account.item_dict["stone"] = stone
		current_account.item_dict["fiber"] = fiber
		current_account.item_dict["meat"] = meat
	return true
