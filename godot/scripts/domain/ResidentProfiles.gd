extends RefCounted

## Cross-journey, local player preferences. Only the four allowlisted text fields can
## enter dialogue requests. Never persist a source path or transmit model/image data.
const ROOT := "user://SpringHaven/resident_profiles/"
const ROLES := ["ling","nai","xixi"]
const FIELDS := {"address":32,"personality":240,"prompt":800}
const TRAITS := ["原有习惯","爱读书","爱音乐","爱料理","爱园艺"]
const LIKES := [[],["book","desk","shelf"],["music"],["cook","dish"],["bloom","leaf"]]
const Human := preload("res://scenes/SharedHome/HomeRig.gd")

static func profile(role: String) -> Dictionary:
	var result := {"address":"","personality":"","prompt":"","trait":0,"portrait":"","model":""}
	if role not in ROLES:
		return result
	var file := FileAccess.open(ROOT+role+".json",FileAccess.READ)
	if not file or file.get_length()>16384:
		return result
	var raw = JSON.parse_string(file.get_as_text())
	if not raw is Dictionary:
		return result
	for key in FIELDS:
		if raw.get(key) is String:
			result[key] = raw[key].strip_edges().left(FIELDS[key])
	result.trait = clampi(int(raw.get("trait",0)),0,TRAITS.size()-1) if typeof(raw.get("trait")) in [TYPE_INT,TYPE_FLOAT] else 0
	for key in ["portrait","model"]:
		var name = raw.get(key)
		var ext := ".png" if key=="portrait" else ".glb"
		if name is String and name.begins_with(role+"-") and name.ends_with(ext) and name.trim_prefix(role+"-").trim_suffix(ext).is_valid_int() and name==name.get_file():
			result[key] = name
	return result

static func voice(role: String) -> Dictionary:
	var data := profile(role)
	var fields := {}
	for key in FIELDS:
		if data[key]!="":
			fields[key] = data[key]
	if data.trait>0:
		fields.trait = TRAITS[data.trait]
	return fields

static func with_voice(role: String, state: Dictionary) -> Dictionary:
	var result := state.duplicate()
	var fields := voice(role)
	if not fields.is_empty():
		result.studio_profile = fields
	return result

static func asset(role: String, key: String) -> String:
	var name: String = profile(role).get(key,"")
	return ProjectSettings.globalize_path(ROOT+name) if not name.is_empty() else ""

static func interest(liking: int, job: String) -> float:
	return 0.85 if liking>=0 and liking<LIKES.size() and job in LIKES[liking] else 0.0

static func portrait_texture(role: String) -> Texture2D:
	var path := asset(role,"portrait")
	if path=="":
		return null
	var img := Image.new()
	if img.load(path)!=OK or img.is_empty():
		return null
	return ImageTexture.create_from_image(img)

static func show_portrait(holder: Control, rig: Control, role: String) -> void:
	var face := holder.get_node_or_null("ResidentPortrait") as TextureRect
	if not face:
		face = TextureRect.new()
		face.name = "ResidentPortrait"
		face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(face)
		face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var path := asset(role,"portrait")
	if face.get_meta("portrait_path","!")!=path:
		face.set_meta("portrait_path",path)
		face.texture = portrait_texture(role) if path!="" else null
	face.visible = face.texture!=null
	rig.visible = not face.visible
	if face.visible:
		holder.move_child(face,-1)

static func valid_glb(f: FileAccess) -> bool:
	if f.get_length()<28 or f.get_length()>80*1024*1024 or f.get_32()!=0x46546c67 or f.get_32()!=2 or f.get_32()!=f.get_length():
		return false
	var length := f.get_32()
	if length>4*1024*1024 or length+28>f.get_length() or f.get_32()!=0x4e4f534a:
		return false
	var gltf = JSON.parse_string(f.get_buffer(length).get_string_from_utf8())
	if not gltf is Dictionary:
		return false
	# Only self-contained GLBs: no external resources, including extension URIs.
	if JSON.stringify(gltf).contains('"uri":') or not gltf.get("skins") is Array or not gltf.get("meshes") is Array or not gltf.get("buffers") is Array:
		return false
	return gltf.buffers.size()==1 and gltf.skins.size()>0 and gltf.meshes.size()>0

static func import_asset(role: String, key: String, path: String, parent: Node) -> Dictionary:
	var ext := "png" if key=="portrait" else "glb"
	if role not in ROLES or key not in ["portrait","model"] or (key=="model" and role=="xixi") or path.get_extension().to_lower()!=ext:
		return {"error":"文件类型或角色不兼容。"}
	var f := FileAccess.open(path,FileAccess.READ)
	if not f:
		return {"error":"无法读取选中的文件。"}
	if DirAccess.make_dir_recursive_absolute(ROOT)!=OK:
		return {"error":"无法创建本机角色目录。"}
	var name := role+"-"+str(Time.get_ticks_usec())+"."+ext
	while FileAccess.file_exists(ROOT+name):
		name = role+"-"+str(Time.get_ticks_usec())+"."+ext
	var target := ROOT+name
	if key=="portrait":
		f.big_endian = true
		if f.get_length()<33 or f.get_length()>12*1024*1024 or f.get_32()!=0x89504e47 or f.get_32()!=0x0d0a1a0a or f.get_32()!=13 or f.get_32()!=0x49484452:
			return {"error":"请选择有效的 PNG，最大 12 MB。"}
		var width := f.get_32()
		var height := f.get_32()
		if mini(width,height)<1 or maxi(width,height)>4096:
			return {"error":"图片每边须在 1 至 4096 像素之间。"}
		f.seek(0)
		var image := Image.new()
		if image.load_png_from_buffer(f.get_buffer(f.get_length()))!=OK:
			return {"error":"图片无法解码。"}
		if maxi(width,height)>1600:
			var ratio := 1600.0/maxi(width,height)
			image.resize(maxi(1,roundi(width*ratio)),maxi(1,roundi(height*ratio)),Image.INTERPOLATE_BILINEAR)
		if image.save_png(target)!=OK:
			return {"error":"无法保存这张立绘。"}
	else:
		if not valid_glb(f):
			return {"error":"需要有蒙皮、无外部引用的 GLB 2.0，最大 80 MB。"}
		f.close()
		if DirAccess.copy_absolute(path,target)!=OK:
			return {"error":"模型复制失败。"}
		var holder := Node3D.new()
		parent.add_child(holder)
		var probe := Human.new()
		holder.add_child(probe)
		var ok := probe.bind(ProjectSettings.globalize_path(target),1.4)
		holder.free()
		if not ok:
			DirAccess.remove_absolute(target)
			return {"error":"模型不含兼容的日文 MMD 人形骨骼；原形象没有改变。"}
	return {"name":name}

static func save(role: String, fields: Dictionary, changes: Dictionary, parent: Node) -> String:
	if role not in ROLES:
		return "未知角色。"
	var old := profile(role)
	var next := old.duplicate()
	for key in FIELDS:
		var value := str(fields.get(key,"")).strip_edges()
		if value.length()>FIELDS[key]:
			return "文字超过长度限制。"
		next[key] = value
	next.trait = clampi(int(fields.get("trait",0)),0,TRAITS.size()-1)
	var created := []
	var error := ""
	for key in ["portrait","model"]:
		if not changes.has(key):
			continue
		if changes[key]=="":
			next[key] = ""
			continue
		var imported := import_asset(role,key,changes[key],parent)
		if imported.has("error"):
			error = imported.error
			break
		next[key] = imported.name
		created.append(imported.name)
	if error=="":
		var dest := ROOT+role+".json"
		var temp := dest+".tmp"
		if DirAccess.make_dir_recursive_absolute(ROOT)==OK:
			var out := FileAccess.open(temp,FileAccess.WRITE)
			if out and out.store_string(JSON.stringify(next)) and out.get_error()==OK:
				out.close()
				if DirAccess.rename_absolute(temp,dest)==OK:
					for key in ["portrait","model"]:
						if old[key]!="" and old[key]!=next[key]:
							DirAccess.remove_absolute(ROOT+old[key])
					return ""
		error = "无法保存角色资料。"
	for name in created:
		DirAccess.remove_absolute(ROOT+str(name))
	return error
