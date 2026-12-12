extends Node3D

const Actors = preload("res://actors.gd")
const Battle = preload("res://battle.gd")
const SUN = Color("ffca64")
const JADE = Color("56ffe2")
const RED = Color("ff4931")
const PALE = Color("fffcd5")

var models: Array[MultiMesh] = []
var shade: MultiMesh
var particles: MultiMesh
var streak := ImmediateMesh.new()
var streak_mat := StandardMaterial3D.new()
var hero: Node3D
var enemy: Node3D
var shards := []
var waves := []
var high := true
var sim: Battle
var running := 0.0
var visible_soldiers := 0
var _rng := RandomNumberGenerator.new()
var landmarks: Array[MeshInstance3D] = []

func _batch(mesh: Mesh, capacity: int, colors := false) -> MultiMesh:
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_colors = colors
	m.mesh = mesh
	m.instance_count = capacity
	m.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = m
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return m

func build(b: Battle):
	sim = b
	for j in 2:
		for i in 5:
			models.append(_batch(Actors.troop(i, j == 1), 1500))
	hero = Actors.new()
	enemy = Actors.new()
	add_child(hero)
	add_child(enemy)
	hero.build(b.hero)
	enemy.build(3)
	var quad := PlaneMesh.new()
	quad.size = Vector2(1.05, 0.85)
	var dark := StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dark.albedo_color = Color(0.07, 0.035, 0.05, 0.45)
	quad.material = dark
	shade = _batch(quad, 1600)
	var cube := BoxMesh.new()
	var glowing := StandardMaterial3D.new()
	glowing.vertex_color_use_as_albedo = true
	glowing.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cube.material = glowing
	particles = _batch(cube, 700, true)
	var fx := MeshInstance3D.new()
	fx.mesh = streak
	fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fx)
	streak_mat.vertex_color_use_as_albedo = true
	streak_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	streak_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	streak_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sim.effect.connect(burst)
	if b.stage != 1:
		for i in 2:
			var place := MeshInstance3D.new()
			place.position = Battle.TOWERS[i] if b.stage == 0 else Battle.POSTS[i]
			place.mesh = _outpost(b.stage == 0)
			add_child(place)
			landmarks.append(place)

func _outpost(tower: bool) -> Mesh:
	var m := Actors.Bake.new()
	if tower:
		for side in [-1,1]:
			for z in [-1,1]:
				m.b(0x713b31,side*1.28,2.0,z*1.28,0.33,4.0,0.33)
				m.b(0xffbe5c,side*1.28,2.8,z*1.28,0.39,0.24,0.39)
			m.b(0x995042,0,1.71,side*1.28,3.65,0.23,0.23,0.79)
			m.b(0x995042,0,1.71,side*1.28,3.65,0.23,0.23,-0.79)
		m.b(0x5e2832,0,3.47,0,3.74,0.47,3.74)
		m.b(0xa0231a,0,4,0,3.22,0.68,3.22)
		m.b(0xffbc51,0,4.42,0,3.49,0.18,3.49)
		for i in 4:
			m.b(0x303448,0,4.63+i*0.22,0,4.0-i*0.72,0.24,4.0-i*0.72)
	m.b(0x673425,0,3.45,0,0.15,6.9,0.15)
	m.b(0xffcc54,0,6.98,0,0.23,0.33,0.23)
	m.b(0xc22218,1.02,6.19,0,2.05,1.1,0.1)
	m.b(0xffc554,0.91,6.19,0,0.57,0.57,0.13,PI/4)
	return m.mesh()

func burst(mode: String, at: Vector3, dir: Vector3, radius: float):
	var color := [SUN, JADE, Color("ff8642")][sim.hero] as Color
	if mode in ["spark", "slam"]:
		color = RED if mode == "slam" else SUN
	if mode != "spark":
		var life := 0.29 if mode == "light" else (0.68 if mode == "musou" else 0.43)
		waves.append([mode, at, dir, radius, color, 0.0, life])
	var n := 94 if mode == "musou" else (10 if mode != "spark" else int(radius * 3))
	for i in n:
		if shards.size() >= 580:
			break
		var v := Vector3(_rng.randf_range(-1,1), _rng.randf_range(0.16,1.2), _rng.randf_range(-1,1))
		if mode == "spark":
			v += dir * 0.75
		v *= _rng.randf_range(4.0, 9.0) if mode != "musou" else 20
		shards.append([at, v, _rng.randf_range(0.25, 0.68), color if i % 3 else PALE])

func _shadow(p: Vector3, i: int, size: float):
	shade.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(size,1,size)), Vector3(p.x,0.048,p.z)))

func draw_army(t: float, dt: float, camera: Camera3D, menu := false, end_time := 0.0):
	var b := sim
	for i in landmarks.size():
		var tower := landmarks[i]
		tower.visible = not menu and i >= b.point
		if not menu and tower.visible and b.stage == 0:
			var ray := camera.position-b.player
			var to := tower.position-b.player
			tower.visible = not (to.dot(ray) > 0 and to.length() < ray.length() and absf(to.cross(ray.normalized()).y) < 2.1)
	running = lerpf(running, clampf(b.speed.length()/8.0,0,1), 1-exp(-15*dt))
	hero.position = b.player
	hero.rotation.y = atan2(-b.face.x, -b.face.z) if menu else lerp_angle(hero.rotation.y, atan2(-b.face.x,-b.face.z),1-exp(-25*dt))
	if b.result == "lose":
		hero.pose(t,0,"dead",minf(1,end_time),1)
	elif b.result == "win":
		var pose := minf(1,b.progress+end_time*1.25)
		hero.pose(t,0,"idle" if pose == 1 else b.action,pose,maxi(1,b.combo))
	else:
		hero.pose(t,running,b.action,b.progress,maxi(1,b.combo))
	var boss := b.boss
	enemy.visible = (boss.hp > 0 or boss.fall > 0) and end_time < 1.24
	enemy.position = boss.pos
	if end_time > 0:
		enemy.position.y -= 4.0*smoothstep(0.64,1.24,end_time)
	enemy.rotation.y = atan2(-boss.face.x, -boss.face.z)
	if boss.hp <= 0:
		enemy.pose(t,0,"dead",minf(1,1-boss.fall/0.55+end_time),1)
	elif boss.stun > 0:
		enemy.pose(t,0,"hit",0.5,1)
	elif boss.wind > 0 or boss.wait > 0.45:
		var phase := 0.4*(1-boss.wind/0.85) if boss.wind > 0 else 0.4+0.6*(0.86-boss.wait)/0.41
		enemy.pose(t,0,"heavy",clampf(phase,0,1),1)
	else:
		enemy.pose(t,1 if boss.moving else 0,"idle",0,1)
	var shadows := 1
	_shadow(b.player,0,1.6)
	if enemy.visible:
		_shadow(boss.pos,1,1.9)
		shadows += 1
	var count := PackedInt32Array([0,0,0,0,0,0,0,0,0,0])
	var cam := camera.position
	var forward := -camera.basis.z
	var near_dist := 16*16 if high else 10*10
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
		if depth < -2 or d2 < 6 or absf(offset.dot(camera.basis.x)) > 1.26*depth + 3:
			continue
		if d2 < 96 and u.pos.distance_squared_to(b.player) > 1 and camera.position.distance_squared_to(b.player) > d2:
			var ray := (cam-b.player).slide(Vector3.UP)
			var a := (u.pos - b.player).slide(Vector3.UP)
			if a.dot(ray) > 0 and absf(a.cross(ray.normalized()).y) < 1.25:
				continue
		var id := u.kind + (0 if d2 < near_dist else 5)
		var p := u.pos
		var basis := Basis(Vector3.UP, atan2(-u.face.x,-u.face.z))
		var phase := t * 11 + index * 7.3
		if u.hp <= 0:
			var f := 1-(u.fall-end_time*0.75)/0.55
			p += u.recoil * minf(0.2,end_time*0.5)
			basis = basis * Basis(Vector3.RIGHT, f * 4.1)
			p.y += sin(f*PI) * 2.0 + f * 0.55
		elif u.stun > 0:
			basis = basis * Basis(Vector3.RIGHT, 0.45)
		elif u.wind > 0:
			basis = basis * Basis(Vector3.RIGHT, 0.25)
		elif u.moving:
			p.y += absf(sin(phase))*0.09
			if id < 5:
				basis = basis * Basis(Vector3.FORWARD,sin(phase)*0.075)
		elif u.wait > 1.25 and id < 5:
			basis = basis * Basis(Vector3.RIGHT,-0.21)
		models[id].set_instance_transform(count[id], Transform3D(basis, p))
		count[id] += 1
		if high or d2 < 20*20:
			_shadow(p,shadows,1.45 if u.kind == 3 else 1.0)
			shadows += 1
	visible_soldiers = 0
	for i in models.size():
		models[i].visible_instance_count = count[i]
		visible_soldiers += count[i]
	shade.visible_instance_count = shadows
	_draw_fx(dt,menu)

func _strip(at: Vector3, radius: float, width: float, color: Color, angle := 0.0, arc := TAU, tilt := 0.0):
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
			streak.surface_add_vertex(inner)
			streak.surface_add_vertex(p)
			streak.surface_add_vertex(inner)
			streak.surface_add_vertex(q)
			streak.surface_add_vertex(p)
		prev = p
		inner = q

func _draw_fx(dt: float, menu: bool):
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
	_strip(sim.player + Vector3.UP * 0.07,0.73,0.048,Color(SUN,0.68))
	if sim.stage == 2:
		var post := sim.goal() + Vector3.UP * 0.1
		_strip(post,5.8,0.24,SUN)
		_strip(post,5.5,0.43,JADE,0,TAU * sim.capture / Battle.CAPTURE)
	if sim.boss.wind > 0 and sim.result == "":
		_strip(sim.boss.pos+Vector3.UP*0.1,5.6,0.16,RED)
		_strip(sim.boss.pos+Vector3.UP*0.1,5.6*(1-sim.boss.wind/0.85),0.28,RED)
	if sim.action == "guard" and sim.result == "":
		_strip(sim.player + Vector3.UP*1.0,1.75,0.23,JADE)
	for i in range(waves.size()-1,-1,-1):
		var w: Array = waves[i]
		w[5] += dt
		var k: float = w[5]/w[6]
		if k >= 1:
			waves.remove_at(i)
			continue
		var r: float = w[3] * (1.0 - pow(1.0-k, 3.0))
		var p: Vector3 = w[1] + Vector3.UP * (0.19 if w[0] == "slam" else 1.3-k*0.57)
		var angle := atan2(w[2].x,-w[2].z) - 2.5 + k * 1.2
		var arc := 4.5 if w[0] == "light" else TAU
		_strip(p, r,0.55,Color(w[4],1-k),angle,arc,0.36)
		_strip(p, r+0.06,0.09,Color(PALE,1-k),angle,arc,0.36)
		if w[0] == "musou":
			_strip(p + Vector3.UP*k*2,r*0.7,0.36,Color(SUN,1-k),0,TAU,0.78)
			_strip(p - Vector3.UP*0.4,r*0.92,0.23,Color(PALE,1-k),0,TAU,0.96)
	streak.surface_end()
