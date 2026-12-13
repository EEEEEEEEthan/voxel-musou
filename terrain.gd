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
var _flanks:=PackedFloat32Array()
var _widths:=PackedFloat32Array()
func _init(mission:int)->void:
	stage=mission
	_roads.resize(WIDTH)
	_flanks.resize(WIDTH)
	_widths.resize(WIDTH)
	_elevations.resize(WIDTH*WIDTH)
	_surface.resize(WIDTH*WIDTH)
	for row in WIDTH:
		var z:=row-96
		_roads[row]=_axis(z)
		_flanks[row]=_side(z)
		_widths[row]=_lane(z)
		for col in WIDTH:
			var x:=col-64
			_elevations[row*WIDTH+col]=_relief(x,z,_roads[row],_flanks[row])
	for row in range(1,WIDTH-1):
		for col in range(1,WIDTH-1):
			var i:=row*WIDTH+col
			var slope:=Vector3((_elevations[i+1]-_elevations[i-1])*0.5,0,(_elevations[i+WIDTH]-_elevations[i-WIDTH])*0.5)
			slope.y=_speed(col-64,row-96,_roads[row],_flanks[row],_widths[row])
			_surface[i]=slope
	_defenses()
func _axis(z:float)->float:
	match stage:
		0:
			return 5.8*sin((z+14.0)*0.12)+3.1*sin((z-2.0)*0.31)-2.4*cos((z+26.0)*0.08)
		1:
			return 4.2*sin((z+8.0)*0.09)+2.6*sin((z-16.0)*0.21)-1.4*cos((z+36.0)*0.07)
		2:
			return -7.0*cos((z+6.0)*PI/16.0)
		3:
			return 5.6*sin((z-FORD_Z)*0.13)*smoothstep(3.0,15.0,absf(z-FORD_Z))+2.8*sin((z+38.0)*0.19)
	return 0.0
func _side(z:float)->float:
	match stage:
		0:
			var west:=-19.0-2.4*sin((z+18.0)*0.16)
			return lerpf(west,_axis(z),smoothstep(-48.0,-58.0,z)*0.55)
		1:
			return 19.0+1.8*sin((z+20.0)*0.14)-0.8*cos((z+8.0)*0.09)
		2:
			return _axis(z)+signf(_axis(z)+0.01)*11.5
		3:
			return 23.0*smoothstep(-2.0,12.0,-z)+_axis(z)*smoothstep(12.0,-2.0,-z)
	return 18.0
func _west(z:float)->float:
	if stage==1:
		return -22.5-2.0*sin((z+24.0)*0.12)+0.7*cos((z+10.0)*0.1)
	if stage==3:
		return -23.0*smoothstep(-2.0,12.0,-z)+_axis(z)*smoothstep(12.0,-2.0,-z)
	return _side(z)
func _lane(z:float)->float:
	match stage:
		0:
			var throat:=1.0-0.7*smoothstep(8.0,0.0,absf(z+27.0))
			throat*=1.0-0.45*smoothstep(10.0,0.0,absf(z+49.0))
			var yard:=0.55*smoothstep(-12.0,2.0,z)+0.4*smoothstep(-42.0,-34.0,z)*smoothstep(-26.0,-34.0,z)
			return clampf(2.2+2.6*throat+2.8*yard,1.9,5.6)
		1:
			var open:=smoothstep(-28.0,-46.0,z)*smoothstep(-58.0,-46.0,z)
			var pinch:=1.0-0.55*smoothstep(10.0,0.0,absf(z+14.0))-0.4*smoothstep(9.0,0.0,absf(z+32.0))
			return clampf(3.0+2.2*pinch+4.8*open,2.6,8.4)
		2:
			var pinch:=0.0
			for gate in PASSES:
				pinch=maxf(pinch,1.0-smoothstep(0.0,6.5,absf(z-gate.y)))
			return lerpf(6.4,2.1,pinch)
		3:
			var bank:=smoothstep(8.0,1.5,absf(z-FORD_Z))
			var ridge:=smoothstep(11.0,3.0,minf(absf(z+33.0),minf(absf(z+48.0),absf(z+58.0))))
			return lerpf(8.4,2.6,ridge)*(1.0-0.35*bank)+5.2*bank
	return 5.0
func _hill(x:float,z:float,cx:float,cz:float,w:float,d:float)->float:
	var delta:=Vector2((x-cx)/w,(z-cz)/d)
	return 1.0-smoothstep(0.0,1.0,delta.length())
func _pad(x:float,z:float,cx:float,cz:float,w:float,d:float,level:float)->float:
	var t:=_hill(x,z,cx,cz,w,d)
	return lerpf(0.0,level,t*t)
func _relief(x:float,z:float,road:float,flank:float)->float:
	var south:=smoothstep(-59.0,-51.0,z) if stage<2 else smoothstep(-85.0,-73.0,z)
	var edge:=(1.0-smoothstep(27.0,36.0,absf(x)))*(1.0-smoothstep(9.0,18.0,z))*south
	if edge<=0.0:
		return 0.0
	var half:=_lane(z)
	var west:=_west(z)
	var a:=absf(x-road)
	var b:=absf(x-flank)
	var c:=absf(x-west)
	var near:=minf(a,minf(b,c)) if stage in [1,3] else minf(a,b)
	var floor:=1.0-smoothstep(half*0.8,half*2.35,near)
	var rim:=smoothstep(half*1.05,half*3.4,near)
	var h:=0.0
	match stage:
		0:
			h=13.2*rim
			h+=8.6*_hill(x,z,-20.0,-17.0,8.0,7.5)+5.8*_hill(x,z,-26.0,-5.0,6.5,7.0)
			h+=7.4*_hill(x,z,21.0,-30.0,7.5,10.0)+6.2*_hill(x,z,17.0,-48.0,7.0,9.0)
			h+=5.4*_hill(x,z,9.0,-22.0,6.0,5.5)*(1.0-floor)+4.6*_hill(x,z,-10.0,-40.0,5.5,5.5)*(1.0-floor)
			h-=_pad(x,z,-19.0,-18.0,6.5,5.5,h*0.72)
			h-=_pad(x,z,0.0,-8.0,7.0,6.0,2.2)
			h=lerpf(h,0.2+0.55*sin(z*0.48+x*0.1),floor*0.9)
		1:
			h=12.6*rim
			h+=7.2*_hill(x,z,8.0,-8.0,6.0,7.0)*(1.0-floor)
			h+=6.6*_hill(x,z,-9.0,-20.0,5.8,6.5)*(1.0-floor)
			h+=6.0*_hill(x,z,7.0,-34.0,5.5,6.0)*(1.0-floor)
			h+=5.4*_hill(x,z,-8.0,-46.0,5.5,5.5)*(1.0-floor)
			h+=7.8*_hill(x,z,22.0,-48.0,7.5,7.5)+7.0*_hill(x,z,-20.0,-52.0,7.0,7.5)
			var bowl:=smoothstep(-32.0,-40.0,z)*smoothstep(-54.0,-44.0,z)
			h-=bowl*_pad(x,z,0.0,-42.0,12.0,10.0,h*0.82+2.2)
			h-=_pad(x,z,19.0,-19.0,5.2,4.5,h*0.75)
			h-=_pad(x,z,-23.0,-27.0,5.2,4.6,h*0.75)
			h-=_pad(x,z,0.0,-17.0,5.5,4.5,h*0.58)
			h=lerpf(h,0.3+0.4*sin(z*0.3)*cos(x*0.12),floor*(0.8+0.14*bowl))
		2:
			var shelf:=(1.0+sin(z*0.22+x*0.08))*3.6*smoothstep(3.2,11.5,a)
			var yard:=0.0
			for gate in PASSES:
				var along:=absf(z-gate.y)
				var portal:=1.0-smoothstep(0.0,4.8,along)
				var court:=smoothstep(4.8,10.0,along)*smoothstep(16.5,10.0,along)
				shelf+=9.2*portal*smoothstep(2.6,6.8,a)
				yard+=2.6*court*(1.0-smoothstep(5.0,12.5,a))
			h=shelf+2.0*(1.0+cos((z+38.0)*PI/32.0))*0.5-yard
			h+=5.6*_hill(x,z,-21.0,-15.0,5.8,5.0)+5.2*_hill(x,z,24.0,-46.0,5.8,5.0)
			h-=_pad(x,z,-21.0,-15.0,4.2,3.6,2.8)+_pad(x,z,24.0,-46.0,4.2,3.6,2.6)
			h=lerpf(h,0.3,floor*0.75)
		3:
			h=14.8*_hill(x,z,-22.0,-42.0,7.5,6.5)+13.6*_hill(x,z,20.0,-57.0,8.0,7.5)
			h+=12.2*_hill(x,z,18.0,-21.0,6.5,5.5)+11.4*_hill(x,z,-18.0,-28.0,6.5,5.5)
			h+=10.2*_hill(x,z,0.0,-47.0,5.5,5.0)+9.0*_hill(x,z,-8.0,-58.0,5.0,5.5)
			h+=8.2*_hill(x,z,10.0,-34.0,5.0,4.5)+7.4*_hill(x,z,-12.0,-52.0,5.0,5.0)
			h+=6.0*_hill(x,z,8.0,-64.0,5.5,4.5)
			h-=5.2*_hill(x,z,0.0,-35.0,8.5,11.0)+4.0*_hill(x,z,22.0,-38.0,6.5,8.0)+3.6*_hill(x,z,-20.0,-48.0,6.5,7.5)
			h+=11.5*rim*(1.0-0.35*floor)
			h-=_pad(x,z,-22.0,-21.0,5.0,4.0,h*0.55)+_pad(x,z,21.0,-33.0,5.0,4.0,h*0.5)
			h-=_pad(x,z,0.0,-47.0,4.5,3.8,h*0.45)
			var channel:=1.0-smoothstep(3.0,7.0,absf(z-FORD_Z))
			var bank:=3.0*smoothstep(3.5,11.0,absf(z-FORD_Z))*smoothstep(18.0,8.0,absf(z-FORD_Z))
			h=lerpf(h+bank,-1.36*smoothstep(3.0,5.0,_bridge_distance(x)),channel)
			h=lerpf(h,0.25+0.4*sin(z*0.35),floor*0.7*(1.0-channel))
	return h*edge
func _bridge_distance(x:float)->float:
	return minf(absf(x),absf(absf(x)-23.0))
func road_x(z:float)->float:
	var row:=clampf(z+96.0,0.0,127.0)
	return lerpf(_roads[int(row)],_roads[int(row)+1],row-int(row))
func lane_half(z:float)->float:
	var row:=clampf(z+96.0,0.0,127.0)
	return lerpf(_widths[int(row)],_widths[int(row)+1],row-int(row))
func flank_x(z:float)->float:
	var row:=clampf(z+96.0,0.0,127.0)
	return lerpf(_flanks[int(row)],_flanks[int(row)+1],row-int(row))
func west_x(z:float)->float:
	return _west(z)
func _speed(x:float,z:float,road:float,flank:float,half:float)->float:
	if stage==3 and absf(z-FORD_Z)<=4.0:
		return 1.35 if _bridge_distance(x)<=3.0 else 0.43
	var on:=minf(absf(x-road),absf(x-flank))
	if stage in [1,3]:
		on=minf(on,absf(x-_west(z)))
	if on<=half:
		return 1.27
	if on<half+2.8:
		return 0.86 if stage==1 else 0.72
	if stage==1:
		return 0.9 if on<half+7.0 else 0.76
	if stage==2 and on<half+2.2:
		return 0.66
	return 0.84 if stage!=0 else 0.7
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
		_crosswall(16.5,-20,12)
		_crosswall(-15.5,-32,11)
		_crosswall(14.5,-44,10)
		_crosswall(-13.0,-52,9)
	if stage==1:
		_crosswall(12,-12,9)
		_crosswall(-13,-22,9)
		_crosswall(11,-34,8)
		_crosswall(-12,-46,8)
		_crosswall(10,-54,7)
	if stage==2:
		for gate in PASSES:
			var left:float=gate.x-HALF_PORT
			var right:float=gate.x+HALF_PORT
			_crosswall((left-39)*0.5,gate.y,left+39)
			_crosswall((right+39)*0.5,gate.y,39-right)
			_add(gate.x,gate.y,HALF_PORT*2,1,4,true)
		_crosswall(18,-12,8)
		_crosswall(-19,-30,8)
		_crosswall(19,-46,8)
	if stage==3:
		_crosswall(-17,-22,10)
		_crosswall(16,-32,10)
		_crosswall(-16,-44,9)
		_crosswall(15,-54,9)
		_crosswall(-14,-62,8)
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
