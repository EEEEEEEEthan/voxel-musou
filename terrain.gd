extends RefCounted
const WIDTH:=577
const LIMIT:=235
const PASSES:=[Vector2(-14,-12),Vector2(36,-91),Vector2(11,-161),Vector2(-51,-234),Vector2(-8,-461)]
const BRIDGES:=[-87,0,82]
const FORD_Z:=-6
const HALF_PORT:=4.5
const OX:=288
const OZ:=496
const Z_MIN:=-488
const Z_MAX:=48
class Fort:
	const MAX_HP:=475.0
	const INTERVAL:=32.0
	const CAPTURE:=2.25
	var title:String
	var flag:Vector3
	var gate:Vector3
	var hp:=MAX_HP
	var capture:=0.0
	var ally:=false
	var timer:float
	var station:int
	var smash:=0.0
	var sortie:=0.0
	var full:=false
	func _init(label:String,x:float,z:float,sector:int)->void:
		title=label
		flag=Vector3(x,0,z)
		gate=flag+Vector3.BACK*10
		station=sector
	func snapshot()->Array:
		return [hp,capture,ally,timer,smash,sortie,full]
	func restore(row:Array)->void:
		hp=row[0]
		capture=row[1]
		ally=row[2]
		timer=row[3]
		smash=row[4]
		sortie=row[5]
		full=row[6]
var forts:Array[Fort]=[]
var stockade_walls:Array[AABB]=[]
var cavalry:=PackedVector2Array()
var archers:=PackedVector2Array()
var musters:=PackedVector2Array()
var lanes:Array[Vector4]=[]
var widths:=PackedFloat32Array()
var _clearance:=PackedFloat32Array()
var _nearest:=PackedInt32Array()
var _trail:=PackedFloat32Array()
var _nav:=AStarGrid2D.new()
var _revision:=-1
var _steps:Dictionary[Vector4i,Vector3]={}
var _guides:Dictionary[Vector4i,Vector3]={}
var _ranks:Dictionary[Vector4i,Vector3]={}
var _from:=Vector3.INF
var _to:=Vector3.INF
var _hint:=Vector3.ZERO
var stage:int
var opened:=0
var walls:Array[AABB]=[]
var doors:Array[AABB]=[]
var _cells:Dictionary[Vector2i,Array]={}
var _elevations:=PackedFloat32Array()
var _surface:=PackedVector3Array()
var _roads:=PackedFloat32Array()
var _erosion:=FastNoiseLite.new()
static var _baked:Dictionary={}
func _init(mission:int)->void:
	stage=mission
	_erosion.seed=3204+stage*103
	_erosion.frequency=0.044
	_erosion.fractal_octaves=4
	_layout()
	if _baked.has(stage):
		var cached:Array=_baked[stage]
		_roads=cached[0]
		_elevations=cached[1]
		_surface=cached[2]
		_defenses()
		return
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
			var noise:=_erosion.get_noise_2d(x,z)
			var edge:=margin_at(x,z)
			var rim:=smoothstep(0,7,-edge)
			var texture:=noise*(0.88+rim*9)+_erosion.get_noise_2d(x*3.7,z*3.7)*(0.18+rim*2.6)
			if stage<2:
				texture*=smoothstep(-433,-416,z)
			if stage==3:
				texture*=smoothstep(6,16,absf(z-river_z(x)))
			if stage==2:
				texture*=smoothstep(-483,-467,z)
			_elevations[row*WIDTH+col]=_relief(x,z,_roads[row])+_cliff(x,z)+texture
	for fort in forts:
		var center:=fort.flag
		var level:=_elevations[_index(center.x,center.z)]
		for dz in range(-17,18):
			for dx in range(-17,18):
				var i:=_index(center.x+dx,center.z+dz)
				var edge:=maxi(abs(dx),abs(dz))
				_elevations[i]=lerpf(level,_elevations[i],smoothstep(11,17,edge))
	for row in range(1,WIDTH-1):
		for col in range(1,WIDTH-1):
			var i:=row*WIDTH+col
			var slope:=Vector3((_elevations[i+1]-_elevations[i-1])*0.5,0,(_elevations[i+WIDTH]-_elevations[i-WIDTH])*0.5)
			slope.y=_speed(col-OX,row-OZ,_roads[row])
			_surface[i]=slope
	_baked[stage]=[_roads,_elevations,_surface]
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
			_path(12,[-24,31,-13,21,0,9,0,-10,0,-23])
			_basin(0,17,20)
			_path(8,[-4,9,-28,8,-48,-2,-41,-15,-30,-23,-19,-18])
			_basin(-19,-18,8)
			_path(4.2,[-19,-18,-14,-11,-6,-9,0,-12])
			for z in range(-22,-438,-2):
				_segment(Vector2(_siege_x(z),z),Vector2(_siege_x(z-2),z-2),11+3.6*cos(z*0.084))
			_basin(39,-76,24)
			_basin(-43,-184,28)
			_basin(0,-267,27)
			_path(8,[39,-76,66,-85,89,-110,80,-137,48,-148,11,-138,-26,-155])
			_path(7,[-43,-184,-84,-196,-93,-215,-74,-245,-44,-247,0,-260])
			_basin(61,-324,29)
			_path(9,[0,-269,-37,-292,-49,-324,-35,-355,3,-377,22,-392])
			_path(8,[0,-428,0,-442,0,-455])
			_basin(0,-455,10)
			_fort("西麓砦",-55,-29,-46,-2)
			_fort("云台砦",72,-107,47,-80)
			_fort("落雁砦",-75,-204,-50,-179)
			_fort("关前砦",34,-418,20,-393)
			archers=PackedVector2Array([Vector2(15,-48),Vector2(41,-102),Vector2(-47,-208),Vector2(63,-340)])
			musters=PackedVector2Array([Vector2(-31,-4),Vector2(-22,-19),Vector2(33,-60),Vector2(37,-72),Vector2(80,-132),Vector2(-43,-184),Vector2(0,-265),Vector2(-84,-230),Vector2(-47,-318),Vector2(63,-317),Vector2(1,-412)])
			cavalry=PackedVector2Array([Vector2(0,-26),Vector2(-43,-185),Vector2(3,-406)])
		1:
			_path(10,[-12,19,0,10,13,4,16,-4,19,-19])
			_basin(0,17,20)
			_path(9,[-6,12,-34,4,-52,-21,-88,-34,-103,-64,-86,-94,-81,-124,-55,-143,-15,-118])
			_basin(-86,-94,21)
			_path(10,[19,-19,56,-36,92,-64,112,-101,86,-126,54,-135,26,-109,-15,-118])
			_basin(19,-19,10)
			_basin(86,-126,20)
			_basin(-15,-118,24)
			_path(8,[-15,-118,3,-142,7,-173,-6,-188,-49,-212,-65,-248,-52,-282,-11,-311,0,-361,2,-380])
			_basin(0,-361,22)
			_basin(-65,-245,23)
			_path(9,[-6,-188,31,-214,69,-230,88,-267,56,-296,14,-291,-11,-311])
			_path(10,[-131,-391,-97,-415,-55,-382,2,-380,54,-388,106,-410,131,-391])
			for side in [-1,1]:
				_basin(side*131,-391,19)
			_fort("前锋砦",-38,-24,-28,6)
			_fort("苍松砦",-120,-116,-93,-85)
			_fort("白狼砦",80,-87,96,-65)
			_fort("北山砦",-89,-274,-63,-245)
			archers=PackedVector2Array([Vector2(-84,-33),Vector2(61,-39),Vector2(-12,-123),Vector2(-7,-330)])
			musters=PackedVector2Array([Vector2(-45,-15),Vector2(-86,-94),Vector2(28,-24),Vector2(101,-96),Vector2(-15,-118),Vector2(2,-355),Vector2(-131,-391),Vector2(131,-391),Vector2(-65,-245),Vector2(84,-259),Vector2(-54,-140),Vector2(56,-134)])
			cavalry=PackedVector2Array([Vector2(-99,-67),Vector2(108,-99),Vector2(1,-176)])
		2:
			_basin(0,17,20)
			_path(9,[0,12,-11,6,-14,-5,-14,-16,-29,-39,-17,-57,10,-61,34,-72,36,-91,36,-105,63,-127,49,-149,11,-151,11,-166,-10,-183,-45,-177,-81,-196,-78,-211,-51,-226,-51,-239,-42,-258,1,-261,24,-278,68,-291,91,-317,88,-356,45,-372,22,-411,-3,-439,-8,-461,-8,-473,-13,-484])
			_path(7,[24,-278,-19,-303,-39,-343,-16,-371,27,-378,45,-372])
			_basin(88,-345,24)
			_path(7,[-17,-57,-41,-69,-64,-62,-78,-79])
			_path(7,[34,-72,66,-59,85,-78])
			_path(7,[-78,-211,-103,-201,-119,-218])
			_path(7,[-10,-183,17,-197,10,-222,-20,-214])
			for gate:Vector2 in PASSES:
				_basin(gate.x,gate.y+11,14)
				musters.append(gate+Vector2(0,11))
			for camp in [Vector2(-78,-79),Vector2(85,-78),Vector2(-119,-218),Vector2(-20,-214)]:
				_basin(camp.x,camp.y,12)
				musters.append(camp)
			_fort("伏牛砦",-5,-42,-23,-25,1)
			_fort("古寺砦",26,-131,46,-114,2)
			_fort("驿前砦",-46,-205,-48,-179,3)
			_fort("津口砦",55,-408,46,-372,4)
			archers=PackedVector2Array([Vector2(11,-62),Vector2(62,-127),Vector2(-81,-199),Vector2(74,-360)])
			cavalry=PackedVector2Array([Vector2(-27,-40),Vector2(50,-143),Vector2(90,-347)])
		3:
			_path(10,[-87,3,-74,24,-42,26,0,12,32,25,62,22,82,3])
			_basin(0,20,19)
			for x in BRIDGES:
				_segment(Vector2(x,4),Vector2(x,-14),3.65)
			_path(9,[-87,-13,-100,-32,-87,-65,-106,-93,-128,-120,-112,-152,-87,-166,-100,-214,-152,-255,-145,-303,-101,-330])
			_path(10,[0,-14,9,-47,-8,-75,-40,-96,-37,-129,-6,-143,10,-165,-4,-201,-29,-224,-27,-278,6,-309,-11,-350,-64,-371])
			_path(9,[82,-13,64,-46,74,-72,96,-93,99,-128,76,-159,92,-195,69,-211,83,-255,132,-281,149,-328,113,-366])
			_path(6,[-87,-65,-63,-57,-44,-73,-40,-96])
			_path(7,[10,-165,33,-188,58,-171,76,-159])
			_path(7,[-100,-214,-69,-239,-29,-224])
			_path(7,[6,-309,42,-328,93,-305,132,-281])
			cavalry=PackedVector2Array([Vector2(-98,-39),Vector2(6,-40),Vector2(140,-311)])
			for camp in [Vector2(-87,-65),Vector2(96,-93),Vector2(-6,-143),Vector2(-101,-330),Vector2(113,-366),Vector2(-64,-371),Vector2(99,-128),Vector2(95,-269),Vector2(-72,-235)]:
				_basin(camp.x,camp.y,18)
				musters.append(camp)
			_fort("渡头砦",36,-57,8,-33)
			_fort("赤壁砦",-129,-87,-91,-64)
			_fort("井东砦",121,-114,90,-82)
			_fort("龙坡砦",-57,-302,-27,-265)
			archers=PackedVector2Array([Vector2(-91,-60),Vector2(0,-62),Vector2(65,-46),Vector2(104,-271)])
	for point in cavalry:
		_basin(point.x,point.y,15)
	for point in archers:
		_basin(point.x,point.y,9)
func _fort(label:String,x:float,z:float,approach_x:float,approach_z:float,sector:=-1)->void:
	var fort:=Fort.new(label,x,z,sector)
	fort.timer=6.0+forts.size()*2.0
	forts.append(fort)
	_basin(x,z,16)
	_path(7,[approach_x,approach_z,x,z+16,x,z])
func _siege_x(z:float)->float:
	return 39*smoothstep(24,77,-z)-82*smoothstep(97,173,-z)+43*smoothstep(199,251,-z)+61*smoothstep(264,322,-z)-61*smoothstep(348,420,-z)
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
			var width:=maxf(3.8,r*(1.0+0.19*sin(next.y*0.21+next.x*0.13)+0.22*_erosion.get_noise_2dv(next*2.5)))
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
		rise*=smoothstep(0,9,absf(z+442))
		if z<-436:
			rise*=smoothstep(19,32,absf(x))
	if stage==3:
		rise*=smoothstep(5.6,12,absf(z-river_z(x)))
	if stage==2:
		rise*=smoothstep(-490,-475,z)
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
	var edge:=(1.0-smoothstep(192,215,absf(x)))*(1.0-smoothstep(25,47,z))
	edge*=smoothstep(-437,-414,z) if stage<2 else smoothstep(-485,-465,z)
	if edge<=0 and stage!=3:
		return 0
	var h:=0.0
	match stage:
		0:
			h=12.2*_hill(x,z,61,-321,90,93)+7.6*_hill(x,z,-19,-18,20,22)+5.6*_hill(x,z,65,-104,64,67)
			h+=9.5*_hill(x,z,-58,-189,72,60)-1.2*_hill(x,z,13,-8,15,13)
		1:
			h=14*_hill(x,z,72,-249,84,99)+8.2*_hill(x,z,19,-19,19,21)+14.8*_hill(x,z,-86,-94,65,73)
			h-=2.4*_hill(x,z,0,-361,36,36)
			h+=1.4*sin(x*0.18)*cos(z*0.16)*smoothstep(-69,-22,z)
		2:
			var foothills:=(1.0+sin(z*0.21+x*0.05))*2.6*smoothstep(5,20,absf(x-road))
			h=foothills+3.4*(1.0+cos((z+38)*PI/32))*0.5
		3:
			h=12*_hill(x,z,-135,-291,100,126)+9*_hill(x,z,113,-309,80,110)+8.8*_hill(x,z,-99,-121,70,89)+6.7*_hill(x,z,87,-181,69,82)
			h+=4.6*_hill(x,z,72,-58,40,39)-1.6*_hill(x,z,0,-35,12,25)
			var bank:=absf(z-river_z(x))
			var channel:=1.0-smoothstep(3.2,6.3+sin(x*0.27),bank)
			if bank<8:
				return lerpf(h*edge,-1.36*smoothstep(3.8,5.6,_bridge_distance(x)),channel)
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
	for i in forts.size():
		var fort:=forts[i]
		var x:=fort.flag.x
		var z:=fort.flag.z
		fort.flag=at(x,z)
		fort.gate=at(x,z+10)
		stockade_walls.append(_add(x,z-10,23,1.2,4))
		for side in [-1,1]:
			stockade_walls.append(_add(x+side*11,z,1.2,20,4))
			stockade_walls.append(_add(x+side*7.75,z+10,7.5,1.2,4))
		_add(x,z+10,8,1.2,4,false,-2-i)
	if stage<2:
		for sign_x in [-1,1]:
			_add(sign_x*32.5,-442.0,55,5.5,9.5)
			for x in [6.7,19.0,34.0]:
				_add(sign_x*x,-439.3,2.9,1.7,9.6)
			_add(sign_x*7,-438.1,1.6,1.6,2.2)
			_add(sign_x*10.7,-438.7,0.4,0.4,11.25)
			for i in 2:
				_add(sign_x*15,-450.5-i*8.4,11,6.4,7)
	if stage==0:
		_add(0,-442.0,10,1.2,8,true)
		_crosswall(29,-80,12)
		_crosswall(-54,-190,13)
	if stage==1:
		_crosswall(-99,-89,10)
		_crosswall(96,-128,8)
		_crosswall(14,-159,7)
	if stage==2:
		for gate in PASSES:
			var left:float=gate.x-HALF_PORT
			var right:float=gate.x+HALF_PORT
			_crosswall((left-LIMIT)*0.5,gate.y,left+LIMIT)
			_crosswall((right+LIMIT)*0.5,gate.y,LIMIT-right)
			_add(gate.x,gate.y,HALF_PORT*2,1,4,true)
	if stage==3:
		_crosswall(-97,-65,10)
		_crosswall(88,-106,9)
		_crosswall(-20,-138,8)
func _crosswall(x:float,z:float,w:float)->void:
	var wall:=_add(x,z,w,0.9,3.2)
	walls.append(wall)
func _add(x:float,z:float,w:float,d:float,h:float,door:=false,fort_id:=-1)->AABB:
	var box:=AABB(Vector3(x-w*0.5,height(Vector3(x,0,z)),z-d*0.5),Vector3(w,h,d))
	var index:=doors.size() if door else fort_id
	if door:
		doors.append(box)
	for row in range(floori((box.position.z-1)/4),floori((box.end.z+1)/4)+1):
		for col in range(floori((box.position.x-1)/4),floori((box.end.x+1)/4)+1):
			var key:=Vector2i(col,row)
			if not _cells.has(key):
				_cells[key]=[]
			_cells[key].append([box,index])
	return box
func _clear_routes()->void:
	_steps.clear()
	_guides.clear()
	_ranks.clear()
	_from=Vector3.INF
func refresh_fort(index:int)->void:
	_clear_routes()
	if _revision<0:
		return
	var gate:=forts[index].gate
	for z in range(int(gate.z)-2,int(gate.z)+3):
		for x in range(int(gate.x)-5,int(gate.x)+6):
			_nav.set_point_solid(Vector2i(x,z),not _free(x,z,0.72))
func _passable(index:int)->bool:
	return index<opened if index>=0 else index<-1 and forts[-index-2].hp<=0
func blocked(p:Vector3)->bool:
	var ground:=height(p)
	if p.y<=ground:
		return true
	var key:=Vector2i(floori(p.x/4),floori(p.z/4))
	if _cells.has(key):
		for item in _cells[key]:
			if _passable(item[1]):
				continue
			var box:AABB=item[0]
			if p.x>=box.position.x and p.x<=box.end.x and p.z>=box.position.z and p.z<=box.end.z and p.y<=ground+box.size.y:
				return true
	return false
func constrain(p:Vector3,radius:float)->Vector3:
	p.x=clampf(p.x,-LIMIT,LIMIT)
	p.z=clampf(p.z,Z_MIN,Z_MAX)
	p=_shore(p,radius)
	var key:=Vector2i(floori(p.x/4),floori(p.z/4))
	if _cells.has(key):
		for item in _cells[key]:
			if _passable(item[1]):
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
			if _passable(item[1]):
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
		_clear_routes()
		_revision=opened
		return
	_nav.region=Rect2i(-LIMIT,Z_MIN,LIMIT*2+1,Z_MAX-Z_MIN+1)
	_nav.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_nav.default_estimate_heuristic=AStarGrid2D.HEURISTIC_OCTILE
	_nav.update()
	for z in range(Z_MIN,Z_MAX+1):
		for x in range(-LIMIT,LIMIT+1):
			var cell:=Vector2i(x,z)
			_nav.set_point_solid(cell,not _free(x,z,0.72))
			_nav.set_point_weight_scale(cell,1.0 if trail_at(x,z)<=0 else 1.35)
	_clear_routes()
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
func contact_open(p:Vector3,target:Vector3)->bool:
	var mid:=(p+target)*0.5
	if _cells.has(Vector2i(floori(mid.x/4),floori(mid.z/4))):
		return clear_line(p,target)
	return margin_at(mid.x,mid.z)>0
func clear_line(p:Vector3,target:Vector3)->bool:
	var count:=ceili(Vector2(target.x-p.x,target.z-p.z).length()/0.45)
	for j in range(1,count):
		var q:=p.lerp(target,float(j)/count)
		if not _free(q.x,q.z,0.64):
			return false
	return true
func waypoint(p:Vector3,target:Vector3,guide:=false,formation:=false)->Vector3:
	if _revision!=opened:
		prepare_routes()
	if guide and not formation:
		if p==_from and target==_to:
			return _hint
		_hint=_route(p,target,true,false)
		_from=p
		_to=target
		return _hint
	return _route(p,target,guide,formation)
func _route(p:Vector3,target:Vector3,guide:bool,formation:bool)->Vector3:
	var dist:=p.distance_squared_to(target)
	if dist<1.0 or (guide and dist<(625 if formation else 56*56) and clear_line(p,target)):
		return target
	var start:=_cell(p)
	var end:=_cell(target)
	if start==end or not _nav.is_in_boundsv(start) or not _nav.is_in_boundsv(end):
		return target
	var key:=Vector4i(start.x,start.y,end.x,end.y)
	var cache:=_ranks if formation else (_guides if guide else _steps)
	if cache.has(key):
		var cached:Vector3=cache[key]
		if not guide or clear_line(p,cached):
			return cached
	if _steps.size()+_guides.size()+_ranks.size()>8192:
		_clear_routes()
	var path:=_nav.get_id_path(start,end)
	if path.size()<2:
		cache[key]=at(start.x,start.y) if not guide or formation else target
		return cache[key]
	if guide:
		var ahead:=mini(10 if formation else 48,path.size()-1)
		var step:=1 if formation else 4
		for i in range(ahead,0,-step):
			var node:=at(path[i].x,path[i].y)
			if clear_line(p,node):
				cache[key]=node
				return node
		cache[key]=at(path[1].x,path[1].y)
		return cache[key]
	for i in range(path.size()-1):
		var next:=path[i+1]
		_steps[Vector4i(path[i].x,path[i].y,end.x,end.y)]=at(next.x,next.y)
	return _steps[key]
