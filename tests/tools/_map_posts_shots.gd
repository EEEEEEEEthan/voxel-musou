extends Node
const OUT:="/cursor/stores/bc-4c4cf582-4a1d-444e-b84f-00d43983e26e/media/combat2"
func _ready()->void:
	await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(OUT)
	var main=get_tree().current_scene
	if main:
		main.hide()
		main.process_mode=Node.PROCESS_MODE_DISABLED
	var vp:=SubViewport.new()
	vp.size=Vector2i(1280,720)
	vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	vp.transparent_bg=false
	add_child(vp)
	var world=load("res://world.gd").new()
	vp.add_child(world)
	var camera:=Camera3D.new()
	vp.add_child(camera)
	camera.current=true
	camera.far=900
	camera.fov=58
	var battle=load("res://battle.gd").new(0,1,1)
	var c=battle.campaign
	world.build(0,true)
	var legion=load("res://legion.gd").new()
	vp.add_child(legion)
	legion.build(battle)
	camera.position=Vector3(90,160,130)
	camera.look_at(Vector3(0,8,-160))
	world.tick(4.0,0.016,battle)
	legion.draw_army(4.0,0.016,camera,false)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	_save(vp,"map_panorama.png")
	var post:Dictionary=c.posts[2]
	battle.player=post.pos+Vector3(6,0,10)
	c._claim(battle,post,1)
	c.packs.append({"pos":post.pos+Vector3(2,0,-2),"life":20.0})
	world.tick(9.0,0.016,battle)
	legion.draw_army(9.0,0.016,camera,false)
	camera.position=post.pos+Vector3(-14,18,20)
	camera.look_at(post.pos+Vector3.UP*3)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	_save(vp,"post_capture.png")
	var east:Dictionary=c.posts[2]
	camera.position=east.pos+Vector3(22,32,-12)
	camera.look_at(east.pos+Vector3.UP)
	world.tick(10.0,0.016,battle)
	legion.draw_army(10.0,0.016,camera,false)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	_save(vp,"post_enemy_camp.png")
	print("MAP_POSTS_SHOTS_OK posts=",c.posts.size())
	get_tree().quit(0)
func _save(vp:SubViewport,name:String)->void:
	var image:Image=vp.get_texture().get_image()
	var path:=OUT+"/"+name
	assert(image.save_png(path)==OK)
	print("SHOT ",path," ",image.get_width(),"x",image.get_height())
