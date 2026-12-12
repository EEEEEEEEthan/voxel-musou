extends RefCounted
const SCALE:=2.5
const WIDTH:=257
const OX:=128
const OZ:=192
const HALF:=90.0
const Z_MIN:=-192.0
const Z_MAX:=42.0
const PASSES:=[Vector2(-17.5,-15),Vector2(17.5,-55),Vector2(-17.5,-95),Vector2(17.5,-135),Vector2(-17.5,-175)]
const BRIDGES:=[-57.5,0.0,57.5]
const FORD_Z:=-15.0
const HALF_PORT:=11.25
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
			1:_roads[row]=15.0*sin((z-15)*0.056)
			2:_roads[row]=-17.5*cos((z+15)*PI/40.0)
			3:_roads[row]=12.5*sin((z-FORD_Z)*0.068)*smoothstep(12.5,40,absf(z-FORD_Z))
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
	var edge:=(1.0-smoothstep(68,90,absf(x)))*(1.0-smoothstep(22,45,z))
	edge*=smoothstep(-148,-128,z) if stage<2 else smoothstep(-212,-182,z)
	if edge<=0:
		return 0
	var h:=0.0
	match stage:
		0:
			h=9.4*_hill(x,z,-48,-45,42,48)+7.2*_hill(x,z,52,-100,38,46)
			h+=3.1*_hill(x,z,0,-80,58,52)-2.0*_hill(x,z,32,-20,32,28)
			h+=4.6*_hill(x,z,-62,-110,28,34)+3.8*_hill(x,z,58,-55,26,30)
			h+=1.8*sin(x*0.09)*cos(z*0.07)*smoothstep(-120,-40,z)
		1:
			h=10.2*_hill(x,z,48,-48,40,46)+8.4*_hill(x,z,-52,-85,38,52)
			h-=3.6*_hill(x,z,0,-100,36,34)
			h+=2.2*sin(x*0.072)*cos(z*0.064)*smoothstep(-80,-35,z)
			h+=5.5*_hill(x,z,62,-130,30,36)+4.2*_hill(x,z,-58,-40,26,28)
		2:
			var foothills:=(1.0+sin(z*0.084+x*0.02))*3.8*smoothstep(12,48,absf(x-road))
			h=foothills+4.6*(1.0+cos((z+95)*PI/80))*0.5
			h+=3.2*_hill(x,z,-55,-70,34,40)+2.8*_hill(x,z,60,-140,32,38)
		3:
			h=11.0*_hill(x,z,-55,-105,48,58)+8.4*_hill(x,z,50,-142,52,62)
			h+=5.8*_hill(x,z,45,-52,36,30)-2.4*_hill(x,z,0,-88,28,58)
			h+=4.0*_hill(x,z,-48,-155,30,34)
			var channel:=1.0-smoothstep(7.5,16.0,absf(z-FORD_Z))
			h=lerpf(h,-2.1*smoothstep(7.5,12.5,_bridge_distance(x)),channel)
	return h*edge
func _bridge_distance(x:float)->float:
	return minf(absf(x),absf(absf(x)-57.5))
func road_x(z:float)->float:
	var row:=clampf(z+OZ,0,WIDTH-2)
	return lerpf(_roads[int(row)],_roads[int(row)+1],row-int(row))
func flank_x(z:float)->float:
	if stage==3:
		return 57.5*smoothstep(0,28,25-z)
	return 52.5*smoothstep(0,50,25-z)*smoothstep(-142,-88,z)
func _speed(x:float,z:float,road:float)->float:
	if stage==3 and absf(z-FORD_Z)<=10.0:
		return 1.62 if _bridge_distance(x)<=7.5 else 0.40
	if absf(x-road)<=12.0:
		return 1.72
	if stage!=2 and absf(absf(x)-flank_x(z))<6.5:
		return 1.42
	return 0.84 if stage!=1 else 0.74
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
			_add(sign_x*81.25,-155,138,14,12)
			for x in [16.75,47.5,85.0]:
				_add(sign_x*x,-148.25,7.25,4.25,12)
			_add(sign_x*17.5,-145.25,4,4,3)
			_add(sign_x*26.75,-146.75,1,1,14)
			for i in 2:
				_add(sign_x*37.5,-176.25-i*21,27.5,16,9)
	if stage==0:
		_add(0,-155,25,3,10,true)
		for side in [-1,1]:
			_crosswall(side*28.75,-70,25)
			_crosswall(side*42,-115,18)
	if stage==1:
		_crosswall(-25,-30,40)
		_crosswall(27.5,-75,35)
		_crosswall(-20,-120,28)
	if stage==2:
		for gate in PASSES:
			var left:float=gate.x-HALF_PORT
			var right:float=gate.x+HALF_PORT
			_crosswall((left-97.5)*0.5,gate.y,left+97.5)
			_crosswall((right+97.5)*0.5,gate.y,97.5-right)
			_add(gate.x,gate.y,HALF_PORT*2,2.5,5,true)
	if stage==3:
		_crosswall(-32.5,-65,28)
		_crosswall(30,-105,25)
		_crosswall(-35,-132,25)
		_crosswall(28,-160,22)
func _crosswall(x:float,z:float,w:float)->void:
	var wall:=_add(x,z,w,2.25,4.0)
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
