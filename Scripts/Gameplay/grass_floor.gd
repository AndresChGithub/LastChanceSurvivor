extends Node2D

# All grass variants cover the same area, even if their source sizes differ.
const TILE_SIZE: int = 96
const GRASS_TEXTURES = [
	preload("res://Assets/Sprites/grass1.png"),
	preload("res://Assets/Sprites/grass2.png"),
	preload("res://Assets/Sprites/grass3.png"),
	preload("res://Assets/Sprites/grass4.png")
]

@export var use_world_seed: bool = false
@export var entrance_seed: int = 1234

var floor_seed: int = 1234
var visible_tiles := Rect2i()


func _ready() -> void:
	floor_seed = DatabaseManager.get_current_world_seed() if use_world_seed else entrance_seed
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_refresh_visible_tiles()


func _process(_delta: float) -> void:
	_refresh_visible_tiles()


# Calculate which grass tiles are visible, including a buffer around the camera.
func _refresh_visible_tiles() -> void:
	# Convert the four viewport corners into local floor coordinates.
	var inverse := get_global_transform_with_canvas().affine_inverse()
	var view := get_viewport_rect()
	var corner_a := inverse * view.position
	var corner_b := inverse * Vector2(view.end.x, view.position.y)
	var corner_c := inverse * view.end
	var corner_d := inverse * Vector2(view.position.x, view.end.y)
	var left := minf(minf(corner_a.x, corner_b.x), minf(corner_c.x, corner_d.x))
	var right := maxf(maxf(corner_a.x, corner_b.x), maxf(corner_c.x, corner_d.x))
	var top := minf(minf(corner_a.y, corner_b.y), minf(corner_c.y, corner_d.y))
	var bottom := maxf(maxf(corner_a.y, corner_b.y), maxf(corner_c.y, corner_d.y))

	var first := Vector2i(floori(left / TILE_SIZE) - 1, floori(top / TILE_SIZE) - 1)
	var last := Vector2i(ceili(right / TILE_SIZE) + 1, ceili(bottom / TILE_SIZE) + 1)
	var next_tiles := Rect2i(first, last - first)
	# Redraw only when the visible tile bounds change.
	if next_tiles != visible_tiles:
		visible_tiles = next_tiles
		queue_redraw()


func _draw() -> void:
	for y in range(visible_tiles.position.y, visible_tiles.end.y):
		for x in range(visible_tiles.position.x, visible_tiles.end.x):
			# The seed and tile coordinates keep the grass pattern consistent.
			var index := posmod(hash([floor_seed, x, y]), GRASS_TEXTURES.size())
			var texture: Texture2D = GRASS_TEXTURES[index]
			var tile := Rect2(Vector2(x * TILE_SIZE, y * TILE_SIZE), Vector2(TILE_SIZE, TILE_SIZE))
			draw_texture_rect(texture, tile, false)
