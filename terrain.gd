extends RefCounted
const WIDTH:=257
const PASSES:=[Vector2(-14,-12),Vector2(20,-48),Vector2(5,-82),Vector2(-27,-121),Vector2(-8,-160)]
const BRIDGES:=[-46,0,39]
const FORD_Z:=-6
const HALF_PORT:=4.5
const OX:=128
const OZ:=192
const Z_MIN:=-179
const Z_MAX:=38
var musters:=PackedVector2Array()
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
		var z:=row-OZ
		match stage:
			0:_roads[row]=_siege_x(z)
			1:_roads[row]=19 if z>-28 else -10
			2:_roads[row]=-15 if z>-28 else 5
			3:_roads[row]=0
		for col in WIDTH:
			var x:=col-OX
			_elevations[row*WIDTH+col]=_relief(x,z,_roads[row])+_cliff(x,z)
	for row in range(1,WIDTH-1):
		for col in range(1,WIDTH-1):
			var i:=row*WIDTH+col
			var slope:=Vector3((_elevations[i+1]-_elevations[i-1])*0.5,0,(_elevations[i+WIDTH]-_elevations[i-WIDTH])*0.5)
			slope.y=_speed(col-OX,row-OZ,_roads[row])
			_surface[i]=slope
	_defenses()
func _layout()->void:
	_clearance.resize(WIDTH*WIDTH)
	_clearance.fill(-32)
	_nearest.resize(WIDTH*WIDTH)
	_nearest.fill(-1)
	_trail.resize(WIDTH*WIDTH)
	_trail.fill(64)
	match stage:
		0:
			_path(9,[-19,24,-7,19,0,9,0,-10,0,-23])
			_basin(0,12,13)
			_path(5.3,[-4,9,-22,5,-36,-3,-38,-15,-30,-23,-19,-18])
			_basin(-19,-18,7)
			_path(4.2,[-19,-18,-14,-11,-6,-9,0,-12])
			for z in range(-22,-128,-2):
				_segment(Vector2(_siege_x(z),z),Vector2(_siege_x(z-2),z-2),7.4+1.9*cos(z*0.15))
			_basin(19,-47,14)
			_basin(-16,-88,15)
			_path(5.2,[18,-48,35,-54,42,-66,32,-75,9,-74,-7,-81])
			_path(5,[0,-122,0,-132,0,-144])
			_basin(0,-119,13)
			_basin(0,-145,9)
			musters=PackedVector2Array([Vector2(-31,-4),Vector2(-22,-19),Vector2(1,-11),Vector2(18,-44),Vector2(37,-66),Vector2(-15,-88),Vector2(0,-118)])
		1:
			_path(8,[-12,19,0,10,13,4,16,-4,19,-19])
			_basin(0,11,12)
			_path(6,[-6,12,-24,7,-31,-6,-49,-14,-55,-30,-44,-46,-39,-61,-25,-70,-8,-59])
			_basin(-44,-46,12)
			_path(6.4,[19,-19,33,-29,48,-34,53,-49,44,-62,27,-66,13,-55,-8,-59])
			_basin(19,-19,9)
			_basin(45,-56,10)
			_basin(-8,-59,12)
			_path(6,[-8,-59,2,-70,3,-81,0,-94,2,-105])
			_basin(0,-94,17)
			_path(8,[-42,-106,-31,-113,-15,-108,2,-105,20,-108,34,-115,42,-106])
			for side in [-1,1]:
				_basin(side*42,-106,11)
			musters=PackedVector2Array([Vector2(-29,-5),Vector2(-44,-46),Vector2(20,-20),Vector2(46,-50),Vector2(-8,-59),Vector2(2,-93),Vector2(-42,-106),Vector2(42,-106)])
		2:
			_basin(0,10,13)
			_path(6,[0,12,-11,6,-14,-5,-14,-16,-11,-26,3,-32,19,-37,20,-48,20,-55,32,-66,24,-74,5,-76,5,-86,-5,-94,-23,-91,-40,-99,-39,-110,-27,-116,-27,-126,-22,-133,-1,-136,9,-144,-6,-153,-8,-160,-8,-166,-13,-175])
			_path(4.5,[-11,-26,-22,-33,-32,-31,-38,-39])
			_path(5,[19,-37,32,-31,43,-40])
			_path(5,[-39,-110,-51,-106,-60,-113])
			_path(4.3,[-5,-94,8,-102,3,-112,-10,-111])
			for gate:Vector2 in PASSES:
				_basin(gate.x,gate.y+7,9.5)
				musters.append(gate+Vector2(0,7))
			for camp in [Vector2(-38,-39),Vector2(43,-40),Vector2(-60,-113),Vector2(-10,-111)]:
				_basin(camp.x,camp.y,7)
				musters.append(camp)
		3:
			_path(6.5,[-46,3,-40,13,-25,16,0,7,16,12,29,11,39,3])
			_basin(0,12,11)
			for x in BRIDGES:
				_segment(Vector2(x,4),Vector2(x,-14),2.85)
			_path(6,[-46,-13,-50,-24,-43,-34,-51,-49,-62,-60,-55,-76,-43,-81])
			_path(7,[0,-14,4,-24,-4,-37,-19,-47,-18,-62,-3,-70,5,-82,-3,-99,-14,-108])
			_path(6,[39,-13,32,-24,36,-36,48,-46,49,-63,37,-78,45,-94,34,-104])
			_path(4.5,[-43,-34,-31,-29,-21,-37,-19,-47])
			_path(5,[5,-82,16,-91,29,-83,37,-78])
			for camp in [Vector2(-43,-34),Vector2(48,-46),Vector2(-3,-70),Vector2(-43,-81),Vector2(34,-104),Vector2(-14,-108),Vector2(49,-63)]:
				_basin(camp.x,camp.y,10)
				musters.append(camp)
func _siege_x(z:float)->float:
	return 19*smoothstep(22,48,-z)-35*smoothstep(49,88,-z)+16*smoothstep(91,120,-z)
func _path(r:float,points:Array)->void:
	var knots:=PackedVector2Array()
	for i in range(0,points.size(),2):
		knots.append(Vector2(points[i],points[i+1]))
	for i in range(knots.size()-1):
		var a:=knots[i]
		var b:=knots[i+1]
		var count:=ceili(a.distance_to(b)/2.5)
		var last:=a
		for j in range(1,count+1):
			var next:=a.cubic_interpolate(b,knots[maxi(0,i-1)],knots[mini(i+2,knots.size()-1)],float(j)/count)
			var width:=r*(1.0+0.13*sin(next.y*0.21+next.x*0.13)+0.08*cos(next.x*0.41))
			_segment(last,next,width)
			last=next
func _basin(x:float,z:float,r:float)->void:
	var center:=Vector2(x,z)
	_segment(center,center,r)
func _segment(a:Vector2,b:Vector2,r:float)->void:
	var index:=lanes.size()
	lanes.append(Vector4(a.x,a.y,b.x,b.y))
	widths.append(r)
	var margin:=r+12
	for z in range(maxi(-OZ,floori(minf(a.y,b.y)-margin)),mini(WIDTH-OZ,ceili(maxf(a.y,b.y)+margin))):
		for x in range(maxi(-OX,floori(minf(a.x,b.x)-margin)),mini(WIDTH-OX,ceili(maxf(a.x,b.x)+margin))):
			var i:=(z+OZ)*WIDTH+x+OX
			var q:=Vector2(x,z)
			var d:=q.distance_to(Geometry2D.get_closest_point_to_segment(q,a,b) if a!=b else a)
			if d>r+11:
				continue
			if r-d>_clearance[i]:
				_clearance[i]=r-d
				_nearest[i]=index
			if a!=b:
				_trail[i]=minf(_trail[i],d-minf(3.8,r*0.46))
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
	var ridge:=0.5+0.25*cos(x*0.113+z*0.072)+0.25*sin(z*0.155-x*0.069)
	var shelf:=sin(z*0.48+x*0.33)*0.65+cos(x*0.58-z*0.16)*0.55
	var rise:=minf(d*1.6,2.5)+(3.4+ridge*13+shelf)*smoothstep(0,10,d)
	if stage<2:
		rise*=smoothstep(0,9,absf(z+132))
		if z<-126:
			rise*=smoothstep(19,32,absf(x))
	if stage==3:
		rise*=smoothstep(5.6,12,absf(z-river_z(x)))
	if stage==2:
		rise*=smoothstep(-179,-167,z)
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
	var edge:=(1.0-smoothstep(69,81,absf(x)))*(1.0-smoothstep(17,34,z))
	edge*=smoothstep(-127,-110,z) if stage<2 else smoothstep(-176,-163,z)
	if edge<=0 and stage!=3:
		return 0
	var h:=0.0
	match stage:
		0:
			h=7.6*_hill(x,z,-19,-18,20,22)+5.6*_hill(x,z,29,-54,31,31)
			h+=1.75*_hill(x,z,-13,-90,38,34)-1.2*_hill(x,z,13,-8,15,13)
		1:
			h=8.2*_hill(x,z,19,-19,19,21)+6.8*_hill(x,z,-44,-46,30,36)
			h-=2.4*_hill(x,z,0,-94,24,24)
			h+=1.4*sin(x*0.18)*cos(z*0.16)*smoothstep(-69,-22,z)
		2:
			var foothills:=(1.0+sin(z*0.21+x*0.05))*2.6*smoothstep(5,20,absf(x-road))
			h=foothills+3.4*(1.0+cos((z+38)*PI/32))*0.5
		3:
			h=8.8*_hill(x,z,-48,-59,33,47)+6.7*_hill(x,z,43,-89,32,39)
			h+=4.6*_hill(x,z,35,-31,24,17)-1.6*_hill(x,z,0,-35,12,25)
			var bank:=absf(z-river_z(x))
			var channel:=1.0-smoothstep(3.2,6.3+sin(x*0.27),bank)
			if bank<8:
				return lerpf(h*edge,-1.36*smoothstep(3.0,5.0,_bridge_distance(x)),channel)
	return (h+smoothstep(15,41,-z)*(sin(z*0.081+x*0.064)*1.4+cos(x*0.083-z*0.045)))*edge
func river_z(x:float)->float:
	var bend:=sin(x*0.094)*3.6+sin(x*0.208)*1.2
	return FORD_Z+bend*smoothstep(4,14,_bridge_distance(x))
func _bridge_distance(x:float)->float:
	return minf(absf(x),minf(absf(x-BRIDGES[0]),absf(x-BRIDGES[2])))
func road_x(z:float)->float:
	var row:=clampf(z+OZ,0,WIDTH-2)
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
	var x:=clampf(p.x+OX,0.0,WIDTH-1.001)
	var z:=clampf(p.z+OZ,0.0,WIDTH-1.001)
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
func mesh(material:Material)->ArrayMesh:
	var vertices:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var uvs:=PackedVector2Array()
	var indices:=PackedInt32Array()
	for row in WIDTH:
		for col in WIDTH:
			var i:=row*WIDTH+col
			vertices.append(Vector3(col-OX,_elevations[i],row-OZ))
			var slope:=_surface[i]
			normals.append(Vector3(-slope.x,1,-slope.z).normalized())
			uvs.append(Vector2(col,row)/float(WIDTH-1))
			if col<WIDTH-1 and row<WIDTH-1:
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
			_add(sign_x*32.5,-132.0,55,5.5,9.5)
			for x in [6.7,19.0,34.0]:
				_add(sign_x*x,-129.3,2.9,1.7,9.6)
			_add(sign_x*7,-128.1,1.6,1.6,2.2)
			_add(sign_x*10.7,-128.7,0.4,0.4,11.25)
			for i in 2:
				_add(sign_x*15,-140.5-i*8.4,11,6.4,7)
	if stage==0:
		_add(0,-132.0,10,1.2,8,true)
		_crosswall(9,-54,12)
		_crosswall(-24,-92,13)
	if stage==1:
		_crosswall(-52,-41,10)
		_crosswall(49,-56,8)
		_crosswall(9,-75,7)
	if stage==2:
		for gate in PASSES:
			var left:float=gate.x-HALF_PORT
			var right:float=gate.x+HALF_PORT
			_crosswall((left-80)*0.5,gate.y,left+80)
			_crosswall((right+80)*0.5,gate.y,80-right)
			_add(gate.x,gate.y,HALF_PORT*2,1,4,true)
	if stage==3:
		_crosswall(-52,-35,10)
		_crosswall(42,-54,9)
		_crosswall(-11,-64,8)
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
	p.x=clampf(p.x,-78,78)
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
func prepare_routes()->void:
	if _revision==opened:
		return
	if _revision>=0:
		for door in doors:
			for z in range(floori(door.position.z)-1,ceili(door.end.z)+2):
				for x in range(floori(door.position.x)-1,ceili(door.end.x)+2):
					_nav.set_point_solid(Vector2i(x,z),not _free(x,z,0.72))
		_steps.clear()
		_revision=opened
		return
	_nav.region=Rect2i(-78,Z_MIN,157,Z_MAX-Z_MIN+1)
	_nav.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_nav.default_estimate_heuristic=AStarGrid2D.HEURISTIC_OCTILE
	_nav.update()
	for z in range(Z_MIN,Z_MAX+1):
		for x in range(-78,79):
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
func clear_line(p:Vector3,target:Vector3)->bool:
	var count:=ceili(Vector2(target.x-p.x,target.z-p.z).length()/0.45)
	for j in range(1,count):
		var q:=p.lerp(target,float(j)/count)
		if not _free(q.x,q.z,0.64):
			return false
	return true
func waypoint(p:Vector3,target:Vector3,guide:=false,formation:=false)->Vector3:
	if p.distance_squared_to(target)<1.0 or (guide and (not formation or p.distance_squared_to(target)<625) and clear_line(p,target)):
		return target
	if _revision!=opened:
		prepare_routes()
	var start:=_cell(p)
	var end:=_cell(target)
	if start==end or not _nav.is_in_boundsv(start) or not _nav.is_in_boundsv(end):
		return target
	var key:=Vector4i(start.x,start.y,end.x,end.y)
	if not guide and _steps.has(key):
		return _steps[key]
	var path:=_nav.get_id_path(start,end)
	if path.size()<2:
		if not guide or formation:
			_steps[key]=at(start.x,start.y)
			return _steps[key]
		return target
	if _steps.size()>8192:
		_steps.clear()
	if guide:
		var ahead:=mini(10,path.size()-1) if formation else path.size()-1
		for i in range(ahead,0,-1):
			var node:=at(path[i].x,path[i].y)
			if clear_line(p,node):
				return node
	for i in range(path.size()-1):
		var next:=path[i+1]
		_steps[Vector4i(path[i].x,path[i].y,end.x,end.y)]=at(next.x,next.y)
	return _steps[key]
