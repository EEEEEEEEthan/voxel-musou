extends Node
const OUT:="/cursor/stores/bc-4c4cf582-4a1d-444e-b84f-00d43983e26e/media/combat2"
func _ready()->void:
	await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(OUT)
	var game=get_tree().current_scene
	game.ensure_controls()
	game.mission=0
	game.general=1
	game.headless=true
	game._build(game.mission,game.general)
	game.camera.begin(game.b,true)
	game.finale=0
	game.enter("battle")
	game.headless=false
	game.screen="battle"
	var c=game.b.campaign
	var post:Dictionary=c.posts[2]
	game.b.player=post.pos+Vector3(4,0,7)
	for u in game.b.units:
		if u.kind!=4 and u.hp>0 and u.pos.distance_squared_to(post.pos)<100:
			u.hp=0
	for i in 45:
		c._tick_posts(game.b,0.2)
	game.camera.position=post.pos+Vector3(-10,14,16)
	game.camera.look_at(post.pos+Vector3.UP*2)
	game.camera.yaw=0.35
	game.field.tick(7.0,0.016,game.b)
	game.army.draw_army(7.0,0.016,game.camera,false)
	game.ui.queue_redraw()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	_save("minimap_posts.png")
	print("MINIMAP_SHOTS_OK side=",post.side," capture=",post.capture)
	game.exiting=true
	game.set_process(false)
	get_tree().quit(0)
func _save(name:String)->void:
	var image:Image=get_viewport().get_texture().get_image()
	var path:=OUT+"/"+name
	assert(image.save_png(path)==OK)
	print("SHOT ",path)
