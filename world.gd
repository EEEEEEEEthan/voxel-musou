extends Node3D

var obstacles: Array[AABB] = []

const SKY_SHADER := preload("res://world_sky.gdshader")
const WIND_SHADER := preload("res://world_wind.gdshader")
const DOOR := AABB(Vector3(-12.5, 0, -156.5), Vector3(25, 10, 3.0))
const WOOD := Color("744331")
const BEAM := Color("462931")
const RED := Color("a53924")
const GOLD := Color("ffb743")
const TILES := Color("303a4b")
const SNOW := Color("dfedf7")
const SCALE := 6
const MAP := 256
const OX := 128
const OZ := 192
const CHUNK := 32
const GROUND := Rect2i(0, 0, MAP * SCALE, MAP * SCALE)

enum Batch { SOLID, DETAIL, GATE, WIND, HALO }
var _buffers: Array[PackedFloat32Array]
var _meshes: Array[MultiMeshInstance3D]
var _rng := RandomNumberGenerator.new()
var _ground: Image
var _shade: Image
var _wind: ShaderMaterial
var _root: Node3D
var _stage: int
var _stone: Color
var _cloth: Color
var _soil: Color
var _road: Color
var _grass: Color
var _terrain
var _objectives


func build(stage: int, high: bool) -> void:
	if is_instance_valid(_root):
		remove_child(_root)
		_root.queue_free()
	_root = Node3D.new()
	_root.name = "Battlefield"
	add_child(_root)
	obstacles.clear()
	_buffers.resize(Batch.size())
	_meshes.clear()
	_meshes.resize(Batch.size())
	_stage=stage
	_terrain=load("res://terrain.gd").new(stage)
	_rng.seed = 1820 + _stage
	_stone=[Color("857472"),Color("61728a"),Color("887667"),Color("705849")][_stage]
	_cloth=[Color("d02f18"),Color("236498"),Color("137260"),Color("453289")][_stage]
	_soil=[Color("956c45"),Color("afbfd5"),Color("748344"),Color("767e4e")][_stage]
	_road=[Color("b58a70"),Color("8894a5"),Color("b78658"),Color("c3995b")][_stage]
	_grass=[Color("d99c36"),Color("8392a1"),Color("adad38"),Color("d4a23b")][_stage]
	_lighting()
	_paint_field()
	if stage<2:
		_fort()
	_fieldworks()
	_surroundings()
	_cover()
	_finish_ground()
	_flush()
	_objectives=load("res://campaign_view.gd").new()
	_root.add_child(_objectives)
	_objectives.build(_terrain)
	quality(high)


func tick(t:float,_delta:float,b=null)->void:
	if _wind != null:
		_wind.set_shader_parameter("clock", t)
	if b!=null:
		_objectives.sync(b,t)
		var opened:int=b.campaign.terrain.opened
		if _terrain.opened!=opened:
			_terrain.opened=opened
			for i in _terrain.doors.size():
				var box:AABB=_terrain.doors[i]
				if i<opened:
					obstacles.erase(box)
				elif not obstacles.has(box):
					obstacles.append(box)
			if _stage==0:
				_meshes[Batch.GATE].visible=opened==0


func quality(high: bool) -> void:
	if not _meshes.is_empty():
		_meshes[Batch.DETAIL].visible = high
		_meshes[Batch.HALO].visible = high


func breach() -> void:
	if obstacles.has(DOOR):
		obstacles.erase(DOOR)
		_meshes[Batch.GATE].hide()


func _lighting() -> void:
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = SKY_SHADER
	var noise := FastNoiseLite.new()
	noise.seed = _stage + 24
	noise.frequency = 0.024
	noise.fractal_octaves = 4
	sky_mat.set_shader_parameter("clouds", ImageTexture.create_from_image(noise.get_seamless_image(256, 256)))
	var sun_dir:Vector3=[Vector3(-0.254,0.18,-1),Vector3(0.29,0.198,-1),Vector3(-0.138,0.208,-1),Vector3(0.35,0.16,-1)][_stage]
	var horizon:Color=[Color("ff9650"),Color("99bedf"),Color("ffe2a1"),Color("ffb07b")][_stage]
	sky_mat.set_shader_parameter("zenith",[Color("362c60"),Color("12244f"),Color("277e99"),Color("512d68")][_stage])
	sky_mat.set_shader_parameter("horizon", horizon)
	sky_mat.set_shader_parameter("cloud_color",[Color("a64949"),Color("495c94"),Color("faf4d0"),Color("aa4556")][_stage])
	sky_mat.set_shader_parameter("glow",[Color("ffb345"),Color("caefff"),Color("ffda77"),Color("ffc15f")][_stage])
	sky_mat.set_shader_parameter("sun_dir", sun_dir.normalized())
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = sky_mat
	env.sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=[Color("efddff"),Color("c0d7ff"),Color("ffe9da"),Color("ffd2e4")][_stage]
	env.ambient_light_energy = 0.68
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 18
	env.fog_depth_end = 420
	env.fog_depth_curve = 1.48
	env.fog_density = 1.0
	env.fog_light_color=[Color("ea906b"),Color("729bda"),Color("f2c78c"),Color("d38f88")][_stage]
	env.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.environment = env
	_root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.light_color=[Color("ffbd77"),Color("c1eaff"),Color("ffdda0"),Color("ffcb88")][_stage]
	sun.light_energy=[1.26,1.1,1.3,1.32][_stage]
	sun.shadow_enabled = false
	_root.add_child(sun)
	sun.look_at(-Vector3(signf(sun_dir.x), 0.82, -0.68), Vector3.UP)


# 直接写入 MultiMesh 的 3×4 变换和顶点色；附加四元组只供动态批次使用。
func _box(x: float, y: float, z: float, w: float, h: float, d: float, c: Color,
		batch: int = Batch.SOLID, fx := Vector4.ZERO) -> void:
	var data := _buffers[batch]
	data.append_array(PackedFloat32Array([
		w, 0, 0, x, 0, h, 0, y, 0, 0, d, z, c.r, c.g, c.b, 1.0
	]))
	if batch == Batch.WIND:
		data.append_array(PackedFloat32Array([fx.x, fx.y, fx.z, fx.w]))


func _flush() -> void:
	var solid := StandardMaterial3D.new()
	solid.vertex_color_use_as_albedo = true
	solid.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	solid.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	_wind = ShaderMaterial.new()
	_wind.shader = WIND_SHADER
	_wind.set_shader_parameter("snow", _stage == 1)
	var cube := BoxMesh.new()
	for i in _buffers.size():
		if _buffers[i].is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = i == Batch.WIND
		mm.mesh = cube
		mm.instance_count = _buffers[i].size() / (20 if mm.use_custom_data else 16)
		mm.buffer = _buffers[i]
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.material_override = _wind if mm.use_custom_data else solid
		if i == Batch.HALO:
			mm.mesh = QuadMesh.new()
			node.material_override = _halo_material()
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.name = Batch.keys()[i]
		if mm.use_custom_data:
			node.extra_cull_margin = 36.0
		if i == Batch.DETAIL:
			node.visibility_range_end = 90.0
			node.visibility_range_end_margin = 12.0
		elif i == Batch.WIND or i == Batch.HALO:
			node.visibility_range_end = 160.0
			node.visibility_range_end_margin = 18.0
		_root.add_child(node)
		_meshes[i] = node
	_buffers.clear()


# 柔光面片代替几十盏实时点光源，仍保留深度遮挡。
func _halo_material() -> StandardMaterial3D:
	var tex := GradientTexture2D.new()
	tex.gradient = Gradient.new()
	tex.gradient.offsets = PackedFloat32Array([0.0, 0.22, 0.58, 1.0])
	tex.gradient.colors = PackedColorArray([Color("ffbe51"), Color("ba440c"), Color("451405"), Color.BLACK])
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 1.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.disable_fog = true
	return mat


func _rand(a: float, b: float) -> float:
	return _rng.randf_range(a, b)


func _tint(c: Color, variation := 0.12) -> Color:
	return c.darkened(_rand(-variation, variation))


# 地图上每格八像素，车辙、碎石、墙脚暗部和长投影均烘入同一张带 mip 的地表。
func _paint(x: float, z: float, w: float, d: float, c: Color) -> void:
	var area := Rect2i(roundi((OX + x - w * 0.5) * SCALE), roundi((OZ + z - d * 0.5) * SCALE),
			maxi(1, roundi(w * SCALE)), maxi(1, roundi(d * SCALE))).intersection(GROUND)
	if area.has_area():
		if c.a < 1.0:
			_shade.fill_rect(area, c)
		else:
			_ground.fill_rect(area, c)


func _shadow(x: float, z: float, w: float, d: float, length: float) -> void:
	var dx := -1.0 if _stage == 1 else 1.0
	for i in range(ceili(length * 2), -1, -1):
		var k := i * 0.5
		_paint(x + k * dx, z + k * 0.7, w, d, Color(0.12, 0.105, 0.24, 0.54 - 0.027 * k))


func _paint_field() -> void:
	_ground = Image.create_empty(GROUND.size.x, GROUND.size.y, false, Image.FORMAT_RGBA8)
	_shade = Image.create_empty(GROUND.size.x, GROUND.size.y, false, Image.FORMAT_RGBA8)
	_ground.fill(_soil)
	for i in 9000:
		_paint(_rand(-140, 140), _rand(-220, 55), _rand(0.8, 9), _rand(0.4, 3.2), _tint(_soil, 0.09))
	for i in range(-420, 100):
		var z := i * 0.5
		var center:float=_terrain.road_x(z)
		if _stage!=2:
			for side in [-1,1]:
				var flank:float=side*_terrain.flank_x(z)
				_paint(flank,z,13.0,0.5,_tint(_soil.lerp(_road,0.78),0.05))
				_paint(flank+3.2,z,0.8,0.5,_road.darkened(0.1))
		var width := 22.0 + 4.0 * cos(z * 0.09) + _rand(0, 5)
		_paint(center, z, width + 6, 0.5, _soil.lerp(_road, 0.55))
		_paint(center, z, width, 0.5, _tint(_road, 0.024))
		for side in [-1, 1]:
			_paint(center + side * 8.5, z, 5.2, 0.5, _road.lightened(0.055))
			for rut in [-1, 1]:
				if _rng.randf() < 0.85:
					_paint(center + side * 8.5 + rut * 1.8, z, 0.4, 0.5, _road.darkened(_rand(0.06, 0.15)))
	for i in 14000:
		var x := _rand(-100, 100)
		var z := _rand(-195, 40)
		var px := clampi(int((x + OX) * SCALE), 0, GROUND.size.x - 1)
		var pz := clampi(int((z + OZ) * SCALE), 0, GROUND.size.y - 1)
		var c := _ground.get_pixel(px, pz)
		_paint(x, z, _rand(0.2, 2.4), _rand(0.16, 0.7), _tint(c, 0.16))
	if _stage>=2:
		return
	for row in 120:
		for col in range(-8, 8):
			if row < 80 or _rng.randf() > (row - 80) * 0.04:
				_paint(col * 2.4 + (row % 2) * 1.0, -210 + row * 1.1, 2.1, 0.7, _tint(_stone.lightened(0.16)))


func _finish_ground() -> void:
	_ground.blend_rect(_shade, GROUND, Vector2i.ZERO)
	_shade = null
	_ground.generate_mipmaps()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(_ground)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	for row in range(0, _terrain.WIDTH - 1, CHUNK):
		for col in range(0, _terrain.WIDTH - 1, CHUNK):
			var node := MeshInstance3D.new()
			node.mesh = _terrain.chunk_mesh(mat, col, row, CHUNK)
			node.visibility_range_end = 280.0
			node.visibility_range_end_margin = 24.0
			node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			_root.add_child(node)
	_ground = null


func _block(x: float, z: float, w: float, h: float, d: float) -> void:
	obstacles.append(AABB(Vector3(x - w * 0.5, 0, z - d * 0.5), Vector3(w, h, d)))
func _fieldworks()->void:
	for wall:AABB in _terrain.walls:
		var z:=wall.get_center().z
		var span:=ceili(wall.size.x)
		var step:=wall.size.x/span
		_shadow(wall.get_center().x,z,wall.size.x,1.2,2.3)
		for j in span:
			var x:=wall.position.x+(j+0.5)*step
			var y:float=_terrain.height(Vector3(x,0,z))
			var h:=_rand(2.65,3.24)
			_box(x,y+h*0.5-0.25,z,step*0.9,h+0.5,0.82,_tint(WOOD,0.26))
			_box(x,y+h+0.18,z,step*0.48,0.36,0.51,SNOW if _stage==1 else Color("e9ac66"))
			for rail in [0.73,1.95]:
				_box(x,y+rail,z+0.43,step,0.31,0.22,BEAM)
			if j%7==3:
				_banner(x,y+2.4,z,4.7,1.5)
			if j%3==0:
				obstacles.append(AABB(Vector3(x-step*0.5,y-0.6,z-0.45),Vector3(step*mini(span-j,3),4.3,1.06)))
	if _stage==2:
		obstacles.append_array(_terrain.doors)
		for i in _terrain.doors.size():
			var door:AABB=_terrain.doors[i]
			var p:=door.get_center()
			p.y=door.position.y
			for side in [-1,1]:
				var x:float=p.x+side*4.93
				_box(x,p.y+2.6,p.z,0.88,6.2,1.2,RED)
				_box(x,p.y+4.96,p.z,1.14,0.32,1.46,GOLD)
				_lantern(x,p.y+3.62,p.z+0.75)
			_box(p.x,p.y+5.63,p.z,11.2,0.9,1.6,BEAM)
			_box(p.x,p.y+5.36,p.z+0.84,3.3,1.2,0.19,RED)
			for n in i+1:
				_box(p.x+(n-i*0.5)*0.48,p.y+5.36,p.z+1,0.21,0.68,0.18,GOLD)
			for j in 4:
				_box(p.x,p.y+6.2+j*0.28,p.z,13-j*0.63,0.3,3.95-j*0.96,TILES)
			obstacles.append(AABB(Vector3(p.x-5.5,p.y+4.8,p.z-1.7),Vector3(11,2.6,3.4)))
	if _stage==3:
		_river()
func _river()->void:
	var z:float=_terrain.FORD_Z
	_box(0,-1.1,z,190,0.28,28,Color("47869b"))
	for i in 360:
		_box(_rand(-88,88),-0.95,z+_rand(-13,13),_rand(0.8,4.0),0.04,0.28,_tint(Color("9fc2c5"),0.3))
	for x in _terrain.BRIDGES:
		for j in 40:
			_box(x,-0.1,z-13+j*0.65,12.5,0.3,0.7,_tint(Color("995737"),0.17))
		for side in [-1,1]:
			_box(x+side*5.8,0.1,z,0.55,0.25,28,BEAM)
			for end in [-1,1]:
				var px:float=x+side*6.6
				_box(px,0.55,z+end*13.5,0.9,4.2,0.9,RED)
				_box(px,2.7,z+end*13.5,1.05,0.4,1.05,GOLD)
			_banner(x+side*6.9,0,z+13.5,8.5,1.8)
func _fort() -> void:
	obstacles.append(AABB(Vector3(-12.5, 10, -161.5), Vector3(25, 3, 14)))
	for side in [-1, 1]:
		var x: float = side * 81.25
		_box(x, 6.0, -155, 138, 12, 12.5, _stone.darkened(0.24))
		_block(x, -155, 138, 12, 14)
		_shadow(x, -155, 138, 14, 8)
		for row in 10:
			for col in 28:
				var bx: float = side * (15.5 + 4.8 * col + (row % 2) * 2.2)
				var color := _tint(_stone.darkened(0.19 - row * 0.018))
				_box(bx, 0.6 + row * 1.15, -148.7, 4.6, 1.1, _rand(0.35, 0.7), color)
		_box(x, 0.6, -155, 138, 1.2, 14, _stone.darkened(0.25))
		_box(x, 11.2, -155, 138, 0.45, 14, _stone.lightened(0.1))
		_box(x, 11.9, -155, 138, 0.5, 14.2, _stone.darkened(0.22))
		for j in range(24, 140, 4):
			_box(side * j, 12.8, -149.5, 2.4, 1.6, 1.8, _tint(_stone))
			_box(side * j, 13.7, -149.5, 2.6, 0.3, 2.0, SNOW if _stage == 1 else _stone.lightened(0.1))
		for j in [16.75, 47.5, 85.0, 120.0]:
			var bx: float = side * j
			_block(bx, -148.25, 7.25, 12, 4.25)
			_box(bx, 6.0, -148.25, 7.2, 12, 4.1, _stone.darkened(0.22))
			for row in 6:
				_box(bx, row * 1.9 + 0.9, -146.2, 6.8, 1.8, 0.5, _tint(_stone))
			_box(bx, 12.1, -147.5, 7.8, 0.5, 5.0, _stone.lightened(0.08))
		_brazier(side * 17.5, 0, -145.25, 1.6, true)
		_block(side * 17.5, -145.25, 4, 3, 4)
		_shadow(side * 17.5, -145.25, 4, 4, 2.5)
		for j in [35, 60, 102]:
			_banner(side * j, 12.0, -150, 8.0, 2.2)
			_brazier(side * (j + 4), 12.0, -150, 1.0, j == 60)
		_banner(side * 26.75, 0, -146.75, 14, 3.4)
		_block(side * 26.75, -146.75, 1, 14, 1)
		_tower(side * 80, 12.0, -155, 18.0, 12.0, 2 if _stage == 0 else 1)
		for j in 3:
			var z := -176.25 - j * 21
			_block(side * 37.5, z, 27.5, 9, 16)
			_box(side * 37.5, 1.6, z, 27.5, 3.2, 16, _stone)
			_tower(side * 37.5, 3.2, z, 20, 12, 1)
	_box(0, 11.3, -155, 25, 2.3, 13, _stone)
	_box(0, 10.5, -148.15, 26.5, 0.85, 1.2, BEAM)
	_box(0, 11.0, -148.1, 28, 0.16, 1.4, GOLD)
	_box(0, 12.1, -155, 40, 0.85, 16, _stone.darkened(0.25))
	_box(0, 11.5, -145.1, 8.5, 1.8, 0.45, GOLD)
	_box(0, 11.5, -144.7, 8.0, 1.5, 0.2, BEAM)
	_box(0, 11.85, -144.5, 1.6, 0.14, 0.14, GOLD)
	_box(0, 11.5, -144.5, 0.2, 0.55, 0.14, GOLD)
	_box(0, 11.35, -144.5, 1.8, 0.14, 0.14, GOLD)
	for side in [-1, 1]:
		_box(side * 0.4, 12.05, -144.5, 0.24, 0.24, 0.14, GOLD)
		for j in 3:
			_box(side * (0.2 + j * 0.28), 11.15 - j * 0.16, -144.5, 0.35, 0.18, 0.14, GOLD)
		_box(side * 2.6, 11.5, -144.5, 2.0, 0.12, 0.14, GOLD)
		_box(side * 3.1, 11.7, -144.5, 0.14, 0.36, 0.14, GOLD)
		_box(side * 2.8, 11.9, -144.5, 0.7, 0.12, 0.14, GOLD)
	_tower(0, 12.5, -155, 32, 16, 2 if _stage != 2 else 1)
	if _stage == 0:
		obstacles.append(DOOR)
		_box(0, 5, -155.4, 25, 10, 2.1, BEAM, Batch.GATE)
		for j in 20:
			var x := -11.7 + j * 1.2
			_box(x, 5, -154.4, 1.1, 9.9, 0.35, _tint(Color("9f3824")), Batch.GATE)
			for y in [0.8, 3.2, 7.2, 9.4]:
				_box(x, y, -154.0, 0.28, 0.28, 0.32, GOLD, Batch.GATE)
		for side in [-1, 1]:
			_box(side * 0.28, 5, -154.1, 0.4, 10, 0.4, BEAM, Batch.GATE)
			for y in [0.8, 3.2, 7.2, 9.4]:
				_box(side * 6.3, y, -154.2, 12.2, 0.5, 0.35, BEAM, Batch.GATE)
			var x: float = side * 3.4
			_box(x, 5.4, -154.0, 2.2, 1.7, 0.32, BEAM, Batch.GATE)
			_box(x, 5.4, -153.8, 1.6, 1.3, 0.35, GOLD, Batch.GATE)
			_box(x, 4.3, -153.7, 1.2, 0.22, 0.22, GOLD, Batch.GATE)
			for k in [-1, 1]:
				_box(x + k * 0.5, 4.75, -153.7, 0.22, 0.9, 0.22, GOLD, Batch.GATE)


func _tower(x: float, y: float, z: float, w: float, d: float, levels: int) -> void:
	for level in levels:
		var front := z + d * 0.5
		_box(x, y + 1.7, z, w, 3.4, d, BEAM)
		_box(x, y + 0.42, z, w + 0.3, 0.42, d + 0.3, RED)
		_box(x, y + 2.9, z, w + 0.65, 0.38, d + 0.65, RED)
		_box(x, y + 3.23, z, w + 1.4, 0.33, d + 1.4, WOOD)
		var spans := maxi(3, roundi(w / 2.3))
		var span := (w - 0.45) / spans
		for j in spans + 1:
			var px := x + (j - spans * 0.5) * span
			_box(px, y + 1.55, front, 0.38, 3.1, 0.55, RED)
			_box(px, y + 2.76, front, 0.78, 0.3, 1.4, GOLD)
			if j != spans:
				_box(px + span * 0.5, y + 1.75, front, span - 0.65, 1.45, 0.16, Color("ffad49"))
				_box(px + span * 0.5, y + 1.75, front + 0.13, 0.12, 1.5, 0.16, BEAM)
				_box(px + span * 0.5, y + 2.14, front + 0.14, span - 0.4, 0.1, 0.15, BEAM, Batch.DETAIL)
		for side in [-1, 1]:
			_lantern(x + side * (w * 0.5 - 0.4), y + 2.1, front + 0.8)
		# 层瓦逐级收分，两端挑檐，正脊兽头。
		var roof := SNOW if _stage == 1 else TILES
		_box(x, y + 3.47, z, w + 3.9, 0.22, d + 3.9, GOLD)
		for i in 6:
			_box(x, y + 3.76 + i * 0.37, z, w + 4.3 - i * 1.32, 0.42,
					d + 4.3 - i * (d + 3.9) / 6.0, _tint(roof, 0.07))
		for side in [-1, 1]:
			for j in 3:
				var px: float = x + side * (w * 0.5 + 1.48 + j * 0.56)
				_box(px, y + 3.96 + j * 0.26, z, 0.72, 0.41, d + 4.38, roof)
				_box(px, y + 3.7 + j * 0.26, z + d * 0.5 + 2.18, 0.72, 0.19, 0.24, GOLD)
		_box(x, y + 5.95, z, w - 1, 0.42, 0.65, roof)
		for side in [-1, 1]:
			_box(x + side * (w * 0.5 - 0.74), y + 6.23, z, 0.5, 0.77, 0.7, GOLD)
		w *= 0.77
		d *= 0.8
		y += 5.1


func _lantern(x: float, y: float, z: float) -> void:
	_box(x, y, z + 0.42, 3.2, 3.2, 1, Color.WHITE, Batch.HALO)
	_box(x, y, z, 0.66, 1.06, 0.66, Color("ff5316"), Batch.WIND, Vector4(0, y - 1, 0, 0))
	_box(x, y, z, 0.68, 0.55, 0.68, Color("ffb325"), Batch.WIND, Vector4(0, y - 1, 0, 0))
	_box(x, y - 0.68, z, 0.18, 0.56, 0.18, GOLD)


func _banner(x: float, y: float, z: float, h: float, w: float) -> void:
	var top := y + h - 0.42
	_box(x, y + h * 0.5, z, 0.17, h, 0.17, BEAM)
	_box(x, y + h, z, 0.28, 0.45, 0.28, GOLD)
	_box(x, top, z, w + 0.6, 0.13, 0.16, WOOD)
	var fx := Vector4(0, top, _rand(0, TAU), 0)
	var step := h * 0.058
	for i in 10:
		var cy := top - (i + 0.5) * step
		var c := GOLD if i == 0 or i == 9 else _cloth
		_box(x, cy, z + 0.15, w, step + 0.012, 0.09, c, Batch.WIND, fx)
		if i >= 2 and i <= 6:
			var span := (3 - absi(i - 4)) * 0.19
			_box(x, cy, z + 0.21, w * span, step, 0.06, GOLD, Batch.WIND, fx)
	for i in [-1, 0, 1]:
		_box(x + i * w * 0.33, top - step * 10.62, z + 0.15, w * 0.2, step * 1.28, 0.09, _cloth, Batch.WIND, fx)


func _brazier(x: float, y: float, z: float, s: float, smoke: bool) -> void:
	_box(x, y + 0.78 * s, z, 0.48 * s, 1.56 * s, 0.48 * s, BEAM)
	_box(x, y + 0.2 * s, z, 1.18 * s, 0.4 * s, 1.18 * s, _stone.darkened(0.32))
	_box(x, y + 1.56 * s, z, 0.95 * s, 0.44 * s, 0.95 * s, TILES)
	_box(x, y + 1.83 * s, z, 1.36 * s, 0.23 * s, 1.36 * s, BEAM)
	var base := y + 1.9 * s
	_box(x, base + 0.64 * s, z + 0.48 * s, 6.0 * s, 6.0 * s, 1, Color.WHITE, Batch.HALO)
	for j in 7:
		var h := _rand(0.64, 1.56) * s
		var c := Color("ff5b0b") if j % 2 == 0 else Color("ffdf49")
		_box(x + _rand(-0.38, 0.38) * s, base + h * 0.5, z + _rand(-0.38, 0.38) * s,
				0.39 * s, h, 0.4 * s, c, Batch.WIND, Vector4(1, base, _rand(0, TAU), 0))
		_box(x, base + s, z, 0.13, 0.19, 0.13, GOLD, Batch.WIND, Vector4(4, s, j / 7.0, 0))
	if smoke:
		for i in 14:
			var size := _rand(0.4, 1.14) * s
			_box(x, base + s, z, size, size, size, _tint(Color("665867")), Batch.WIND, Vector4(2, s, i / 14.0, 0))


func _surroundings() -> void:
	var rock:Color=[Color("665567"),Color("445273"),Color("496262"),Color("5d4057")][_stage]
	for i in 160:
		var a := TAU * i / 160
		var x := sin(a) * 250
		var z := -55 - cos(a) * 250
		var h := (36 + 14 * sin(8 * a) + 7 * cos(17 * a)) * _rand(0.85, 1.15)
		if z < -180:
			h *= lerpf(0.44, 1.0, smoothstep(90, 170, absf(x)))
		var c := _tint(rock, 0.24)
		_box(x, h * 0.5 - 8, z, 28, h + 16, 32, c)
		_box(x, h, z, 18, 8, 20, SNOW if _stage == 1 else c)
		if i % 2 == 0:
			_box(x * 0.79, h * 0.24 - 8, -55 + (z + 55) * 0.79, 30, h * 0.48 + 16, 36, _tint(rock))
	for side in [-1, 1]:
		_box(side * 150, -2.0, -60, 80, 4, 320, _soil)
		for i in 28:
			var z := 45 - i * 10.0
			var h := _rand(6, 22)
			_box(side * 150, h * 0.5, z, 28, h, 14, _tint(rock))
			_box(side * 150, h, z, 28.2, 1.0, 14.2, SNOW if _stage == 1 else _soil)
			_tree(side * _rand(110, 130), z, _rand(1.1, 2.2))
		for i in 8:
			var z := 28.0 - i * 28
			var x: float = side * 95
			_tent(x, z, 1.35 if _stage != 2 else 1.55)
			_banner(side * 88, 0, z - 8, 9.5, 3.0)
			_block(side * 88, z - 8, 0.8, 9.5, 0.8)
			_brazier(side * 88, 0, z + 8, 1.3, i % 2 == 0)
			_block(side * 88, z + 8, 2.2, 2.5, 2.2)
			_shadow(side * 88, z + 8, 2.0, 2.0, 2.4)
			_tree(side * 100, z - 12, _rand(1.0, 1.6))
			_block(side * 100, z - 12, 1.6, 8, 1.6)
		_palisade(side * 110, -55, 160, true)
		_palisade(side * 65, 42, 70, false)
		_block(side * 110, -55, 1.4, 4.5, 160)
		_block(side * 65, 42, 70, 4.5, 1.4)
		_tower(side * 80, 7, 45, 14, 11, 1)
		_box(side * 80, 3.5, 45, 14, 7, 11, WOOD)
		for j in [32, 55]:
			_banner(side * j, 0, 40, 10, 2.6)
			_brazier(side * (j + 4), 0, 40, 1.3, false)
	_box(0, -2.0, -250, 280, 4, 48, _soil)
	_box(0, -2.0, 90, 280, 4, 60, _soil)
	_box(0, 3.5, -215, 100, 7, 8, _stone)
	_tower(0, 7.0, -215, 24, 10, 1)
	_box(0, 4.5, 75, 85, 9, 14, _stone)
	_tower(0, 9.0, 75, 30, 16, 1)
	match _stage:
		0:
			for side in [-1, 1]:
				_box(side * 110, 10, -172, 22, 22, 22, _stone)
				_tower(side * 110, 22, -172, 24, 16, 2)
				_brazier(side * 95, 14, -155, 2.4, true)
		1:
			_box(-55, 9, -220, 34, 18, 34, rock)
			_box(-55, 18, -220, 36, 1.8, 36, SNOW)
			_tower(-55, 18.5, -220, 28, 24, 4)
			for i in 12:
				var x := _rand(50, 65)
				_tree(x, -160 - i * 4, _rand(1.8, 2.6))
				_block(x, -160 - i * 4, 2.4, 12, 2.4)
		2:
			_box(0,2.0,-205,160,0.25,16,Color("639a9c"))
			_box(-17.5,2.4,-200,9,1.0,14,WOOD)
			_box(-17.5,8.5,-202,0.3,12,0.3,BEAM)
			for i in 6:
				_box(-17.5,5.5+i*1.2,-202.5,9.2-i*0.55,1.1,0.3,Color("ffdc96"))
		3:
			for side in [-1,1]:
				for j in 4:
					var x:float=side*(28+j*18)
					_tower(x,0,-208,10,8,1)
					_brazier(x,5,-205,2.2,true)


func _palisade(x: float, z: float, length: int, along_z: bool) -> void:
	for i in length:
		var pos := i - length * 0.5 + 0.5
		var h := _rand(2.3, 3.35)
		var px := x if along_z else x + pos
		var pz := z + pos if along_z else z
		_box(px, h * 0.5, pz, 0.76, h, 0.76, _tint(WOOD, 0.2))
		_box(px, h + 0.22, pz, 0.38, 0.44, 0.38, SNOW if _stage == 1 else Color("dc9c53"), Batch.DETAIL)
	for y in [0.62, 1.8]:
		_box(x, y, z, 0.9 if along_z else length, 0.26, length if along_z else 0.9, BEAM)


func _tent(x: float, z: float, s: float, y := 0.0) -> void:
	var canvas := SNOW if _stage == 1 else Color("efcc96")
	if y == 0:
		_block(x, z, 7 * s, 5 * s, 6 * s)
		_shadow(x, z, 7 * s, 6 * s, 4)
	_box(x, y + 1.18 * s, z, 7 * s, 2.36 * s, 6 * s, _tint(canvas))
	_box(x, y + 2.37 * s, z, 7.8 * s, 0.38 * s, 6.6 * s, _cloth)
	_box(x, y + 1.18 * s, z + 3.01 * s, 2.3 * s, 2.36 * s, 0.16, BEAM)
	for i in 6:
		_box(x, y + (2.75 + i * 0.43) * s, z, (7.8 - i * 1.28) * s, 0.45 * s, 6.6 * s, _tint(canvas, 0.055))
	_box(x, y + 5.24 * s, z, 0.45 * s, 0.32 * s, 7.5 * s, WOOD)
	for side in [-1, 1]:
		_box(x + side * 3.38 * s, y + 1.37 * s, z + 3.06 * s, 0.22, 2.75 * s, 0.22, WOOD)
		_box(x + side * 1.26 * s, y + 1.17 * s, z + 3.12 * s, 0.32, 2.34 * s, 0.22, _cloth)
		_box(x + side * 3.5 * s, y + 0.28 * s, z, 0.1, 0.32 * s, 6 * s, _cloth)
		for j in [-2, 0, 2]:
			_box(x + side * 3.55 * s, y + 1.16 * s, z + j * s, 0.2, 2.32 * s, 0.18, WOOD)


func _tree(x: float, z: float, s: float) -> void:
	_shadow(x, z, 3.2 * s, 3.2 * s, 4.8 * s)
	_box(x, 3 * s, z, 0.82 * s, 6 * s, 0.8 * s, BEAM)
	if _stage == 1:
		for i in 4:
			var w := (5.4 - i * 1.3) * s
			_box(x, (3.7 + i * 1.6) * s, z, w, 1.7 * s, w, Color("244356"))
			_box(x, (4.55 + i * 1.6) * s, z, w + 0.1, 0.45 * s, w + 0.1, SNOW)
	else:
		var leaves := Color("c78823") if _stage == 0 else Color("d3421a")
		for i in 7:
			var w := _rand(2.6, 4.6) * s
			var h := _rand(4.8, 8.3) * s
			_box(x + _rand(-1.8, 1.8) * s, h, z + _rand(-1.6, 1.6) * s,
					w, _rand(1.5, 3.4) * s, w, _tint(leaves, 0.32))


func _cover() -> void:
	for i in 900:
		var x := _rand(-95, 95)
		var z := _rand(-150, 40)
		var batch := Batch.SOLID if i < 220 else Batch.DETAIL
		var y:float=_terrain.height(Vector3(x,0,z))
		if absf(x-_terrain.road_x(z))>_rand(12,28):
			var h := _rand(0.18, 0.52)
			var c := _tint(_grass, 0.24)
			_paint(x, z, 1.4, 0.7, _soil.darkened(0.2))
			for j in 4:
				var blade := _rand(0.42, 1.15) * h
				_box(x+j*0.24-0.4,y+blade*0.5-0.05,z+_rand(-0.2,0.2),0.16,blade+0.12,0.15,_tint(c),batch)
		else:
			_box(x,y+0.04,z,_rand(0.14,0.4),0.09,_rand(0.15,0.35),_tint(_stone),batch)
	var fleck:Color=[GOLD,SNOW,Color("ff741c"),Color("ffad4f")][_stage]
	for i in (1400 if _stage == 1 else 700):
		var size := _rand(0.05, 0.13)
		_box(_rand(-120, 120), _rand(0, 22), _rand(-200, 40), size, size * 0.6, size,
				fleck, Batch.WIND, Vector4(3, _rand(1.0, 3.5), _rand(0, TAU), 0))
