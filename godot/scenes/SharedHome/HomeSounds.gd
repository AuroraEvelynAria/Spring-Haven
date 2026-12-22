extends AudioStreamPlayer

## 由短噪声、衰减的泛音和落水声合成，样本在第一次使用后复用。
const Together := preload("res://scenes/SharedHome/HomeTogether.gd")
const Reader := preload("res://scenes/IndoorRoom/WindowReader.gd")
const RATE := 22050
const BREAKFAST := ["pan","cup","plate","chair","bite","clear","wash","dry"]
const AUDIO_DIR := "res://assets/shared_home/audio/"
const USER_AUDIO := "user://SpringHaven/audio/"
var _clips := {}
var _players: Array[AudioStreamPlayer] = []
var _vinyl_level := 0.0
var _next_voice := 0


func breakfast_cue(kind: String) -> void:
	if not kind in BREAKFAST or DisplayServer.get_name()=="headless":
		return
	if not _clips.has(kind):
		_clips[kind] = breakfast_clip(kind)
	if _players.size()<5:
		var channel := AudioStreamPlayer.new()
		add_child(channel)
		_players.append(channel)
	var voice := _players[_next_voice]
	_next_voice = (_next_voice+1)%5
	voice.stop()
	voice.stream = _clips[kind]
	var settings := get_node_or_null("/root/Settings")
	var master := 0.8
	if settings:
		master = clampf(float(settings.settings.audio.get("master",0.8)),0.0,1.0)
	var gain := float(settings.settings.audio.get("breakfast",1.0)) if settings else 1.0
	voice.volume_db = meal_db(master,gain)
	voice.play()


static func meal_db(master: float, gain: float) -> float:
	return linear_to_db(maxf(clampf(master,0,1)*clampf(gain,0,1),0.00001))-6


func pause_meal(value: bool) -> void:
	for voice in _players:
		voice.stream_paused = value


# 本地声音可以直接放到存档目录旁，无须重新导出。已导入资源用于随工程分发。
func breakfast_clip(kind: String, folder := USER_AUDIO) -> AudioStream:
	if not kind in BREAKFAST:
		return null
	for ext in [".ogg",".wav",".mp3"]:
		var path: String = folder+kind+ext
		if FileAccess.file_exists(path):
			var clip: AudioStream
			match ext:
				".ogg": clip = AudioStreamOggVorbis.load_from_file(path)
				".wav": clip = AudioStreamWAV.load_from_file(path)
				".mp3": clip = AudioStreamMP3.load_from_file(path)
			if clip:
				return _once(clip)
	for ext in [".ogg",".wav",".mp3"]:
		var path: String = AUDIO_DIR+kind+ext
		if ResourceLoader.exists(path):
			var clip := load(path) as AudioStream
			if clip:
				return _once(clip.duplicate())
	return _kitchen_sound(kind)


func _once(clip: AudioStream) -> AudioStream:
	if clip is AudioStreamWAV:
		clip.loop_mode = AudioStreamWAV.LOOP_DISABLED
	elif clip is AudioStreamOggVorbis or clip is AudioStreamMP3:
		clip.loop = false
	return clip


func _kitchen_sound(kind: String) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 270
	var bytes := PackedByteArray()
	var duration: float = {"pan":5.6,"wash":5.55,"dry":1.0,"chair":0.64,"bite":0.35}.get(kind,0.8)
	var size := floori(RATE*duration)
	bytes.resize(2*size)
	var low := 0.0
	for i in size:
		var t := float(i)/RATE
		var r := rng.randf_range(-1,1)
		low = lerpf(low,r,0.12)
		var sample := 0.0
		match kind:
			"wash":
				sample = (low*0.44+r*0.035)*(0.8+0.2*sin(t*9))
				var drop := fmod(t,0.27)
				sample += sin(drop*TAU*(610+drop*1900))*0.065*exp(-34*drop)
			"pan": sample = (r-low)*0.042+0.16*r*exp(-100*fmod(t,0.077))
			"bite": sample = (r-low)*0.115*exp(-14*t)*(0.5+0.5*cos(93*t))
			"chair": sample = (0.34*low+0.08*sin(TAU*t*(117.0+21.0*t)))*sin(t/duration*PI)
			"dry": sample = 0.37*low*pow(sin(t*PI*3),2)
			_:
				var f := 1530 if kind=="cup" else (936 if kind=="plate" else 712)
				var d := t if t<0.135 else t-0.135
				sample = (sin(TAU*d*f)*0.16+sin(TAU*d*f*1.54)*0.08+0.18*low)*exp(-d*18)
		sample *= minf(1,120*t)*minf(1,22*(duration-t))
		bytes.encode_s16(2*i,int(32767*clampf(sample,-1,1)))
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = RATE
	sound.data = bytes
	return sound


func _exit_tree() -> void:
	for voice in _players:
		voice.stop()
		voice.stream = null
	_players.clear()
	stop()
	stream = null


func follow(task: Together) -> void:
	if task.phase==Together.Phase.WORK:
		_sound(task.task)
	elif task.phase==Together.Phase.FINISHED:
		_sound("saved")
	elif task.phase==Together.Phase.FREE:
		stop()


func record(value: bool) -> void:
	if value:
		_sound("vinyl")
		_vinyl_level = volume_db
	elif stream!=null and stream==_clips.get("vinyl"):
		stop()


func soften_record(delta: float) -> void:
	if stream!=null and stream==_clips.get("vinyl"):
		volume_db = move_toward(volume_db,_vinyl_level-13,delta*12)


func play_detail(kind: String) -> void:
	if not playing:
		_sound(kind)


func _sound(kind: String) -> void:
	if DisplayServer.get_name()=="headless":
		return
	var settings := get_node_or_null("/root/Settings")
	var master := 0.8
	if settings:
		master = clampf(float(settings.settings.audio.get("master",0.8)),0.0,1.0)
	if master<=0:
		return
	if not _clips.has(kind):
		_clips[kind] = Reader.page_sound() if kind=="read" else _synth(kind)
	volume_db = linear_to_db(master)-8.0
	stream = _clips[kind]
	play()


func _synth(kind: String) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 733
	var samples := PackedByteArray()
	var count := RATE*2
	var melody := [659.25,784.0,587.33,523.25,493.88,392.0,440.0,523.25,587.33,659.25,880.0,784.0,659.25,587.33,523.25,392.0]
	if kind=="vinyl":
		count = RATE*8
	elif kind=="shutter":
		count = int(RATE*0.24)
	samples.resize(count*2)
	var low := 0.0
	var phase := 0.0
	var period := 0.068 if kind=="water" else 0.12
	for i in count:
		var t := float(i)/RATE
		var noise := rng.randf_range(-1.0,1.0)
		low = lerpf(low,noise,0.135)
		var value := 0.0
		if kind=="vinyl":
			var idx := floori(t*2.0)
			var dt := fmod(t,0.5)
			var note := TAU*float(melody[idx])*dt
			var bass := TAU*float([130.81,110,87.31,98][floori(t/2.0)])*fmod(t,2.0)
			value = (sin(note)+0.32*sin(2.003*note))*0.15*exp(-6.4*dt)*minf(1.0,dt*95)
			value += 0.074*(sin(bass)+0.28*sin(1.5*bass))*sin(PI*fmod(t,2.0)/2)
			value += low*0.02
		elif kind=="shutter":
			for offset in [0.0,0.072]:
				var dt: float = t-offset
				if dt>=0:
					value += (0.21*noise+0.15*sin(TAU*dt*720))*exp(-dt*91)*minf(1,dt*830)
		elif kind=="chime":
			var ring := TAU*1318.51*t
			value = (sin(ring)+0.37*sin(2.71*ring)+0.18*sin(4.22*ring))*0.17*exp(-3.2*t)*minf(1,t*290)
		elif kind=="saved":
			for j in 2:
				var dt := maxf(0,t-j*0.14)
				var angle := dt*TAU*(659.26 if j==0 else 987.77)
				value += (sin(angle)+0.2*sin(2.03*angle))*0.13*exp(-6.7*dt)*minf(1,dt*90.0)
		elif kind=="fold":
			var shake := exp(-pow((t-0.56)*4.1,2))+exp(-pow((t-1.42)*6.8,2))
			value = low*0.63*shake+sin(t*TAU*88.0)*0.09*exp(-pow((t-1.46)*14.0,2))
		else:
			var drop := fposmod(t,period)
			if drop<1.0/RATE:
				phase = rng.randf_range(600,1120)
			var bubble := sin(TAU*drop*(phase+2400.0*drop))*exp(-drop*58.0)
			value = (0.22*low+0.10*bubble)*sin(PI*t*0.5)
			if kind=="tea":
				value += 0.08*sin(TAU*t*1568.0)*exp(-6.0*t)
		samples.encode_s16(i*2,int(clampf(value,-1.0,1.0)*32767))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = RATE
	clip.data = samples
	if kind=="vinyl":
		clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
		clip.loop_end = count
	return clip
