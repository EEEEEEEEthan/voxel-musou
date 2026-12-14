extends Node
const RATE:=22050
const D4:=293.6648
const LAYERS:=["march","clash","duel"]
var _bank:Dictionary[String,AudioStream]={}
var _rng:=RandomNumberGenerator.new()
var _effects:AudioStreamPlaybackPolyphonic
var _bus:StringName
var _cooldowns:Dictionary[String,float]={}
var _score:=AudioStreamSynchronized.new()
var _army:AudioStreamPlayer
var _camp:AudioStreamPlayer
var _ending:AudioStreamPlayer
var _voice:AudioStreamPlayer
var _codas:Dictionary[String,AudioStreamOggVorbis]={}
var _combat:=false
var _duel:=false
var _clash_left:=0.0
var _musou_left:=0.0
var _clash_gain:=0.0
var _duel_gain:=0.0
var _duck:=0.0
func _ready()->void:
	if DisplayServer.get_name()=="headless":
		set_process(false)
		return
	_rng.seed=317
	_lute()
	_impacts()
	_bank["short"]=_track("voices/effort",false)
	_bank["long"]=_track("voices/warcry",false)
	_bus="Battle_%d"%get_instance_id()
	var index:=AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(index,_bus)
	var limiter:=AudioEffectHardLimiter.new()
	limiter.ceiling_db=-1.8
	AudioServer.add_bus_effect(index,limiter)
	var voices:=AudioStreamPolyphonic.new()
	voices.polyphony=24
	var sounds:=_player(voices)
	sounds.volume_db=-7.0
	sounds.play()
	_effects=sounds.get_stream_playback()
	_score.stream_count=LAYERS.size()
	for i in LAYERS.size():
		_score.set_sync_stream(i,_track(LAYERS[i],true))
		_score.set_sync_stream_volume(i,0.0 if i==0 else -80.0)
	_army=_player(_score)
	_camp=_player(_track("camp",true))
	_ending=_player(null)
	_bank["capture"]=_track("capture",false)
	_bank["defeat"]=_track("voices/defeat",false)
	_voice=_player(null)
	_voice.volume_db=-0.5
	for key in ["win","lose"]:
		_codas[key]=_track(key,false)
	_camp.play()
func _exit_tree()->void:
	if not _bus.is_empty():
		var index:=AudioServer.get_bus_index(_bus)
		if index>0:
			AudioServer.remove_bus(index)
func _track(key:String,loop:bool)->AudioStreamOggVorbis:
	var path:="res://music/%s.ogg"%key
	var stream:AudioStreamOggVorbis
	if FileAccess.file_exists(path):
		stream=AudioStreamOggVorbis.load_from_file(path)
	else:
		stream=load(path)
	stream.loop=loop
	return stream
func _player(stream:AudioStream)->AudioStreamPlayer:
	var player:=AudioStreamPlayer.new()
	player.bus=_bus
	player.stream=stream
	player.volume_db=-80
	add_child(player)
	return player
func silence()->void:
	set_process(false)
	for player in get_children():
		player.stop()
	_effects=null
func battle(active:bool)->void:
	if active==_combat or not _effects:
		return
	_combat=active
	_duel=false
	_clash_left=0.0
	_musou_left=0.0
	if active:
		_clash_gain=0.0
		_duel_gain=0.0
		_score.set_sync_stream_volume(1,-80)
		_score.set_sync_stream_volume(2,-80)
		_army.volume_linear=0.72
		_army.play()
func duel(active:bool)->void:
	_duel=_combat and active
func _process(delta:float)->void:
	for event in _cooldowns:
		_cooldowns[event]-=delta
	var coda:=_ending.playing and not _combat
	var camp:=not _combat and (not coda or _ending.get_playback_position()>_ending.stream.get_length()-2.2)
	_fade(_camp,camp,delta,1.2,0.31)
	if _voice.playing:
		_duck=0.73
	_fade(_army,_combat,delta,0.17,0.24)
	_fade(_ending,coda,delta,0.16,0.29)
	if _combat:
		var peak:=_duel or _musou_left>0.0
		var clash:=peak or _clash_left>0.0
		_clash_gain=move_toward(_clash_gain,float(clash),delta/(0.33 if clash else 1.6))
		_duel_gain=move_toward(_duel_gain,float(peak),delta/(0.18 if peak else 0.95))
		_score.set_sync_stream_volume(1,linear_to_db(maxf(_clash_gain,0.0001)))
		_score.set_sync_stream_volume(2,linear_to_db(maxf(_duel_gain,0.0001)))
		_clash_left-=delta
		_musou_left-=delta
	_duck=move_toward(_duck,0.0,delta*1.15)
func _fade(player:AudioStreamPlayer,active:bool,delta:float,rise:float,fall:float)->void:
	if not player.playing:
		if not active:
			return
		player.play()
	var gain:=move_toward(player.volume_linear,1.0-_duck if active else 0.0,delta/(rise if active else fall))
	if gain<=0.0:
		player.stop()
	player.volume_linear=maxf(gain,0.0001)
func fx(event:String)->void:
	if _effects==null or _cooldowns.get(event,0.0)>0.0:
		return
	if event in ["hit","hurt","parry","block","kill","musou"]:
		_duck=0.26
		_army.volume_linear=minf(_army.volume_linear,1.0-_duck)
		_clash_left=5.6
		if event=="musou":
			_musou_left=4.8
	_cooldowns[event]=0.055
	var p:=_rng.randf_range(0.93,1.07)
	match event:
		"voice0","voice1","voice2","voice3":
			var hero:=event.to_int()
			_cooldowns[event]=0.51
			_play("short",-3,p*[1.04,0.93,0.86,1.12][hero])
		"roar":
			_cooldowns[event]=1.65
			_play("long",-5,p*0.97)
		"cry":
			_cooldowns[event]=0.82
			_play("short",-13,_rng.randf_range(0.78,1.12))
		"ui":_play("lute",-10,2.0)
		"swish":_play("swing",-2,p*1.18)
		"sweep":_play("swing",-1,p*0.82)
		"officer_swing":
			_cooldowns[event]=0.14
			_play("swing",-7,p*0.91)
		"soldier_swing":
			_cooldowns[event]=0.12
			_play("swing",-13,p*1.33)
		"heavy":
			_play("drum",-7,0.85)
		"hit":
			_play("impact",-4,p)
			_cooldowns[event]=0.075
		"parry":
			_play("clang",-5,1.34)
			_play("rim",-7,1.1)
		"dodge":_play("wind",-7,p*1.2)
		"musou":
			_play("gong",-5,1.12)
			_play("drum",-5,0.88)
			_play("swing",-6,0.46)
		"kill":
			if _cooldowns.get("hit",0.0)<=0.0:
				_play("impact",-7,0.68*p)
				_cooldowns["hit"]=0.055
			_play("lute",-13,1.5)
			_cooldowns[event]=0.14
		"win","lose":
			battle(false)
			_ending.stream=_codas[event]
			_ending.volume_linear=0.77
			_ending.play()
		"hurt":_play("impact",-4,0.57*p)
		"block":_play("clang",-7,0.78*p)
		"capture","defeat":
			if event=="capture" and _voice.playing and _voice.stream==_bank["defeat"]:
				return
			_voice.stream=_bank[event]
			_duck=0.73
			_army.volume_linear=minf(_army.volume_linear,0.27)
			if event=="capture":
				_play("gong",-6,1.24)
				_play("drum",-4,0.71)
			else:
				_play("drum",-6,0.72)
			_voice.play()
		"charge":
			_play("gong",-4,0.73)
			_play("rim",-3,0.58)
			_clash_left=5.0
		"gallop":
			_play("wind",-2,0.61)
			_play("drum",-2,0.82)
		"volley":
			_play("twang",-3,0.72)
			_play("twang",-5,1.26)
			_play("wind",-3,0.72)
		"rally":_play("drum",-6,1.2)
		"breach":
			_play("impact",-1,0.54)
			_play("rim",-6,0.66)
		"bow":
			_play("twang",-6,p)
			_play("wind",-11,1.8)
func _play(sample:String,db:float,pitch:=1.0)->void:
	_effects.play_stream(_bank[sample],0.0,db,pitch)
func _save(key:String,pcm:PackedFloat32Array,wide:=false)->void:
	var data:=PackedByteArray()
	var stride:=4 if wide else 2
	data.resize(pcm.size()*stride)
	for i in pcm.size():
		var fade:=minf(1.0,(pcm.size()-i)/480.0)
		var l:=pcm[i]
		var r:=l
		if wide:
			if i>=1741:
				l+=0.21*pcm[i-1741]
			if i>=2609:
				r+=0.19*pcm[i-2609]
			data.encode_s16(i*stride+2,int(tanh(r)*32767*fade))
		data.encode_s16(i*stride,int(tanh(l)*32767*fade))
	var wav:=AudioStreamWAV.new()
	wav.format=AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate=RATE
	wav.stereo=wide
	wav.data=data
	_bank[key]=wav
func _lute()->void:
	var pcm:=PackedFloat32Array()
	pcm.resize(int(RATE*1.25))
	for i in pcm.size():
		var t:=float(i)/RATE
		var a:=TAU*D4*t
		var pick:=sin(a*2.01)*0.31+sin(a*3.015)*0.23+sin(a*6.09)*0.14
		pcm[i]=(0.51*sin(a)+pick*exp(-5*t))*exp(-3.8*t)*minf(1,t*600)
	_save("lute",pcm,true)
func _impacts()->void:
	var pcm:=PackedFloat32Array()
	for key in ["drum","rim","impact","gong","clang","twang","swing","wind"]:
		var length:=2.35 if key=="gong" else (0.85 if key in ["drum","clang"] else 0.4)
		if key=="swing":
			length=0.58
		pcm.resize(int(RATE*length))
		var body:=0.0
		var gust:=0.0
		var air:=0.0
		var breath:=0.0
		var low:=0.0
		var mid:=0.0
		for i in pcm.size():
			var t:=float(i)/RATE
			var a:=TAU*t
			var noise:=_rng.randf_range(-1,1)
			low+=(noise-low)*0.08
			mid+=(noise-mid)*0.46
			match key:
				"drum":
					var skin:=sin(71*a-8.0*exp(-45*t))*0.73+sin(119*a)*0.19
					pcm[i]=skin*exp(-6*t)+mid*0.57*exp(-46*t)
				"rim":
					pcm[i]=(0.5*sin(202*a)+0.35*sin(467*a)+mid*0.65)*exp(-18*t)
				"impact":
					var thump:=sin(98*a-15*exp(-58*t))*exp(-16*t)
					pcm[i]=0.8*thump+(noise*0.55+mid)*exp(-38*t)
				"gong":
					var mode:=146*a+4*exp(-6*t)
					var ring:=sin(mode)+sin(mode*1.474)*0.7+sin(mode*2.53)*0.49
					pcm[i]=0.34*ring*exp(-1.55*t)+(sin(mode*6.89)*0.2+mid*0.5)*exp(-8*t)
				"clang":
					var metal:=sin(a*742)*0.37+sin(a*1172)*0.31+sin(a*1987)*0.18
					pcm[i]=metal*exp(-6*t)+noise*0.68*exp(-65*t)
				"twang":
					var string:=387*a-9*exp(-30*t)
					pcm[i]=(sin(string)*0.46+sin(string*2.1)*0.25+mid*0.5)*exp(-14*t)
				"swing":
					# 两层共振风声随挥动先升后降，低频气流在掠过后逐渐消散。
					var rise:=smoothstep(0,0.095,t)
					var pass_by:=smoothstep(0.065,0.27,t)
					var f:=TAU*(215.0+185.0*rise-260.0*pass_by)/RATE
					body+=f*gust
					gust+=f*(noise-body-0.31*gust)
					air+=2.65*f*breath
					breath+=2.65*f*(noise-air-0.56*breath)
					var tail:=maxf(0,t-0.095)
					var swell:=rise*exp(-9.0*tail)
					pcm[i]=(1.5*gust+0.42*breath+0.7*low)*swell+body*0.56*smoothstep(0.09,0.19,t)*exp(-7*tail)
				"wind":
					var swell:=minf(1.0,t*9)*exp(-14*maxf(0.0,t-0.11))
					air=low*1.6
					pcm[i]=(air+0.16*sin(a*(540-810*t)))*swell
			pcm[i]*=minf(1.0,t*1100)
		_save(key,pcm,key in ["gong","swing"])
