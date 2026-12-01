extends "res://tests/test_case.gd"

const EnemyScene = preload("res://Scenes/Entities/Enemy.tscn")
const EnemyScript = preload("res://Scripts/Gameplay/enemy.gd")
const PlayerScript = preload("res://Scripts/Gameplay/player.gd")
const Spawner = preload("res://Scripts/Gameplay/enemy_spawner.gd")

class TestPlayer extends Node2D:
	var health: int = 100

	func is_alive() -> bool:
		return health > 0

	func take_damage(amount: int) -> void:
		health = maxi(0, health - amount)

var tree: SceneTree
var enemy: EnemyScript
var player: TestPlayer
var spawner: Spawner


func before_each() -> void:
	player = TestPlayer.new()
	player.position = Vector2(100, 0)
	tree.root.add_child(player)
	enemy = EnemyScene.instantiate() as EnemyScript
	enemy.target = player
	tree.root.add_child(enemy)


func after_each() -> void:
	if is_instance_valid(enemy):
		enemy.free()
	if is_instance_valid(spawner):
		spawner.free()
	if is_instance_valid(player):
		player.free()


func test_enemy_chases_only_in_detection_range() -> void:
	check(enemy.is_in_group("enemies"), "combat target group")
	enemy.update_behavior(0.0)
	check_eq(enemy.state, EnemyScript.State.CHASE, "enemy detects player")
	check_eq(enemy.velocity, Vector2(180, 0), "enemy moves toward player")
	player.position = Vector2(400, 0)
	enemy.update_behavior(0.0)
	check_eq(enemy.state, EnemyScript.State.IDLE, "far player ignored")
	check_eq(enemy.velocity, Vector2.ZERO, "enemy stops moving")


func test_enemy_attacks_with_cooldown() -> void:
	player.position = Vector2(25, 0)
	enemy.update_behavior(0.0)
	check_eq(enemy.state, EnemyScript.State.ATTACK, "close player attacked")
	check_eq(player.health, 90, "enemy deals damage")
	enemy.update_behavior(0.5)
	check_eq(player.health, 90, "cannot attack during cooldown")
	enemy.update_behavior(1.0)
	check_eq(player.health, 80, "attacks again after cooldown")


func test_enemy_cannot_attack_out_of_range_or_dead_player() -> void:
	check(not enemy.try_attack(), "out of range")
	player.position = Vector2(25, 0)
	player.health = 0
	enemy.update_behavior(0.0)
	check_eq(enemy.state, EnemyScript.State.IDLE, "depleted player ignored")
	check(not enemy.try_attack(), "depleted player cannot be attacked")


func test_enemy_takes_damage_and_dies() -> void:
	check_eq(enemy.health, 30, "starts at full health")
	enemy.take_damage(-10)
	check_eq(enemy.health, 30, "negative damage ignored")
	enemy.take_damage(15)
	check_eq(enemy.health, 15, "enemy loses health")
	check(not enemy.is_queued_for_deletion(), "enemy survives first hit")
	enemy.take_damage(20)
	check_eq(enemy.health, 0, "health clamped to zero")
	check_eq(enemy.state, EnemyScript.State.DEAD, "enemy defeated")
	check(enemy.is_queued_for_deletion(), "defeated enemy removed")
	check(not enemy.try_attack(), "defeated enemy cannot attack")


func test_equipped_item_damage() -> void:
	check_eq(PlayerScript.attack_damage_for(""), 5, "fists")
	check_eq(PlayerScript.attack_damage_for("wood"), 5, "resource stack")
	check_eq(PlayerScript.attack_damage_for("knife"), 15, "knife")
	check_eq(PlayerScript.attack_damage_for("axe"), 20, "axe")
	check_eq(PlayerScript.attack_damage_for("pickaxe"), 10, "pickaxe")
	check_eq(PlayerScript.attack_damage_for("bow"), 5, "ranged attacks not implemented")


func test_spawner_respects_capacity_and_depleted_health() -> void:
	spawner = Spawner.new()
	spawner.player = player
	tree.root.add_child(spawner)
	spawner.max_enemies = 0
	check(not spawner.spawn_enemy(), "population cap")
	spawner.max_enemies = 5
	player.health = 0
	check(not spawner.spawn_enemy(), "no spawn for depleted player")
	check_eq(spawner.enemies.size(), 0, "no unexpected enemies")


func test_enemy_kill_reports_loot_only_once() -> void:
	check(not enemy.take_damage(10), "nonlethal hit does not award meat")
	check(enemy.take_damage(20), "lethal hit awards meat")
	check(not enemy.take_damage(20), "dead enemy cannot award meat twice")


func test_player_receives_one_meat_per_enemy() -> void:
	var attacker := PlayerScript.new()
	attacker.equipped_item = "axe"
	var loot: Array[int] = []
	attacker.resource_collected.connect(func(item: String, amount: int):
		if item == "meat":
			loot.append(amount)
	)
	attacker._hit_enemy(enemy)
	check_eq(loot.size(), 0, "nonlethal attack gives no meat")
	attacker._hit_enemy(enemy)
	check_eq(loot.size(), 1, "lethal attack gives loot")
	if loot.size() == 1:
		check_eq(loot[0], 1, "one meat per kill")
	attacker._hit_enemy(enemy)
	check_eq(loot.size(), 1, "cannot loot same enemy twice")
	attacker.free()


func test_player_damage_event_caps_overkill_and_counts_kill_once() -> void:
	var attacker := PlayerScript.new()
	attacker.equipped_item = "axe"
	var damage: Array[int] = []
	var kills: Array[bool] = []
	attacker.enemy_damaged.connect(func(amount: int, killed: bool):
		damage.append(amount)
		kills.append(killed)
	)
	attacker._hit_enemy(enemy)
	attacker._hit_enemy(enemy)
	attacker._hit_enemy(enemy)
	check_eq(damage, [20, 10], "actual HP lost, no overkill")
	check_eq(kills, [false, true], "one kill only")
	attacker.free()


func test_difficulty_ramps_and_caps() -> void:
	spawner = Spawner.new()
	check_eq(spawner.current_spawn_interval(), 15.0, "initial interval")
	check_eq(spawner.current_population_limit(), 5, "initial cap")
	spawner.run_seconds = 120.0
	check_eq(spawner.current_spawn_interval(), 9.0, "faster after two minutes")
	check_eq(spawner.current_population_limit(), 9, "more enemies after two minutes")
	spawner.run_seconds = 10000.0
	check_eq(spawner.current_spawn_interval(), 3.0, "interval has a floor")
	check_eq(spawner.current_population_limit(), 15, "population has a cap")
	spawner.run_seconds = 0.0
	check_eq(spawner.current_spawn_interval(), 15.0, "new run resets difficulty")


func test_pickaxe_harvest_strength() -> void:
	check_eq(PlayerScript.harvest_hits_for("pickaxe"), 3, "pickaxe uses three hits")
	check_eq(PlayerScript.harvest_hits_for(""), 1, "fists use one hit")
	check_eq(PlayerScript.harvest_hits_for("axe"), 1, "other items unchanged")
