extends Node3D

var obstacles: Array[AABB] = []

const SKY_SHADER := preload("res://world_sky.gdshader")
const WIND_SHADER := preload("res://world_wind.gdshader")
const DOOR := AABB(Vector3(-5, 0, -62.6), Vector3(10, 8, 1.2))
const WOOD := Color("744331")
const BEAM := Color("462931")
const RED := Color("a53924")
const GOLD := Color("ffb743")
const TILES := Color("303a4b")
const SNOW := Color("dfedf7")
const SCALE := 8
const GROUND := Rect2i(0, 0, 128 * SCALE, 128 * SCALE)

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
	env.fog_depth_begin = 5
	env.fog_depth_end = 170
	env.fog_depth_curve = 1.62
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
			node.extra_cull_margin = 20.0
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
	var area := Rect2i(roundi((64 + x - w * 0.5) * SCALE), roundi((96 + z - d * 0.5) * SCALE),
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


func _outcrop(x:float,z:float,edge:float,stone:Color,cap:Color)->void:
	var y:float=_terrain.height(Vector3(x,0,z))
	var w:=minf(-edge*1.18,_rand(1.2,3.4))
	var d:=minf(-edge*1.18,_rand(1,3))
	var h:=_rand(0.3,2.3)+minf(3,-edge*0.09)
	_box(x,y+h*0.5-5,z,w,h+10,d,_tint(stone,0.14))
	_box(x,y+h,z,w+0.12,0.54,d+0.12,_tint(cap,0.08))
	var grove:=sin(x*0.087+z*0.12)+cos(z*0.094-x*0.05)
	if edge>-4 or grove<_rand(-0.7,2.3):
		return
	var size:=_rand(0.32,0.86)
	var pine:=_stage==1 or _stage==2
	var leaf:=_tint([Color("c07620"),Color("284356"),Color("365637"),Color("813b29")][_stage],0.24)
	_box(x,y+h+2*size,z,0.65*size,5*size,0.65*size,BEAM)
	for i in 3:
		var span:float=(5.6-i*1.55 if pine else 5.8-i*0.96)*size
		var top:=y+h+(3.7+i*1.6)*size
		var shift:=0.0 if pine else _rand(-1.1,1.1)
		_box(x+shift,top,z,span,2.1*size,span,_tint(leaf))
		if _stage==1:
			_box(x,top+size,z,span+0.1,0.4*size,span+0.1,SNOW)
func _paint_field() -> void:
	_ground = Image.create_empty(GROUND.size.x, GROUND.size.y, false, Image.FORMAT_RGBA8)
	_shade = Image.create_empty(GROUND.size.x, GROUND.size.y, false, Image.FORMAT_RGBA8)
	_ground.fill(_soil)
	for i in 5200:
		_paint(_rand(-56, 56), _rand(-90, 27), _rand(0.5, 5), _rand(0.25, 2), _tint(_soil, 0.09))
	for z in range(-96,32):
		for x in range(-64,64):
			var edge:float=_terrain.margin_at(x,z)
			if edge<0:
				var stone:=_stone.darkened(0.29) if edge>-5 else _stone
				var cap:=SNOW if _stage==1 else _soil.lerp(_grass,0.35)
				var tint:=stone.lerp(cap,smoothstep(4,14,-edge))
				_paint(x,z,1,1,_tint(tint,0.11))
				if edge<-3 and _rng.randf()<0.14 and not (_stage==3 and absf(z+6)<6) and not (_stage<2 and z<-57):
					_outcrop(x,z,edge,stone,tint)
				continue
			var road:float=_terrain.trail_at(x,z)
			if road<1.3:
				var mix:=smoothstep(-1,1.3,road+_rand(-0.7,0.7))
				_paint(x,z,1,1,_tint(_road.lerp(_soil,mix),0.06))
				if absf(road+1.3)<0.5:
					_paint(x,z,0.8,0.8,_road.darkened(0.14))
	for i in 9500:
		var x := _rand(-40, 40)
		var z := _rand(-78, 18)
		var c := _ground.get_pixel(int((x + 64) * SCALE), int((z + 96) * SCALE))
		_paint(x, z, _rand(0.14, 1.6), _rand(0.12, 0.5), _tint(c, 0.16))
	if _stage>=2:
		return
	for row in 67:
		for col in range(-4, 4):
			if row < 47 or _rng.randf() > (row - 47) * 0.05:
				_paint(col * 1.25 + (row % 2) * 0.5, -88 + row * 0.625, 1.125, 0.5, _tint(_stone.lightened(0.16)))


func _finish_ground() -> void:
	_ground.blend_rect(_shade, GROUND, Vector2i.ZERO)
	_shade = null
	_ground.generate_mipmaps()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(_ground)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	var node := MeshInstance3D.new()
	node.mesh=_terrain.mesh(mat)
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
			if _terrain.margin_at(x,z)<-0.5:
				continue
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
	_box(0,-0.73,z,76,0.2,11.2,Color("47869b"))
	for i in 210:
		_box(_rand(-35,35),-0.62,z+_rand(-5.3,5.3),_rand(0.45,2.3),0.03,0.17,_tint(Color("9fc2c5"),0.3))
	for x in _terrain.BRIDGES:
		for j in 22:
			_box(x,-0.06,z-5.25+j*0.5,6.2,0.23,0.47,_tint(Color("995737"),0.17))
		for side in [-1,1]:
			_box(x+side*2.9,0.07,z,0.36,0.18,11.2,BEAM)
			for end in [-1,1]:
				var px:float=x+side*3.3
				_box(px,0.37,z+end*5.4,0.56,2.84,0.56,RED)
				_box(px,1.8,z+end*5.4,0.66,0.27,0.66,GOLD)
			_banner(x+side*3.46,0,z+5.4,6.2,1.21)
func _fort() -> void:
	# 门洞过梁只挡相机，角色忽略高空障碍；两侧墩台内沿恰好位于 ±5。
	obstacles.append(AABB(Vector3(-5, 8, -64.6), Vector3(10, 2, 5.6)))
	for side in [-1, 1]:
		var x: float = side * 32.5
		_box(x, 4.75, -62, 55, 9.5, 5, _stone.darkened(0.24))
		_block(x, -62, 55, 9.5, 5.5)
		_shadow(x, -62, 55, 5.5, 5)
		for row in 10:
			for col in 22:
				var bx: float = side * (6.25 + 2.5 * col + (row % 2) * 1.1)
				var color := _tint(_stone.darkened(0.19 - row * 0.018))
				_box(bx, 0.47 + row * 0.94, -59.48, 2.455, 0.89, _rand(0.2, 0.44), color)
		_box(x, 0.5, -62, 55, 1.0, 5.7, _stone.darkened(0.25))
		_box(x, 8.85, -62, 55, 0.35, 5.65, _stone.lightened(0.1))
		_box(x, 9.35, -62, 55, 0.40, 5.75, _stone.darkened(0.22))
		for j in range(10, 59, 2):
			_box(side * j, 10.1, -59.86, 1.24, 1.28, 1, _tint(_stone))
			_box(side * j, 10.8, -59.86, 1.36, 0.24, 1.15, SNOW if _stage == 1 else _stone.lightened(0.1))
		for j in [6.7, 19.0, 34.0, 49.0]:
			var bx: float = side * j
			_block(bx, -59.3, 2.9, 9.6, 1.7)
			_box(bx, 4.8, -59.3, 2.88, 9.6, 1.65, _stone.darkened(0.22))
			for row in 6:
				_box(bx, row * 1.58 + 0.78, -58.5, 2.74, 1.52, 0.32, _tint(_stone))
			_box(bx, 9.55, -59, 3.15, 0.4, 2.5, _stone.lightened(0.08))
		_brazier(side * 7.0, 0, -58.1, 1.12, true)
		_block(side * 7.0, -58.1, 1.6, 2.2, 1.6)
		_shadow(side * 7.0, -58.1, 1.6, 1.6, 1.7)
		for j in [14, 24, 41]:
			_banner(side * j, 9.6, -60, 6.4, 1.65)
			_brazier(side * (j + 2), 9.6, -60, 0.78, j == 24)
		_banner(side * 10.7, 0, -58.7, 11.25, 2.6)
		_block(side * 10.7, -58.7, 0.4, 11.25, 0.4)
		_tower(side * 32, 9.5, -62, 10.0, 7.0, 2 if _stage == 0 else 1)
		# 城后民居，留出中央街道和返身观察时的纵深。
		for j in 3:
			var z := -70.5 - j * 8.4
			_block(side * 15, z, 11, 7, 6.4)
			_box(side * 15, 1.25, z, 11, 2.5, 6.4, _stone)
			_tower(side * 15, 2.5, z, 11, 6.4, 1)
	_box(0, 8.92, -62, 10, 1.84, 5.2, _stone)
	_box(0, 8.34, -59.26, 10.6, 0.68, 0.55, BEAM)
	_box(0, 8.74, -59.24, 11.5, 0.13, 0.65, GOLD)
	_box(0, 9.55, -62, 18, 0.67, 7.8, _stone.darkened(0.25))
	_box(0, 9.11, -58.05, 4.2, 1.42, 0.28, GOLD)
	_box(0, 9.11, -57.88, 3.96, 1.18, 0.12, BEAM)
	# 金匾“关”字，两侧云纹。
	_box(0, 9.35, -57.8, 0.83, 0.11, 0.1, GOLD)
	_box(0, 9.12, -57.8, 0.13, 0.4, 0.1, GOLD)
	_box(0, 9.04, -57.8, 1.05, 0.11, 0.1, GOLD)
	for side in [-1, 1]:
		_box(side * 0.22, 9.49, -57.8, 0.16, 0.16, 0.1, GOLD)
		for j in 3:
			_box(side * (0.12 + j * 0.14), 8.9 - j * 0.108, -57.8, 0.21, 0.13, 0.1, GOLD)
		_box(side * 1.29, 9.12, -57.8, 1.06, 0.09, 0.1, GOLD)
		_box(side * 1.55, 9.24, -57.8, 0.09, 0.24, 0.1, GOLD)
		_box(side * 1.38, 9.36, -57.8, 0.42, 0.09, 0.1, GOLD)
	_tower(0, 9.87, -62, 15.6, 7.8, 2 if _stage != 2 else 1)
	# 两扇包铁木门、门钉和衔环，整组实例随破门一次隐藏。
	if _stage == 0:
		obstacles.append(DOOR)
		_box(0, 4, -62.16, 10, 8, 0.84, BEAM, Batch.GATE)
		for j in 16:
			var x := -4.686 + j * 0.625
			_box(x, 4, -61.75, 0.59, 7.96, 0.18, _tint(Color("9f3824")), Batch.GATE)
			for y in [0.5, 2.3, 5.7, 7.5]:
				_box(x, y, -61.50, 0.17, 0.17, 0.18, GOLD, Batch.GATE)
		for side in [-1, 1]:
			_box(side * 0.14, 4, -61.6, 0.24, 8, 0.24, BEAM, Batch.GATE)
			for y in [0.5, 2.3, 5.7, 7.5]:
				_box(side * 2.52, y, -61.63, 4.91, 0.35, 0.2, BEAM, Batch.GATE)
			var x: float = side * 1.38
			_box(x, 4.28, -61.59, 1.2, 1.18, 0.18, BEAM, Batch.GATE)
			_box(x, 4.28, -61.5, 0.85, 0.84, 0.20, GOLD, Batch.GATE)
			_box(x, 3.51, -61.46, 0.7, 0.14, 0.14, GOLD, Batch.GATE)
			for k in [-1, 1]:
				_box(x + k * 0.29, 3.79, -61.46, 0.14, 0.62, 0.14, GOLD, Batch.GATE)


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
	# 雾中错叠的台地。远峰不需要逐层堆实体，用高低错落的方柱构成山脊。
	var rock:Color=[Color("665567"),Color("445273"),Color("496262"),Color("5d4057")][_stage]
	for i in 110:
		var a := TAU * i / 110
		var x := sin(a) * 108
		var z := -24 - cos(a) * 108
		var h := (24 + 10 * sin(8 * a) + 5 * cos(17 * a)) * _rand(0.85, 1.15)
		# 主视线方向山谷压低，日轮落在雉堞与檐角之间。
		if z < -74:
			h *= lerpf(0.44, 1.0, smoothstep(45, 81, absf(x)))
		var c := _tint(rock, 0.24)
		_box(x, h * 0.5 - 5, z, 14, h + 10, 16, c)
		_box(x, h, z, 9, 5, 10, SNOW if _stage == 1 else c)
		if i % 2 == 0:
			_box(x * 0.79, h * 0.24 - 5, -24 + (z + 24) * 0.79, 15, h * 0.48 + 10, 18, _tint(rock))
	for side in [-1, 1]:
		_box(side * 65, -1.55, -25, 40, 3, 140, _soil)
		for i in 18:
			var z := 23 - i * 6.0
			var h := _rand(4, 15)
			_box(side * 65, h * 0.5, z, 16, h, 8, _tint(rock))
			_box(side * 65, h, z, 16.1, 0.75, 8.1, SNOW if _stage == 1 else _soil)
			_tree(side * _rand(47, 55), z, _rand(0.8, 1.7))
		for i in 5:
			var z := 13.0 - i * 15
			var x: float = side * 41
			_tent(x, z, 1.0 if _stage != 2 else 1.23)
			_banner(side * 37, 0, z - 4.5, 7.5, 2.4)
			_block(side * 37, z - 4.5, 0.5, 7.5, 0.5)
			_brazier(side * 37, 0, z + 4.5, 1, i % 2 == 0)
			_block(side * 37, z + 4.5, 1.6, 2, 1.6)
			_shadow(side * 37, z + 4.5, 1.4, 1.4, 1.7)
			_tree(side * 42, z - 7, _rand(0.72, 1.2))
			_block(side * 42, z - 7, 1.1, 6, 1.1)
		_palisade(side * 45.2, -23, 88, true)
		_palisade(side * 27, 20, 37, false)
		_block(side * 45.2, -23, 0.9, 3.3, 88)
		_block(side * 27, 20, 37, 3.3, 0.9)
		_tower(side * 34, 5, 23, 9, 7, 1)
		_box(side * 34, 2.5, 23, 9, 5, 7, WOOD)
		for j in [13, 23]:
			_banner(side * j, 0, 19, 8.5, 2)
			_brazier(side * (j + 2), 0, 19, 1, false)
	# 出生点背后与关城内街尽头封景，中央留空，避免相机穿模。
	_box(0, -1.55, -107, 125, 3, 24, _soil)
	_box(0, -1.55, 49, 125, 3, 36, _soil)
	_box(0, 2.45, -88, 48, 5, 4, _stone)
	_tower(0, 4.9, -88, 14, 6, 1)
	_box(0, 3.2, 39, 42, 6.4, 8, _stone)
	_tower(0, 6.4, 39, 17, 9, 1)
	match _stage:
		0:
			# 双阙与烽燧。
			for side in [-1, 1]:
				_box(side * 48, 7.5, -69, 11, 15, 11, _stone)
				_tower(side * 48, 15, -69, 12, 9, 2)
				_brazier(side * 41, 10, -62, 1.8, true)
		1:
			# 雪岭上的孤塔。
			_box(-22, 6, -89, 17, 12, 17, rock)
			_box(-22, 12, -89, 18, 1.2, 18, SNOW)
			_tower(-22, 12.4, -89, 14, 12, 4)
			for i in 9:
				var x := _rand(22, 27)
				_tree(x, -67 - i * 2, _rand(1.5, 2.2))
				_block(x, -67 - i * 2, 1.8, 9, 1.8)
		2:
			_box(0,1.4,-83,78,0.15,8,Color("639a9c"))
			_box(-7,1.68,-81,4.3,0.63,7,WOOD)
			_box(-7,5.6,-82,0.18,8,0.18,BEAM)
			for i in 6:
				_box(-7,3.9+i*0.85,-82.2,4.6-i*0.36,0.83,0.2,Color("ffdc96"))
		3:
			for side in [-1,1]:
				for j in 3:
					var x:float=side*(12+j*9)
					_tower(x,0,-84,6.4,5.4,1)
					_brazier(x,4,-83,1.8,true)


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
	# 排兵区只放脚踝高的细节。沿车辙留白，外围草丛成簇分布。
	for i in 540:
		var x := _rand(-39, 39)
		var z := _rand(-56, 18)
		var batch := Batch.SOLID if i < 150 else Batch.DETAIL
		var y:float=_terrain.height(Vector3(x,0,z))
		if _terrain.trail_at(x,z)>0.5:
			var h := _rand(0.14, 0.41)
			var c := _tint(_grass, 0.24)
			_paint(x, z, 0.95, 0.48, _soil.darkened(0.2))
			for j in 4:
				var blade := _rand(0.42, 1.15) * h
				_box(x+j*0.19-0.3,y+blade*0.5-0.05,z+_rand(-0.16,0.16),0.14,blade+0.1,0.13,_tint(c),batch)
		else:
			_box(x,y+0.033,z,_rand(0.11,0.32),0.075,_rand(0.12,0.28),_tint(_stone),batch)
	var fleck:Color=[GOLD,SNOW,Color("ff741c"),Color("ffad4f")][_stage]
	for i in (1000 if _stage == 1 else 490):
		var size := _rand(0.042, 0.105)
		_box(_rand(-50, 50), _rand(0, 15), _rand(-80, 18), size, size * 0.6, size,
				fleck, Batch.WIND, Vector4(3, _rand(1.0, 3.5), _rand(0, TAU), 0))
