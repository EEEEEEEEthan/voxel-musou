extends RefCounted
const SCALE:=4.0
const WIDTH:=385
const OX:=160
const OZ:=320
const HALF:=140.0
const Z_MIN:=-308.0
const Z_MAX:=68.0
const PASSES:=[Vector2(-28,-24),Vector2(28,-88),Vector2(-28,-152),Vector2(28,-216),Vector2(-28,-280)]
const BRIDGES:=[-92.0,0.0,92.0]
const FORD_Z:=-24.0
const HALF_PORT:=18.0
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
		var z:=row-OZ
		match stage:
			0:_roads[row]=0
			1:_roads[row]=24.0*sin((z-24)*0.035)
			2:_roads[row]=-28.0*cos((z+24)*PI/64.0)
			3:_roads[row]=20.0*sin((z-FORD_Z)*0.042)*smoothstep(20,64,absf(z-FORD_Z))
		for col in WIDTH:
			var x:=col-OX
			_elevations[row*WIDTH+col]=_relief(x,z,_roads[row])
	for row in range(1,WIDTH-1):
		for col in range(1,WIDTH-1):
			var i:=row*WIDTH+col
			var slope:=Vector3((_elevations[i+1]-_elevations[i-1])*0.5,0,(_elevations[i+WIDTH]-_elevations[i-WIDTH])*0.5)
			slope.y=_speed(col-OX,row-OZ,_roads[row])
			_surface[i]=slope
	_defenses()
func _hill(x:float,z:float,cx:float,cz:float,w:float,d:float)->float:
	var delta:=Vector2((x-cx)/w,(z-cz)/d)
	return 1.0-smoothstep(0,1,delta.length())
func _relief(x:float,z:float,road:float)->float:
	var edge:=(1.0-smoothstep(108,140,absf(x)))*(1.0-smoothstep(35,72,z))
	edge*=smoothstep(-236,-204,z) if stage<2 else smoothstep(-340,-290,z)
	if edge<=0:
		return 0
	var h:=0.0
	match stage:
		0:
			h=10.5*_hill(x,z,-76,-72,67,77)+8.0*_hill(x,z,83,-160,61,74)
			h+=3.5*_hill(x,z,0,-128,93,83)-2.2*_hill(x,z,51,-32,51,45)
			h+=5.2*_hill(x,z,-99,-176,45,54)+4.3*_hill(x,z,93,-88,42,48)
			h+=4.0*_hill(x,z,-70,-220,40,50)+3.6*_hill(x,z,80,-240,36,44)
			h+=2.0*sin(x*0.056)*cos(z*0.044)*smoothstep(-192,-64,z)
		1:
			h=11.4*_hill(x,z,76,-77,64,74)+9.4*_hill(x,z,-83,-136,61,83)
			h-=4.0*_hill(x,z,0,-160,58,54)
			h+=2.5*sin(x*0.045)*cos(z*0.04)*smoothstep(-128,-56,z)
			h+=6.2*_hill(x,z,99,-208,48,58)+4.7*_hill(x,z,-93,-64,42,45)
			h+=3.8*_hill(x,z,0,-240,50,40)
		2:
			var foothills:=(1.0+sin(z*0.052+x*0.012))*4.4*smoothstep(19,77,absf(x-road))
			h=foothills+5.2*(1.0+cos((z+152)*PI/128))*0.5
			h+=3.6*_hill(x,z,-88,-112,54,64)+3.2*_hill(x,z,96,-224,51,61)
			h+=2.8*_hill(x,z,0,-200,48,40)
		3:
			h=12.3*_hill(x,z,-88,-168,77,93)+9.4*_hill(x,z,80,-227,83,99)
			h+=6.5*_hill(x,z,72,-83,58,48)-2.7*_hill(x,z,0,-141,45,93)
			h+=4.5*_hill(x,z,-77,-248,48,54)+3.5*_hill(x,z,90,-180,40,50)
			var channel:=1.0-smoothstep(12.0,25.6,absf(z-FORD_Z))
			h=lerpf(h,-2.4*smoothstep(12.0,20.0,_bridge_distance(x)),channel)
	return h*edge
func _bridge_distance(x:float)->float:
	return minf(absf(x),absf(absf(x)-92.0))
func road_x(z:float)->float:
	var row:=clampf(z+OZ,0,WIDTH-2)
	return lerpf(_roads[int(row)],_roads[int(row)+1],row-int(row))
func flank_x(z:float)->float:
	if stage==3:
		return 92.0*smoothstep(0,45,40-z)
	return 84.0*smoothstep(0,80,40-z)*smoothstep(-227,-141,z)
func _speed(x:float,z:float,road:float)->float:
	if stage==3 and absf(z-FORD_Z)<=16.0:
		return 1.2 if _bridge_distance(x)<=12.0 else 0.38
	if absf(x-road)<=18.0:
		return 1.18
	if stage!=2 and absf(absf(x)-flank_x(z))<10.0:
		return 1.08
	return 0.82 if stage!=1 else 0.72
func height(p:Vector3)->float:
	var x:=clampf(p.x+OX,0.0,float(WIDTH)-1.001)
	var z:=clampf(p.z+OZ,0.0,float(WIDTH)-1.001)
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
	var i:=clampi(roundi(p.z)+OZ,0,WIDTH-1)*WIDTH+clampi(roundi(p.x)+OX,0,WIDTH-1)
	var grade:=_surface[i]
	var climb:=grade.x*direction.x+grade.z*direction.z
	return grade.y*clampf(1.0-climb*0.84,0.48,1.26)
func chunk_mesh(material:Material,col0:int,row0:int,span:int)->ArrayMesh:
	var col1:=mini(WIDTH-1,col0+span)
	var row1:=mini(WIDTH-1,row0+span)
	var cols:=col1-col0+1
	var rows:=row1-row0+1
	var vertices:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var uvs:=PackedVector2Array()
	var indices:=PackedInt32Array()
	vertices.resize(cols*rows)
	normals.resize(cols*rows)
	uvs.resize(cols*rows)
	for row in rows:
		for col in cols:
			var src:=(row0+row)*WIDTH+(col0+col)
			var dest:=row*cols+col
			vertices[dest]=Vector3(col0+col-OX,_elevations[src],row0+row-OZ)
			var slope:=_surface[src]
			normals[dest]=Vector3(-slope.x,1,-slope.z).normalized()
			uvs[dest]=Vector2(col0+col,row0+row)/float(WIDTH-1)
	for row in rows-1:
		for col in cols-1:
			var i:=row*cols+col
			indices.append_array(PackedInt32Array([i,i+1,i+cols,i+1,i+cols+1,i+cols]))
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
func mesh(material:Material)->ArrayMesh:
	return chunk_mesh(material,0,0,WIDTH-1)
func _defenses()->void:
	if stage<2:
		for sign_x in [-1,1]:
			_add(sign_x*130,-248,220,22,14)
			for x in [27,76,136]:
				_add(sign_x*x,-237,12,7,14)
			_add(sign_x*28,-232,6,6,4)
			_add(sign_x*43,-235,1.6,1.6,16)
			for i in 2:
				_add(sign_x*60,-282-i*34,44,26,11)
	if stage==0:
		_add(0,-248,40,5,12,true)
		for side in [-1,1]:
			_crosswall(side*46,-112,40)
			_crosswall(side*67,-184,29)
			_crosswall(side*50,-220,24)
	if stage==1:
		_crosswall(-40,-48,64)
		_crosswall(44,-120,56)
		_crosswall(-32,-192,45)
		_crosswall(36,-250,40)
	if stage==2:
		for gate in PASSES:
			var left:float=gate.x-HALF_PORT
			var right:float=gate.x+HALF_PORT
			_crosswall((left-156)*0.5,gate.y,left+156)
			_crosswall((right+156)*0.5,gate.y,156-right)
			_add(gate.x,gate.y,HALF_PORT*2,4,6,true)
	if stage==3:
		_crosswall(-52,-104,45)
		_crosswall(48,-168,40)
		_crosswall(-56,-211,40)
		_crosswall(45,-256,35)
func _crosswall(x:float,z:float,w:float)->void:
	var wall:=_add(x,z,w,3.6,5.0)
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
	p.x=clampf(p.x,-HALF,HALF)
	p.z=clampf(p.z,Z_MIN,Z_MAX)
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
