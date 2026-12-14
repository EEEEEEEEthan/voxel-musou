extends Node
const Battle=preload("res://battle.gd")
const WARMUP:=30
const SAMPLES:=180
const STEP:=1.0/60
var game
var frame:=0
var last:=0
var times:=PackedInt64Array()
var cpu:=PackedInt64Array()
var live:=false
func _ready()->void:
	set_process(false)
	await get_tree().process_frame
	game=get_tree().current_scene
	game.set_process(false)
	game.mission=0
	game.general=1
	live="live" in OS.get_cmdline_user_args()
	game.data.high="high" in OS.get_cmdline_user_args()
	game._build(game.mission,game.general)
	if not game.headless:
		game.field.quality(game.data.high)
	game.screen="battle"
	game._save_timer=INF
	var b:=game.b as Battle
	b.invincible=600
	b.player=b.campaign.terrain.at(0,-267)
	b._place(b.escort,b.player+Vector3.BACK*3,Vector3.FORWARD)
	var first_ally:=b.squads.find(b.escort)+1
	for i in 6:
		var side:float=(i%3-1)*10.4
		var row:float=1.5+floorf(i/3.0)*6.5
		b._place(b.squads[2+i],b.player+Vector3(side,0,-row),Vector3.BACK)
		b._place(b.squads[first_ally+i],b.player+Vector3(side,0,row),Vector3.FORWARD)
	game.camera.begin(b,true)
	game.camera.zoom=1.33
	game.camera.tilt=0.23
	game.camera.follow(b,STEP)
	set_process(true)
func _process(delta:float)->void:
	var start:=Time.get_ticks_usec()
	game._process(delta if live else STEP)
	if frame>=WARMUP:
		cpu.append(Time.get_ticks_usec()-start)
		times.append(start-last)
	frame+=1
	last=start
	if times.size()<SAMPLES:
		return
	set_process(false)
	print("750 troops, high=",game.data.high," live=",live," viewport=",get_viewport().get_visible_rect().size)
	_report("frame",times)
	_report("update",cpu)
	game.quit_game()
func _report(title:String,samples:PackedInt64Array)->void:
	samples.sort()
	print("%s median %.2f ms, p95 %.2f ms, max %.2f ms"%[title,samples[SAMPLES/2]*0.001,samples[floori(SAMPLES*0.95)]*0.001,samples[-1]*0.001])
