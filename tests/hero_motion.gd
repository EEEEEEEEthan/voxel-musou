extends Node
func _ready()->void:
	var actor=load("res://actors.gd").new()
	add_child(actor)
	var army=load("res://legion.gd").new()
	actor.position=Vector3(2,1,-4)
	actor.rotation.y=0.79
	var root_pose:Transform3D=actor.transform
	for kind in [0,1,2,4]:
		actor.build(kind)
		actor.pose(0.31,0.4,"musou",0.4,0)
		actor.set_stains(Vector2(0.4,0.5),kind)
		army._flash(actor,true)
		assert(actor._body.material_override is ShaderMaterial and actor._body.material_overlay!=null)
		assert(actor._ghost.visible and actor._tint.albedo_color.a<0.2)
		for copy in actor._copies:
			assert(copy.material_override==actor._tint and copy.material_overlay==null,"残影被实体材质覆盖")
		var ribbon_found:=false
		for child in actor.get_children():
			if child is MeshInstance3D and child.mesh==actor._trail:
				ribbon_found=true
				assert(child.get_active_material(0)==actor._ink and child.material_overlay==null,"刀光被实体材质覆盖")
		assert(ribbon_found)
		army._flash(actor,false)
		actor.pose(0.31,0.4,"idle",0,0)
		var rest:Transform3D=actor._body.transform
		var silhouettes:Array[Transform3D]=[]
		for action in ["light","heavy","counter","musou","parry","dodge"]:
			var steps:=range(1,5) if action=="light" else range(5) if action=="heavy" else [0]
			for combo:int in steps:
				actor.pose(0.31,0.4,action,0.4,combo)
				var contact:Transform3D=actor._body.transform
				assert(not contact.is_equal_approx(rest))
				for previous in silhouettes:
					assert(not previous.is_equal_approx(contact),"动作重复：%d %s %d"%[kind,action,combo])
				silhouettes.append(contact)
				if action!="dodge":
					assert(actor._trail.get_surface_count()>0)
				for i in 21:
					actor.pose(0.31,0.4,action,i/20.0,combo)
					assert(actor.transform.is_equal_approx(root_pose))
					assert(actor._body.transform.is_finite())
					for prop in actor._weapons:
						var model:Transform3D=actor._body.transform*prop.transform
						var length:float=1.706 if kind==0 and prop==actor._weapons[0] else actor.LENGTH[kind]
						assert(model.is_finite())
						assert((model*(Vector3.UP*length)).y>=0.0,"收势穿地：%d %s %d"%[kind,action,combo])
						assert((model*(Vector3.DOWN*(0.417 if kind==0 else 1.607))).y>=0.0)
					for side in 2:
						var hand:Vector3=actor._cuffs[side].transform*Vector3(0,-0.382,0)
						var target:Vector3=actor._weapons[side].position if kind==0 else actor._weapons[0].transform*Vector3(0,(side*2-1)*0.375,0)
						if kind==2 and action=="musou" and i in range(8,20):
							var shaft:Vector3=actor._weapons[0].transform.affine_inverse()*hand
							if side==1:
								assert(Vector2(shaft.x,shaft.z).length()<0.001 and shaft.y>0.37 and shaft.y<1.2,"右手始终握住矛杆")
							elif i in range(13,18):
								assert(hand.distance_to(target)>0.8,"落地后左手松开")
								var tip:Vector3=actor._body.transform*actor._weapons[0].transform*(Vector3.UP*actor.LENGTH[kind])
								assert(absf(tip.y-0.03*actor._size)<0.001,"怒吼时矛尖钉住地面")
						else:
							assert(hand.distance_to(target)<0.0001,"手部脱离挂点")
						assert(actor._boots[side].transform.is_finite())
				assert(actor._body.transform.is_equal_approx(rest),"收招未归位：%d %s %d"%[kind,action,combo])
				assert(not actor._ghost.visible and actor._trail.get_surface_count()==0)
				actor.pose(0.31,0.4,action,0.4,combo)
				assert(actor._body.transform.is_equal_approx(contact))
		actor.pose(0,0,"guard",0,0)
		var guard:Transform3D=actor._body.transform
		actor.pose(0,0,"parry",0.4,0)
		assert(not guard.is_equal_approx(actor._body.transform))
		actor.pose(0,0,"musou",0.4,0)
		assert(actor._ghost.visible)
		actor.pose(0,0,"hit",0.4,0)
		assert(not actor._ghost.visible and actor._trail.get_surface_count()==0)
	for kind in [0,1,2,3,4]:
		actor.build(kind)
		actor.pose(0,1,"idle",0,0)
		var planted:Vector3=actor._boots[0].global_position
		var lifted:Vector3=actor._boots[1].global_position
		var direction:Vector3=-actor.basis.z
		for step in 6:
			var delta:Vector3=direction*0.09
			actor.position+=delta
			actor.travel(delta)
			actor.pose(step*0.1,1,"idle",0,0)
			var support:Vector3=actor._boots[0].global_position
			assert(support.is_equal_approx(planted),"支撑脚必须留在落地点")
		assert((actor._boots[1].global_position-lifted).dot(direction)>0,"抬脚向移动方向迈出")
	actor.build(3)
	var bosses:Array[Transform3D]=[]
	for combo in range(1,6):
		actor.pose(0,0,"light",0.4,combo)
		assert(actor._trail.get_surface_count()>0)
		for previous in bosses:
			assert(not previous.is_equal_approx(actor._body.transform))
		bosses.append(actor._body.transform)
		actor.pose(0,0,"light",1,combo)
		assert(actor._trail.get_surface_count()==0)
	army.free()
	actor.free()
	await get_tree().process_frame
	get_tree().current_scene.quit_game()
