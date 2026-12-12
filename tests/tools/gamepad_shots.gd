extends Node
func _ready()->void:
	await get_tree().process_frame
	var game=get_tree().current_scene
	var root:=_out_dir()
	DirAccess.make_dir_recursive_absolute(root)
	print("GAMEPAD_SHOTS_BEGIN ",root)
	game.device="gamepad"
	game.enter("home",1)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	_save(game,root+"/gamepad_home.png")
	game.enter("settings")
	game.device="gamepad"
	await RenderingServer.frame_post_draw
	_save(game,root+"/gamepad_settings.png")
	game.enter("bindings")
	game.device="gamepad"
	await RenderingServer.frame_post_draw
	_save(game,root+"/gamepad_bindings.png")
	game.mission=0
	game.general=1
	game.headless=true
	game._build(game.mission,game.general)
	game.camera.begin(game.b,true)
	game.finale=0
	game.enter("battle")
	game.headless=false
	game.device="gamepad"
	game.b.rage=100
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	_save(game,root+"/gamepad_battle.png")
	print("GAMEPAD_SHOTS_OK ",root)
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
