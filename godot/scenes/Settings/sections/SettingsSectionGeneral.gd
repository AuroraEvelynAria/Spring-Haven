extends "res://scenes/Settings/sections/SettingsSectionBase.gd"
## 设置面板 · 体验分节：主题、自定义颜色、显示与声音、字号字体、可读性、2D 舞台。

const Ink := preload("res://scenes/SharedHome/HomeInk.gd")
const Paper := preload("res://scripts/ui/MorningPaper.gd")
const KIT := preload("res://scenes/Settings/sections/SettingsUIKit.gd")

const Sounds := preload("res://scenes/SharedHome/HomeSounds.gd")
var _preview: AudioStreamPlayer
var _bg_picker: ColorPickerButton
var _primary_picker: ColorPickerButton
var _accent_picker: ColorPickerButton
var _readability_panel: PanelContainer
var _readability_row: HBoxContainer
var _resolution_select: OptionButton
var _fullscreen_toggle: CheckBox


func build(parent: VBoxContainer, data: Dictionary, subcategory: String) -> void:
	_build_general_settings_pages(parent, data, subcategory)


func build_life_presentation_page(parent: VBoxContainer, data: Dictionary, subcategory: String) -> void:
	var start := parent.get_child_count()
	_build_2d_presentation_section(parent, data)
	_set_content_children_visible(parent, start, subcategory == "presentation")


func stop_preview() -> void:
	if is_instance_valid(_preview):
		_preview.stop()


func release_controls() -> void:
	stop_preview()
	_preview = null
	_bg_picker = null
	_primary_picker = null
	_accent_picker = null
	_readability_panel = null
	_readability_row = null
	_resolution_select = null
	_fullscreen_toggle = null


func _set_content_children_visible(parent: VBoxContainer, start_index: int, visible: bool) -> void:
	for index in range(start_index, parent.get_child_count()):
		(parent.get_child(index) as CanvasItem).visible = visible


func _build_general_settings_pages(parent: VBoxContainer, data: Dictionary, subcategory: String) -> void:
	var start := parent.get_child_count()
	if Book.enabled():
		_build_book_palette(parent,data)
	_build_theme_section(parent, data)
	_build_custom_color_section(parent, data)
	_set_content_children_visible(parent, start, subcategory == "appearance")
	start = parent.get_child_count()
	_build_display_section(parent, data)
	_build_audio_section(parent, data)
	_set_content_children_visible(parent, start, subcategory == "window_audio")
	start = parent.get_child_count()
	_build_readability(parent, data)
	_build_size_section(parent, data)
	_build_font_section(parent, data)
	_set_content_children_visible(parent, start, subcategory == "readability")


func _build_2d_presentation_section(parent: VBoxContainer, data: Dictionary) -> void:
	parent.add_child(KIT.section_label("角色表现层", data))
	var card := PanelContainer.new()
	card.add_theme_stylebox_override(
		"panel", KIT.style(Color(data.primary, 0.055), Color(data.text, 0.12), 8, 12)
	)
	parent.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 9)
	card.add_child(column)
	var title := Label.new()
	title.text = "2D 对话舞台"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(data.primary))
	column.add_child(title)
	var summary := Label.new()
	summary.text = "对话、记忆、生活状态与互动规则由 Companion Core 统一驱动；立绘、分层动画与未来 Live2D 只负责表现。"
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.add_theme_font_size_override("font_size", 11)
	summary.add_theme_color_override("font_color", Color(data.secondary, 0.96))
	column.add_child(summary)
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 7)
	column.add_child(mode_row)
	var mode_label := Label.new()
	mode_label.text = "默认入口"
	mode_label.custom_minimum_size = Vector2(92, 0)
	mode_row.add_child(mode_label)
	var current_mode := str(Settings.settings.display.get("view_mode", "2d"))
	var mode_group := ButtonGroup.new()
	mode_group.allow_unpress = false
	for mode in [
		{"id": "2d", "label": "2D 对话舞台"},
		{"id": "3d", "label": "3D 探索实验"},
	]:
		var button := Button.new()
		button.text = str(mode.label)
		button.toggle_mode = true
		button.button_group = mode_group
		button.button_pressed = current_mode == str(mode.id)
		button.custom_minimum_size = Vector2(148, 34)
		var mode_id := str(mode.id)
		button.pressed.connect(func(): Settings.set_setting("display", "view_mode", mode_id))
		mode_row.add_child(button)
	var adapter_status := Label.new()
	adapter_status.text = "当前渲染器：分层立绘适配器 · 已支持眨眼、视线、呼吸、口型、思考与情绪状态"
	adapter_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	adapter_status.add_theme_font_size_override("font_size", 10)
	adapter_status.add_theme_color_override("font_color", Color(data.text, 0.88))
	column.add_child(adapter_status)


func _build_display_section(parent: VBoxContainer, data: Dictionary) -> void:
	parent.add_child(KIT.section_label("显示", data))
	var row := _toolbar(10)
	parent.add_child(row)

	_resolution_select = OptionButton.new()
	_resolution_select.custom_minimum_size = Vector2(186 if Book.enabled() else 220, 36)
	_resolution_select.tooltip_text = "窗口分辨率"
	var current_resolution := Settings.get_resolution()
	var selected_index := 0
	for key in Settings.RESOLUTIONS.keys():
		var index := _resolution_select.item_count
		_resolution_select.add_item(str(key))
		_resolution_select.set_item_metadata(index, str(key))
		if str(key) == current_resolution:
			selected_index = index
	_resolution_select.select(selected_index)
	_resolution_select.disabled = bool(Settings.settings.display.fullscreen)
	_resolution_select.item_selected.connect(_on_resolution_selected)
	var resolution_popup := _resolution_select.get_popup()
	resolution_popup.add_theme_color_override("font_color", Color(data.text))
	resolution_popup.add_theme_color_override("font_hover_color", Color(data.text))
	resolution_popup.add_theme_stylebox_override("panel", KIT.style(Color(data.bg), Color(data.text, 0.22), 10, 8))
	resolution_popup.add_theme_stylebox_override("hover", KIT.style(Color(data.primary, 0.16), Color(data.primary), 7, 8))
	row.add_child(_resolution_select)

	_fullscreen_toggle = CheckBox.new()
	_fullscreen_toggle.text = "全屏"
	_fullscreen_toggle.button_pressed = bool(Settings.settings.display.fullscreen)
	_fullscreen_toggle.toggled.connect(_on_fullscreen_toggled)
	row.add_child(_fullscreen_toggle)

	var vsync_toggle := CheckBox.new()
	vsync_toggle.text = "垂直同步"
	vsync_toggle.button_pressed = bool(Settings.settings.display.vsync)
	vsync_toggle.toggled.connect(_on_vsync_toggled)
	row.add_child(vsync_toggle)
	var motion := CheckBox.new()
	motion.name = "ReduceMotion"
	motion.text = "减少动效"
	motion.tooltip_text = "静止封面，减少初见引导、菜单与旅程档案的动画。"
	motion.button_pressed = Paper.still()
	motion.toggled.connect(func(enabled: bool):
		Settings.settings.ui.reduce_motion = enabled
		if not Settings.save():
			Settings.settings.ui.reduce_motion = not enabled
			motion.set_pressed_no_signal(not enabled)
			push_warning(Settings.last_save_error)
	)
	row.add_child(motion)

const THEME_NAMES := {"graphite":"石墨","aurora":"极光","slate":"青灰","carbon":"炭黑","nocturne":"夜曲",
	"amber":"琥珀","wisteria":"紫藤","sakura":"樱花","mint":"薄荷","ocean":"深海",
	"dusk":"暮色","stardust":"星尘","haru":"春日","haru_night":"春夜"}


# 用主题本身的背景、主色、强调色和文字色画一枚日出或月夜。
class Landscape extends Control:
	var palette: Dictionary
	var selected: bool
	var rim: Color

	func _init(colors: Dictionary, chosen: bool, tint: Color) -> void:
		palette = colors
		selected = chosen
		rim = tint
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		var bg := Color(palette.bg)
		var sun := Color(palette.primary)
		var hills := Color(palette.accent)
		var near := Color(palette.text)
		var compact := size.y<100
		var center := Vector2(roundf(size.x/2),28 if compact else 38)
		draw_set_transform(center,0,Vector2.ONE*(0.74 if compact else 1.0))
		draw_circle(Vector2.ZERO,29,bg,true,-1,true)
		draw_circle(Vector2(7,-9),10,sun,true,-1,true)
		if palette.is_dark:
			draw_circle(Vector2(11,-13),8.5,bg,true,-1,true)
			for dot in [Vector2(-13,-12),Vector2(-7,-19),Vector2(19,-4)]:
				draw_line(dot-Vector2(0,2.3),dot+Vector2(0,2.3),near,1.2,true)
				draw_line(dot-Vector2(1.9,0),dot+Vector2(1.9,0),near,1.2,true)
		else:
			draw_polyline(PackedVector2Array([Vector2(-17,-12),Vector2(-13,-10),Vector2(-9,-13)]),near,1.5,true)
			draw_line(Vector2(3,-5),Vector2(19,-5),bg,2,true)
		# 两道山脊沿圆弧收边。
		var ridge := PackedVector2Array([Vector2(-29,0),Vector2(-20,2),Vector2(-7,-5),Vector2(4,2),Vector2(17,-2),Vector2(29,0)])
		var shore := PackedVector2Array([Vector2(-29,0),Vector2(-10,8),Vector2(6,10),Vector2(29,0)])
		for j in range(1,32):
			var edge := Vector2.from_angle(j*PI/32.0)*29
			ridge.append(edge)
			shore.append(edge)
		draw_colored_polygon(ridge,hills.lerp(bg,0.25))
		draw_colored_polygon(shore,near.lerp(hills,0.34))
		for i in 3:
			var point := Vector2(-5+i*3,13+4*i)
			draw_line(point,point+Vector2(10-i*2,0),bg,1.5,true)
		draw_arc(Vector2.ZERO,29,0,TAU,80,Color(rim,0.23),1,true)
		if selected:
			draw_arc(Vector2.ZERO,33,0,TAU,80,rim,2,true)
			draw_circle(Vector2(23,21),10,rim,true,-1,true)
			var check := Color.WHITE if KIT.relative_luminance(rim)<0.35 else Color("221d18")
			draw_polyline(PackedVector2Array([Vector2(18,21),Vector2(22,25),Vector2(28,17)]),check,2.1,true)


func _build_book_palette(parent: VBoxContainer, data: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",8)
	parent.add_child(row)
	var title := KIT.section_label("绘本配色",data)
	row.add_child(title)
	var group := ButtonGroup.new()
	var names := ["晨光","春日薄雾","旧日手记"]
	for index in Book.PALETTES.size():
		var button := Button.new()
		button.name = "BookPalette_"+Book.PALETTES[index]
		button.text = names[index]
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = index==Book.palette_index()
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size",clampi(int(Settings.settings.ui.font_size),16,21))
		Paper.text_color(button,Color(data.text))
		for state in ["normal","hover","pressed","hover_pressed"]:
			var selected: bool = state.ends_with("pressed")
			var style := Ink.paper(Color(data.text,0.06 if state.begins_with("hover") else 0.0),0,3,6)
			style.border_width_bottom = 2
			style.border_color = KIT.marker_color(data) if selected else Color.TRANSPARENT
			button.add_theme_stylebox_override(state,style)
		button.pressed.connect(func():
			if Book.set_palette(index):
				title.text = "绘本配色"
			else:
				group.get_buttons()[Book.palette_index()].button_pressed = true
				title.text = "保存失败"
		)
		row.add_child(button)


func _build_theme_section(parent: VBoxContainer, data: Dictionary) -> void:
	parent.add_child(KIT.section_label("预设主题",data))
	var grid := GridContainer.new()
	grid.name = "Seasons"
	grid.columns = 7
	grid.add_theme_constant_override("h_separation",3 if Book.enabled() else 8)
	grid.add_theme_constant_override("v_separation",6)
	parent.add_child(grid)
	for key in ThemeMgr.get_theme_keys():
		var theme_key := str(key)
		var item := ThemeMgr.get_theme_data(theme_key)
		var chosen := theme_key==ThemeMgr.current_theme_name
		var button := Button.new()
		button.name = "Palette_"+theme_key
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(50,84) if Book.enabled() else Vector2(84,104)
		button.text = str(THEME_NAMES.get(key,key))
		button.tooltip_text = button.text+("  ·  当前主题" if chosen else "")
		button.add_theme_font_size_override("font_size",clampi(int(Settings.settings.ui.font_size)+1,16,21))
		for state in ["normal","hover","pressed"]:
			var style := Ink.paper(Color(data.text,0.0 if state=="normal" else 0.06),18,0,0)
			style.content_margin_top = 54 if Book.enabled() else 69
			button.add_theme_stylebox_override(state,style)
		Paper.text_color(button,KIT.marker_color(data) if chosen else Color(data.text))
		button.add_child(Landscape.new(item,chosen,KIT.marker_color(data)))
		button.pressed.connect(func():
			Settings.settings.ui.theme = theme_key
			Settings.save()
			ThemeMgr.apply_theme(theme_key)
		)
		grid.add_child(button)


func _volume_track(slider: HSlider, data: Dictionary) -> void:
	var rail := Ink.paper(Color(data.text,0.16),4,0,3)
	var filled := Ink.paper(KIT.marker_color(data),4,0,3)
	slider.add_theme_stylebox_override("slider",rail)
	slider.add_theme_stylebox_override("grabber_area",filled)
	slider.add_theme_stylebox_override("grabber_area_highlight",filled)
	var knob := GradientTexture2D.new()
	knob.width = 22
	knob.height = 22
	knob.fill = GradientTexture2D.FILL_RADIAL
	knob.fill_from = Vector2(0.5,0.5)
	knob.fill_to = Vector2(1.0,0.5)
	knob.gradient = Gradient.new()
	knob.gradient.offsets = PackedFloat32Array([0,0.58,0.68,0.86,0.98])
	knob.gradient.colors = PackedColorArray([Paper.PAPER,Paper.PAPER,KIT.marker_color(data),KIT.marker_color(data),Color.TRANSPARENT])
	slider.add_theme_icon_override("grabber",knob)
	slider.add_theme_icon_override("grabber_highlight",knob)


func _build_audio_section(parent: VBoxContainer, data: Dictionary) -> void:
	parent.add_child(KIT.section_label("声音", data))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)

	var label := Label.new()
	label.text = "背景音乐"
	label.custom_minimum_size = Vector2(76, 0)
	row.add_child(label)

	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.01
	slider.value = Audio.get_music_volume()
	slider.custom_minimum_size = Vector2(130 if Book.enabled() else 230, 32)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_volume_track(slider,data)
	row.add_child(slider)

	var value_label := Label.new()
	value_label.text = "%d%%" % roundi(slider.value * 100.0)
	value_label.custom_minimum_size = Vector2(48, 0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value_label)

	var mute_button := Button.new()
	mute_button.text = "静音" if slider.value > 0.0 else "恢复"
	mute_button.custom_minimum_size = Vector2(70, 32)
	row.add_child(mute_button)

	slider.value_changed.connect(func(value: float):
		Audio.set_music_volume(value)
		value_label.text = "%d%%" % roundi(value * 100.0)
		mute_button.text = "静音" if value > 0.0 else "恢复"
	)
	mute_button.pressed.connect(func():
		slider.value = 0.0 if slider.value > 0.0 else 0.7
	)
	_build_kitchen_sounds(parent,data)


func _build_kitchen_sounds(parent: VBoxContainer, data: Dictionary) -> void:
	parent.add_child(KIT.section_label("早餐音效",data))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",12)
	parent.add_child(row)
	var volume := HSlider.new()
	volume.name = "BreakfastGain"
	volume.min_value = 0.0
	volume.max_value = 1.0
	volume.step = 0.01
	volume.value = float(Settings.settings.audio.get("breakfast",1.0))
	volume.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var percent := Label.new()
	percent.custom_minimum_size.x = 58
	percent.text = "%d%%" % roundi(volume.value*100)
	var player := Sounds.new()
	_preview = player
	row.add_child(player)
	var select := OptionButton.new()
	select.name = "BreakfastClip"
	select.custom_minimum_size.x = 110 if Book.enabled() else 158
	for label in ["煎蛋","端杯","摆盘","拉椅子","咬吐司","收餐具","洗碗","擦干"]:
		select.add_item(label)
	row.add_child(select)
	_volume_track(volume,data)
	row.add_child(volume)
	row.add_child(percent)
	player.volume_db = Sounds.meal_db(Settings.settings.audio.master,volume.value)
	volume.value_changed.connect(func(value: float):
		player.volume_db = Sounds.meal_db(Settings.settings.audio.master,value)
		percent.text = "%d%%" % roundi(value*100)
		Settings.settings.audio.breakfast = value
		if not volume.is_dragging():
			Settings.save()
	)
	volume.drag_ended.connect(func(changed: bool):
		if changed:
			Settings.save()
	)
	var play := Button.new()
	play.name = "PlayBreakfast"
	play.text = "试听"
	play.custom_minimum_size = Vector2(80,36)
	play.pressed.connect(func():
		if player.playing:
			player.stop()
			play.text = "试听"
		else:
			player.stream = player.breakfast_clip(Sounds.BREAKFAST[select.selected])
			player.play()
			play.text = "停止"
	)
	player.finished.connect(func(): play.text = "试听")
	select.item_selected.connect(func(_index: int):
		player.stop()
		play.text = "试听"
	)
	row.add_child(play)
	var hint := Label.new()
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size",14)
	hint.add_theme_color_override("font_color",Color(data.secondary))
	var update := func(index: int):
		hint.text = "替换音效时，把 %s.wav 放入用户数据目录下的 SpringHaven/audio 文件夹。也支持 OGG 和 MP3。" % Sounds.BREAKFAST[index]
	select.item_selected.connect(update)
	update.call(0)
	parent.add_child(hint)


func _build_custom_color_section(parent: VBoxContainer, data: Dictionary) -> void:
	parent.add_child(KIT.section_label("自定义颜色", data))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	_bg_picker = _color_picker("背景", Color(data.bg), row)
	_primary_picker = _color_picker("主色", Color(data.primary), row)
	_accent_picker = _color_picker("强调", Color(data.accent), row)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	var apply_button := Button.new()
	apply_button.text = "应用配色"
	apply_button.custom_minimum_size = Vector2(110,40)
	apply_button.size_flags_vertical = Control.SIZE_SHRINK_END
	for state in ["normal","hover","pressed"]:
		apply_button.add_theme_stylebox_override(state,Ink.paper(Ink.FOCUS if state=="normal" else Color("537761"),20,12,4))
	Paper.text_color(apply_button,Paper.PAPER)
	apply_button.pressed.connect(_apply_custom_colors)
	row.add_child(apply_button)

func _build_readability(parent: VBoxContainer, data: Dictionary) -> void:
	_readability_panel = PanelContainer.new()
	parent.add_child(_readability_panel)
	_readability_row = HBoxContainer.new()
	_readability_row.add_theme_constant_override("separation", 8)
	_readability_panel.add_child(_readability_row)
	_update_readability(data)

func _build_size_section(parent: VBoxContainer, data: Dictionary) -> void:
	parent.add_child(KIT.section_label("界面字号", data))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	parent.add_child(row)
	var labels := {13: "小", 15: "默认", 17: "大", 19: "特大", 21: "超大"}
	for size in labels:
		var button := Button.new()
		button.text = labels[size]
		button.custom_minimum_size = Vector2(74, 34)
		if int(Settings.settings.ui.font_size) == size:
			button.add_theme_stylebox_override("normal", KIT.style(Color(data.primary, 0.24), Color(data.primary), 17, 5))
		var selected_size: int = size
		button.pressed.connect(func():
			Settings.settings.ui.font_size = selected_size
			Settings.save()
			ThemeMgr.apply_theme(str(Settings.settings.ui.theme))
			Global.font_size_changed.emit(selected_size)
		)
		row.add_child(button)

func _build_font_section(parent: VBoxContainer, data: Dictionary) -> void:
	parent.add_child(KIT.section_label("界面字体", data))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	parent.add_child(row)
	var fonts := {"system": "系统", "serif": "宋体", "modern": "现代", "mono": "等宽"}
	for family in fonts:
		var button := Button.new()
		button.text = fonts[family]
		button.custom_minimum_size = Vector2(82, 34)
		if str(Settings.settings.ui.font_family) == family:
			button.add_theme_stylebox_override("normal", KIT.style(Color(data.primary, 0.24), Color(data.primary), 17, 5))
		var selected_family := str(family)
		button.pressed.connect(func():
			Settings.settings.ui.font_family = selected_family
			Settings.save()
			ThemeMgr.apply_theme(str(Settings.settings.ui.theme))
			Global.font_size_changed.emit(int(Settings.settings.ui.font_size))
		)
		row.add_child(button)


func _color_picker(label_text: String, color: Color, parent: HBoxContainer) -> ColorPickerButton:
	var group := VBoxContainer.new()
	group.add_theme_constant_override("separation", 3)
	parent.add_child(group)
	var label := Label.new()
	label.text = label_text
	label.add_theme_font_size_override("font_size", 15)
	group.add_child(label)
	var picker := ColorPickerButton.new()
	picker.color = color
	picker.custom_minimum_size = Vector2(75 if Book.enabled() else 110, 38)
	picker.edit_alpha = false
	picker.tooltip_text = "%s  #%s" % [label_text, color.to_html(false).to_upper()]
	var data := ThemeMgr.get_current_theme_data()
	var normal := KIT.style(color, Color(data.text, 0.28), 7, 3)
	var hover := normal.duplicate()
	hover.border_color = Color(data.primary)
	var focus := KIT.style(Color(0, 0, 0, 0), Color(data.primary), 7, 0)
	picker.add_theme_stylebox_override("normal", normal)
	picker.add_theme_stylebox_override("hover", hover)
	picker.add_theme_stylebox_override("pressed", hover)
	picker.add_theme_stylebox_override("focus", focus)
	_configure_color_picker(picker, data)
	group.add_child(picker)
	return picker

func _configure_color_picker(button: ColorPickerButton, data: Dictionary) -> void:
	var picker := button.get_picker()
	picker.picker_shape = ColorPicker.SHAPE_HSV_RECTANGLE
	picker.color_modes_visible = false
	picker.sliders_visible = true
	picker.hex_visible = true
	picker.presets_visible = false
	picker.sampler_visible = false
	picker.custom_minimum_size = Vector2(300, 300)

	var popup := button.get_popup()
	popup.transparent_bg = false
	popup.add_theme_stylebox_override("panel", KIT.style(Color(data.bg), Color(data.text, 0.24), 10, 12))
	popup.about_to_popup.connect(func():
		popup.size = Vector2i(324, 340)
	)

func _apply_custom_colors() -> void:
	Settings.set_custom_colors(_bg_picker.color.to_html(false), _primary_picker.color.to_html(false), _accent_picker.color.to_html(false))

func _on_resolution_selected(index: int) -> void:
	var key := str(_resolution_select.get_item_metadata(index))
	Settings.set_resolution(key)

func _on_fullscreen_toggled(enabled: bool) -> void:
	Settings.settings.display.fullscreen = enabled
	Settings.save()
	Settings.apply_display()
	_resolution_select.disabled = enabled

func _on_vsync_toggled(enabled: bool) -> void:
	Settings.settings.display.vsync = enabled
	Settings.save()
	Settings.apply_display()

func _update_readability(data: Dictionary) -> void:
	for child in _readability_row.get_children():
		child.free()
	var ratio := KIT.contrast_ratio(Color(data.bg), Color(data.text))
	var icon := "✅"
	var message := "对比度 %.1f:1 · AAA 级 · 极佳" % ratio
	var status := Color("#4CAF7D")
	if ratio < 3.0:
		icon = "❌"
		message = "对比度 %.1f:1 · 可读性不足！" % ratio
		status = Color("#D9534F")
	elif ratio < 4.5:
		icon = "⚠"
		message = "对比度 %.1f:1 · 建议调整" % ratio
		status = Color("#D9A441")
	elif ratio < 7.0:
		message = "对比度 %.1f:1 · AA 级 · 良好" % ratio
	_readability_panel.add_theme_stylebox_override("panel", KIT.style(Color(status, 0.10), Color(status, 0.35), 10, 9))
	var label := Label.new()
	label.text = icon + "  " + message
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", 12)
	_readability_row.add_child(label)
	if ratio < 4.5:
		var optimize := Button.new()
		optimize.text = "智能优化"
		optimize.pressed.connect(func():
			Settings.settings.ui.theme = "amber"
			Settings.save()
			ThemeMgr.apply_theme("amber")
		)
		_readability_row.add_child(optimize)
