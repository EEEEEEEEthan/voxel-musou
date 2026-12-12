extends Node
class ShotGuard extends RefCounted:
	func drive(_g)->void:
		pass
func _ready()->void:
	await get_tree().process_frame
	var game=get_tree().current_scene
	var root:=_out_dir()
	DirAccess.make_dir_recursive_absolute(root)
	print("COMBAT2_SHOTS_BEGIN ",root)
	game.ensure_controls()
	game.data.difficulty=1
	game.mission=0
	game.general=1
	game.headless=true
	game._build(game.mission,game.general)
	game.camera.begin(game.b,true)
	game.finale=0
	game.replay=ShotGuard.new()
	game.enter("battle")
	game.headless=false
	var b=game.b
	b.campaign._boss(b,"华雄",b.campaign.terrain.at(0,-20),2080)
	b.player=b.boss.pos+Vector3(0,0,5.2)
	b.face=(b.boss.pos-b.player).slide(Vector3.UP).normalized()
	b.boss.face=-b.face
	b.boss.sequence=2
	b.phase=1
	b._windup(b.boss,0,b.player)
	for i in 8:
		game.camera.follow(b,0.05)
		await RenderingServer.frame_post_draw
	_save(game,root+"/boss_whirl_windup.png")
	b._release(b.boss,b.ENEMIES+b.ALLIES,null)
	for i in 10:
		b._army(1.0/30.0)
		game.army.draw_army(i/30.0,1.0/30.0,game.camera)
		game.camera.follow(b,1.0/30.0)
		await RenderingServer.frame_post_draw
	_save(game,root+"/boss_whirl_release.png")
	b.boss.sequence=3
	b.boss.wind=0
	b.boss.dash=0
	b.boss.recovery=0
	b.boss.followup=false
	b.boss.stun=0
	b._windup(b.boss,0,b.player)
	b._release(b.boss,b.ENEMIES+b.ALLIES,null)
	for i in 12:
		b._army(1.0/30.0)
		game.army.draw_army(i/30.0,1.0/30.0,game.camera)
		game.camera.follow(b,1.0/30.0)
		await RenderingServer.frame_post_draw
	_save(game,root+"/boss_leap.png")
	b.player=Vector3(0,0,2)
	for i in 24:
		var foe=b.units[i]
		var ally=b.units[b.ENEMIES+(i%b.ALLIES)]
		foe.hp=maxi(foe.hp,30)
		ally.hp=maxi(ally.hp,30)
		foe.pos=b.player+Vector3((i%6-2.5)*1.3,0,-2.0-floorf(i/6.0)*1.2)
		ally.pos=foe.pos+Vector3(0.9,0,0.35)
		foe.target=b.ENEMIES+(i%b.ALLIES)
		ally.target=i
		foe.wait=0
		ally.wait=0
	for i in 45:
		b._army(1.0/30.0)
		game.army.draw_army(i/30.0,1.0/30.0,game.camera)
		game.camera.follow(b,1.0/30.0)
		await RenderingServer.frame_post_draw
	_save(game,root+"/minion_melee.png")
	print("COMBAT2_SHOTS_OK ",root)
	game.replay=null
	game.exiting=true
	game.set_process(false)
	get_tree().quit(0)
func _out_dir()->String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot-dir="):
			return arg.trim_prefix("--shot-dir=")
	return OS.get_user_data_dir()+"/combat2"
func _save(game,path:String)->void:
	var image:Image=game.get_viewport().get_texture().get_image()
	var err:int=image.save_png(path)
	print("SHOT ",path," ",err)
