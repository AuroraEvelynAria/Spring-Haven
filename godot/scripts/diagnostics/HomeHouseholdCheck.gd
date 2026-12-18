extends SceneTree

## 新建独立手记，包含真实点击、导航烘焙、自动日程、跨天读档。无需联网。
const Scene := preload("res://scenes/SharedHome/SharedHome.tscn")
const Home := preload("res://scenes/SharedHome/SharedHome.gd")
const Memory := preload("res://scenes/SharedHome/HomeMemory.gd")
const House := Memory.Household
const Catalog := Memory.Catalog
var home: Home
var checks := 0
var failures := 0
var path := "user://diagnostics/chores_%d_%d.json" % [OS.get_process_id(),Time.get_ticks_usec()]


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, title: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(title)


func _key(code: Key) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.pressed = true
	root.push_input(key,true)
	key = key.duplicate()
	key.pressed = false
	root.push_input(key,true)


func _click(at: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.pressed = true
	root.push_input(event,true)
	await process_frame
	event = event.duplicate()
	event.pressed = false
	root.push_input(event,true)
	for i in 3:
		await process_frame


func _open(file: String) -> void:
	home = Scene.instantiate()
	home.online_dialogue = false
	home.memory_path = file
	root.add_child(home)
	home.life._rng.seed = 824
	for i in 13:
		await process_frame


func _close() -> void:
	home.queue_free()
	for i in 4:
		await process_frame


func _catalog() -> void:
	await _open(path)
	var layout := home.layout
	var editor := home.editor
	_key(KEY_Z)
	for i in 4:
		await process_frame
	_check(layout.snapshot().is_empty() and editor.visible,"默认布局无多余差异")
	for key in Catalog.STOCK:
		_check(not layout.is_out(key) and home.plan.movable[key].body.collision_layer==0,"库存没有碰撞 "+key)
		editor.retrieve(key)
		_check(layout.is_out(key) and layout.problem(key,home.life.agents)=="","新家具可取出 "+key)
		editor.dye(3)
		_check(layout.palette(key)==3 and not home.plan.movable[key].surfaces.is_empty(),"换色 "+key)
		editor.undo()
		editor.undo()
		_check(layout.snapshot().is_empty(),"撤销后仍是空布局 "+key)
	await _click(editor._stock.get_child(0).get_global_rect().get_center())
	_check(editor.selected=="endtable" and home.plan.stations.nook!=home.plan.stations.east,"圆几可读书")
	await _click(home.overview.unproject_position(layout.center("sofa")))
	await _click(editor._swatches[2].get_global_rect().get_center())
	_check(layout.palette("sofa")==2,"色卡点击")
	editor._select("reading")
	editor.dye(4)
	_check(layout.palette("armchair")==0,"相同模型的另一把椅子不染色")
	editor.store_item()
	_check(not layout.is_out("reading") and layout.palette("reading")==4,"收起后保留颜色")
	editor._select("table")
	editor.store_item()
	_check(layout.is_out("table"),"活动依赖家具不能收起")
	var poses := layout.snapshot()
	_key(KEY_ENTER)
	_check(not editor.visible and home.memory.furniture==poses,"自定义家具保存")
	await _close()
	await _open(path)
	_check(home.layout.snapshot()==poses and home.layout.is_out("endtable"),"重载后保留库存与颜色")
	_key(KEY_Z)
	home.editor.retrieve("reading")
	_check(home.layout.palette("reading")==4 and home.layout.is_out("reading"),"恢复原色和位置")
	home.editor.reset()
	_check(home.layout.snapshot().is_empty(),"重置全部陈设")
	_key(KEY_ESCAPE)
	_check(home.layout.snapshot()==poses,"取消不覆盖旧布局")
	home.memory.house.finish("novel",1,17.5,false)
	home.plan.house.sync(home.memory.house)
	_check(home.plan.house.pages.visible and home.plan.house.pages.position.y>0.5,"摊开的书在小圆几上")
	_key(KEY_Z)
	home.editor._select("endtable")
	home.editor.store_item()
	_check(home.plan.house.pages.position.y<0.5,"收起圆几后书回到客厅茶几")
	_key(KEY_ESCAPE)
	_check(home.plan.house.pages.position.y>0.5,"恢复圆几和书")
	await _close()


func _clock() -> void:
	var m := Memory.new()
	m.start_breakfast()
	m.start_breakfast()
	_check(m.house.eggs==3 and m.house.bread==3 and m.house.crumbs(),"重复开火不会重复扣库存")
	m.house.finish("wash",1,12.0,false)
	_check(m.house.next_job(1,12.1)=="air","另一位接手晾晒")
	m.house.finish("air",1,12.25,false)
	_check(m.house.dry_in(House.stamp(1,13.0))==90 and m.house.hanging(),"从挂起来才开始计时")
	_check(m.house.next_job(1,14.49)!="gather" and m.house.next_job(1,14.51)=="gather","晒干才收")
	m.house.finish("gather",1,14.6,true)
	m.house.finish("gather",1,14.9,true)
	_check(m.house.recent.size()==3 and m.house.helped.size()==1,"同一件家务不重复记")
	_check(not Catalog.valid("sofa",[0,0,0,9,1],m._integer),"无效色号")
	_check(not Catalog.valid("table",[0,0,0,0,0],m._integer),"核心家具不能藏进存档")
	_check(not m.house.restore({"bread":-1},1,m._integer),"无效库存")
	m = Memory.new()
	m.hour = 6
	m.away.saved_at = 1700000000
	m.away.resume(m,1700000000+15*3600)
	_check(m.house.eggs==9 and m.house.bread==9 and not m.house.crumbs(),"离线补货和打扫")
	_check(m.house.last.size()==7 and m.house.helped.is_empty(),"离线自主完成，玩家没有冒领")
	_check(m.stories.seen.has("suncloth") and m.stories.seen.has("leafmark"),"晾衣和红叶故事入册")
	m.away.resume(m,1700000000+8*86400)
	_check(m.house.recent.size()==8 and m.house.used_day==m.day,"多日记录有界")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	data.version = 5
	data.erase("house")
	data.furniture = {"table":[235,283,0]}
	var f := FileAccess.open(path,FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()
	m = Memory.new()
	m.open(path)
	_check(m.house.eggs==6 and m.furniture.table==[235,283,0],"第 5 版布局迁移")


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _fridge() -> void:
	await _open(path)
	var f := home.plan.fridge
	var stock := home.memory.house
	var original := stock.bread
	var time := home.sun.hour
	home.memory.stories.complete("packed",home.memory.day,time)
	home.plan.covered.show()
	await _click(home.overview.unproject_position(f.global_position+Vector3(0,1.15,0.4)))
	_check(home.pantry.visible and home.life.paused,"点冰箱进入近景并暂停")
	await create_timer(0.8).timeout
	_check(f.fraction==1 and f.glow.visible and home.sun.hour==time,"冰箱门和照明")
	_check(f.bread[original-1].visible and not f.bread[original].visible,"吐司层与库存一致")
	_key(KEY_E)
	_key(KEY_E)
	_check(stock.bread==original-1 and not f.bread[original-1].visible,"取一片吐司，一天一次")
	_check(home.memory.has_plate() and home.plan.covered.visible,"不挪用留饭")
	_key(KEY_R)
	_check(stock.eggs==9 and stock.bread==8 and f.eggs[8].visible,"补货更新实物")
	_key(KEY_ESCAPE)
	await create_timer(0.8).timeout
	_check(not home.pantry.visible and not home.life.paused and f.fraction==0 and not f.glow.visible,"关门恢复生活")
	_check(root.get_camera_3d()==home.overview,"还原俯视")
	_key(KEY_TAB)
	await _frames(5)
	var cam := root.get_camera_3d()
	home.player.position = Vector3(4.5,0.03,-1.03)
	await _frames(4)
	_key(KEY_I)
	_check(not home.pantry.visible,"卧室隔墙不能开冰箱")
	home.player.position = Vector3(4.35,0.03,1.88)
	await _frames(4)
	_key(KEY_I)
	await create_timer(0.7).timeout
	_check(home.pantry.visible and not home.player.input_enabled,"第一人称站在冰箱前可以开门")
	_key(KEY_I)
	await create_timer(0.7).timeout
	_check(home.player.input_enabled and root.get_camera_3d()==cam,"恢复第一人称输入")
	_key(KEY_TAB)
	_key(KEY_P)
	_key(KEY_I)
	await create_timer(0.7).timeout
	_key(KEY_ESCAPE)
	await create_timer(0.7).timeout
	_check(home.life.paused,"原本已暂停时保持暂停")
	await _close()
	await _open(path)
	_check(home.memory.house.eggs==9 and home.memory.house.bread==8 and home.memory.house.snack_day==home.memory.day,"读档保留冰箱和加餐记录")
	_check(home.plan.fridge.bread[7].visible and not home.plan.fridge.bread[8].visible,"重开时货架一致")
	await _close()


func _day() -> void:
	home = Scene.instantiate()
	home.online_dialogue = false
	home.memory_path = ":memory:"
	var m := home.memory
	m.day = 2
	m.hour = 9.4
	m.stories.complete("breakfast",2,7.5)
	m.start_breakfast()
	m.finish_eating("berry")
	m.breakfast_stage = 3
	m.furniture = {"endtable":[-419,-58,0,0,1],"sofa":[-338,66,0,2,1]}
	root.add_child(home)
	home.life._rng.seed = 824
	var c := home.life.chores
	var props := home.plan.house
	var observed := {}
	var timeout := create_timer(267.0)
	while timeout.time_left>0:
		await process_frame
		if c.job=="gather" and c.seconds>0.3 and not c.helped:
			_key(KEY_G)
		if c.job=="air" and props.bundle.visible and home.life.moving[1]:
			observed.carry = true
		if props.linen.visible and m.house.hanging():
			observed.laundry = true
		if props.broom.visible and props.crumbs.visible:
			observed.broom = true
		if props.grocery.visible and home.plan.fridge.fraction>0.8:
			observed.eggs = true
		if m.house.reading() and props.pages.visible and props.open_book.visible and props.pages.position.y>0.5:
			observed.opened = true
		if m.house.last.has("mark") or m.day>2:
			break
	_check(m.house.last.size()==7 and m.day==2,"七项家务和习惯")
	_check(observed.size()==5,"搬运、晾晒、扫帚、食材和摊开的书 "+str(observed))
	_check(m.house.helped.size()==1 and m.house.helped.has("gather"),"只有玩家参与的任务标记为共同完成")
	_check(props.folded.visible and not props.linen.visible and not props.crumbs.visible,"收拾后的痕迹")
	_check(props.closed_book.visible and not props.open_book.visible and props.pages.visible,"合书夹上红叶")
	_check(home.life.failures==0,"编辑后整日自主走动")
	_key(KEY_U)
	_check(home.hud.journal.visible and home.hud.journal.tab==4 and home.life.paused,"家务簿暂停时间")
	_key(KEY_ESCAPE)
	_check(not home.life.paused,"家务簿退出后恢复")
	print("HOUSEHOLD ",m.house.recent," routes_failed=",home.life.failures)
	await _close()


func _run() -> void:
	await _catalog()
	_clock()
	await _open(path)
	_check(home.plan.table_at().is_equal_approx(Vector3(2.35,0,2.83)),"旧手记的真实餐桌位置")
	await _close()
	await _fridge()
	await _day()
	for suffix in ["",".bak"]:
		if FileAccess.file_exists(path+suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	print("HOME_HOUSEHOLD_CHECK checks=",checks," failures=",failures)
	quit(int(failures>0))
