extends Node2D
## Godot 4 example for torch_brazier_v1.
## Scene: TorchBrazier(Node2D with this script)
##          Base (Sprite2D -> assets/brazier_base_128x160.png)
##          Flame (Sprite2D -> assets/flame_sheet_8frames_1024x160.png)
## Both children stay at local position (0, 0). The parent's origin is the ground anchor.

const FRAME_W := 128
const FRAME_H := 160
const FRAME_COUNT := 8
const FRAME_MS := 110.0
const CYCLE_MS := FRAME_MS * FRAME_COUNT

@export_range(0.0, 880.0, 1.0) var start_phase_ms: float = 0.0
@export var burning: bool = true

@onready var base: Sprite2D = $Base
@onready var flame: Sprite2D = $Flame

var _elapsed_ms: float = 0.0
var _frame: int = -1

func _ready() -> void:
	_elapsed_ms = start_phase_ms
	# Both textures share the same canvas and must align at their top-left.
	base.centered = false
	flame.centered = false
	base.region_enabled = false
	flame.region_enabled = true
	flame.region_rect = Rect2(0, 0, FRAME_W, FRAME_H)
	_show_frame(0)

func _process(delta: float) -> void:
	if burning:
		_elapsed_ms = fmod(_elapsed_ms + delta * 1000.0, CYCLE_MS)
		var next_frame := int(floor(_elapsed_ms / FRAME_MS)) % FRAME_COUNT
		_show_frame(next_frame)

func _show_frame(index: int) -> void:
	if index == _frame:
		return
	_frame = index
	flame.visible = true
	flame.region_enabled = true
	flame.region_rect = Rect2(index * FRAME_W, 0, FRAME_W, FRAME_H)

## Optional: call from interaction code to extinguish only the flame layer.
func set_burning(on: bool) -> void:
	burning = on
	flame.visible = on

## Optional deterministic phase for synchronised braziers:
## set_phase_ms(456.0) selects a known point in the 880 ms loop.
func set_phase_ms(phase_ms: float) -> void:
	_elapsed_ms = fposmod(phase_ms, CYCLE_MS)
	if burning:
		_show_frame(int(floor(_elapsed_ms / FRAME_MS)) % FRAME_COUNT)
