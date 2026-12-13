extends Node3D
const GOLD:=Color("ffb42c")
const RED:=Color("ae3127")
const INK:=Color("342033")
const WOOD:=Color("985232")
const BRASS:=Color("db7828")
const CREAM:=Color("ffe4a3")
const JADE:=Color("3dffcc")
const FIRE:=Color("ff3c10")
var _terrain
var _props:MultiMesh
var _runes:MultiMesh
var _screen:ShaderMaterial
var _count:=0
var _marks:=0
func build(terrain)->void:
	_terrain=terrain
	_props=_batch(320,false)
	_runes=_batch(240,true)
func _batch(capacity:int,glow:bool)->MultiMesh:
	var material:=StandardMaterial3D.new()
	material.vertex_color_use_as_albedo=true
	material.specular_mode=BaseMaterial3D.SPECULAR_DISABLED
	if glow:
		material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	var out:=MultiMesh.new()
	out.transform_format=MultiMesh.TRANSFORM_3D
	out.use_colors=true
	out.mesh=BoxMesh.new()
	out.instance_count=capacity
	out.visible_instance_count=0
	var node:=MultiMeshInstance3D.new()
	node.multimesh=out
	node.material_override=material
	if _terrain.stage==0 and not glow:
		# 冲车和旗杆是可穿行的动态道具。只镂空从摄影机到主角的遮挡部分。
		_screen=ShaderMaterial.new()
		_screen.shader=Shader.new()
		_screen.shader.code="""
shader_type spatial;
uniform vec3 hero;
void fragment(){
	vec3 focus = (VIEW_MATRIX * vec4(hero, 1.0)).xyz;
	vec3 axis = normalize(focus);
	float depth = dot(VERTEX, axis);
	if (depth < length(focus) + 0.28) {
		float distance_to_ray = length(VERTEX - axis * depth);
		float coverage = 1.0 - smoothstep(1.18, 1.72, distance_to_ray);
		float noise = fract(52.982 * fract(dot(floor(FRAGCOORD.xy), vec2(0.0671, 0.00584))));
		if (noise < coverage * 0.94) discard;
	}
	ALBEDO = COLOR.rgb;
	SPECULAR = 0.0;
}
"""
		node.material_override=_screen
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return out
func _box(p:Vector3,x:float,y:float,z:float,w:float,h:float,d:float,c:Color,basis3:=Basis.IDENTITY)->void:
	var pos:=p+Vector3(x,y,z)
	_props.set_instance_transform(_count,Transform3D(basis3.scaled_local(Vector3(w,h,d)),pos))
	_props.set_instance_color(_count,c)
	_count+=1
func _light(p:Vector3,size:Vector3,c:Color,rotation3:=Basis.IDENTITY)->void:
	_runes.set_instance_transform(_marks,Transform3D(rotation3.scaled_local(size),p))
	_runes.set_instance_color(_marks,c)
	_marks+=1
func sync(b,t:float)->void:
	_count=0
	_marks=0
	if _screen:
		_screen.set_shader_parameter("hero",b.player+Vector3.UP*1.34)
	var c=b.campaign
	match b.stage:
		0:
			_ram(c)
			for j in 6:
				var lip:Vector3=_terrain.at(-13.8,-21+j*1.2)
				_box(lip,0,0.25,0,0.55,0.9,1.18,WOOD)
				_box(lip,0,0.78,0,0.6,0.16,0.94,RED if b.point==0 else JADE)
			_standard(_terrain.at(-19,-18),RED if b.point==0 else JADE,t)
		1:
			if c.rock_time>=0:
				_rolling_stone(c,t)
			if b.point<4:
				if c.drum<c.WING_POWER:
					_drum(c.wing(true))
					_ring(c.wing(true),4.4,c.drum/c.WING_POWER,22,GOLD)
				if c.beacon<c.WING_POWER:
					_standard(c.wing(false),RED,t)
					_ring(c.wing(false),4.4,c.beacon/c.WING_POWER,22,GOLD)
				if b.point==2:
					var stores:Vector3=_terrain.at(c.flank*42,-106)
					for j in 6:
						var x:=float(j%3-1)*1.52
						var y:=0.67+floorf(j/3.0)*1.32
						_box(stores,x,y,0,1.46,1.24,1.53,WOOD)
						_box(stores,x,y,0,0.44,1.33,1.65,BRASS if j%2==0 else RED)
				if b.point==3:
					_standard(_terrain.at(-8,-59),RED,t)
			if c.duel:
				_ring(c.arena,11.2,0.0,72,GOLD)
				if c.warning>0:
					_lane(b.boss.pos,c.charge_direction,t)
		2:
			if b.point in [2,4] and not c.fire_broken:
				var post:Vector3=c.fire_post(b.point)
				_standard(post,RED,t)
				_ring(post,3.2,c._work/365,24,GOLD)
				for j in 8:
					var h:=1.9+1.2*sin(t*5.0+j)
					_light(post+Vector3(sin(j)*1.0,h*0.5,cos(j)),Vector3(0.55,h,0.55),FIRE if j%2 else GOLD)
			for i in range(c.terrain.opened,_terrain.doors.size()):
				var door:AABB=_terrain.doors[i]
				_port(door.get_center()-Vector3.UP*2)
		3:
			_raid(b,t)
	if c.volley>0:
		_ring(c.impact_at,4.0,0,28,FIRE)
		if b.stage==0:
			_cliff_volley(c)
		for j in (0 if b.stage==0 else 15):
			var angle:=j*2.4
			var pos:Vector3=c.impact_at+Vector3(sin(angle),0,cos(angle))*sqrt(j)
			pos.y=_terrain.height(pos)+c.volley*14
			_light(pos,Vector3(0.09,1.35,0.09),FIRE if b.point==4 else GOLD)
	if not c.won and not c.boss_active:
		var target:Vector3=c.goal(b)
		var radius:=4.8 if b.stage==0 and b.point==0 else 3.2
		_ring(target,radius,c.progress,36,CREAM)
		var marker:=target+Vector3.UP*(4.05+sin(t*4.0)*0.3)
		for side in [-1,1]:
			_light(marker+Vector3.RIGHT*side*0.32,Vector3(0.85,0.21,0.24),GOLD,Basis(Vector3.BACK,side*0.65))
		_light(marker+Vector3.UP*0.85,Vector3(0.55,0.55,0.2),CREAM,Basis(Vector3.BACK,PI*0.25))
	_props.visible_instance_count=_count
	_runes.visible_instance_count=_marks
func _cliff_volley(c)->void:
	var f:=clampf(1.0-c.volley/1.18,0,1)
	for j in c.salvo_from.size()*3:
		var origin:Vector3=c.salvo_from[j%c.salvo_from.size()]
		var dest:Vector3=c.impact_at+Vector3(sin(j*2.4),0,cos(j*2.4))*sqrt(j)
		dest.y=_terrain.height(dest)
		var pos:=origin.lerp(dest,f)+Vector3.UP*20*f*(1-f)
		var axis:=dest-origin+Vector3.UP*20*(1-2*f)
		var rotation:=Basis.looking_at(axis)
		_light(pos,Vector3(0.07,0.07,1.3),GOLD,rotation)
		_light(pos+axis.normalized()*0.64,Vector3(0.12,0.12,0.24),FIRE,rotation)
func _rolling_stone(c,t:float)->void:
	if c.rock_time>c.ROCK_DELAY+c.ROCK_TRAVEL:
		return
	var f:=maxf(0,(c.rock_time-c.ROCK_DELAY)/c.ROCK_TRAVEL)
	var p:Vector3=c.rock_position(c.rock_time)
	var axis:=Vector3(-0.24,0,1).normalized()
	var side:=Vector3(axis.z,0,-axis.x)
	for i in 24:
		var center:Vector3=c.rock_position(c.ROCK_DELAY+c.ROCK_TRAVEL*sqrt(i/23.0))
		if center.z<p.z:
			continue
		for sign_x in [-1,1]:
			var point:Vector3=center+side*sign_x*1.65
			point.y=_terrain.height(point)+0.17
			_light(point,Vector3(0.18,0.13,0.72),FIRE if sin(t*9-i)>0 else GOLD,Basis.looking_at(axis))
	var rot:=Basis(side,f*(0.4+0.6*f)*12)
	p.y+=1.22
	_box(p,0,0,0,2.15,1.9,2.0,Color("453947"),rot)
	_box(p,0,0,0,1.68,2.28,1.76,Color("746368"),rot)
	_box(p,0,0,0,1.65,1.48,2.45,Color("907a70"),rot)
func _ring(center:Vector3,radius:float,ratio:float,count:int,color:Color)->void:
	for i in count:
		var angle:=TAU*i/count
		var rot:=Basis(Vector3.UP,angle)
		var pos:=center+rot*Vector3.BACK*radius
		pos.y=_terrain.height(pos)+0.12
		var filled:=float(i)/count<ratio
		_light(pos,Vector3(TAU*radius*0.79/count,0.12,0.28 if filled else 0.14),JADE if filled else color,rot)
func _lane(p:Vector3,dir:Vector3,t:float)->void:
	if dir.is_zero_approx():
		return
	var rot:=Basis.looking_at(dir)
	for i in range(1,15):
		for side in [-1,1]:
			var pos:Vector3=p+dir*i+rot.x*side*2.8
			pos.y=_terrain.height(pos)+0.14
			_light(pos,Vector3(0.25,0.21,0.85),FIRE if sin(i-t*16)>0 else GOLD,rot)
func _standard(p:Vector3,c:Color,t:float)->void:
	_box(p,0,2.8,0,0.22,6.1,0.22,WOOD)
	_box(p,0,5.85,0,0.47,0.47,0.47,GOLD,Basis(Vector3.BACK,PI/4))
	_box(p,0,5.27,0,3.4,0.17,0.19,INK)
	for j in 9:
		var offset:=j*0.045*sin(t*3.6-j*0.8)
		_box(p,offset,5.12-j*0.31,0.18,2.91,0.33,0.16,GOLD if j in [0,8] else c)
		if j>1 and j<7:
			_box(p,offset,5.12-j*0.31,0.27,0.36*(3-abs(4-j)),0.32,0.09,CREAM)
	for side in [-1,1]:
		_box(p,side*0.49,0.44,0,0.21,1.54,0.32,BRASS,Basis(Vector3.BACK,side*0.81))
func _drum(p:Vector3)->void:
	_box(p,0,0.4,0,3.6,0.54,2,INK)
	for side in [-1,1]:
		_box(p,side*1.32,1.58,0,0.37,3.55,0.4,RED)
		_box(p,side*1.32,3.4,0,0.5,0.42,0.53,GOLD)
	for j in 4:
		var rot:=Basis(Vector3.BACK,j*PI/4)
		_box(p,0,2.08,0,2.65,1.13,1.8,RED,rot)
		_box(p,0,2.08,0,2.37,1.01,1.93,CREAM,rot)
		_box(p,0,2.08,0,1.02,0.45,2.04,BRASS,rot)
func _port(p:Vector3)->void:
	for i in 14:
		_box(p,(i-6.5)*0.64,2.0,0,0.58,4,0.83,WOOD if i%2 else RED)
	for y in [0.47,2.13,3.6]:
		_box(p,0,y,0,9,0.36,1.01,INK)
		for x in [-3.6,-1.3,1.3,3.6]:
			_box(p,x,y,0,0.23,0.23,1.16,GOLD)
	_box(p,0,2,0.62,1.1,1.1,0.24,GOLD,Basis(Vector3.BACK,PI/4))
func _ram(c)->void:
	var p:Vector3=_terrain.at(_terrain.road_x(c.ram_z),c.ram_z)
	var start:=_count
	var swing:=sin(c.ram_kick/0.54*PI)
	for side in [-1,1]:
		_box(p,side*1.06,0.97,0,0.38,0.36,5.1,WOOD)
		for end in [-1,1]:
			_box(p,side*1.03,1.78,end*1.65,0.26,2.72,0.28,WOOD,Basis(Vector3.BACK,side*0.24))
			_box(p,side*1.12,1.03,end*1.65,0.45,0.42,0.44,GOLD)
			var wheel:=p+Vector3(side*1.38,0.76,end*1.72)
			for i in 4:
				var rot:=Basis(Vector3.RIGHT,c.ram_z/0.76+i*PI/4)
				_box(wheel,0,0,0,0.3,1.46,0.61,INK,rot)
				_box(wheel,0,0,0,0.33,1.15,0.19,BRASS,rot)
			_box(wheel,0,0,0,0.45,0.38,0.38,GOLD)
		_box(p,0,2.85,side*1.65,2.45,0.32,0.42,WOOD)
		_box(p,0,2.36,side*1.63-swing*0.51,0.16,0.96,0.14,INK)
	for row in 4:
		_box(p,0,3.04+row*0.18,0,3.69-row*0.84,0.23,4.7,RED if row%2 else INK)
	_box(p,0,3.8,0,0.4,0.18,4.95,GOLD)
	_box(p,0,1.72,-0.41-1.17*swing,0.94,0.94,5.56,WOOD)
	_box(p,0,1.72,-3.24-1.17*swing,1.25,1.25,0.79,INK)
	for i in [-2,0,2]:
		_box(p,0,1.72,i-0.4-1.17*swing,1.07,1.07,0.27,BRASS)
	var front:Vector3=_terrain.at(_terrain.road_x(c.ram_z-1),c.ram_z-1)
	var back:Vector3=_terrain.at(_terrain.road_x(c.ram_z+1),c.ram_z+1)
	var orientation:=Basis.looking_at(front-back)
	for i in range(start,_count):
		var piece:=_props.get_instance_transform(i)
		piece.origin=p+orientation*(piece.origin-p)
		piece.basis=orientation*piece.basis
		_props.set_instance_transform(i,piece)
func _raid(b,t:float)->void:
	var i:int=mini(6,b.point/2)
	var raid:Array=b.campaign.RAIDS[i]
	var p:Vector3=_terrain.at(raid[0].x,raid[0].y)
	if b.point%2==0:
		match i:
			0,5:_standard(p,RED,t)
			1:
				_box(p,0,0.85,0,1.8,2.3,1.8,WOOD)
				_box(p,0,2.04,0,2.2,0.46,2.2,INK)
				for j in 8:
					var h:=1.5+sin(t*5+j*2.7)
					_light(p+Vector3(sin(j)*0.59,2+h/2,cos(j)*0.59),Vector3(0.56,h,0.56),FIRE if j%2 else GOLD)
			2:_drum(p)
			4:
				for j in 8:
					var rot:=Basis(Vector3.UP,TAU*j/8)
					_box(p+rot*Vector3.BACK*1.24,0,0.41,0,1.05,1.17,0.38,Color("978c72"),rot)
				_box(p,0,2.96,0,4.4,0.37,2.6,INK)
				for side in [-1,1]:
					_box(p,side*1.2,1.6,0,0.22,3,0.24,WOOD)
	else:
		_standard(_terrain.at(raid[1]+2.4,3),JADE,t)
	if b.point>=9:
		var back:Vector3=b.player-b.face*0.51
		_box(back,1.5*b.face.z*0.15,1.36,0,0.62,0.75,0.58,Color("edf0e8"))
		_box(back,1.5*b.face.z*0.15,1.37,0,0.65,0.19,0.62,RED)
