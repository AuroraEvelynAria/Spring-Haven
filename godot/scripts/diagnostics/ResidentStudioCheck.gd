extends SceneTree

const P := preload("res://scripts/domain/ResidentProfiles.gd")
var failed := 0
var checks := 0

func _initialize() -> void:
	if "--isolated-studio-check" not in OS.get_cmdline_user_args() or not "SpringHaven-Handoff-" in ProjectSettings.globalize_path("user://"):
		printerr("Refusing to write outside an explicit isolated SpringHaven-Handoff- test profile.")
		quit(2)
		return
	run.call_deferred()

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failed += 1
		push_error(label)

func frames(n: int) -> void:
	for i in n:
		await process_frame

func run() -> void:
	root.get_node("UITuner").suppress = true
	if "--reload" in OS.get_cmdline_user_args():
		check(P.profile("ling").address=="旅伴","称呼跨进程保留")
		check(P.profile("nai").address=="朋友","两人的称呼分开")
		var scene = load("res://scenes/SharedHome/SharedHome.tscn").instantiate()
		scene.memory_path = "user://diagnostics/studio-home.json"
		scene.online_dialogue = false
		root.add_child(scene)
		await frames(6)
		check(scene.life.visuals[0].human!=null and scene.life.visuals[1].human==null,"导入的人形用于实际小家，另一人保留布偶")
		check(scene.life._traits==[1,0] and P.interest(scene.life._traits[0],"book")>P.interest(scene.life._traits[0],"cook"),"生活偏好参与闲暇选择")
		scene.queue_free()
		await frames(4)
		var err := change_scene_to_file("res://scenes/GameWorld/GameWorld.tscn")
		check(err==OK,"旅程舞台加载")
		await scene_changed
		await frames(5)
		var world = current_scene
		world._switch_role("ling",false,false)
		world._refresh_sidebar()
		var face = world._stage_portrait_holder.get_node("ResidentPortrait")
		check(face.visible and not world._portrait_rig.visible,"实际旅程显示上传的静态立绘")
		world._switch_role("nai",false,false)
		check(not face.visible and world._portrait_rig.visible,"切换角色恢复原生形象")
		check(P.save("ling",{},{"portrait":"","model":""},root)=="","恢复默认档案")
		check(P.asset("ling","model")=="" and P.voice("ling").is_empty() and P.profile("nai").address=="朋友","清除不影响另一位角色")
	else:
		if DirAccess.dir_exists_absolute(P.ROOT):
			push_error("Use a new test directory for the first run.")
			quit(2)
			return
		change_scene_to_file("res://scenes/MainMenu/MainMenu.tscn")
		await scene_changed
		await frames(5)
		current_scene.find_child("Studios",true,false).pressed.emit()
		await frames(30)
		current_scene.find_child("CharacterStudioButton",true,false).pressed.emit()
		for i in 160:
			await process_frame
			if current_scene and current_scene.has_node("ProfileEditor"):
				break
			if current_scene and current_scene.scene_file_path.ends_with("CharacterStudio.tscn"):
				break
		if not current_scene or not current_scene.scene_file_path.ends_with("CharacterStudio.tscn"):
			check(false,"主菜单进入角色工坊")
			finish()
			return
		var studio = current_scene
		studio.find_child("EditResident",true,false).pressed.emit()
		var ed = studio.editor
		check(ed.visible and ed.role=="ling","主菜单 → 工坊 → 小玲角色档案")
		var img := Image.create_empty(64,96,false,Image.FORMAT_RGBA8)
		img.fill(Color.CORAL)
		var image_path := ProjectSettings.globalize_path("user://sample.png")
		img.save_png(image_path)
		ed.address.text="旅伴"
		ed.personality.text="慢热但好奇"
		ed.prompt.text="聊起园艺时用短句"
		ed.liking.select(1)
		ed.picking="portrait"
		ed.picker.file_selected.emit(image_path)
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--test-rig="):
				ed.picking="model"
				ed.picker.file_selected.emit(arg.trim_prefix("--test-rig="))
		ed.get_ok_button().pressed.emit()
		await frames(2)
		check(not ed.visible and P.profile("ling").address=="旅伴","保存按钮写入档案")
		check(P.asset("ling","portrait")!=image_path and P.portrait_texture("ling")!=null,"形象复制进本机管理目录")
		check(P.asset("ling","model")!="" and studio._rig_holder.get_node("ResidentPortrait").visible,"工坊显示静态预览并保留独立的 3D 形象")
		var before := P.profile("ling")
		check(P.save("ling",{"address":"x".repeat(33)},{},root)!="" and P.profile("ling")==before,"超长称呼不截断保存")
		var bad_png := ProjectSettings.globalize_path("user://broken.png")
		var truncated := FileAccess.open(bad_png,FileAccess.WRITE)
		truncated.store_string("synthetic invalid image")
		truncated.close()
		check(P.save("ling",{},{"portrait":bad_png},root)!="" and P.profile("ling")==before,"损坏 PNG 不能替换旧形象")
		var bad_path := ProjectSettings.globalize_path("user://bad.glb")
		var bad := FileAccess.open(bad_path,FileAccess.WRITE)
		bad.store_string("not a model")
		bad.close()
		check(P.save("ling",{"address":"不应保存"},{"model":bad_path},root)!="" and P.profile("ling")==before,"坏模型不替换现有资料")
		ed.edit("ling")
		ed.address.text="不应保存"
		ed.get_cancel_button().pressed.emit()
		check(P.profile("ling")==before,"取消不更改档案")
		studio._role_buttons["nai"].pressed.emit()
		ed.edit("nai")
		check(ed.address.text=="" and not studio._rig_holder.get_node("ResidentPortrait").visible,"小奈不会继承小玲的立绘和文字")
		ed.address.text="朋友"
		ed.commit()
		ed.edit("xixi")
		check(not ed.model_row.visible,"汐汐不是小家中的第三位住户")
		ed.hide()
		var fields := P.with_voice("ling",{}).studio_profile as Dictionary
		check(fields.size()==4 and fields.address=="旅伴" and fields.trait=="爱读书" and not fields.has("portrait"),"模型只读文字，不读路径或素材")
		var by_role: Dictionary = root.get_node("CompanionCore")._studio_states({})
		check(by_role.ling.studio_profile!=by_role.nai.studio_profile and not by_role.has("xixi"),"编排会话按发言者区分")
		check(not root.get_node("CompanionCore")._studio_states({},["ling"]).has("nai"),"单人对话不发送另一人的档案")
	finish()

func finish() -> void:
	print("RESIDENT_STUDIO_CHECK checks=",checks," failures=",failed)
	quit(int(failed>0))
