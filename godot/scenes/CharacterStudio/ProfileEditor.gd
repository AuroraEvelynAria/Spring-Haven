extends ConfirmationDialog

signal applied(role: String)
const Profiles := preload("res://scripts/domain/ResidentProfiles.gd")
var role := ""
var address := LineEdit.new()
var personality := TextEdit.new()
var prompt := TextEdit.new()
var liking := OptionButton.new()
var changes := {}
var labels := {}
var model_row: VBoxContainer
var feedback := Label.new()
var picker := FileDialog.new()
var picking := ""
var form := VBoxContainer.new()

func _ready() -> void:
	title = "编辑住户档案"
	min_size = Vector2i(420,320)
	ok_button_text = "保存并应用"
	cancel_button_text = "取消"
	dialog_hide_on_ok = false
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_theme_constant_override("separation",7)
	scroll.add_child(form)
	form.add_child(note("本机角色档案 · 跨旅程生效。形象不上传；使用模型对话时，文字设定会提供给已选择的模型。"))
	add_field("她如何称呼你（不是角色名，最多 32 字）",address)
	address.placeholder_text = "例如：旅伴；留空沿用原设定"
	address.max_length = 32
	for item in Profiles.TRAITS:
		liking.add_item(item)
	add_field("生活偏好 · 影响小家空闲时选什么做",liking)
	add_field("性格描述 · 最多 240 字",personality)
	personality.placeholder_text = "例如：慢热，熟悉以后很爱讲冷笑话。"
	add_field("补充提示词 · 最多 800 字",prompt)
	prompt.placeholder_text = "例如：用轻松的短句，不必每次都提问。全年龄与角色边界始终有效。"
	for field in [personality,prompt]:
		field.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		field.custom_minimum_size.y = 62
	asset_row("portrait","旅程立绘 · 静态 PNG，最高 4096 像素 / 12 MB")
	model_row = asset_row("model","双人小家人形 · 自带贴图的日文 MMD 骨骼 GLB，最高 80 MB")
	form.add_child(feedback)
	feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	picker.file_selected.connect(func(path: String): changes[picking]=path; refresh_labels())
	add_child(picker)
	confirmed.connect(commit)

func note(s: String) -> Label:
	var label := Label.new()
	label.text = s
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

func add_field(title_text: String, field: Control) -> void:
	form.add_child(note(title_text))
	form.add_child(field)

func asset_row(key: String, label: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	form.add_child(box)
	box.add_child(note(label))
	labels[key] = note("")
	box.add_child(labels[key])
	var row := HBoxContainer.new()
	box.add_child(row)
	var pick := Button.new()
	pick.text = "选择本机文件…"
	pick.pressed.connect(func():
		picking = key
		picker.filters = PackedStringArray(["*.png ; PNG 图像"] if key=="portrait" else ["*.glb ; 自包含 GLB 模型"])
		picker.popup_centered_clamped(Vector2i(760,520),0.88)
	)
	row.add_child(pick)
	var reset := Button.new()
	reset.text = "恢复原形象"
	reset.pressed.connect(func(): changes[key]=""; refresh_labels())
	row.add_child(reset)
	return box

func refresh_labels() -> void:
	for key in labels:
		if changes.has(key):
			labels[key].text = "待应用："+(str(changes[key]).get_file() if changes[key]!="" else "原形象")
		else:
			labels[key].text = "当前：原形象" if Profiles.asset(role,key)=="" else "当前：自定义形象"

func edit(id: String) -> void:
	role = id
	var data := Profiles.profile(role)
	title = "住户档案 · "+str(Global.ROLES[id].name)
	address.text = data.address
	personality.text = data.personality
	prompt.text = data.prompt
	liking.select(data.trait)
	liking.disabled = id=="xixi"
	liking.tooltip_text = "汐汐不住在双人小家。" if liking.disabled else ""
	model_row.visible = id!="xixi"
	changes.clear()
	feedback.text = ""
	refresh_labels()
	popup_centered_clamped(Vector2i(590,710),0.91)

func commit() -> void:
	var error := Profiles.save(role,{"address":address.text,"trait":liking.selected,"personality":personality.text,"prompt":prompt.text},changes,self)
	if not error.is_empty():
		feedback.text = error
		title = "未保存 · "+error
		return
	applied.emit(role)
	hide()
