extends Node3D

# 面朝 -Z；颜色直接烘进顶点，每个活动部件只有一个表面。根节点完全交给战场控制。
const INK := 0x161526
const HAIR := 0x261c28
const LOCK := 0x402935
const GOLD := 0xffbc38
const LIGHT := 0xffed90
const BRONZE := 0xa84e21
const JADE := 0x30f0bc
const STEEL := 0x89aac0
const EDGE := 0xedffff
const RED := 0xd92532
const WINE := 0x791933
const IVORY := 0xfff3ce
const COAT := [0x2464bd, 0x098657, 0x35374a, 0xcd263d]
const SHADE := [0x142e72, 0x093c37, 0x19192b, 0x670e2c]
const TRIM := [0x46d7fa, 0x42dc87, 0xff7832, 0xff5336]
const SKIN := [0xffbc79, 0xc95633, 0xc77849, 0xe18955]
const ARMOR := [0xfff1cb, 0x225e4d, 0x32354a, 0xffb833]
const SIDES := [-1, 1]

class Bake:
	# 各面的局部切线与副切线；顺时针索引，硬边法线。
	const NORMAL := [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]
	const U := [Vector3.FORWARD, Vector3.BACK, Vector3.RIGHT, Vector3.RIGHT, Vector3.RIGHT, Vector3.LEFT]
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	static var paint: StandardMaterial3D

	func b(rgb: int, x: float, y: float, z: float, w: float, h: float, d: float, roll := 0.0) -> void:
		var rot := Basis(Vector3.BACK, roll)
		var center := Vector3(x, y, z)
		var half := Vector3(w, h, d) * 0.5
		var color := Color.hex((rgb << 8) | 255)
		for i in 6:
			var n: Vector3 = NORMAL[i]
			var u: Vector3 = U[i]
			var v := n.cross(u)
			var start := vertices.size()
			for p: Vector3 in [n-u-v, n-u+v, n+u+v, n+u-v]:
				vertices.append(center + rot * (half * p))
				normals.append(rot * n)
				colors.append(color)
			indices.append_array(PackedInt32Array([start, start+1, start+2, start, start+2, start+3]))

	func mesh() -> ArrayMesh:
		if paint == null:
			paint = StandardMaterial3D.new()
			paint.vertex_color_use_as_albedo = true
			paint.vertex_color_is_srgb = true
			paint.roughness = 0.82
			paint.cull_mode = BaseMaterial3D.CULL_BACK
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		var out := ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(0, paint)
		return out

var _kind: int
var _body: MeshInstance3D
var _head: MeshInstance3D
var _hair: MeshInstance3D
var _cape: MeshInstance3D
var _hem: MeshInstance3D
var _arms: Array[MeshInstance3D] = []
var _cuffs: Array[MeshInstance3D] = []
var _legs: Array[MeshInstance3D] = []
var _boots: Array[MeshInstance3D] = []
var _weapons: Array[MeshInstance3D] = []
static var _parts := {}
static var _troops := {}

func _part(parent: Node3D, label: String, maker: Callable, side := 0) -> MeshInstance3D:
	var key := str(_kind) + label
	if not _parts.has(key):
		var a := Bake.new()
		maker.call(a, side)
		_parts[key] = a.mesh()
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = _parts[key]
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

func build(kind: int) -> void:
	if is_instance_valid(_body):
		_body.free()
		_arms.clear()
		_cuffs.clear()
		_legs.clear()
		_boots.clear()
		_weapons.clear()
	_kind = kind
	_body = _part(self, "Torso", _torso)
	_head = _part(_body, "Head", _face)
	_head.position.y = 0.85
	_hair = _part(_head, "Silks", _silks)
	_cape = _part(_body, "Mantle", _mantle)
	_cape.position = Vector3(0, 0.77, 0.29)
	_hem = _part(_cape, "Hem", _mantle, 1)
	_hem.position.y = -0.57
	for s: int in SIDES:
		_legs.append(_part(_body, "Thigh" + str(s), _thigh, s))
		_boots.append(_part(_body, "Boot" + str(s), _boot, s))
		_arms.append(_part(_body, "Arm" + str(s), _upper, s))
		_cuffs.append(_part(_body, "Glove" + str(s), _glove, s))
		if kind == 0 or s == 1:
			_weapons.append(_part(_body, "Blade" + str(s), _blade, s))
	pose(0, 0, "idle", 0, 1)

func _torso(a: Bake, _side: int) -> void:
	var k := _kind
	a.b(SHADE[k], 0, 0.38, 0, 0.68, 0.81, 0.45)
	a.b(COAT[k], 0, 0.62, 0, 0.83, 0.36, 0.52)
	a.b(SKIN[k], 0, 0.83, 0, 0.39, 0.16, 0.34)
	a.b(GOLD, 0, 0.78, 0, 0.69, 0.09, 0.6)
	a.b(IVORY if k == 0 else RED, 0, 0.83, 0, 0.63, 0.09, 0.55)
	# 札甲、交领和挂在腰封两侧的护裙。
	for row in 4:
		var w := 0.65 + row * 0.045
		var y := 0.225 + row * 0.115
		a.b(ARMOR[k], 0, y, -0.015, w, 0.105, 0.51 + row * 0.017)
		a.b(BRONZE if k == 3 else SHADE[k], 0, y - 0.048, -0.02, w, 0.025, 0.52 + row * 0.017)
		for s: int in SIDES:
			a.b(GOLD if k != 3 else LIGHT, s * (w / 2 - 0.066), y + 0.009, -0.28 - row * 0.009, 0.043, 0.039, 0.032)
	for s: int in SIDES:
		a.b(SHADE[k], 0.134*s, 0.636, -0.313, 0.15, 0.45, 0.06, -s*0.79)
		a.b(GOLD, 0.14*s, 0.61, -0.35, 0.042, 0.43, 0.03, -s*0.79)
		a.b(COAT[k], s*0.36, -0.07, 0, 0.19, 0.45, 0.54, s*0.24)
		for row in 3:
			a.b(ARMOR[k], s*(0.343 + row*0.03), 0.02-row*0.124, -0.012, 0.23, 0.094, 0.57)
		a.b(GOLD, s*0.409, -0.277, 0, 0.23, 0.039, 0.59)
	a.b(SHADE[k], 0, -0.125, -0.285, 0.38, 0.48, 0.084)
	a.b(COAT[k], 0, -0.13, -0.33, 0.3, 0.45, 0.036)
	a.b(GOLD, 0, -0.318, -0.35, 0.3, 0.035, 0.03)
	a.b(TRIM[k], 0, -0.187, -0.36, 0.115, 0.115, 0.027, PI/4)
	a.b(HAIR, 0, 0.1, 0, 0.83, 0.153, 0.642)
	a.b(COAT[3] if k != 3 else INK, 0, 0.111, 0, 0.846, 0.073, 0.653)
	for y: float in [0.1, 0.485]:
		a.b(BRONZE, 0, y, -0.368, 0.204, 0.204, 0.068, PI/4)
		a.b(GOLD, 0, y+0.012, -0.401, 0.174, 0.174, 0.031, PI/4)
		a.b(JADE if k < 2 else RED, 0, y+0.013, -0.427, 0.085, 0.085, 0.04, PI/4)

func _thigh(a: Bake, _side: int) -> void:
	a.b(SHADE[_kind], 0, -0.187, 0, 0.326, 0.42, 0.352)
	a.b(COAT[_kind], 0, -0.27, 0, 0.342, 0.104, 0.365)

func _boot(a: Bake, s: int) -> void:
	a.b(HAIR, 0, -0.158, 0, 0.27, 0.362, 0.29)
	a.b(INK, 0, -0.292, -0.077, 0.31, 0.184, 0.45)
	a.b(BRONZE, 0, -0.363, -0.077, 0.32, 0.048, 0.47)
	a.b(GOLD, 0, -0.233, -0.239, 0.316, 0.045, 0.139)
	a.b(ARMOR[_kind], 0, -0.071, -0.046, 0.314, 0.225, 0.3)
	a.b(GOLD, 0, -0.012, -0.058, 0.327, 0.041, 0.31)
	a.b(TRIM[_kind], 0.159*s, -0.088, -0.013, 0.02, 0.102, 0.088)

func _upper(a: Bake, s: int) -> void:
	var k := _kind
	a.b(COAT[k] if k != 2 else SKIN[k], 0, -0.177, 0, 0.284, 0.443, 0.32)
	a.b(SHADE[k], 0, -0.302, 0, 0.31, 0.091, 0.35)
	a.b(GOLD, 0, -0.319, 0, 0.32, 0.037, 0.36)
	for j in 3:
		var y := 0.111-j*0.11
		var x := s*(0.013+j*0.044)
		a.b(ARMOR[k], x, y, 0, 0.355, 0.117, 0.461+j*0.024)
		a.b(BRONZE if k == 3 else GOLD, x, y-0.048, 0, 0.371, 0.037, 0.48+j*0.024)
		a.b(LIGHT, x+0.088*s, y+0.007, -0.242-j*0.012, 0.042, 0.04, 0.03)
	a.b(GOLD, 0.258*s, 0.033, 0, 0.117, 0.186, 0.204)
	a.b(TRIM[k] if k != 3 else RED, 0.326*s, 0.036, 0, 0.038, 0.104, 0.112)
	if k >= 2:
		for i in 3:
			a.b(IVORY if k == 2 else LIGHT, 0.2*s, 0.164, (i-1)*0.151, 0.101, 0.225 if i == 1 else 0.154, 0.109, -s*0.54)

func _glove(a: Bake, s: int) -> void:
	a.b(HAIR, 0, -0.175, 0, 0.236, 0.352, 0.242)
	a.b(ARMOR[_kind], 0, -0.152, 0, 0.279, 0.218, 0.267)
	for y: float in [-0.066, -0.256]:
		a.b(GOLD, 0, y, 0, 0.295, 0.045, 0.293)
	a.b(COAT[_kind], 0.135*s, -0.155, 0, 0.04, 0.108, 0.159)
	a.b(SKIN[_kind] if _kind < 3 else INK, 0, -0.382, 0, 0.232, 0.214, 0.24)
	a.b(HAIR, 0, -0.357, 0.045, 0.245, 0.115, 0.17)

func _face(a: Bake, _side: int) -> void:
	var k := _kind
	a.b(SKIN[k], 0, 0.274, -0.027, 0.645, 0.555, 0.561)
	a.b(HAIR, 0, 0.425, 0.084, 0.704, 0.39, 0.512)
	a.b(INK, 0, 0.231, 0.221, 0.581, 0.326, 0.243)
	a.b(LOCK, 0, 0.588, 0, 0.559, 0.132, 0.555)
	a.b(SKIN[k], 0, 0.183, -0.319, 0.085, 0.113, 0.077)
	a.b(WINE, 0, 0.084, -0.316, 0.162, 0.043, 0.036)
	for s: int in SIDES:
		a.b(SKIN[k], s*0.339, 0.214, 0, 0.084, 0.168, 0.151)
		a.b(HAIR, s*0.306, 0.342, -0.159, 0.095, 0.269, 0.267)
		a.b(HAIR, s*0.311, 0.198, -0.201, 0.062, 0.147, 0.119)
		a.b(LOCK, s*0.202, 0.34, 0.341, 0.065, 0.293, 0.032)
		# 眉眼故意夸张，保持缩小时的脸部识别度。
		var eye := 0.134 if k == 2 else 0.09
		a.b(IVORY, s*0.157, 0.25, -0.318, 0.171, eye, 0.032)
		a.b(INK, s*0.133, 0.25, -0.339, 0.083, eye+0.012, 0.026)
		a.b(EDGE if k != 3 else RED, s*0.119, 0.274, -0.355, 0.031, 0.029, 0.013)
		a.b(INK, s*0.153, 0.333, -0.348, 0.244, 0.064 if k != 2 else 0.094, 0.055, s*0.31)
		if k != 3:
			a.b(HAIR, s*0.101, 0.124, -0.352, 0.151, 0.044 if k == 0 else 0.076, 0.064, -s*0.22)
		if k in [1, 2]:
			a.b(INK, s*0.248, 0.059, -0.3, 0.143, 0.246, 0.133)
			a.b(HAIR, s*0.205, 0.071, -0.394, 0.188, 0.084, 0.066, s*0.35)
	match k:
		0: # 双剑：束发金冠、垂耳、短须。
			a.b(HAIR, 0, -0.01, -0.305, 0.177, 0.092, 0.096)
			a.b(INK, 0, 0.522, 0, 0.709, 0.175, 0.67)
			a.b(COAT[k], 0, 0.489, 0, 0.731, 0.114, 0.697)
			a.b(GOLD, 0, 0.451, 0, 0.745, 0.033, 0.715)
			a.b(HAIR, 0, 0.692, 0.068, 0.24, 0.186, 0.232)
			a.b(GOLD, 0, 0.671, 0.06, 0.314, 0.123, 0.335)
			for s: int in SIDES:
				a.b(GOLD, s*0.106, 0.644, -0.177, 0.054, 0.252, 0.339, -s*0.27)
				a.b(LIGHT, s*0.193, 0.526, -0.36, 0.197, 0.056, 0.06, s*0.37)
				a.b(GOLD, s*0.357, 0.148, -0.013, 0.051, 0.09, 0.081)
			a.b(LIGHT, 0, 0.731, 0.055, 0.49, 0.047, 0.063)
		1: # 长髯：裹巾向后叠起，后结两侧有金环。
			a.b(COAT[k], 0, 0.591, 0.036, 0.709, 0.257, 0.669)
			a.b(SHADE[k], 0, 0.505, 0, 0.755, 0.16, 0.736)
			a.b(COAT[k], 0, 0.543, 0, 0.77, 0.124, 0.752, 0.079)
			a.b(GOLD, 0, 0.454, 0, 0.765, 0.033, 0.749)
			a.b(COAT[k], 0, 0.709, 0.165, 0.576, 0.117, 0.444)
			a.b(TRIM[k], 0, 0.67, -0.29, 0.564, 0.039, 0.033, 0.08)
			for s: int in SIDES:
				a.b(GOLD, s*0.369, 0.518, 0.146, 0.066, 0.168, 0.087)
				a.b(SHADE[k], s*0.239, 0.341, 0.35, 0.148, 0.392, 0.104, s*0.29)
		2: # 虬髯：鬓角炸开，虎纹额带。
			a.b(HAIR, 0, 0.547, 0, 0.751, 0.153, 0.694)
			a.b(RED, 0, 0.473, 0, 0.758, 0.112, 0.718)
			a.b(INK, 0, 0.731, 0.106, 0.319, 0.197, 0.29)
			a.b(GOLD, 0, 0.67, 0.106, 0.342, 0.073, 0.314)
			for s: int in SIDES:
				for j in 3:
					a.b(HAIR if j % 2 else INK, s*(0.355-j*0.041), 0.438+j*0.079, 0.131, 0.136, 0.256, 0.455, -s*0.67)
					a.b(HAIR, s*(0.323-j*0.032), 0.078-j*0.066, -0.237, 0.142, 0.115, 0.172, s*0.41)
				a.b(GOLD, s*0.195, 0.475, -0.373, 0.045, 0.108, 0.041, s*0.43)
		3: # 敌将：金兜鍪、鬼面、朝天双角。
			a.b(BRONZE, 0, 0.543, 0, 0.789, 0.211, 0.759)
			a.b(GOLD, 0, 0.648, 0.04, 0.664, 0.136, 0.621)
			a.b(INK, 0, 0.491, 0, 0.81, 0.085, 0.796)
			a.b(GOLD, 0, 0.434, -0.107, 0.858, 0.066, 0.69)
			a.b(INK, 0, 0.085, -0.279, 0.538, 0.215, 0.192)
			a.b(RED, 0, 0.084, -0.369, 0.303, 0.045, 0.046)
			for s: int in SIDES:
				a.b(LIGHT, s*0.131, 0.056, -0.4, 0.056, 0.141, 0.045, s*0.24)
				for i in 3:
					a.b(GOLD, s*(0.351+i*0.026), 0.348-i*0.139, 0.064, 0.132, 0.109, 0.591)
				a.b(GOLD, s*0.321, 0.586, -0.403, 0.136, 0.421, 0.135, -s*0.86)
				a.b(LIGHT, s*0.481, 0.782, -0.404, 0.087, 0.244, 0.101, -s*0.329)
	a.b(GOLD, 0, 0.516, -0.407, 0.169, 0.169, 0.081, PI/4)
	a.b(JADE if k < 2 else RED, 0, 0.52, -0.456, 0.089, 0.089, 0.031, PI/4)
	a.b(GOLD, 0, 0.518, 0.373, 0.18, 0.18, 0.089, PI/4)
	a.b(TRIM[k], 0, 0.523, 0.424, 0.102, 0.102, 0.039, PI/4)

func _silks(a: Bake, _side: int) -> void:
	match _kind:
		0: # 冠后双绶
			for s: int in SIDES:
				a.b(COAT[0], s*0.113, -0.164, 0, 0.098, 0.399, 0.055, s*0.5)
				a.b(LIGHT, s*0.206, -0.339, 0, 0.105, 0.056, 0.063, s*0.5)
		1, 2:
			var long := _kind == 1
			a.b(INK, 0, -0.024, 0, 0.495, 0.173, 0.156)
			for i in range(-3, 4):
				var length := (0.802 - absf(i)*0.159) if long else (0.221 + (i & 1)*0.065)
				a.b(HAIR if i % 2 else INK, i*0.074, -length/2, -0.068, 0.083, length, 0.136, i*0.063)
				a.b(LOCK, i*0.073, -length*0.4, -0.139, 0.022, length*0.47, 0.019, i*0.063)
			if long:
				a.b(GOLD, 0, -0.601, -0.063, 0.176, 0.055, 0.157)
		3:
			for s: int in SIDES:
				for j in 13:
					var p := j / 12.0
					var y := 1.64*p - 1.87*p*p
					var x := s*(0.127 + p*0.444)
					a.b(WINE, x, y, p*1.382, 0.122, 0.192, 0.166)
					a.b(RED if j % 3 else 0xff5346, x, y+0.062, p*1.382, 0.135, 0.156, 0.159)

# 逐行合并像素绣纹；每件披风各有一种背章：飞翼、盘龙、虎面、烈日。
const CRESTS := [
	["#.....#.....#", "##...#+#...##", ".###..#..###.", "#..##.+.##..#", ".##.#####.##.", "...###+###...", ".##..#+#..##.", "...##.#.##...", ".....#+#.....", "......#......"],
	["...#...#..#..", "....#######..", "...###.+##...", "..##..###.##.", ".##........#.", ".##.####..##.", "..###..####..", "....####..##.", "..##....###..", ".....###....."],
	["##....#....##", ".###..#..###.", ".#..#####..#.", ".##...#...##.", "..##+.#.+##..", ".#..##.##..#.", "..##..#..##..", "...#.#.#.#...", "...#..#..#...", "....#...#...."],
	["......#......", "..#...#...#..", "...#.###.#...", "....##+##....", ".#.##+++##.#.", "....##+##....", "...#.###.#...", "..#...#...#..", ".....#.#.....", "......#......"]
]

func _mantle(a: Bake, lower: int) -> void:
	var k := _kind
	var base: int = [IVORY, COAT[1], 0x292636, 0xb01432][k]
	var fold: int = [0xe4ba73, 0x066043, INK, WINE][k]
	var ink: int = [COAT[0], LIGHT, 0xff9237, GOLD][k]
	var w := 1.096 + 0.12*lower
	a.b(base, 0, -0.285, 0, w, 0.58, 0.092)
	for s: int in SIDES:
		a.b(fold, s*(w/2-0.065), -0.29, 0.03, 0.152, 0.58, 0.094)
		a.b(GOLD, s*(w/2-0.051), -0.286, 0.085, 0.035, 0.577, 0.039)
		a.b(SHADE[k], s*(w/2+0.035), -0.313, 0.016, 0.074, 0.549, 0.107)
		if lower:
			for j in 3:
				var h := 0.094+j*0.06
				a.b(base, s*(0.462-j*0.183), -0.54-h/2, 0, 0.194, h, 0.09)
				a.b(ink, s*(0.462-j*0.183), -0.54-h, 0, 0.199, 0.07, 0.107)
				a.b(GOLD, s*(0.462-j*0.183), -0.485-h, 0.051, 0.198, 0.032, 0.033)
		else:
			a.b(SHADE[k], s*0.26, -0.063, 0.058, 0.573, 0.141, 0.133, s*0.14)
			a.b(GOLD, s*0.26, -0.133, 0.123, 0.569, 0.039, 0.043, s*0.14)
			a.b(GOLD, s*0.459, -0.079, 0.141, 0.134, 0.134, 0.055, PI/4)
			a.b(TRIM[k], s*0.459, -0.08, 0.181, 0.073, 0.073, 0.047, PI/4)
	for row in range(5*lower, 5*lower+5):
		var line: String = CRESTS[k][row]
		var col := 0
		while col < line.length():
			var end := col+1
			while end < line.length() and line[end] == line[col]:
				end += 1
			if line[col] != ".":
				var y := -0.57 + 0.071*(4.5-row) + lower*0.57
				a.b(ink if line[col] == "#" else TRIM[k], (col+end-13)*0.035, y, 0.059, (end-col)*0.07, 0.071, 0.032)
			col = end

# 兵器沿局部 Y 轴生长，原点为握点（长兵器取两拳之间）。刃口按像素层阶梯收锋。
func _blade(a: Bake, s: int) -> void:
	var k := _kind
	if k == 0:
		a.b(SHADE[0], 0, 0, 0, 0.083, 0.59, 0.084)
		a.b(GOLD, 0, -0.278, 0, 0.138, 0.113, 0.135)
		a.b(RED, 0, -0.378, 0, 0.074, 0.113, 0.066)
		for i: int in SIDES:
			a.b(GOLD, i*0.118, 0.225, 0, 0.262, 0.082, 0.118, i*0.32)
			a.b(LIGHT, i*0.219, 0.292, 0, 0.06, 0.106, 0.101)
		var length := 1.274 if s == -1 else 1.104
		a.b(EDGE, 0, 0.261+length/2, 0, 0.166, length, 0.066)
		a.b(STEEL, 0.019, 0.261+length/2, 0, 0.086, length, 0.077)
		a.b(0x42cdf2, 0, 0.61, 0, 0.028, 0.642, 0.087)
		a.b(GOLD, 0, 0.253, 0, 0.176, 0.176, 0.148, PI/4)
		a.b(JADE, 0, 0.26, 0, 0.09, 0.09, 0.158, PI/4)
		for i in 3:
			a.b(EDGE, 0, length+0.29+i*0.066, 0, 0.131-i*0.043, 0.072, 0.056)
		return
	a.b(INK, 0, 0, 0, 0.101, 2.838, 0.101)
	a.b(COAT[k], 0, 0.019, 0, 0.113, 1.694, 0.113)
	for y: float in [-1.385, -1.256, -0.834, -0.206, 0.216, 0.811, 1.073, 1.238]:
		a.b(GOLD, 0, y, 0, 0.142, 0.057, 0.141)
	a.b(STEEL, 0, -1.498, 0, 0.077, 0.212, 0.078)
	a.b(RED, -0.118, 1.196, 0, 0.119, 0.341, 0.126, -0.57)
	a.b(WINE, -0.272, 1.028, 0, 0.108, 0.214, 0.097, -0.961)
	a.b(GOLD, 0, 1.39, 0, 0.218, 0.284, 0.175)
	match k:
		1:
			# 青龙偃月：金龙吞口，青脊与雪刃。
			for j in 10:
				var x: float = [0,0,0,0,0.02,0.04,0.09,0.16,0.19,0.26][j]
				var w: float = [0.23,0.26,0.336,0.39,0.419,0.42,0.409,0.336,0.239,0.124][j]
				var y := 1.522 + j*0.104
				a.b(EDGE, x, y, 0, w, 0.104, 0.091)
				a.b(0x268888, x+0.036, y, 0, w-0.078, 0.104, 0.101)
				a.b(JADE, x+w/2-0.03, y, 0, 0.044, 0.104, 0.107)
			a.b(GOLD, -0.066, 1.552, 0, 0.407, 0.124, 0.183, 0.234)
			a.b(LIGHT, 0.152, 1.727, 0, 0.072, 0.41, 0.154, -0.317)
			a.b(GOLD, 0.053, 1.641, 0, 0.184, 0.18, 0.193)
			a.b(RED, 0.021, 1.669, 0, 0.082, 0.056, 0.214)
		2:
			# 蛇矛：双股银锋。
			for i: int in SIDES:
				a.b(BRONZE, 0.118*i, 1.409, 0, 0.213, 0.091, 0.135, 0.497*i)
				for j in 12:
					var x := sin(j*0.882)*0.071 + i*(0.093-0.006*j)
					var y := 1.538+j*0.091
					a.b(EDGE, x, y, 0, 0.138-j*0.005, 0.091, 0.075)
					a.b(STEEL, x-0.018*i, y, 0, 0.077-j*0.004, 0.091, 0.085)
			a.b(RED, 0, 1.455, 0, 0.123, 0.124, 0.191, PI/4)
		3:
			a.b(GOLD, 0, 1.875, 0, 0.182, 0.894, 0.11)
			a.b(RED, 0, 1.914, 0, 0.079, 0.961, 0.123)
			a.b(LIGHT, 0, 2.393, 0, 0.112, 0.192, 0.099)
			for i: int in SIDES:
				a.b(GOLD, 0.175*i, 1.647, 0, 0.306, 0.081, 0.107)
				for j in 6:
					var w := 0.184 - absf(j-2.3)*0.037
					var x := i*(0.327+sin(j*0.859)*0.074)
					a.b(LIGHT, x, 1.463+0.12*j, 0, w, 0.122, 0.091)
					a.b(WINE, x-i*0.034, 1.463+0.12*j, 0, w-0.059, 0.122, 0.105)
			a.b(GOLD, 0, 1.646, 0, 0.248, 0.248, 0.161, PI/4)
			a.b(RED, 0, 1.646, 0, 0.141, 0.141, 0.187, PI/4)

# 每类每档只生成一次，包含坐骑在内均可直接作为 MultiMesh 的原型。
static func troop(kind: int, far: bool) -> Mesh:
	var id := kind + (5 if far else 0)
	if _troops.has(id):
		return _troops[id]
	var a := Bake.new()
	var ally := kind == 4
	var cloth := 0x167dc1 if ally else 0xba192e
	var accent := 0x38f7ee if ally else 0xff4531
	var iron := 0x183555 if ally else 0x2e2331
	var skin := 0xe79657
	var horse := kind == 3
	var y := 0.545 if horse else 0.0
	if far:
		if horse:
			a.b(0x713835, 0, 0.8, 0, 0.731, 0.692, 1.685)
			a.b(HAIR, 0, 0.28, -0.54, 0.597, 0.56, 0.312)
			a.b(HAIR, 0, 0.28, 0.551, 0.597, 0.56, 0.308)
			a.b(0x713835, 0, 1.295, -0.847, 0.438, 0.72, 0.631)
		else:
			a.b(iron, 0, 0.314, 0, 0.516, 0.628, 0.343)
			a.b(skin, 0, 1.472, -0.04, 0.481, 0.291, 0.429)
			if kind == 1:
				a.b(iron, 0.21, 0.874, -0.391, 0.651, 1.092, 0.142)
			else:
				a.b(HAIR if kind == 2 else STEEL, -0.459, 1.139, -0.301, 0.087, 1.592, 0.087, 0.147)
			a.b(accent, 0, 1.832, 0.048, 0.145, 0.204, 0.198)
		a.b(cloth, 0, y+0.972, 0, 0.826, 0.803, 0.433)
		a.b(iron, 0, y+1.668, 0, 0.567, 0.307 if not horse else 0.601, 0.539)
	else:
		if horse:
			_mount(a)
		for s: int in SIDES:
			var x := s*(0.402 if horse else 0.17)
			a.b(iron, x, y+0.392, s*0.089, 0.231, 0.562, 0.252)
			a.b(HAIR, x, y+0.117, s*0.089-0.045, 0.253, 0.234, 0.343)
			a.b(cloth, s*0.361, y+1.087, 0, 0.208, 0.398, 0.324)
			a.b(iron, s*0.368, y+1.239, 0, 0.258, 0.153, 0.387)
			a.b(accent, s*0.373, y+1.178, 0, 0.267, 0.046, 0.398)
			a.b(iron, s*0.381, y+0.895, -0.127, 0.202, 0.224, 0.332)
			a.b(skin, s*0.391, y+0.91, -0.309, 0.171, 0.164, 0.162)
			a.b(INK, s*0.236, y+1.515, 0.034, 0.058, 0.29, 0.372)
			a.b(INK, s*0.118, y+1.524, -0.244, 0.099, 0.057, 0.034, s*0.178)
		a.b(cloth, 0, y+0.886, 0, 0.573, 0.882, 0.409)
		a.b(iron, 0, y+1.099, 0, 0.492, 0.409, 0.455)
		a.b(accent, 0, y+1.304, 0, 0.518, 0.107, 0.481)
		a.b(iron, 0, y+0.768, 0, 0.593, 0.151, 0.439)
		a.b(GOLD, 0, y+0.778, -0.219, 0.13, 0.104, 0.039)
		a.b(cloth, 0, y+1.105, 0, 0.172, 0.173, 0.481, PI/4)
		a.b(skin, 0, y+1.502, -0.018, 0.457, 0.343, 0.437)
		a.b(INK, 0, y+1.533, 0.15, 0.478, 0.325, 0.184)
		a.b(iron, 0, y+1.687, 0, 0.51, 0.211, 0.493)
		a.b(cloth, 0, y+1.628, 0, 0.586, 0.071, 0.567)
		a.b(accent, 0, y+1.83, 0.057, 0.126, 0.169, 0.236)
		if kind == 1:
			a.b(INK, 0.286, 0.907, -0.496, 0.731, 1.118, 0.158)
			a.b(cloth, 0.286, 0.907, -0.577, 0.592, 0.979, 0.047)
			a.b(BRONZE, 0.286, 0.907, -0.615, 0.079, 1.086, 0.044)
			a.b(GOLD, 0.286, 0.937, -0.65, 0.265, 0.265, 0.076, PI/4)
			a.b(iron, 0.286, 0.937, -0.69, 0.145, 0.145, 0.046, PI/4)
		if kind == 2:
			# 弓臂用错层体素，箭筒从背后高出肩膀。
			for i in range(-3, 4):
				a.b(BRONZE, -0.398, 0.918+i*0.181, -0.413+i*i*0.029, 0.085, 0.201, 0.155)
			a.b(IVORY, -0.398, 0.918, -0.151, 0.021, 1.177, 0.021)
			a.b(HAIR, 0.246, 1.016, 0.302, 0.204, 0.747, 0.221, -0.227)
			a.b(IVORY, 0.361, 1.491, 0.302, 0.131, 0.298, 0.118, -0.227)
		elif horse or ally:
			a.b(HAIR, -0.419, y+1.041, -0.323, 0.071, 1.852, 0.072, 0.094)
			a.b(accent, -0.479, y+1.832, -0.323, 0.151, 0.173, 0.089)
			a.b(EDGE, -0.523, y+2.064, -0.323, 0.107, 0.321, 0.072, 0.094)
		else:
			a.b(HAIR, -0.395, 0.886, -0.329, 0.07, 0.521, 0.07)
			a.b(BRONZE, -0.409, 1.082, -0.329, 0.293, 0.068, 0.115)
			a.b(STEEL, -0.485, 1.441, -0.329, 0.128, 0.713, 0.065, 0.214)
			a.b(EDGE, -0.554, 1.407, -0.329, 0.049, 0.701, 0.071, 0.214)
	_troops[id] = a.mesh()
	return _troops[id]

static func _mount(a: Bake) -> void:
	const HIDE := 0x8a4431
	a.b(HIDE, 0, 0.833, 0, 0.69, 0.619, 1.69)
	a.b(WINE, 0, 0.983, 0, 0.744, 0.449, 0.874)
	a.b(GOLD, 0, 0.773, 0, 0.751, 0.058, 0.888)
	a.b(HAIR, 0, 0.701, 0.91, 0.161, 0.691, 0.192)
	a.b(HIDE, 0, 1.263, -0.706, 0.46, 0.714, 0.481)
	a.b(INK, 0, 1.448, -0.49, 0.18, 0.539, 0.134)
	a.b(HIDE, 0, 1.507, -0.975, 0.444, 0.378, 0.54)
	a.b(HAIR, 0, 1.366, -1.19, 0.399, 0.298, 0.308)
	a.b(RED, 0, 1.442, -1.103, 0.476, 0.445, 0.096)
	for s: int in SIDES:
		a.b(INK, s*0.212, 1.532, -0.98, 0.062, 0.082, 0.074)
		a.b(HIDE, s*0.168, 1.744, -0.832, 0.081, 0.183, 0.112)
		for f: int in SIDES:
			a.b(HIDE, s*0.23, 0.412, f*0.58+s*0.097, 0.178, 0.582, 0.217)
			a.b(INK, s*0.23, 0.091, f*0.58+s*0.097, 0.193, 0.182, 0.244)

# 以握点驱动手臂，肘向外折；腿则反求髋到膝的方向，避免扭腰时脚跟一起转。
func _arm(i: int, hand: Vector3) -> void:
	var s := i*2-1
	var shoulder := Vector3(s*0.479, 0.637, 0)
	var reach := hand - shoulder
	var pole := Vector3(s*0.81, -0.7, 0.64).slide(reach.normalized()).normalized()
	var elbow := shoulder + reach*0.5 + pole*sqrt(maxf(0.006, 0.158-reach.length_squared()*0.25))
	for j in 2:
		var joint := _arms[i] if j == 0 else _cuffs[i]
		var start := shoulder if j == 0 else elbow
		var d := (elbow if j == 0 else hand) - start
		var basis_arm := Basis(Quaternion(Vector3.DOWN, d.normalized()))
		basis_arm.y *= d.length()/0.382
		joint.transform = Transform3D(basis_arm, start)

func _weapon(i: int, grip: Vector3, direction: Vector3) -> void:
	var y := direction.normalized()
	var x := y.cross(Vector3(0.04, -0.4, 1)).normalized()
	_weapons[i].transform = Transform3D(Basis(x, y, x.cross(y)), grip)
	if _kind == 0:
		_arm(i, grip)
	else:
		_arm(0, grip - y*0.375)
		_arm(1, grip + y*0.375)

func pose(t: float, run: float, action: String, progress: float, combo: int) -> void:
	var p := clampf(progress, 0, 1)
	var heavy := action == "heavy"
	var special := action == "musou"
	var attack := action == "light" or heavy or special
	var guard := 1.0 if action == "guard" else 0.0
	var hit := sin(p*PI) if action == "hit" else 0.0
	var dodge := sin(p*PI) if action == "dodge" else 0.0
	var dead := smoothstep(0.0, 0.86, p) if action == "dead" else 0.0
	var weight := smoothstep(0.0, 0.21, p)*(1.0-smoothstep(0.612, 1.0, p)) if attack else 0.0
	# 0.4 恰好穿过正前方。预摆、斩击和回收分开计时，重击先挑高再劈下。
	var sweep := smoothstep(0.175, 0.625, p)*2.0-1.0
	var strike := weight * (1.0-absf(sweep))
	var side := -1 if combo % 2 == 0 else 1
	var spin := special or (action == "light" and combo == 4)
	var turn := TAU*smoothstep(0.4, 0.96, p) if spin else 0.0
	if special:
		turn += TAU*smoothstep(0.0, 0.4, p)
	var pace := clampf(run, 0, 1)*(1-weight)*(1-dodge)*(1-dead)
	var step := t*14.0
	var stride := sin(step)*pace
	var breath := sin(t*3.6)*(1-dead)
	var size := 1.22 if _kind == 3 else 0.974
	var rise := sin(p*PI)*weight*(0.41 if special else 0.0)
	var dip := 0.17*guard+0.264*dodge+0.091*strike+0.416*dead
	var height := 0.763 + 0.013*breath + absf(stride)*0.084 + rise - dip
	var yaw := 0.214*stride + 0.119 + turn - 0.34*guard
	# 长兵器靠转胯带动横扫，双手始终分处躯干两侧，不反向交叉。
	if _kind == 0:
		yaw += side*weight*sweep*0.816
	else:
		var amplitude := 0.254 if heavy or combo == 3 else 0.986
		yaw += weight*(0.41 + side*sweep*amplitude)
	var lean := -pace*0.238 - strike*0.231 - dodge*0.896 + hit*0.487 + dead*1.51
	if heavy:
		lean -= weight*sweep*0.215
	var rot := Basis.from_euler(Vector3(lean, yaw, -0.043*stride+0.195*hit+0.247*dodge))
	var bulk := 1.108 if _kind == 2 else 1.0
	_body.transform = Transform3D(rot*Basis.from_scale(Vector3(bulk, 1, 1)*size), Vector3(0, height, 0.489*dead)*size)
	_head.rotation = Vector3(-lean*(0.48-0.36*dead)-0.047+breath*0.023, (turn-yaw)*0.62, 0.038*stride)
	var wind := 0.55*pace + 0.719*dodge + 0.42*weight
	var ripple := sin(t*5.6)*0.046 + sin(step-0.7)*0.052*pace
	_cape.rotation = Vector3((-0.271-wind+ripple-lean*0.44)*(1-dead), -sweep*weight*0.271, stride*0.052)
	_hem.rotation = Vector3((-0.129+sin(t*5.6-1.4)*0.113+stride*0.111)*(1-dead), 0, 0.095*weight*sweep)
	match _kind:
		0:
			_hair.position = Vector3(0, 0.471, 0.391)
			_hair.rotation = Vector3(-0.423-wind+ripple, 0, -0.122*stride)
		1, 2:
			_hair.position = Vector3(0, 0.042, -0.342)
			_hair.rotation = Vector3(0.294+ripple-wind*0.213, 0, 0.087*stride-0.353*weight*sweep)
		3:
			_hair.position = Vector3(0, 0.713, 0.068)
			_hair.rotation = Vector3(ripple+0.088*weight, -0.211*stride, 0.074*breath)

	for i in 2:
		var s := i*2-1
		var hip := Vector3(0.201*s, 0, 0)
		var knee := Vector3((0.242+0.121*guard)*s, 0.387+maxf(0, cos(step)*s)*pace*0.238+rise, s*(0.093+0.26*pace*sin(step)+0.204*strike)-0.036)
		knee.z += dead*0.018
		knee = knee.rotated(Vector3.UP, turn+0.36*weight*side*sweep)
		knee = rot.transposed() * (knee - _body.position/size)
		var thigh := Basis(Quaternion(Vector3.DOWN, (knee-hip).normalized()))
		thigh.y *= (knee-hip).length()/0.39
		_legs[i].transform = Transform3D(thigh, hip)
		var boot := Basis.from_euler(Vector3(-maxf(0, cos(step)*s)*pace*0.884+dead*1.36, turn-s*0.181, 0))
		_boots[i].transform = Transform3D(rot.transposed()*boot, knee)
		if _kind == 0:
			var hand := Vector3(s*0.626, 0.143+0.064*s+0.026*breath, -0.422-s*stride*0.25)
			var dir := Vector3(s*0.908, 0.715+s*0.319+0.04*breath, -0.807+pace*1.93+dodge*2.81)
			if guard > 0:
				hand = Vector3(s*0.446, 0.417, -0.59+s*0.073)
				dir = Vector3(-s, 1.04, -0.092)
			elif attack:
				var arc := -side*sweep*(1.49 if not heavy else 0.442)
				var lift := -sweep*(1.262 if heavy else 0.417*side*s)
				var aim := Vector3(sin(arc)+s*0.135, lift+0.062, -cos(arc))
				if spin:
					aim = Vector3(s, 0.216*s, -0.21).lerp(aim, strike)
				elif not heavy and s == side and combo != 3:
					aim = Vector3(s*1.12, 0.231, 0.451)
				dir = dir.lerp(aim, weight)
				hand = hand.lerp(Vector3(s*0.414, 0.511, -0.196)+aim.normalized()*0.537, weight)
			_weapon(i, hand, dir)
	if _kind != 0:
		var hand := Vector3(-0.035, 0.357+breath*0.026, -0.554)
		var tilt := 0.371 if _kind == 2 else 0.542
		var dir := Vector3(1, tilt+stride*0.193, -0.239-pace*0.38)
		if guard > 0:
			hand.y = 0.589
			dir = Vector3(1, 0.223, 0.032)
		elif attack:
			var arc := 0.754 + sweep*sweep*0.471 - sweep*side*0.257
			var lift := -sweep*0.193
			if heavy:
				arc = 0.754
				lift = -sweep*(1.867 if sweep < 0 else 0.207)
			elif combo == 3:
				arc = 0.754
			var offset := -0.294*cos(arc)
			hand = hand.lerp(Vector3(offset, 0.39+0.293*lift, -0.474-0.098*strike), weight)
			dir = dir.lerp(Vector3(sin(arc), lift+0.157, -cos(arc)), weight)
		_weapon(0, hand, dir)
