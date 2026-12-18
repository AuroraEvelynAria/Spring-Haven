extends Node3D

const SLIDE_DISTANCE := 0.689
const SLIDE_SECONDS := 0.48

@onready var _sliding_panel: Node3D = $Visual/FrontPanel
@onready var _closed_x := _sliding_panel.position.x

var _open := false
var _slide: Tween


func toggle() -> void:
	if not visible:
		return
	_open = not _open
	if _slide != null:
		_slide.kill()
	_slide = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_slide.tween_property(
		_sliding_panel, "position:x", _closed_x - SLIDE_DISTANCE if _open else _closed_x, SLIDE_SECONDS
	)


func action_hint() -> String:
	return "E 关衣柜" if _open else "E 开衣柜"


func reset_closed() -> void:
	if _slide != null:
		_slide.kill()
	_open = false
	_sliding_panel.position.x = _closed_x
