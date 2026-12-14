extends Node
class ShotGuard extends RefCounted:
	func drive(_g)->void:
		pass
func _ready()->void:
	await get_tree().process_frame
	var game=get_tree().current_scene
	var root:=_out_dir()
	DirAccess.make_dir_recursive_absolute(root)
	print("GAMEPAD_SHOTS_BEGIN ",root)
	game.ensure_controls()
	game.device="gamepad"
	game.enter("bindings")
	game.device="gamepad"
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	_save(game,root+"/gamepad_bindings.png")
	game.mission=0
	game.general=1
	game.headless=true
	game._build(game.mission,game.general)
	game.camera.begin(game.b,true)
	game.finale=0
	# 占住 replay：避免丢焦点进暂停，且 drive 为空不抢输入。
	game.replay=ShotGuard.new()
	game.enter("battle")
	game.headless=false
	game.device="gamepad"
	game.screen="battle"
	game.b.rage=100
	var target=game.b.units[2]
	target.officer="敌将"
	target.hp=maxi(1,int(target.hp))
	target.pos=game.b.player+Vector3.FORWARD*4.5
	game.b.lock=2
	game.camera.follow(game.b,0.05)
	game.ui.queue_redraw()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	_save(game,root+"/gamepad_lock.png")
	print("GAMEPAD_SHOTS_OK ",root," lock=",game.b.lock," screen=",game.screen)
	game.replay=null
	game.exiting=true
	game.set_process(false)
	get_tree().quit(0)
func _out_dir()->String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot-dir="):
			return arg.trim_prefix("--shot-dir=")
	return OS.get_user_data_dir()+"/gamepad_shots"
func _save(game,path:String)->void:
	var image:Image=game.get_viewport().get_texture().get_image()
	var err:int=image.save_png(path)
	print("SHOT ",path," ",err)
