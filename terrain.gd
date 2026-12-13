extends RefCounted
const WIDTH:=129
const PASSES:=[Vector2(-7,-6),Vector2(7,-22),Vector2(-7,-38),Vector2(7,-54),Vector2(-7,-70)]
const BRIDGES:=[-23,0,23]
const FORD_Z:=-6
const HALF_PORT:=4.5
const OX:=64
const OZ:=96
const Z_MIN:=-77
const Z_MAX:=17
var lanes:Array[Vector4]=[]
var widths:=PackedFloat32Array()
var _clearance:=PackedFloat32Array()
var _nearest:=PackedInt32Array()
var _trail:=PackedFloat32Array()
var _nav:=AStarGrid2D.new()
var _revision:=-1
var _steps:Dictionary[Vector4i,Vector3]={}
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
	_layout()
	_roads.resize(WIDTH)
	_elevations.resize(WIDTH*WIDTH)
	_surface.resize(WIDTH*WIDTH)
	for row in WIDTH:
		var z:=row-96
		match stage:
			0:_roads[row]=0
			1:_roads[row]=-4.5*smoothstep(-42,-28,z)*(1.0-smoothstep(-28,-17,z))
			2:_roads[row]=-7.0*cos((z+6)*PI/16.0)
			3:_roads[row]=-4.0*smoothstep(-47,-36,z)*(1.0-smoothstep(-36,-25,z))
		for col in WIDTH:
			var x:=col-64
			_elevations[row*WIDTH+col]=_relief(x,z,_roads[row])+_cliff(x,z)
	for row in range(1,WIDTH-1):
		for col in range(1,WIDTH-1):
			var i:=row*WIDTH+col
			var slope:=Vector3((_elevations[i+1]-_elevations[i-1])*0.5,0,(_elevations[i+WIDTH]-_elevations[i-WIDTH])*0.5)
			slope.y=_speed(col-64,row-96,_roads[row])
			_surface[i]=slope
	_defenses()
func _layout()->void:
	_clearance.resize(WIDTH*WIDTH)
	_clearance.fill(-32)
	_nearest.resize(WIDTH*WIDTH)
	_nearest.fill(-1)
	_trail.resize(WIDTH*WIDTH)
	_trail.fill(64)
	_lane(5,[-27,12,0,9,27,12])
	match stage:
		0:
			_lane(5.2,[0,10.5,0,-34.5,0,-56.2])
			_lane(3.5,[0,5.5,-10,-5,-19,-18,-22.5,-30,-16.5,-38.5,0,-43])
			_lane(3,[-19,-18,-12,-14,-10,-8,0,-6])
			_lane(3.2,[0,-20.2,13.5,-25.2,20.5,-35,18,-40.2,4.8,-34])
			_lane(2.8,[18,-40.2,24.5,-48.5,12.5,-55.5,0,-56])
			_lane(4.5,[0,-55.5,0,-67.5])
			_lane(7.8,[0,-67.5,0,-71.2])
			_basin(-19,-18,6.2)
			_basin(4.8,-34,6.8)
			_basin(0,-52.8,7.8)
		1:
			_lane(3.8,[0,8.8,-14,1,-23,-9.2,-23,-27,-18.5,-38.8,-22,-52])
			_lane(4.2,[0,9,15.5,-2.5,19,-19,23.2,-33.2,22,-52])
			_lane(3.5,[0,7,0,-17,-4.5,-27.8,0,-42])
			_lane(3.2,[-23,-27,-12.5,-35,0,-42,16.5,-45.2,22,-48])
			_lane(3,[19,-19,10,-27.5,0,-23.5])
			_lane(3.8,[-22,-52,0,-51.8,22,-52])
			_lane(3.5,[0,-51.8,0,-57.5])
			_basin(0,-42,12.5)
			_basin(-23,-27,6.5)
			_basin(19,-19,6.5)
			_basin(0,-17,5.8)
		2:
			_lane(4.2,[0,9,-7,-3,-7,-8.5,0,-12.5,7,-18.5,7,-24.5,-2.5,-28.8,-7,-35.2,-7,-40.5,7,-49,7,-57,0,-61.2,-7,-67.2,-7,-76])
			_lane(3,[-7,-10.8,-21,-15,-9,-17.8,7,-15.8,23,-19.5])
			_lane(3,[-7,-43.8,-16,-51.5,-2.5,-48.2,7,-45,24,-46,7,-50.5])
			_lane(2.5,[7,-25.5,13.5,-29.8,5,-35,-7,-35.2])
			_lane(2.5,[0,-61.2,-16,-59,-22,-64.5,-7,-67])
			for gate:Vector2 in PASSES:
				_basin(gate.x,gate.y+3.5,6)
		3:
			_lane(3.8,[-23,3,0,4.2,23,3])
			_lane(3.2,[-23,3,-23,9.8,-17,10])
			_lane(3.2,[23,3,23,9.8,17,10])
			for x in BRIDGES:
				_lane(2.6,[x,3,x,-14.5])
			_lane(4,[-23,-14,-22,-21,-26,-33,-23,-46,-26.5,-58.8,-13,-66.5,-2,-63])
			_lane(4.5,[0,-13.8,0,-25,-4,-36.5,0,-47,-7.5,-50,-2,-63])
			_lane(3.8,[23,-13.8,18.2,-22,21,-33,23,-38,25.8,-49,23,-59])
			_lane(2.8,[-22,-21,-10,-15,0,-16.5,18.2,-22])
			_lane(2.8,[-26,-33,-14,-35.8,-4,-36.5,7.5,-29.2,21,-33])
			_lane(3,[-23,-46,-7.5,-50,0,-47,25.8,-49])
			_lane(3.2,[-2,-63,10.5,-56.8,23,-59])
			_basin(0,-40,7)
			_basin(23,-59,6)
			_basin(-22,-21,5.8)
func _basin(x:float,z:float,r:float)->void:
	_lane(r,[x,z,x,z])
func _lane(r:float,points:Array)->void:
	for j in range(2,points.size(),2):
		var a:=Vector2(points[j-2],points[j-1])
		var b:=Vector2(points[j],points[j+1])
		var index:=lanes.size()
		lanes.append(Vector4(a.x,a.y,b.x,b.y))
		widths.append(r)
		var margin:=r+9
		for z in range(maxi(-OZ,floori(minf(a.y,b.y)-margin)),mini(WIDTH-OZ,ceili(maxf(a.y,b.y)+margin))):
			for x in range(maxi(-OX,floori(minf(a.x,b.x)-margin)),mini(WIDTH-OX,ceili(maxf(a.x,b.x)+margin))):
				var i:=(z+OZ)*WIDTH+x+OX
				var q:=Vector2(x,z)
				var d:=q.distance_to(Geometry2D.get_closest_point_to_segment(q,a,b) if a!=b else a)
				if r-d>_clearance[i]:
					_clearance[i]=r-d
					_nearest[i]=index
				if a!=b:
					_trail[i]=minf(_trail[i],d-minf(2.7,r*0.52))
func _index(x:float,z:float)->int:
	return clampi(roundi(z)+OZ,0,WIDTH-1)*WIDTH+clampi(roundi(x)+OX,0,WIDTH-1)
func margin_at(x:float,z:float)->float:
	return _clearance[_index(x,z)]
func trail_at(x:float,z:float)->float:
	return _trail[_index(x,z)]
func _cliff(x:float,z:float)->float:
	var d:=-margin_at(x,z)
	if d<=0:
		return 0
	if stage==0 and x>-14 and x<-5 and z<-10 and z>-26:
		return minf(1.8,d*1.2)
	var rise:=minf(d*2.6,3.2)+(4.5+sin(x*0.49)+cos(z*0.39))*smoothstep(0,8,d)
	if stage<2:
		rise*=smoothstep(1,6,absf(z+62))
	if stage==3:
		rise*=smoothstep(5,8,absf(z-FORD_Z))
	return rise
func _shore(p:Vector3,radius:float)->Vector3:
	var i:=_index(p.x,p.z)
	if _clearance[i]>radius+0.72:
		return p
	var q:=Vector2(p.x,p.z)
	var best:=INF
	var result:=q
	var id:=_nearest[i]
	for k in (lanes.size() if id<0 else 1):
		var j:=k if id<0 else id
		var line:=lanes[j]
		var a:=Vector2(line.x,line.y)
		var b:=Vector2(line.z,line.w)
		var center:=Geometry2D.get_closest_point_to_segment(q,a,b) if a!=b else a
		var point:=center+(q-center).limit_length(widths[j]-radius)
		if point.distance_squared_to(q)<best:
			best=point.distance_squared_to(q)
			result=point
	return Vector3(result.x,0,result.y)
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
func _speed(x:float,z:float,road:float)->float:
	if stage==3 and absf(z-FORD_Z)<=4.0:
		return 1.35 if _bridge_distance(x)<=3 else 0.43
	if trail_at(x,z)<=0 and absf(x-road)<=4.75:
		return 1.27
	if trail_at(x,z)<=0:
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
		_crosswall(15,-30,8)
	if stage==2:
		for gate in PASSES:
			var left:float=gate.x-HALF_PORT
			var right:float=gate.x+HALF_PORT
			_crosswall((left-39)*0.5,gate.y,left+39)
			_crosswall((right+39)*0.5,gate.y,39-right)
			_add(gate.x,gate.y,HALF_PORT*2,1,4,true)
	if stage==3:
		_crosswall(-19,-26,8)
		_crosswall(19,-42,7)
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
	p.z=clampf(p.z,Z_MIN,Z_MAX)
	p=_shore(p,radius)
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
func _free(x:float,z:float,padding:float)->bool:
	if margin_at(x,z)<padding or z<Z_MIN or z>Z_MAX:
		return false
	var key:=Vector2i(floori(x/4),floori(z/4))
	if _cells.has(key):
		for item in _cells[key]:
			if item[1]>=0 and item[1]<opened:
				continue
			var box:AABB=item[0]
			if x>box.position.x-padding and x<box.end.x+padding and z>box.position.z-padding and z<box.end.z+padding:
				return false
	return true
func _refresh_nav()->void:
	_nav.region=Rect2i(-35,-77,71,95)
	_nav.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_nav.default_estimate_heuristic=AStarGrid2D.HEURISTIC_OCTILE
	_nav.update()
	for z in range(-77,18):
		for x in range(-35,36):
			var cell:=Vector2i(x,z)
			_nav.set_point_solid(cell,not _free(x,z,0.72))
			_nav.set_point_weight_scale(cell,1.0 if trail_at(x,z)<=0 else 1.35)
	_steps.clear()
	_revision=opened
func _cell(p:Vector3)->Vector2i:
	var q:=Vector2(p.x,p.z)
	var cell:=Vector2i(q.round())
	if _nav.is_in_boundsv(cell) and not _nav.is_point_solid(cell):
		return cell
	var best:=INF
	var result:=cell
	for z in range(cell.y-2,cell.y+3):
		for x in range(cell.x-2,cell.x+3):
			var other:=Vector2i(x,z)
			var d:=q.distance_squared_to(Vector2(other))
			if d<best and _nav.is_in_boundsv(other) and not _nav.is_point_solid(other):
				result=other
				best=d
	return result
func _clear_line(p:Vector3,target:Vector3)->bool:
	var count:=ceili(Vector2(target.x-p.x,target.z-p.z).length()/0.45)
	for j in range(1,count):
		var q:=p.lerp(target,float(j)/count)
		if not _free(q.x,q.z,0.64):
			return false
	return true
func waypoint(p:Vector3,target:Vector3,guide:=false)->Vector3:
	if p.distance_squared_to(target)<1.0 or (guide and _clear_line(p,target)):
		return target
	if _revision!=opened:
		_refresh_nav()
	var start:=_cell(p)
	var end:=_cell(target)
	if start==end or not _nav.is_in_boundsv(start) or not _nav.is_in_boundsv(end):
		return target
	var key:=Vector4i(start.x,start.y,end.x,end.y)
	if not guide and _steps.has(key):
		return _steps[key]
	var path:=_nav.get_id_path(start,end)
	if path.size()<2:
		if not guide:
			_steps[key]=at(start.x,start.y)
			return _steps[key]
		return target
	if _steps.size()>8192:
		_steps.clear()
	if guide:
		for i in range(path.size()-1,0,-1):
			var node:=at(path[i].x,path[i].y)
			if _clear_line(p,node):
				return node
	for i in range(path.size()-1):
		var next:=path[i+1]
		_steps[Vector4i(path[i].x,path[i].y,end.x,end.y)]=at(next.x,next.y)
	return _steps[key]
