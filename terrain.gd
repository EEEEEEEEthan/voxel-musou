extends RefCounted
const WIDTH:=129
const PASSES:=[Vector2(-7,-6),Vector2(7,-22),Vector2(-7,-38),Vector2(7,-54),Vector2(-7,-70)]
const BRIDGES:=[-23,0,23]
const FORD_Z:=-6
const HALF_PORT:=4.5
var stage:int
var opened:=0
var walls:Array[AABB]=[]
var doors:Array[AABB]=[]
var _cells:Dictionary[Vector2i,Array]={}
var _elevations:=PackedFloat32Array()
var _surface:=PackedVector3Array()
var _roads:=PackedFloat32Array()
func _init(mission:int)->void:
	stage=mission
	_roads.resize(WIDTH)
	_elevations.resize(WIDTH*WIDTH)
	_surface.resize(WIDTH*WIDTH)
	for row in WIDTH:
		var z:=row-96
		match stage:
			0:_roads[row]=0
			1:_roads[row]=6.0*sin((z-6)*0.14)
			2:_roads[row]=-7.0*cos((z+6)*PI/16.0)
			3:_roads[row]=5.0*sin((z-FORD_Z)*0.17)*smoothstep(5,16,absf(z-FORD_Z))
		for col in WIDTH:
			var x:=col-64
			_elevations[row*WIDTH+col]=_relief(x,z,_roads[row])
	for row in range(1,WIDTH-1):
		for col in range(1,WIDTH-1):
			var i:=row*WIDTH+col
			var slope:=Vector3((_elevations[i+1]-_elevations[i-1])*0.5,0,(_elevations[i+WIDTH]-_elevations[i-WIDTH])*0.5)
			slope.y=_speed(col-64,row-96,_roads[row])
			_surface[i]=slope
	_defenses()
func _hill(x:float,z:float,cx:float,cz:float,w:float,d:float)->float:
	var delta:=Vector2((x-cx)/w,(z-cz)/d)
	return 1.0-smoothstep(0,1,delta.length())
func _relief(x:float,z:float,road:float)->float:
	var edge:=(1.0-smoothstep(27,36,absf(x)))*(1.0-smoothstep(9,18,z))
	edge*=smoothstep(-59,-51,z) if stage<2 else smoothstep(-85,-73,z)
	if edge<=0:
		return 0
	var h:=0.0
	match stage:
		0:
			h=7.6*_hill(x,z,-19,-18,20,22)+5.6*_hill(x,z,21,-40,17,21)
			h+=1.75*_hill(x,z,0,-32,27,23)-1.2*_hill(x,z,13,-8,15,13)
		1:
			h=8.2*_hill(x,z,19,-19,19,21)+6.8*_hill(x,z,-21,-34,18,23)
			h-=2.4*_hill(x,z,0,-40,16,15)
			h+=1.4*sin(x*0.18)*cos(z*0.16)*smoothstep(-32,-14,z)
		2:
			var foothills:=(1.0+sin(z*0.21+x*0.05))*2.6*smoothstep(5,20,absf(x-road))
			h=foothills+3.4*(1.0+cos((z+38)*PI/32))*0.5
		3:
			h=8.8*_hill(x,z,-22,-42,21,25)+6.7*_hill(x,z,20,-57,23,27)
			h+=4.6*_hill(x,z,18,-21,16,13)-1.6*_hill(x,z,0,-35,12,25)
			var channel:=1.0-smoothstep(3.0,6.5,absf(z-FORD_Z))
			h=lerpf(h,-1.36*smoothstep(3.0,5.0,_bridge_distance(x)),channel)
	return h*edge
func _bridge_distance(x:float)->float:
	return minf(absf(x),absf(absf(x)-23.0))
func road_x(z:float)->float:
	var row:=clampf(z+96,0,127)
	return lerpf(_roads[int(row)],_roads[int(row)+1],row-int(row))
func flank_x(z:float)->float:
	if stage==3:
		return 23.0*smoothstep(0,11,10-z)
	return 21.0*smoothstep(0,20,10-z)*smoothstep(-57,-35,z)
func _speed(x:float,z:float,road:float)->float:
	if stage==3 and absf(z-FORD_Z)<=4.0:
		return 1.35 if _bridge_distance(x)<=3 else 0.43
	if absf(x-road)<=4.75:
		return 1.27
	if stage!=2 and absf(absf(x)-flank_x(z))<2.6:
		return 1.14
	return 0.87 if stage!=1 else 0.78
func height(p:Vector3)->float:
	var x:=clampf(p.x+64.0,0.0,127.999)
	var z:=clampf(p.z+96.0,0.0,127.999)
	var i:=int(z)*WIDTH+int(x)
	x-=int(x)
	z-=int(z)
	if x+z<=1.0:
		return _elevations[i]*(1.0-x-z)+_elevations[i+1]*x+_elevations[i+WIDTH]*z
	return _elevations[i+WIDTH+1]*(x+z-1.0)+_elevations[i+WIDTH]*(1.0-x)+_elevations[i+1]*(1.0-z)
func at(x:float,z:float)->Vector3:
	var p:=Vector3(x,0,z)
	p.y=height(p)
	return p
func ground_tilt(p:Vector3)->Quaternion:
	var dx:=height(p-Vector3.RIGHT*0.5)-height(p+Vector3.RIGHT*0.5)
	var dz:=height(p-Vector3.BACK*0.5)-height(p+Vector3.BACK*0.5)
	return Quaternion(Vector3.UP,Vector3(dx,1,dz).normalized())
func pace(p:Vector3,direction:Vector3)->float:
	var i:=clampi(roundi(p.z)+96,0,128)*WIDTH+clampi(roundi(p.x)+64,0,128)
	var grade:=_surface[i]
	var climb:=grade.x*direction.x+grade.z*direction.z
	return grade.y*clampf(1.0-climb*0.84,0.48,1.26)
func mesh(material:Material)->ArrayMesh:
	var vertices:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var uvs:=PackedVector2Array()
	var indices:=PackedInt32Array()
	for row in WIDTH:
		for col in WIDTH:
			var i:=row*WIDTH+col
			vertices.append(Vector3(col-64,_elevations[i],row-96))
			var slope:=_surface[i]
			normals.append(Vector3(-slope.x,1,-slope.z).normalized())
			uvs.append(Vector2(col,row)/128.0)
			if col<128 and row<128:
				indices.append_array(PackedInt32Array([i,i+1,i+WIDTH,i+1,i+WIDTH+1,i+WIDTH]))
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_TEX_UV]=uvs
	arrays[Mesh.ARRAY_INDEX]=indices
	var out:=ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	out.surface_set_material(0,material)
	return out
func _defenses()->void:
	if stage<2:
		for sign_x in [-1,1]:
			_add(sign_x*32.5,-62,55,5.5,9.5)
			for x in [6.7,19.0,34.0]:
				_add(sign_x*x,-59.3,2.9,1.7,9.6)
			_add(sign_x*7,-58.1,1.6,1.6,2.2)
			_add(sign_x*10.7,-58.7,0.4,0.4,11.25)
			for i in 2:
				_add(sign_x*15,-70.5-i*8.4,11,6.4,7)
	if stage==0:
		_add(0,-62,10,1.2,8,true)
		for side in [-1,1]:
			_crosswall(side*11.5,-28,10)
	if stage==1:
		_crosswall(-10,-12,16)
		_crosswall(11,-30,14)
	if stage==2:
		for gate in PASSES:
			var left:float=gate.x-HALF_PORT
			var right:float=gate.x+HALF_PORT
			_crosswall((left-39)*0.5,gate.y,left+39)
			_crosswall((right+39)*0.5,gate.y,39-right)
			_add(gate.x,gate.y,HALF_PORT*2,1,4,true)
	if stage==3:
		_crosswall(-13,-26,11)
		_crosswall(12,-42,10)
		_crosswall(-14,-53,10)
func _crosswall(x:float,z:float,w:float)->void:
	var wall:=_add(x,z,w,0.9,3.2)
	walls.append(wall)
func _add(x:float,z:float,w:float,d:float,h:float,door:=false)->AABB:
	var box:=AABB(Vector3(x-w*0.5,height(Vector3(x,0,z)),z-d*0.5),Vector3(w,h,d))
	var index:=doors.size() if door else -1
	if door:
		doors.append(box)
	for row in range(floori((box.position.z-1)/4),floori((box.end.z+1)/4)+1):
		for col in range(floori((box.position.x-1)/4),floori((box.end.x+1)/4)+1):
			var key:=Vector2i(col,row)
			if not _cells.has(key):
				_cells[key]=[]
			_cells[key].append([box,index])
	return box
func blocked(p:Vector3)->bool:
	var ground:=height(p)
	if p.y<=ground:
		return true
	var key:=Vector2i(floori(p.x/4),floori(p.z/4))
	if _cells.has(key):
		for item in _cells[key]:
			if item[1]>=0 and item[1]<opened:
				continue
			var box:AABB=item[0]
			if p.x>=box.position.x and p.x<=box.end.x and p.z>=box.position.z and p.z<=box.end.z and p.y<=ground+box.size.y:
				return true
	return false
func constrain(p:Vector3,radius:float)->Vector3:
	p.x=clampf(p.x,-35,35)
	p.z=clampf(p.z,-77,17)
	var key:=Vector2i(floori(p.x/4),floori(p.z/4))
	if _cells.has(key):
		for item in _cells[key]:
			if item[1]>=0 and item[1]<opened:
				continue
			var box:AABB=item[0]
			if p.x<=box.position.x-radius or p.x>=box.end.x+radius or p.z<=box.position.z-radius or p.z>=box.end.z+radius:
				continue
			var delta:=p-box.get_center()
			if absf(delta.x)-box.size.x*0.5>absf(delta.z)-box.size.z*0.5:
				p.x=box.end.x+radius if delta.x>0 else box.position.x-radius
			else:
				p.z=box.end.z+radius if delta.z>0 else box.position.z-radius
	p.y=height(p)
	return p
