extends Node

# Shared sound effects and local audio settings.
const CONFIG_PATH: String = "user://audio_settings.cfg"
const STREAMS = {
	"wood": preload("res://Assets/Sounds/wood.ogg"),
	"stone": preload("res://Assets/Sounds/stone.ogg"),
	"fiber": preload("res://Assets/Sounds/fiber.ogg"),
	"hit": preload("res://Assets/Sounds/hit.ogg"),
	"hurt": preload("res://Assets/Sounds/hurt.ogg"),
	"kill": preload("res://Assets/Sounds/kill.ogg"),
	"eat": preload("res://Assets/Sounds/eat.ogg"),
	"craft": preload("res://Assets/Sounds/craft.ogg"),
	"death": preload("res://Assets/Sounds/death.ogg"),
	"click": preload("res://Assets/Sounds/click.ogg"),
	"error": preload("res://Assets/Sounds/error.ogg")
}
# Individual clip volumes in decibels, before the user volume is applied.
const LEVELS = {"wood": -12.0, "stone": -12.0, "fiber": -12.0,
	"hit": -10.0, "hurt": -9.0, "kill": -10.0, "eat": -10.0,
	"craft": -12.0, "death": -8.0, "click": -18.0, "error": -16.0}
const VOICE_COUNT: int = 8
var volume: float = 0.75
var muted: bool = false
var voices: Array[AudioStreamPlayer] = []
var next_voice: int = 0
var sound_rng := RandomNumberGenerator.new()


func _ready() -> void:
	var config := ConfigFile.new()
	if config.load(CONFIG_PATH) == OK:
		volume = clampf(float(config.get_value("audio", "volume", 0.75)), 0.0, 1.0)
		muted = bool(config.get_value("audio", "muted", false))
	# Reuse a pool of players so several sounds can overlap.
	for i in range(VOICE_COUNT):
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		voices.append(voice)
	get_tree().node_added.connect(_on_node_added)
	# The autoload stays alive across menu and game scene changes.
	process_mode = Node.PROCESS_MODE_ALWAYS


func play(sound: String) -> void:
	if muted or volume <= 0.0 or not STREAMS.has(sound) or voices.is_empty():
		return
	# Prefer an idle player. If all are busy, reuse the next one in the pool.
	var voice: AudioStreamPlayer = voices[next_voice]
	for candidate in voices:
		if not candidate.playing:
			voice = candidate
			break
	next_voice = (voices.find(voice) + 1) % voices.size()
	voice.stop()
	voice.stream = STREAMS[sound]
	voice.volume_db = float(LEVELS.get(sound, -12.0)) + linear_to_db(volume)
	# Small pitch changes keep repeated impacts from sounding identical.
	voice.pitch_scale = sound_rng.randf_range(0.95, 1.05) if sound in ["wood", "stone", "fiber", "hit"] else 1.0
	voice.play()


func set_volume(value: float) -> void:
	volume = clampf(value, 0.0, 1.0)
	if volume == 0.0:
		_stop_voices()
	_save_settings()


func set_muted(value: bool) -> void:
	muted = value
	if muted:
		_stop_voices()
	_save_settings()


func _stop_voices() -> void:
	for voice in voices:
		voice.stop()


func _save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("audio", "volume", volume)
	config.set_value("audio", "muted", muted)
	config.save(CONFIG_PATH)


# Attach click sounds after nodes enter the tree. Pass IDs because short-lived
# buttons may be freed before the deferred connection runs.
func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		_connect_button.call_deferred(node.get_instance_id())
	elif node is PopupMenu:
		_connect_popup.call_deferred(node.get_instance_id())


func _connect_button(node_id: int) -> void:
	if not is_instance_id_valid(node_id):
		return
	var node := instance_from_id(node_id) as Node
	if node == null or not node.is_inside_tree():
		return
	var button := node as BaseButton
	if button == null:
		return
	# Crafting buttons already play their own success or failure sounds.
	var parent := button.get_parent()
	while parent != null:
		if parent.name == "CraftingPanel":
			return
		parent = parent.get_parent()
	if not button.button_down.is_connected(_click):
		button.button_down.connect(_click)


func _connect_popup(node_id: int) -> void:
	if not is_instance_id_valid(node_id):
		return
	var node := instance_from_id(node_id) as Node
	if node == null or not node.is_inside_tree():
		return
	var popup := node as PopupMenu
	if popup != null and not popup.id_pressed.is_connected(_popup_click):
		popup.id_pressed.connect(_popup_click)


func _click() -> void:
	play("click")


func _popup_click(_id: int) -> void:
	play("click")
