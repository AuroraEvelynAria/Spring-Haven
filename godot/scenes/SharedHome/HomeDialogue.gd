extends Node

## 只让本机 Python 进程接触供应商配置。Godot 只收两句字幕。
signal received(event: String, pair: Array)

var enabled := true
var _child := {}
var _event := ""
var _last := -45000
var _bytes := PackedByteArray()


func request(event: String, period: String) -> void:
	_event = ""
	if not enabled or not _child.is_empty() or Time.get_ticks_msec()-_last < 45000:
		return
	if event not in ["tea","window","meal"] or period not in ["day","gold","night"]:
		return
	var base := ProjectSettings.globalize_path("res://../companion-core").simplify_path()
	var python := base.path_join(".venv/Scripts/python.exe")
	var tool := base.path_join("tools/home_dialogue.py")
	if not FileAccess.file_exists(python) or not FileAccess.file_exists(tool):
		return
	_last = Time.get_ticks_msec()
	_child = OS.execute_with_pipe(python,["-I",tool,event,period],false)
	_bytes.clear()
	_event = event


func _process(_delta: float) -> void:
	if _child.is_empty():
		return
	var pipe := _child.stdio as FileAccess
	var data := pipe.get_buffer(1024)
	if _bytes.size()<2048:
		_bytes.append_array(data)
	if OS.is_process_running(_child.pid):
		if Time.get_ticks_msec()-_last>19000:
			cancel()
		return
	_bytes.append_array(pipe.get_buffer(1024))
	_child.clear()
	if not enabled or _event.is_empty() or _bytes.is_empty():
		return
	var json := JSON.new()
	if json.parse(_bytes.get_string_from_utf8()) != OK:
		return
	var pair: Variant = json.data
	if pair is Array and pair.size()==2 and pair[0] is String and pair[1] is String:
		received.emit(_event,pair)


func cancel() -> void:
	if not _child.is_empty() and OS.is_process_running(_child.pid):
		OS.kill(_child.pid)
	_child.clear()
	_event = ""


func _exit_tree() -> void:
	cancel()
