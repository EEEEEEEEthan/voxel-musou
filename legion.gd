extends Node3D

const Actors = preload("res://actors.gd")
const Battle = preload("res://battle.gd")
const SUN = Color("ffca64")
const JADE = Color("56ffe2")
const RED = Color("ff4931")
const PALE = Color("fffcd5")

var models: Array[MultiMesh] = []
var shade: MultiMesh
const BLOOD_CAP:=384
class Drop:
	var pos:Vector3
	var velocity:Vector3
	var width:float
	var stain:=0.0
	var tilt:=Basis.IDENTITY

var blood:MultiMesh
var drops:Array[Drop]=[]
var _cursor:=0
var particles: MultiMesh
var standards:MultiMesh
var streak := ImmediateMesh.new()
var streak_mat := StandardMaterial3D.new()
var hero: Node3D
var enemy: Node3D
var shards := []
var waves := []
var high := true
var _flare:OmniLight3D
var sim: Battle
var running := 0.0
var visible_soldiers := 0
var _rng := RandomNumberGenerator.new()
var _hit_material := StandardMaterial3D.new()
var _hero_flash := false
var _boss_flash := false
var _feet := 0.0
var _gallop:=0
var _swing:=0
var _wall:=0
var _officers:Dictionary={}
var _arms:Array[MultiMesh]=[]
var _props:Array[MultiMesh]=[]

func _yaw(u:Battle.Unit,dt:float)->float:
	var goal:=atan2(-u.face.x,-u.face.z)
	if is_inf(u.visual_yaw):
		u.visual_yaw=goal
	elif not u.face.is_zero_approx():
		var eased:=lerp_angle(u.visual_yaw,goal,1-exp(-18*dt))
		u.visual_yaw=rotate_toward(u.visual_yaw,eased,dt*8.5)
	return u.visual_yaw

var _pike:=0
var _gold:MultiMesh
var _lit:=0

# 聚气束在一次蓄力内由外向胸口收拢，所有士兵共用一个批次。
func _gather(center:Vector3,phase:float,seed_id:int)->void:
	var beams:=9 if high else 5
	if _lit+beams>_gold.instance_count:
		return
	for n in beams:
		var f:=clampf((phase-0.17*float(n%3))*1.52,0,1)
		var angle:=seed_id*2.4+n*TAU/beams+f*0.85
		var dir:=Vector3(cos(angle),-0.55+0.34*(n%5),sin(angle)).normalized()
		var extent:=sin(PI*f)
		var pos:=center+dir*lerpf(2.12,0.25,f*f)
		var frame:=Basis.looking_at(dir).scaled_local(Vector3(0.05,0.05,0.10+0.56*extent))
		_gold.set_instance_transform(_lit,Transform3D(frame,pos))
		_gold.set_instance_color(_lit,Color(1,0.72,0.17,extent*0.92))
		_lit+=1

func _swing_pose(u:Battle.Unit,body:Transform3D,team:int,n:int,charge:float)->void:
	var wind:=1.0-u.wind/maxf(0.01,u.telegraph) if u.wind>0 else 1.0
	var recover:=1.0-u.recovery/Battle.RECOVERY if u.wind<=0 else 0.0
	var load:=smoothstep(0,0.55,wind)
	var strike:=smoothstep(0.74,1.07,wind+recover)
	var settle:=1.0-smoothstep(0.22,1.0,recover)
	var cut:=(load-1.36*smoothstep(0.76,1.19,wind+recover))*settle
	var elbow:=Vector3(-0.381,0.932,0)
	var hand:=Vector3(-0.391,0.934,-0.343)
	var swing:=Basis(Vector3.UP,cut*(0.32 if u.style else 1.05))*Basis(Vector3.RIGHT,cut*0.67)
	swing=swing.scaled_local(Vector3(1,1,1+0.68*strike*settle))
	var rest:=Actors.READY_PIKE if team>0 else Actors.READY_BLADE
	var blade:=Basis(Vector3.UP,cut*1.1+0.52*strike*settle)*Basis(Vector3.RIGHT,lerpf(rest,-1.55 if u.style else -1.94,strike*settle)+cut*0.66)
	var heavy:=u.troop_heavy() and (u.wind>0 or u.recovery>0)
	if u.wind<=0 and u.recovery<=0:
		swing=Basis.IDENTITY
		blade=Basis(Vector3.RIGHT,rest)
	elif heavy:
		var ready:=smoothstep(0,0.48,wind)*clampf(u.recovery/0.46 if u.wind<=0 else 1.0,0,1)
		var drive:=smoothstep(0.70,1.0,wind)
		if u.profile==0:
			swing=Basis(Vector3.RIGHT,ready*(2.1-1.85*drive))
			blade=Basis(Vector3.RIGHT,lerpf(rest,0.64-2.26*drive,ready))
		elif u.profile==4:
			swing=Basis(Vector3.RIGHT,ready*0.28).scaled_local(Vector3(1,1,1+drive*ready))
			blade=Basis(Vector3.RIGHT,lerpf(rest,-1.23,ready))
		else:
			swing=Basis(Vector3.UP,ready*0.8)
			blade=Basis(Vector3.RIGHT,rest+ready*0.4)
	var arm:=Transform3D(swing,elbow-swing*elbow)
	var prop:=body*Transform3D(blade,arm*hand-blade*hand)
	_arms[team].set_instance_transform(n,body*arm)
	_props[team].set_instance_transform(n,prop)
	var glow:=Color(0,0,0,charge)
	_arms[team].set_instance_custom_data(n,glow)
	_props[team].set_instance_custom_data(n,glow)

var _troop_stains:=ShaderMaterial.new()
var _retain_blood:=false
func _troop(mesh:Mesh,capacity:int)->MultiMesh:
	return _batch(mesh,capacity,true,true)

func _batch(mesh: Mesh, capacity: int, colors := false, stained:=false) -> MultiMesh:
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_colors = colors
	m.mesh = mesh
	m.use_custom_data=stained
	m.instance_count = capacity
	m.visible_instance_count = 0
	if stained:
		# Compatibility renderer multiplies vertex colors by the instance tint.
		for i in capacity:
			m.set_instance_color(i,Color.WHITE)
	var node := MultiMeshInstance3D.new()
	node.multimesh = m
	if stained:
		node.material_override=_troop_stains
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return m

func build(b: Battle):
	sim = b
	_troop_stains.shader=Actors.STAIN_SHADER
	_troop_stains.set_shader_parameter("crowd",true)
	_flare=OmniLight3D.new()
	_flare.light_color=b.aura_color()
	_flare.omni_attenuation=0.65
	_flare.visible=false
	add_child(_flare)
	for j in 2:
		for i in 5:
			models.append(_troop(Actors.troop(i, j == 1),Battle.UNIT_CAP))
	_hit_material.albedo_color = Color("fff8dc")
	_hit_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for i in 5:
		var white := Actors.troop(i,false).duplicate() as ArrayMesh
		white.surface_set_material(0,_hit_material)
		models.append(_batch(white,Battle.UNIT_CAP))
	models.append(_troop(Actors.troop(4,false,true),Battle.ESCORT_SIZE))
	models.append(_troop(Actors.troop(4,true,true),Battle.ESCORT_SIZE))
	for kind in 5:
		models.append(_troop(Actors.troop(kind,false,false,true),(ceili(float(Battle.UNIT_CAP)/Battle.SQUAD_SIZE)+14)))
	_gallop=models.size()
	for elite:bool in [false,true]:
		for step in Actors.STRIDE_FRAMES:
			models.append(_troop(Actors.troop(3,false,false,elite,step),(ceili(float(Battle.UNIT_CAP)/Battle.SQUAD_SIZE)+14) if elite else Battle.UNIT_CAP))
	_swing=models.size()
	var gold:=StandardMaterial3D.new()
	gold.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	gold.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	gold.vertex_color_use_as_albedo=true
	gold.emission_enabled=true
	gold.emission=Color(1.0,0.53,0.0)
	gold.emission_energy_multiplier=2.2
	var light_box:=BoxMesh.new()
	light_box.material=gold
	_gold=_batch(light_box,1152,true)
	for team in 4:
		_arms.append(_troop(Actors.swing_arm(team in [1,2]),Battle.UNIT_CAP))
		_props.append(_troop(Actors.swing_prop(team>0,team==2),Battle.UNIT_CAP))
	for elite:bool in [false,true]:
		for kind:int in [0,1,4,4]:
			var guard:bool=(models.size()-_swing)%4==3
			models.append(_troop(Actors.troop(kind,false,guard,elite,-1,true),Battle.UNIT_CAP))
	_wall=models.size()
	models.append(_troop(Actors.troop(1,false,false,false,-1,false,true),Battle.UNIT_CAP))
	_pike=models.size()
	for far in [false,true]:
		models.append(_troop(Actors.troop(0,far,false,false,-1,false,false,true),Battle.UNIT_CAP))
	hero = Actors.new()
	enemy = Actors.new()
	add_child(hero)
	add_child(enemy)
	hero.build(Battle.Move.RIG[Battle.Move.HERO_WEAPONS[b.hero]])
	enemy.build(3)
	var quad := PlaneMesh.new()
	quad.size = Vector2(1.05, 0.85)
	var dark := StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dark.albedo_color = Color(0.07, 0.035, 0.05, 0.45)
	quad.material = dark
	shade = _batch(quad,Battle.UNIT_CAP)
	var cube := BoxMesh.new()
	var glowing := StandardMaterial3D.new()
	glowing.vertex_color_use_as_albedo = true
	glowing.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cube.material = glowing
	particles = _batch(cube, 700, true)
	# 在调色之后叠加世界血迹，保留深红色，仍参与深度测试。
	var blood_box:=BoxMesh.new()
	var red:=glowing.duplicate() as StandardMaterial3D
	red.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	red.render_priority=-80
	blood_box.material=red
	blood=_batch(blood_box,BLOOD_CAP,true)
	var cloth:=BoxMesh.new()
	var fabric:=StandardMaterial3D.new()
	fabric.vertex_color_use_as_albedo=true
	fabric.specular_mode=BaseMaterial3D.SPECULAR_DISABLED
	cloth.material=fabric
	standards=_batch(cloth,(ceili(float(Battle.UNIT_CAP)/Battle.SQUAD_SIZE)+14)*7,true)
	var fx := MeshInstance3D.new()
	fx.mesh = streak
	fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fx)
	streak_mat.vertex_color_use_as_albedo = true
	streak_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	streak_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	streak_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sim.effect.connect(burst)

func _flash(root: Actors, on: bool):
	for part in root.solid_parts:
		part.material_overlay = _hit_material if on else null

func _spray(at:Vector3,dir:Vector3,strength:float)->void:
	var axis:=dir.slide(Vector3.UP).normalized()
	if axis.is_zero_approx():
		axis=Vector3.FORWARD
	for i in ceili(strength*8):
		if drops.size()<BLOOD_CAP:
			drops.append(Drop.new())
		var drop:=drops[_cursor]
		_cursor=(_cursor+1)%BLOOD_CAP
		drop.pos=at+Vector3.UP*_rng.randf_range(-0.24,0.32)
		drop.velocity=axis.rotated(Vector3.UP,_rng.randf_range(-1.15,1.15))*_rng.randf_range(1.2,4.6)
		drop.velocity.y=_rng.randf_range(0.4,4.2)
		drop.width=_rng.randf_range(0.044,0.104)
		drop.stain=0

func _draw_blood(dt:float)->void:
	var count:=0
	var land=sim.campaign.terrain
	for drop in drops:
		if drop.stain<0:
			continue
		if drop.stain==0:
			drop.velocity.y-=19*dt
			drop.pos+=drop.velocity*dt
			var floor_y:float=land.height(drop.pos)+0.035
			if drop.pos.y<=floor_y:
				drop.pos.y=floor_y
				drop.tilt=Basis(land.ground_tilt(drop.pos))*Basis(Vector3.UP,atan2(drop.velocity.x,drop.velocity.z))
				drop.stain=4.0
		var w:=drop.width
		var basis:Basis
		var tint:Color
		if drop.stain>0:
			w*=smoothstep(0,1,drop.stain)
			basis=drop.tilt.scaled_local(Vector3(w*1.8,0.015,w*3))
			tint=Color("53131b").lerp(Color("991824"),drop.stain/4)
			drop.stain-=dt
			if drop.stain<=0:
				drop.stain=-1
		else:
			basis=Basis.looking_at(drop.velocity).scaled_local(Vector3(w,w,2.4*w))
			tint=Color("cd1827") if w>0.07 else Color("8f0717")
		blood.set_instance_transform(count,Transform3D(basis,drop.pos))
		blood.set_instance_color(count,tint)
		count+=1
	blood.visible_instance_count=count

func burst(mode: String, at: Vector3, dir: Vector3, radius: float):
	if mode=="blood":
		_spray(at,dir,radius)
		return
	var special:=mode.begins_with("musou")
	var color:=sim.aura_color()
	if mode == "triumph":
		color = SUN
	if mode in ["spark", "slam"]:
		color = RED if mode == "slam" else SUN
	if mode != "spark":
		var life := 0.29 if mode == "light" else (0.72 if special else 0.43)
		waves.append([mode, at, dir, radius, color, 0.0, life])
	var n := 94 if special or mode=="triumph" else (10 if mode != "spark" else int(radius * 3))
	if mode in ["musou_left","musou_right","musou_cross"]:
		n=26
	for i in n:
		if shards.size() >= 580:
			break
		var v := Vector3(_rng.randf_range(-1,1), _rng.randf_range(0.16,1.2), _rng.randf_range(-1,1))
		if mode == "spark":
			v += dir * 0.75
		elif special and mode!="musou_thunder":
			v=dir*absf(v.dot(dir))+dir.cross(Vector3.UP)*v.dot(dir.cross(Vector3.UP))+Vector3.UP*v.y
			if mode=="musou_dash":
				v=dir+0.23*v
		v *= _rng.randf_range(4.0, 9.0) if not special else 20
		shards.append([at, v, _rng.randf_range(0.25, 0.68), color if i % 3 else PALE])

func _shadow(p: Vector3, i: int, size: float):
	shade.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(size,1,size)), Vector3(p.x,p.y+0.056,p.z)))

func _actor_shadow(p: Vector3, i: int, size: float):
	var land=sim.campaign.terrain
	var angle:=Basis(land.ground_tilt(p))
	p.y=land.height(p)+0.056
	shade.set_instance_transform(i,Transform3D(angle.scaled_local(Vector3(size,1,size)),p))

func draw_army(t: float, dt: float, camera: Camera3D, menu := false, end_time := 0.0):
	var b := sim
	var burst_charge:=smoothstep(0,0.4,b.burst_time)*(1.0-smoothstep(b.FREEZE+0.4,b.FREEZE+1.3,b.burst_time))
	_flare.visible=high and not menu and (burst_charge>0 or b.strike>0)
	if _flare.visible:
		var spread:=smoothstep(b.FREEZE,b.FREEZE+0.5,b.burst_time)
		_flare.position=b.player+Vector3.UP*(1.45+b.air_height)+b.face*(1.2-spread)
		_flare.omni_range=3.8+spread*12
		_flare.light_energy=0.55*b.strike+burst_charge*(0.38+spread*1.3)
	if not menu and b.result == "":
		dt *= b.time_scale
		_feet += dt
		t = _feet
	if _hero_flash != (b.impact>0.73 and b.result==""):
		_hero_flash = not _hero_flash
		_flash(hero,_hero_flash)
	if _boss_flash != (b.boss.flash>0 and b.result==""):
		_boss_flash = not _boss_flash
		_flash(enemy,_boss_flash)
	var delta:=(b.player-hero.position).slide(Vector3.UP)
	var walking:=not menu and b.result=="" and b.airborne<=0 and dt>0 and delta.length_squared()<9
	running=clampf(delta.slide(Vector3.UP).length()/maxf(dt*1.5,0.001),0,1) if walking else 0.0
	var retain:=b.hp<b.max_hp*0.32
	if retain!=_retain_blood:
		_retain_blood=retain
		_troop_stains.next_pass=Actors.blood_pass(true) if retain else null
	hero.set_stains(b.hero_stains(),b.hero+7,retain)
	hero.position=b.player+Vector3.UP*b.air_height
	var yaw:=atan2(-b.face.x,-b.face.z)
	hero.rotation=Vector3(0,yaw if menu or b.burst_time>0 else lerp_angle(hero.rotation.y,yaw,1-exp(-25*dt)),0)
	if walking:
		hero.travel(delta)
	if b.result == "lose":
		hero.basis = Basis(Vector3.UP,atan2(-b.face.x,-b.face.z))
		hero.pose(t,0,"dead",minf(1,end_time),1)
		hero.fit_ground(b.campaign.terrain,end_time)
	elif b.result == "win":
		var pose := minf(1,b.progress+end_time*1.25)
		hero.pose(t,0,"idle" if pose == 1 else b.action,pose,b.combo)
		hero.fit_ground(b.campaign.terrain,0,pose<1)
	else:
		hero.form=b.form if b.action in ["light","heavy"] else ""
		if b.jumping>0 and b.action=="idle":
			hero.pose(t,0,"jump",1-b.jumping/Battle.JUMP_TIME,0)
		else:
			hero.pose(t,running,b.action,b.progress,b.combo)
		if b.airborne>0:
			hero.rotate_object_local(Vector3.RIGHT,-sin(PI*b.progress)*0.85)
		elif b.action=="hit" and b.duration in [Battle.STAGGER_TIME,Battle.PUSH_TIME]:
			hero.rotate_object_local(Vector3.RIGHT,0.52*sin(PI*b.progress))
		if walking and b.action=="idle" and b.jumping<=0:
			hero.fit_ground(b.campaign.terrain,0,false,running>0)
	var boss := b.boss
	if enemy._kind!=Battle.Move.RIG[boss.weapon]:
		enemy.build(Battle.Move.RIG[boss.weapon],3)
	enemy.set_stains(boss.stains(),abs(b.campaign.boss_name.hash()),retain)
	enemy.visible = boss.hp > 0 or boss.fall > 0
	var boss_delta:=boss.pos-enemy.position
	enemy.position = boss.pos+Vector3.UP*boss.leap()
	enemy.form=boss.technique.variant if boss.technique else ""
	enemy.basis = Basis(Vector3.UP,_yaw(boss,dt))
	enemy.travel(boss_delta)
	if boss.hp <= 0:
		var fall := clampf(1-boss.fall/0.55+end_time,0,1)
		enemy.pose(t,0,"dead",fall,1)
		if enemy.visible:
			enemy.fit_ground(b.campaign.terrain,fall)
	elif boss.stun > 0:
		enemy.pose(t,0,"hit",0.5,1)
	elif boss.wind > 0 or boss.recovery > 0 or boss.dash > 0:
		var phase := 0.4*(1-boss.wind/boss.telegraph) if boss.wind > 0 else 1-0.6*boss.recovery/Battle.BOSS_RECOVERY
		if boss.dash>0:
			phase=0.42
		if boss.technique:
			enemy.pose(t,0,boss.technique.mode,boss.pose_phase(),boss.technique.combo)
		else:
			enemy.pose(t,0,"light",clampf(phase,0,1),5 if boss.followup else boss.style+1)
	else:
		enemy.pose(t,1 if boss.moving else 0,"idle",0,1)
	var shadows := 0
	if b.result != "win":
		_actor_shadow(b.player,shadows,1.6)
		shadows += 1
	if enemy.visible:
		_actor_shadow(boss.pos if boss.hp>0 else enemy._body.global_position,shadows,1.9)
		shadows += 1
	var count := PackedInt32Array()
	count.resize(models.size())
	var cam := camera.position
	var forward := -camera.basis.z
	var right:=camera.basis.x
	var up:=camera.basis.y
	var slope:=tan(deg_to_rad(camera.fov)*0.5)
	var size:=camera.get_viewport().get_visible_rect().size
	var aspect:=size.x/maxf(size.y,1)
	var vertical:=slope if camera.keep_aspect==Camera3D.KEEP_HEIGHT else slope/aspect
	var horizontal:=vertical*aspect
	var ray:=(cam-b.player).slide(Vector3.UP)
	var side:=ray.normalized()
	var boom:=cam.distance_squared_to(b.player)
	var near_dist := 16*16 if high else 10*10
	var horse_dist:=46*46 if high else 26*26
	var swings:=[0,0,0,0]
	_lit=0
	if b.action=="heavy" and b.form=="air" and b.hero==Battle.Move.Weapon.SERPENT and b.progress<0.43:
		_gather(hero.position+Vector3.UP*1.2,b.progress/0.43,0)
	var riders:Dictionary={}
	for group in b.squads:
		if group.riders and group.charge>=0:
			for i in range(group.first,group.first+group.size):
				riders[i]=minf(1,group.charge/Battle.FORM_TIME)
	for actor in _officers.values():
		actor.visible=false
	var index := 0
	for u in b.units:
		index += 1
		if u.kind == 5 or (u.hp <= 0 and u.fall <= end_time*0.75):
			continue
		if end_time > 0.5 and u.pos.distance_squared_to(b.player) < 12:
			continue
		var offset := u.pos - cam
		var d2 := offset.length_squared()
		var depth := offset.dot(forward)
		if depth<-2 or d2<6 or depth>camera.far+3 or absf(offset.dot(right))>horizontal*depth+4 or absf(offset.dot(up))>vertical*depth+5:
			continue
		# Keep both subjects visible while the camera arcs through the ranks.
		var featured:=b.finish>0 and u.officer!="" and u.hp<=0 and u.pos.distance_squared_to(b.finish_focus)<1.0
		if b.finish>0 and not featured and d2<400:
			var target:=b.finish_focus+Vector3.UP*1.35
			var chest:=u.pos+Vector3.UP*1.2
			if chest.distance_squared_to(Geometry3D.get_closest_point_to_segment(chest,cam,target))<1.35:
				continue
		if not featured and d2<96 and u.pos.distance_squared_to(b.player)>1 and boom>d2:
			var a := (u.pos - b.player).slide(Vector3.UP)
			if a.dot(ray)>0 and absf(a.cross(side).y)<1.25:
				continue
		if u.officer!="" and d2<48*48:
			_draw_officer(u,t,dt)
			_shadow(u.pos,shadows,1.5)
			shadows+=1
			continue
		var detailed:=d2<(horse_dist if u.kind==3 else near_dist)
		var enemy_pike:=u.kind==0 and u.profile==4
		var kind:=0 if enemy_pike else u.profile
		var id:=kind+(0 if detailed else 5)
		if enemy_pike:
			id=_pike+int(not detailed)
		if index>b.escort.first and index<=b.escort.first+b.escort.size:
			id=15 if d2<near_dist else 16
		if u.elite:
			id=17+kind
		if u.flash > 0 and end_time < 0.11 and d2 < 23*23:
			id = kind+10
		var p := u.pos
		var foot := p
		var basis := Basis(Vector3.UP, _yaw(u,dt))
		var charge:=0.0
		if u.hp>0 and u.stun<=0 and (u.troop_heavy() or kind==3):
			var buildup:=0.0
			if kind==3 and riders.has(index-1):
				buildup=riders[index-1]
			elif u.wind>0:
				buildup=1.0-u.wind/u.telegraph
			if buildup>0:
				charge=0.22+0.78*smoothstep(0,0.75,buildup)
				if d2<28*28 and buildup<1:
					_gather(p+Vector3.UP*(1.62 if kind==3 else 1.0),buildup,index)
		var phase := t * 11 + index * 7.3
		u.gait=move_toward(u.gait,1.0 if u.moving and u.wind<=0 and u.recovery<=0 and u.stun<=0 else 0.0,dt*8)
		if u.soldier() and (u.launch>0 or u.down>0 or u.hp<=0):
			var flat:=u.prone()
			var height:=u.launch_height()
			var rise:=sin(PI*flat) if u.launch<=0 else 0.0
			var tilt:=flat*PI*0.5+0.34*sin(PI*u.launch/u.launch_duration)
			# 绕腰旋转，落地时背部贴地，起身先侧滚再立直。
			var pivot:=basis.y*0.86
			basis*=Basis(Vector3.RIGHT,tilt)*Basis(Vector3.FORWARD,0.53*rise)
			p+=pivot-basis.y*0.86
			p.y+=height-0.51*flat+0.13*rise
			if u.hp<=0 and u.fall<0.38:
				p.y-=1.2*(1-smoothstep(0,0.38,u.fall))
		elif u.hp <= 0:
			var f := 1-(u.fall-end_time*0.75)/0.55
			p += u.recoil * minf(0.2,end_time*0.5)
			basis = basis * Basis(Vector3.RIGHT, f * 4.1)
			p.y += sin(f*PI) * (u.launch_peak if u.launch>0 else 2.0) + f * 0.55
		elif u.launch > 0:
			var height:=u.launch_height()
			p.y += height
			basis *= Basis(Vector3.RIGHT,0.45+height*0.25)
		elif u.stun > 0:
			basis = basis * Basis(Vector3.RIGHT, 0.45)
		elif u.braced:
			id=_wall
			basis*=Basis(Vector3.RIGHT,-0.08)
		elif kind in [0,1,4] and d2<32*32 and (u.wind>0 or u.recovery>0) and u.flash<=0:
			var team:=2 if id in [15,16] else (1 if kind==4 else 0)
			id=_swing+(team+1 if team else kind)+(4 if u.elite else 0)
			var tension:=1.0-u.wind/maxf(0.01,u.telegraph)
			var extension:=smoothstep(0.7,1,tension)
			if u.wind<=0:
				extension*=smoothstep(0,0.42,u.recovery)
			var brace:=smoothstep(0,0.65,tension)*(1.0-extension) if u.wind>0 else 0.0
			p-=basis.z*extension*0.32
			basis*=Basis(Vector3.UP,0.54*brace-0.62*extension)*Basis(Vector3.RIGHT,0.16*brace-0.24*extension)
			if enemy_pike:
				team=3
			if u.troop_heavy() and (u.wind>0 or u.recovery>0):
				var drive:=clampf(1.0-u.wind/Battle.HEAVY_DRIVE,0,1)
				var weight:=clampf(u.recovery/0.46 if u.wind<=0 else 1.0,0,1)
				basis=Basis(Vector3.UP,u.visual_yaw)*Basis(Vector3.RIGHT,(0.12*tension-0.46*drive)*weight)
				if u.profile==0:
					p.y+=4*drive*(1-drive)*1.28
			_swing_pose(u,Transform3D(basis.scaled_local(Vector3.ONE*(1.02 if u.elite else 0.91)),p),team,swings[team],charge)
			swings[team]+=1
		elif u.wind > 0:
			var tension := 1-u.wind/maxf(0.01,u.telegraph)
			basis = basis * Basis(Vector3.RIGHT,0.12+0.38*tension)
			basis *= Basis(Vector3.FORWARD,0.24*tension if u.style else -0.18*tension)
		elif u.recovery > 0:
			basis *= Basis(Vector3.RIGHT,-0.48*u.recovery/Battle.RECOVERY)
		elif u.kind==3 and detailed and u.moving and u.flash<=0:
			var stride:=fposmod(t*2.85+index*0.37,1.0)
			id=_gallop+floori(stride*Actors.STRIDE_FRAMES)+(Actors.STRIDE_FRAMES if u.elite else 0)
			p.y+=0.07+sin(TAU*stride)*0.066
			basis*=Basis(Vector3.RIGHT,cos(TAU*stride)*0.095)
		elif u.gait>0:
			p.y += absf(sin(phase))*0.09*u.gait
			if id < 5:
				basis = basis * Basis(Vector3.FORWARD,sin(phase)*0.075*u.gait)
		var stature:=1.02 if u.elite else 0.91
		if models[id].use_custom_data:
			var wear:=u.stains() if d2<42*42 else Vector2.ZERO
			models[id].set_instance_custom_data(count[id],Color(wear.x,wear.y,(index%127)/127.0,charge))
		models[id].set_instance_transform(count[id],Transform3D(basis.scaled_local(Vector3.ONE*stature),p))
		count[id] += 1
		if d2<(58*58 if high else 20*20):
			_shadow(foot,shadows,1.45 if u.kind == 3 else 1.0)
			shadows += 1
	_gold.visible_instance_count=_lit
	for team in 4:
		_arms[team].visible_instance_count=swings[team]
		_props[team].visible_instance_count=swings[team]
	visible_soldiers = 0
	for i in models.size():
		models[i].visible_instance_count = count[i]
		visible_soldiers += count[i]
	shade.visible_instance_count = shadows
	_standards(t,camera)
	_draw_fx(dt,menu)

func _draw_officer(u:Battle.Unit,t:float,dt:float)->void:
	if not _officers.has(u.officer):
		var model:=Actors.new()
		add_child(model)
		model.build(Battle.Move.RIG[u.weapon],0 if u.kind==4 else 3)
		_officers[u.officer]=model
	var actor:Node3D=_officers[u.officer]
	actor.set_stains(u.stains(),abs(u.officer.hash()),_retain_blood)
	actor.visible=true
	actor.travel(u.pos-actor.position)
	actor.position=u.pos+Vector3.UP*(u.launch_height() if u.launch>0 else u.leap())
	actor.form=u.technique.variant if u.technique else ""
	actor.rotation.y=_yaw(u,dt)
	if u.hp<=0:
		actor.pose(t,0,"dead",1-u.fall/0.55,1)
	elif u.stun>0:
		actor.pose(t,0,"hit",0.5,1)
	elif u.wind>0 or u.recovery>0:
		actor.pose(t,0,u.technique.mode if u.technique else "light",u.pose_phase(),u.technique.combo if u.technique else 1)
	else:
		actor.pose(t,1 if u.moving else 0,"idle",0,1)

func _standards(t:float,camera:Camera3D)->void:
	var n:=0
	for group in sim.squads:
		if group.alive<4 or group.center.distance_squared_to(sim.player)<81:
			continue
		var leader:=group.first
		while leader<group.first+group.size and sim.units[leader].hp<=0:
			leader+=1
		if leader==group.first+group.size:
			continue
		var u:=sim.units[leader]
		if u.launch>0 or not camera.is_position_in_frustum(u.pos+Vector3.UP*2):
			continue
		var p:=u.pos-group.facing*0.28
		var tint:=Color("197786") if group.ally else (Color("782162") if group.archers else Color("901e1f"))
		if group==sim.escort:
			tint=JADE
		var wave:=t*4.2+group.first
		var basis:=Basis(Vector3.UP,0.42+sin(wave)*0.12)
		standards.set_instance_transform(n,Transform3D(basis.scaled_local(Vector3(0.084,2.8,0.084)),p+Vector3.UP*2.04))
		standards.set_instance_color(n,Color("542d22"))
		n+=1
		for j in 6:
			var offset:=Vector3(0.12+j*0.21,2.88-0.02*j,sin(wave-j*0.7)*j*0.046)
			var dimensions:=Vector3(0.225,1.04-0.04*j,0.09)
			standards.set_instance_transform(n,Transform3D(basis.scaled_local(dimensions),p+basis*offset))
			standards.set_instance_color(n,SUN if j==1 else tint)
			n+=1
	standards.visible_instance_count=n
func _strip(at: Vector3, radius: float, width: float, color: Color, angle := 0.0, arc := TAU, tilt := 0.0, feather:=false):
	var steps := 50 if radius > 4 else 24
	var prev: Vector3
	var inner: Vector3
	for i in steps+1:
		var k := float(i)/steps
		var a := angle + arc*k
		var d := Vector3(sin(a),0,-cos(a))
		var p := at + d * radius + Vector3.UP * sin(a*2) * tilt
		var q := p - d * width * (1.0 if arc == TAU else sin(k*PI))
		if i:
			streak.surface_set_color(color)
			streak.surface_add_vertex(prev)
			if feather:
				streak.surface_set_color(Color(color,0))
			streak.surface_add_vertex(inner)
			if feather:
				streak.surface_set_color(color)
			streak.surface_add_vertex(p)
			if feather:
				streak.surface_set_color(Color(color,0))
			streak.surface_add_vertex(inner)
			streak.surface_add_vertex(q)
			if feather:
				streak.surface_set_color(color)
			streak.surface_add_vertex(p)
		prev = p
		inner = q

# 近景投影逐点沿坡铺开，取代跨在雪脊上的水平选中圈与方形阴影。
func _contact_shadow(center: Vector3, radius: Vector2, strength: float):
	var land = sim.campaign.terrain
	center.y = land.height(center)+0.012
	var prev: Vector3
	for i in 25:
		var t := TAU*i/24
		var p := center+Vector3(cos(t)*radius.x,0,sin(t)*radius.y)
		p.y = land.height(p)+0.012
		if i:
			streak.surface_set_color(Color(0.028,0.042,0.09,strength))
			streak.surface_add_vertex(center)
			streak.surface_set_color(Color(0.028,0.042,0.09,0))
			streak.surface_add_vertex(prev)
			streak.surface_add_vertex(p)
		prev = p

# Tapered ribbons spiral up from the ground along the expanding front.
func _vortex(center:Vector3,r:float,k:float,tint:Color)->void:
	for arm in 6:
		var last:Vector3
		var edge:Vector3
		for j in 19:
			var t:=j/18.0
			var a:=arm*TAU/6+k*3.6+t*1.35
			var p:=center+Vector3(sin(a),0,cos(a))*r*(0.96-0.24*t)
			p.y=sim.campaign.terrain.height(p)+0.15+t*t*(2.8+1.4*sin(arm*7.0))+k*2
			var q:=p+Vector3.UP*sin(PI*t)*0.85
			if j>0:
				for v in [last,p,edge,edge,p,q]:
					streak.surface_set_color(Color(tint,0.02) if v==edge or v==q else Color(tint,0.82*(1-k)))
					streak.surface_add_vertex(v)
			last=p
			edge=q

func _blade_line(a:Vector3,b:Vector3,width:float,color:Color)->void:
	var side:=(b-a).cross(Vector3.UP).normalized()*width
	for v in [a-side,a+side,b,a+side,b+side,b]:
		streak.surface_set_color(color)
		streak.surface_add_vertex(v)
func _draw_burst(w:Array,k:float)->void:
	var origin:Vector3=w[1]
	var radius:float=w[3]
	var tint:=Color(w[4],0.85*(1-k))
	var white:=Color(PALE,1-k)
	var forward:Vector3=w[2]
	var side:=forward.cross(Vector3.UP)
	var yaw:=atan2(forward.x,-forward.z)
	var grow:=1-pow(1-k,3)
	# 扇面近身的环形剑风与命中圆共用半径。
	if w[0] in ["musou_left","musou_right","musou_cross","musou_moon","musou_gather","air_thrust"]:
		var core:=Battle.Move.THRUST_CORE if w[0]=="air_thrust" else Battle.Move.BURST_CORE
		var near_center:=origin+Vector3.UP*(0.38+k*0.65)
		var r:=core*(0.5+0.5*grow)
		_strip(near_center,r,0.42,tint,yaw,TAU,0.23,true)
		_strip(near_center,r,0.08,white,yaw,TAU,0.23)
	match w[0]:
		"musou_left","musou_right","musou_cross":
			var center:=origin+Vector3.UP*1.25
			var cross_cut:bool=w[0]=="musou_cross"
			for sign_value:int in [-1,1]:
				if not cross_cut and (w[0]=="musou_left")!=(sign_value<0):
					continue
				var start:=center+side*sign_value*2.8
				var tip:=center+(forward-side*sign_value*0.68).normalized()*radius*(0.78+0.22*grow)
				if not cross_cut:
					var angle:=yaw+(-1.18 if sign_value<0 else -0.18)
					_strip(center,radius*grow,0.89,tint,angle,1.36,0.6,true)
					continue
				var width:=(tip-start).cross(Vector3.UP).normalized()*(1-k)
				var middle:=start.lerp(tip,0.55)
				for edge in [middle-width,middle+width]:
					for v in [start,middle,edge,middle,tip,edge]:
						streak.surface_set_color(Color("49beff",0.1) if v==edge else white)
						streak.surface_add_vertex(v)
				_blade_line(start+Vector3.UP*0.06,tip,0.12*(1-k),white)
		"musou_moon","musou_gather":
			var span:=Battle.Move.MOON_SPAN if w[0]=="musou_moon" else PI
			var r:=radius*grow
			var center:=origin+Vector3.UP*1.2
			_strip(center,r,1.15,tint,yaw-span/2,span,0.65,true)
			_strip(center,r+0.04,0.13,white,yaw-span/2,span,0.65)
			_strip(center+Vector3.UP*0.5,r*0.85,0.34,tint,yaw-span/2,span,0.5)
		"musou_thunder":
			var r:=radius*grow
			var center:=origin+Vector3.UP*0.18
			_strip(center,r,0.9,tint,0,TAU,0.08)
			_strip(center,r*0.72,0.15,white)
			var spokes:=12 if high else 8
			for n in spokes:
				var ray:=Vector3(sin(n*TAU/spokes),0,cos(n*TAU/spokes))
				var tip:=center+ray*r
				tip.y=sim.campaign.terrain.height(tip)+0.1
				_blade_line(center+ray*r*0.35,tip,0.16*(1-k),tint)
			if high:
				_vortex(origin,radius*0.8,k,w[4])
		"musou_dash","air_thrust":
			var center:=origin+Vector3.UP*0.35
			var spacing:=Battle.Move.DASH_WIDTH/3 if w[0]=="musou_dash" else 0.49
			for i in 7:
				var ray:=center+side*(i-3)*spacing
				var tip:=ray+forward*grow*(4.8-absi(i-3)*0.46)+Vector3.UP*grow*(3.5 if w[0]=="air_thrust" else 0.75)
				_blade_line(ray,tip,0.18*(1-k),white if i%2 else tint)
		"air_spin":
			_strip(origin+Vector3.UP,radius*grow,0.37,tint,yaw+k*5,TAU,0.42)

# 弧刃的中心直接取战斗模拟的位置。两道斜切方向相反，弧端收尖。
func _crescent(wave:Dictionary)->void:
	var forward:Vector3=wave.face
	var axis:Vector3=forward.cross(Vector3.UP)+Vector3.UP*0.58*wave.tilt
	var center:Vector3=wave.pos
	var tint:=JADE if wave.source<0 or sim.units[wave.source].kind==4 else RED
	var prev:Vector3
	var back:Vector3
	for i in 25:
		var t:=i/12.0-1
		var edge:=center+axis*t*Battle.Move.WAVE_WIDTH-forward*t*t*1.6
		var tail:=edge-forward*1.2*(1-t*t)
		if i>0:
			for v in [prev,edge,back,back,edge,tail]:
				streak.surface_set_color(Color(tint,0.04) if v==tail or v==back else Color(tint,0.95))
				streak.surface_add_vertex(v)
			_blade_line(prev,edge,0.09,PALE)
		prev=edge
		back=tail

func _technique_fx()->void:
	for wave in sim.crescents:
		_crescent(wave)
	var p:=sim.progress
	var at:=sim.player+Vector3.UP*(1.15+sim.air_height)
	var tint:=sim.aura_color()
	if sim.action=="heavy" and sim.form=="air" and sim.hero==Battle.Move.Weapon.SERPENT and p<0.62:
		var charge:=smoothstep(0,0.43,p)
		_strip(at,2.4-1.6*charge,0.14,Color(PALE,charge),p*11,5.2,0.44)
	elif sim.action=="musou" and sim.move_set.charges() and p>sim.move_set.beat_time(0) and p<0.78:
		var side:=sim.face.cross(Vector3.UP)
		var fade:=1-smoothstep(Battle.Move.DASH_END,0.78,p)
		var width:=Battle.Move.DASH_WIDTH
		var tail:=minf(9.0,sim.move_set.travel_at(p))
		var yaw:=atan2(sim.face.x,-sim.face.z)
		_strip(at,width,0.72,Color(tint,0.74*fade),yaw-PI/2,PI,0.28,true)
		_strip(at,width,0.12,Color(PALE,0.85*fade),yaw-PI/2,PI,0.28)
		for i in 15:
			var a:=i*TAU/15+9*p
			var offset:=side*sin(a)*width+Vector3.UP*cos(a)*0.88
			_blade_line(at+offset-sim.face*tail,at+offset*0.55+sim.face*2.4,0.13*fade,Color(PALE if i%3==0 else tint,0.78*fade))

func _draw_fx(dt: float, menu: bool):
	_draw_blood(dt)
	var j := 0
	for i in range(shards.size()-1,-1,-1):
		var s: Array = shards[i]
		s[2] -= dt
		if s[2] <= 0:
			shards.remove_at(i)
			continue
		s[0] += s[1] * dt
		s[1].y -= 21*dt
		var size: float = minf(0.075, s[2]*0.42)
		var mat := Basis.looking_at(s[1]).scaled_local(Vector3(size,size,size*3))
		particles.set_instance_transform(j,Transform3D(mat,s[0]))
		particles.set_instance_color(j,s[3])
		j += 1
	for a in sim.arrows:
		var mat := Basis.looking_at(a[1]).scaled_local(Vector3(0.05,0.05,1.5))
		particles.set_instance_transform(j, Transform3D(mat,a[0]))
		particles.set_instance_color(j, SUN)
		j += 1
	particles.visible_instance_count = j
	streak.clear_surfaces()
	if menu:
		return
	streak.surface_begin(Mesh.PRIMITIVE_TRIANGLES,streak_mat)
	if sim.result == "win":
		_contact_shadow(sim.player,Vector2(1.13,1.08),0.48)
		for boot: MeshInstance3D in hero._boots:
			_contact_shadow(boot.to_global(Vector3(0,-0.387,-0.077)),Vector2(0.45,0.45),0.95)
	else:
		_strip(sim.player + Vector3.UP * 0.07,0.73,0.048,Color(SUN,0.68))
	_technique_fx()
	if sim.wind_shell>0 and sim.result=="":
		var gust:=1.0-sim.wind_shell/0.56
		var heading:=sim.speed.slide(Vector3.UP).normalized()
		var origin:=sim.player+Vector3.UP*(1.05+sim.air_height)-heading*gust*1.35
		for i in 7:
			var layer:=float(i)/6
			var radius:=(0.7+0.74*sin(PI*layer))*(0.55+0.7*gust)
			var at:=origin+Vector3.UP*(layer-0.5)*2.2
			_strip(at,radius,0.11*(1-gust),Color("a0fff6",0.84*(1-gust)),gust*9+i*2.4,4.2,0.23)
	if sim.result == "":
		for u in sim.threats:
			if u.wind <= 0:
				continue
			var ratio := 1.0-u.wind/u.telegraph
			var ring := u.pos + Vector3.UP*0.13
			var tint := SUN if u.wind > Battle.PARRY_WINDOW else RED
			if u.breaks_guard():
				tint=Color("ffcd24")
			if u.weapon==Battle.Move.Weapon.BOW:
				_strip(u.aim+Vector3.UP*0.15,1.0,0.13,tint)
			elif u.technique and (u.technique.charges() or u.technique.casts_wave()):
				var width:=Battle.Move.DASH_WIDTH if u.technique.charges() else Battle.Move.WAVE_WIDTH
				if u.technique.charges():
					_strip(ring,width,0.13,tint)
					var end:=ring+u.face*u.technique.reach()
					end.y=sim.campaign.terrain.height(end)+0.13
					_strip(end,width,0.13,tint,atan2(u.face.x,-u.face.z)-PI/2,PI)
				for sign_value:int in [-1,1]:
					var edge:=ring+u.face.cross(Vector3.UP)*width*sign_value
					var tip:=edge+u.face*u.technique.reach()
					tip.y=sim.campaign.terrain.height(tip)+0.13
					_blade_line(edge,tip,0.13,tint)
			elif u.kind == 3 or (u==sim.boss and u.style==1):
				for i in 7:
					var p := u.pos + u.face*(1.8+i*1.55)
					p.y = sim.campaign.terrain.height(p)+0.12
					_strip(p,0.55,0.24,tint,atan2(u.face.x,-u.face.z)-1.3,2.6)
			else:
				var reach := u.range_of_attack()
				var span := TAU if u.style==2 or (u.kind==1 and u.style==1) else 3.4
				if u.troop_heavy():
					span=2*acos(0.5)
					reach+=u.drive_distance()*clampf(u.wind/Battle.HEAVY_DRIVE,0,1)
				if u.technique:
					span=2*acos(u.technique.spread)
					if u.technique.mode=="musou" and u.technique.spread>-1:
						_strip(ring,Battle.Move.BURST_CORE,0.13,tint)
					elif u.technique.aerial() and u.technique.weapon==Battle.Move.Weapon.SILVER:
						_strip(ring,Battle.Move.THRUST_CORE,0.13,tint)
				var angle := atan2(u.face.x,-u.face.z)-span*0.5
				_strip(ring,reach,0.16,tint,angle,span)
				_strip(ring,reach*ratio,0.29,Color(tint,0.75),angle,span)
	if sim.action == "guard" and sim.result == "":
		_strip(sim.player + Vector3.UP*1.0,1.75,0.23,JADE)
	for i in range(waves.size()-1,-1,-1):
		var w: Array = waves[i]
		w[5] += dt
		var k: float = w[5]/w[6]
		if k >= 1:
			waves.remove_at(i)
			continue
		if String(w[0]).begins_with("musou_") or w[0] in ["air_thrust","air_spin"]:
			_draw_burst(w,k)
			continue
		var r: float = w[3] * (1.0 - pow(1.0-k, 3.0))
		var p: Vector3 = w[1] + Vector3.UP * (0.19 if w[0] == "slam" else 1.3-k*0.57)
		var angle := atan2(w[2].x,-w[2].z) - 2.5 + k * 1.2
		var arc := 4.5 if w[0] == "light" else TAU
		_strip(p, r,0.55,Color(w[4],1-k),angle,arc,0.36)
		_strip(p, r+0.06,0.09,Color(PALE,1-k),angle,arc,0.36)
	streak.surface_end()
