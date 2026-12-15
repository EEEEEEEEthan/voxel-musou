extends Node3D
const CombatMove=preload("res://moves.gd")
enum {LIU,GUAN,ZHANG,ENEMY,ZHAO}
enum {YAW,BOW,BANK,ARC,LIFT,STEP,LEFT_ARC,LEFT_LIFT}
const COLORS:=[Color("50caff"),Color("33fdbd"),Color("ff7038"),Color("ff4028"),Color("9baaff")]
const LENGTH:=[1.54,2.51,2.58,2.46,2.69]
const TEMPO:=[
	[0.18,0.21,0.248,0.18,0.255,0.246,0.21,0.278,0.245,0.09,0.17,0.22],
	[0.203,0.179,0.268,0.189,0.261,0.246,0.207,0.22,0.282,0.09,0.176,0.18],
	[0.261,0.216,0.285,0.297,0.275,0.244,0.29,0.22,0.291,0.09,0.211,0.286],
	[0.21,0.21,0.21,0.21,0.255,0.255,0.255,0.255,0.255,0.09,0.18,0.22],
	[0.254,0.208,0.264,0.195,0.282,0.192,0.277,0.22,0.25,0.09,0.18,0.204]
]
# 每行六轨：胸转、俯仰、侧倾、道具横角、仰角、步法；刘备另有左手两轨。
# 角度轨三值为蓄势、亮相、随动。步法三值为领步、腾空、回旋。序：四轻、直重、四派生、弹反、反击、无双。
const WINGS:=[
	[Vector3(-47,18,74),Vector3(5,-18,-9),Vector3(12,-9,-18),Vector3(98,18,-39),Vector3(41,4,-23),Vector3(0.27,0,0),Vector3(-22,-113,-135),Vector3(46,14,32)],
	[Vector3(52,-32,-74),Vector3(-16,-8,9),Vector3(-17,14,7),Vector3(11,121,77),Vector3(54,-4,8),Vector3(-0.33,0.08,0),Vector3(-97,-25,17),Vector3(-17,7,63)],
	[Vector3(17,-6,24),Vector3(-7,-28,-15),Vector3(15,-6,-13),Vector3(123,-13,-47),Vector3(-16,18,48),Vector3(0.42,0,0),Vector3(-92,11,27),Vector3(62,-2,-19)],
	[Vector3(-66,8,57),Vector3(-23,7,-12),Vector3(-14,14,-6),Vector3(-22,14,117),Vector3(44,5,-11),Vector3(-0.24,0.28,1),Vector3(43,-30,-108),Vector3(-17,2,24)],
	[Vector3(-23,9,22),Vector3(16,-29,-33),Vector3(4,9,-8),Vector3(52,-5,37),Vector3(74,5,-17),Vector3(0.36,0,0),Vector3(-87,-12,-58),Vector3(69,21,-25)],
	[Vector3(49,-20,-61),Vector3(-21,1,15),Vector3(-18,-9,21),Vector3(53,126,91),Vector3(-8,11,34),Vector3(-0.28,0.38,0),Vector3(-43,-18,-7),Vector3(-13,21,83)],
	[Vector3(-60,28,106),Vector3(-11,-25,-4),Vector3(21,8,-22),Vector3(109,31,-41),Vector3(9,-12,16),Vector3(0.41,0,1),Vector3(23,-57,-137),Vector3(52,37,13)],
	[Vector3(9,-8,-38),Vector3(-25,-33,3),Vector3(-18,6,13),Vector3(4,-13,130),Vector3(-10,3,34),Vector3(-0.46,0,0),Vector3(36,-4,-111),Vector3(8,4,-8)],
	[Vector3(60,-12,-80),Vector3(18,-32,-41),Vector3(19,-4,-20),Vector3(14,-20,63),Vector3(73,25,-32),Vector3(0.33,0.63,-1),Vector3(-21,14,-11),Vector3(61,-8,-15)],
	[Vector3(-28,6,35),Vector3(-14,-6,11),Vector3(17,-8,-12),Vector3(-44,10,82),Vector3(34,42,13),Vector3(-0.2,0,0),Vector3(47,-15,-102),Vector3(50,15,28)],
	[Vector3(-39,5,55),Vector3(-12,-27,-16),Vector3(7,12,-12),Vector3(-12,-14,113),Vector3(65,15,-13),Vector3(0.44,0.15,0),Vector3(23,24,-109),Vector3(-8,1,51)],
	[Vector3(-62,12,63),Vector3(-19,8,-23),Vector3(25,-17,22),Vector3(-34,29,118),Vector3(-11,28,-2),Vector3(-0.31,0.77,2),Vector3(38,-7,-117),Vector3(55,-10,24)]
]
const MOON:=[
	[Vector3(-36,57,119),Vector3(2,-11,-15),Vector3(-8,7,17),Vector3(109,52,34),Vector3(13,3,-9),Vector3(-0.26,0,0)],
	[Vector3(119,63,-31),Vector3(-17,-21,9),Vector3(14,-17,-8),Vector3(46,64,124),Vector3(-10,7,41),Vector3(0.32,0,0)],
	[Vector3(12,44,69),Vector3(14,-20,-31),Vector3(-6,-9,14),Vector3(91,51,54),Vector3(71,7,-16),Vector3(-0.42,0,0)],
	[Vector3(-74,67,129),Vector3(-18,-8,7),Vector3(16,-11,-23),Vector3(91,59,82),Vector3(-11,2,19),Vector3(0.31,0.17,1)],
	[Vector3(-15,56,102),Vector3(13,-24,-37),Vector3(21,6,-14),Vector3(117,52,32),Vector3(59,4,-12),Vector3(-0.37,0,0)],
	[Vector3(84,52,6),Vector3(-26,-7,15),Vector3(12,-15,-17),Vector3(38,59,89),Vector3(-15,19,73),Vector3(0.26,0.16,0)],
	[Vector3(-58,64,147),Vector3(-18,-29,-7),Vector3(-12,14,19),Vector3(102,56,33),Vector3(4,-9,7),Vector3(-0.38,0,1)],
	[Vector3(137,60,-44),Vector3(11,-15,-28),Vector3(-11,-16,19),Vector3(33,65,106),Vector3(46,8,-11),Vector3(0.39,0,-1)],
	[Vector3(-41,42,65),Vector3(22,-24,-43),Vector3(-13,9,-17),Vector3(79,44,51),Vector3(76,6,-18),Vector3(-0.4,0.52,0)],
	[Vector3(8,45,77),Vector3(-17,-3,8),Vector3(17,0,-17),Vector3(88,97,115),Vector3(6,27,51),Vector3(0.17,0,0)],
	[Vector3(102,51,-21),Vector3(3,-21,-8),Vector3(-17,14,16),Vector3(38,44,108),Vector3(39,-6,-13),Vector3(-0.39,0,0)],
	[Vector3(-87,66,117),Vector3(-26,4,-19),Vector3(-19,17,8),Vector3(87,62,70),Vector3(-8,9,37),Vector3(0.34,0.31,1)]
]
const THUNDER:=[
	[Vector3(-9,68,38),Vector3(-7,-28,-19),Vector3(17,-8,3),Vector3(94,57,77),Vector3(21,3,1),Vector3(0.38,0,0)],
	[Vector3(117,43,-24),Vector3(-26,-12,-15),Vector3(13,-19,-8),Vector3(36,57,107),Vector3(-9,-3,25),Vector3(-0.37,0,0)],
	[Vector3(13,56,85),Vector3(-33,6,12),Vector3(-21,18,4),Vector3(79,55,35),Vector3(-9,23,57),Vector3(0.23,0.32,0)],
	[Vector3(-36,38,64),Vector3(18,-33,-42),Vector3(22,-18,0),Vector3(99,44,72),Vector3(69,-8,-11),Vector3(-0.34,0.19,0)],
	[Vector3(-25,65,113),Vector3(-22,-35,-18),Vector3(-17,18,22),Vector3(101,66,26),Vector3(24,-2,-8),Vector3(0.44,0,0)],
	[Vector3(116,58,18),Vector3(-11,-22,11),Vector3(11,-22,-18),Vector3(38,59,98),Vector3(29,-9,47),Vector3(-0.32,0,0)],
	[Vector3(8,59,39),Vector3(14,-35,-14),Vector3(-13,-4,-9),Vector3(72,49,83),Vector3(51,3,12),Vector3(0.48,0.13,0)],
	[Vector3(-71,57,124),Vector3(-27,2,-22),Vector3(14,22,-14),Vector3(111,67,46),Vector3(6,6,-8),Vector3(-0.36,0.26,1)],
	[Vector3(31,68,33),Vector3(25,-35,-47),Vector3(-18,11,-4),Vector3(89,64,88),Vector3(79,-16,-6),Vector3(0.37,0.68,0)],
	[Vector3(-20,16,45),Vector3(-27,-36,-9),Vector3(9,-13,17),Vector3(112,94,68),Vector3(12,-8,23),Vector3(-0.29,0,0)],
	[Vector3(4,53,78),Vector3(-24,-15,16),Vector3(-12,24,-8),Vector3(109,58,42),Vector3(-9,8,65),Vector3(0.33,0.25,0)],
	[Vector3(-32,71,15),Vector3(24,-39,-21),Vector3(21,-14,18),Vector3(83,61,100),Vector3(74,-9,23),Vector3(0.39,0.91,0)]
]
const CLOUD:=[
	[Vector3(16,59,45),Vector3(6,-17,-4),Vector3(-14,6,18),Vector3(81,56,77),Vector3(-12,2,23),Vector3(-0.4,0,0)],
	[Vector3(-44,47,106),Vector3(-18,-6,9),Vector3(13,21,-5),Vector3(93,57,53),Vector3(-7,8,48),Vector3(0.29,0.21,0)],
	[Vector3(94,65,2),Vector3(8,-26,-11),Vector3(16,-24,-8),Vector3(47,58,109),Vector3(49,1,-7),Vector3(-0.42,0,0)],
	[Vector3(139,48,-26),Vector3(-12,-5,-22),Vector3(-19,18,-16),Vector3(51,60,99),Vector3(38,3,-17),Vector3(0.25,0.56,-1)],
	[Vector3(3,47,34),Vector3(-5,-33,-14),Vector3(7,-21,-9),Vector3(70,51,65),Vector3(38,2,-8),Vector3(-0.48,0.15,0)],
	[Vector3(84,48,9),Vector3(-19,8,18),Vector3(11,-16,-21),Vector3(31,46,73),Vector3(-11,24,66),Vector3(0.23,0.67,-1)],
	[Vector3(-38,72,96),Vector3(-8,-21,6),Vector3(-14,17,8),Vector3(107,68,56),Vector3(17,1,47),Vector3(-0.36,0,1)],
	[Vector3(119,52,-14),Vector3(14,-27,-31),Vector3(-22,16,-6),Vector3(59,49,89),Vector3(58,-13,-14),Vector3(0.34,0.81,0)],
	[Vector3(9,64,38),Vector3(-32,-11,11),Vector3(-11,8,19),Vector3(79,61,87),Vector3(-3,6,49),Vector3(-0.47,0.35,-1)],
	[Vector3(29,67,88),Vector3(-8,9,17),Vector3(-18,23,9),Vector3(101,91,43),Vector3(68,37,9),Vector3(0.19,0.14,0)],
	[Vector3(121,57,-19),Vector3(-21,-9,6),Vector3(-23,7,19),Vector3(41,61,86),Vector3(-8,12,33),Vector3(-0.32,0.34,-1)],
	[Vector3(84,54,-36),Vector3(-31,-13,16),Vector3(-26,28,-14),Vector3(41,49,96),Vector3(-10,11,56),Vector3(-0.26,1.01,-2)]
]
# 横扫、追风突、震营、回马连斩的去势和回势。
const WARLORD:=[
	[Vector3(-69,46,139),Vector3(8,-16,-6),Vector3(-20,6,21),Vector3(119,47,7),Vector3(12,2,23),Vector3(-0.46,0,0)],
	[Vector3(82,21,-6),Vector3(12,-32,-19),Vector3(16,-9,-14),Vector3(34,21,41),Vector3(41,4,12),Vector3(0.49,0.09,0)],
	[Vector3(-41,51,99),Vector3(23,-37,-21),Vector3(-14,4,17),Vector3(103,48,61),Vector3(81,-5,-19),Vector3(-0.45,0.58,0)],
	[Vector3(-76,58,125),Vector3(-9,-18,8),Vector3(14,-12,-21),Vector3(113,49,12),Vector3(-13,7,47),Vector3(0.36,0.12,0)],
	[Vector3(125,38,-64),Vector3(8,-23,-12),Vector3(-21,7,19),Vector3(12,38,107),Vector3(47,4,-10),Vector3(-0.41,0,-1)]
]
const SCORES:=[WINGS,MOON,THUNDER,WARLORD,CLOUD]
class Frame:
	var body:Transform3D
	var head:Vector3
	var cloth:Vector3
	var hem:Vector3
	var silk:Vector3
	var turn:=0.0
	var stride:=0.0
	var phase:=0.0
	var pace:=0.0
	var step:=0.0
	var wide:=0.0
	var air:=0.0
	var knee:=0.0
	var fall:=0.0
	var plant:=0.0
	var right:Transform3D
	var left:Transform3D
var _kind:int
var costume:=0
var form:=""
var _body:MeshInstance3D
var _head:MeshInstance3D
var _hair:MeshInstance3D
var _cape:MeshInstance3D
var _hem:MeshInstance3D
var _arms:Array[MeshInstance3D]=[]
var _cuffs:Array[MeshInstance3D]=[]
var _legs:Array[MeshInstance3D]=[]
var _boots:Array[MeshInstance3D]=[]
var _weapons:Array[MeshInstance3D]=[]
var _size:float
const CYCLE:=3.86
const STANCE:=0.26
var _planted:=[true,true]
var _distance:=0.0
var _direction:=Vector3.FORWARD
var _trail:=ImmediateMesh.new()
var _ink:=StandardMaterial3D.new()
var _tint:=StandardMaterial3D.new()
var _ghost:Node3D
var _copies:Array[MeshInstance3D]=[]
var _parts_to_echo:Array[MeshInstance3D]=[]
var _contacts:Dictionary[MeshInstance3D,PackedVector3Array]={}
func _bind_motion()->void:
	_contacts.clear()
	_size=1.22 if _kind==ENEMY else 1.025
	_distance=0
	_direction=Vector3.FORWARD
	_hair.position=[Vector3(0,0.471,0.391),Vector3(0,0.042,-0.342),Vector3(0,0.042,-0.342),Vector3(0,0.713,0.068),Vector3(0,0.779,0.089)][costume]
	if is_instance_valid(_ghost):
		_ghost.free()
		_copies.clear()
		_parts_to_echo.clear()
		_trail.clear_surfaces()
	else:
		var ribbon:=MeshInstance3D.new()
		ribbon.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ribbon.mesh=_trail
		add_child(ribbon)
		_ink.vertex_color_use_as_albedo=true
		_ink.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		_ink.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		_ink.cull_mode=BaseMaterial3D.CULL_DISABLED
	_ghost=Node3D.new()
	add_child(_ghost)
	_ghost.visible=false
	if _kind==ENEMY:
		return
	_tint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	_tint.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	_parts_to_echo=[_body,_head,_cape,_hair,_hem]
	_parts_to_echo.append_array(_arms)
	_parts_to_echo.append_array(_cuffs)
	_parts_to_echo.append_array(_weapons)
	_parts_to_echo.append_array(_legs)
	_parts_to_echo.append_array(_boots)
	for part in _parts_to_echo:
		var copy:=MeshInstance3D.new()
		copy.mesh=part.mesh
		copy.material_override=_tint
		copy.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if part==_body:
			_ghost.add_child(copy)
		elif part==_hair:
			_copies[1].add_child(copy)
		elif part==_hem:
			_copies[2].add_child(copy)
		else:
			_copies[0].add_child(copy)
		_copies.append(copy)
func _track(keys:Vector3,u:float)->float:
	return lerpf(keys.x,keys.z,u)+4.0*u*(1.0-u)*(keys.y-(keys.x+keys.z)*0.5)
func _slot(action:String,combo:int)->int:
	if _kind==ENEMY:
		return clampi(combo-1,0,4) if action in ["light","heavy"] else -1
	match action:
		"light":return clampi(combo-1,0,3)
		"heavy":return 4+clampi(combo,0,4)
		"parry":return 9
		"counter":return 10
		"musou":return 11
	return -1
func _strike_count(slot:int)->int:
	if _kind==ENEMY or slot<0 or slot>8 or form!="":
		return 1
	var hero_id:=3 if _kind==ZHAO else _kind
	if slot<4:
		return 2 if slot==3 and _kind in [LIU,ZHAO] else 1
	return CombatMove.HEAVY[hero_id][slot-4][4]
func travel(delta:Vector3)->void:
	var horizontal:=delta.slide(Vector3.UP)
	if horizontal.length_squared()<0.000001 or horizontal.length_squared()>9:
		return
	_distance=fposmod(_distance+horizontal.length()/_size,CYCLE)
	_direction=basis.inverse()*horizontal.normalized()
func _sample(t:float,run:float,action:String,p:float,slot:int)->Frame:
	# 连斩的第二段从上一段的命中姿态衔接。
	if _kind==ENEMY and slot==4 and p<0.21:
		var previous:=_sample(t,run,action,0.4+p,3)
		var next:=_sample(t,run,action,0.21,4)
		var blend:=smoothstep(0.05,0.21,p)
		previous.body=previous.body.interpolate_with(next.body,blend)
		previous.right=previous.right.interpolate_with(next.right,blend)
		previous.head=previous.head.lerp(next.head,blend)
		previous.step=lerpf(previous.step,next.step,blend)
		previous.knee=lerpf(previous.knee,next.knee,blend)
		previous.wide=lerpf(previous.wide,next.wide,blend)
		previous.air=lerpf(previous.air,next.air,blend)
		return previous
	var f:=Frame.new()
	var score:Array=SCORES[_kind][maxi(0,slot)]
	var foot:Vector3=score[STEP] if slot>=0 else Vector3.ZERO
	var spare:=action=="dodge"
	var special:=action=="musou"
	var block:=action=="guard"
	var hurt:=sin(p*PI) if action=="hit" else 0.0
	f.fall=smoothstep(0.0,0.86,p) if action=="dead" else 0.0
	var hold:float=0.81 if special or slot==8 or _strike_count(slot)>1 else [0.565,0.641,0.61,0.59,0.54][_kind]
	var start:float=TEMPO[_kind][slot] if slot>=0 else 0.21
	var weight:=smoothstep(0,start,p)*(1.0-smoothstep(hold,1.0,p)) if slot>=0 or spare else 0.0
	if block:
		weight=1.0
	var pace:=clampf(run,0,1)*(1.0-weight)*(1.0-f.fall)
	var breath:=sin(t*3.6)*(1.0-f.fall)*(1.0-weight)
	f.phase=_distance/CYCLE
	f.pace=pace
	var beat:=TAU*(f.phase-STANCE*0.5)
	f.stride=sin(beat)*pace
	var facing:=deg_to_rad([9,11,-6,7,23][_kind])
	var yaw:=facing+0.21*f.stride
	var lean:=-0.24*pace+hurt*0.49+f.fall*1.51
	var bank:=-0.058*f.stride+hurt*0.24
	var center:=Vector3(0,0.892+0.017*breath-0.048*cos(beat*2)*pace-0.542*f.fall,0.489*f.fall)
	var wind:=0.52*pace
	var lag:=0.0
	var turn:=0.0
	var right:=Vector2([49,91,62,77,77][_kind],[42,30,14,28,21][_kind])
	var left:=Vector2(-53,19)
	right+=Vector2(79*pace if _kind==LIU else -13*pace,8*f.stride+2*breath)
	left+=Vector2(-71*pace,-11*f.stride+2*breath)
	var reach:=0.0
	if slot>=0:
		var u:=smoothstep(start,0.8-start,p)
		var torso:=smoothstep(start-0.052,0.8-start+0.045,p)
		var footwork:=smoothstep(start-0.106,0.36,p)
		var accent:=sin(PI*u)
		yaw=lerpf(yaw,deg_to_rad(_track(score[YAW],torso)),weight)
		lean=lerpf(lean,deg_to_rad(_track(score[BOW],torso)),weight)
		bank=lerpf(bank,deg_to_rad(_track(score[BANK],torso)),weight)
		var drop:=(_kind==ZHANG and slot in [3,8,11]) or (_kind==ENEMY and slot==2)
		var spring:=sin(PI*smoothstep(0.031,0.44,p)) if drop else sin(PI*smoothstep(0.13,0.69,p))
		f.air=foot.y*spring
		f.step=foot.x*weight*footwork
		# 沉胯蓄势，跨步带动腰肩，亮相后回收。
		var sink:=smoothstep(0.0,start,p)*(1.0-smoothstep(start,0.4,p))
		var stance:=weight*smoothstep(0.16,0.4,p)
		center.y-=0.085*sink+0.04*stance
		center.x-=0.09*signf(foot.x)*sink
		yaw-=signf(score[YAW].z-score[YAW].x)*0.21*sink
		f.wide=weight*(0.09+absf(foot.x)*0.24)+0.057*stance
		f.knee=signf(foot.x)*(0.224*sin(PI*smoothstep(0.025,0.36,p))-minf(0.29,f.air*0.91))
		var heavy:=slot>=4 and slot<=8
		var dip:=0.154 if heavy or _kind==ZHANG else 0.112
		var land:=sin(PI*smoothstep(0.32,0.624,p) if drop else PI*smoothstep(0.535,0.86,p))*minf(0.158,foot.y)
		center+=Vector3(foot.x*(footwork-0.49)*0.56,-dip+accent*0.071,0.083-0.266*footwork)*weight
		center.y+=f.air-land
		turn=TAU*signf(foot.z)*smoothstep(0.386,0.81,p)
		if absf(foot.z)>1:
			turn+=TAU*signf(foot.z)*smoothstep(0.02,0.397,p)
		var angles:=Vector2(_track(score[ARC],u),_track(score[LIFT],u))
		if _kind!=ENEMY and not special:
			yaw+=(deg_to_rad(_track(score[YAW],torso))-facing)*0.28*weight
			lean+=lean*0.18*weight
			f.step*=1.45
			f.wide+=0.10*weight
			center.z-=0.20*accent*weight
			match _kind:
				LIU:
					angles.x*=1.42
					angles.y+=18*sin(PI*u)
				GUAN:
					angles.x=55+(angles.x-55)*2.0
					angles.y*=1.4
				ZHANG:
					angles.x=55+(angles.x-55)*1.65
					angles.y*=1.7
				ZHAO:
					if slot in [0,4,6,8]:
						angles.x=lerpf(angles.x,0.0,accent)
						angles.y=lerpf(angles.y,4.0,accent)
						center.z-=0.34*accent*weight
					else:
						angles.x=55+(angles.x-55)*1.5
		if _kind==LIU:
			var follow:=smoothstep(start+0.027,0.815-start,p)
			left=left.lerp(Vector2(_track(score[LEFT_ARC],follow)*1.42,_track(score[LEFT_LIFT],follow)),weight)
		elif _kind==GUAN:
			f.knee+=signf(foot.x)*0.11*sin(PI*smoothstep(0.04,0.34,p))
		elif _kind==ZHANG and slot in [0,4,6]:
			var rebound:=sin(PI*smoothstep(0.409,0.62,p))
			lean+=0.291*rebound
			angles.y+=14*rebound
		elif _kind==ZHAO and slot in [0,2,6,8]:
			var flutter:=sin(TAU*smoothstep(0.403,0.732,p))
			angles.x+=24*flutter
			bank+=0.167*flutter
		reach=weight*(0.36+0.64*accent)
		if not special and _strike_count(slot)>1:
			var extra:=0.0
			for hit in range(1,_strike_count(slot)):
				var impact:=0.4+hit*(0.16 if _strike_count(slot)==3 else 0.27)
				extra+=sin(TAU*smoothstep(impact-0.09,impact+0.09,p))
			angles.x+=85*extra
			left.x-=85*extra*weight
			yaw+=0.3*extra*weight
			center.z-=0.12*absf(extra)*weight
		if special:
			var hero_id:=3 if _kind==ZHAO else _kind
			var envelope:=smoothstep(0,0.12,p)*(1-smoothstep(0.84,1,p))
			weight=envelope
			f.air=CombatMove.burst_height(hero_id,p)
			center=Vector3(0,0.892+0.017*breath-0.048*cos(beat*2)*pace+f.air-0.16*envelope,-0.22*envelope)
			f.wide=0.28*envelope
			f.knee=0.42*envelope
			f.step=0.45*envelope
			turn=0
			reach=envelope
			match _kind:
				LIU:
					var cut_l:=smoothstep(0.16,0.34,p)
					var cut_r:=smoothstep(0.38,0.56,p)
					var close:=smoothstep(0.65,0.84,p)
					var twist:=cut_l-cut_r
					yaw=lerpf(yaw,0.68-1.42*twist-0.68*close,envelope)
					bank=lerpf(bank,0.32*twist-0.16*sin(PI*cut_r),envelope)
					lean=lerpf(lean,-0.18-0.32*sin(PI*close),envelope)
					angles=Vector2(108-144*cut_r+138*smoothstep(0.55,0.65,p)-155*close,55-76*cut_r+46*close)
					left=left.lerp(Vector2(-103+139*cut_l-136*cut_r+160*close,58-80*cut_l+70*cut_r-68*close),envelope)
					center.x=0.32*twist-0.16*envelope
				GUAN:
					var sweep:=smoothstep(0.26,0.50,p)
					var cleave:=smoothstep(0.62,0.86,p)
					yaw=lerpf(yaw,-0.94+1.88*(sweep-cleave),envelope)
					lean=lerpf(lean,-0.21-0.34*sin(PI*cleave),envelope)
					bank=lerpf(bank,-0.23+0.46*sweep,envelope)
					angles=Vector2(102-204*(sweep-cleave),21-32*sweep+56*sin(PI*cleave))
				ZHANG:
					var sweep:=smoothstep(0.18,0.41,p)
					var crash:=smoothstep(0.51,0.64,p)
					var roar:=smoothstep(0.64,0.73,p)*(1-smoothstep(0.86,0.98,p))
					f.plant=smoothstep(0.39,0.60,p)*(1-smoothstep(0.86,0.99,p))
					yaw=lerpf(yaw,-0.78+1.46*sweep-0.84*crash,envelope)
					lean=lerpf(lean,-0.23-0.34*crash+0.84*roar,envelope)
					bank=lerpf(bank,0.13,envelope)
					angles=Vector2(100-193*sweep,13-33*sweep)
					f.wide=0.45*envelope
					f.knee*=1-crash
					center.y-=0.21*crash*envelope-0.29*roar
				ZHAO:
					var drive:=smoothstep(0.16,0.28,p)*(1-smoothstep(CombatMove.DASH_END,0.86,p))
					yaw=lerpf(yaw,-0.62+0.62*drive,envelope)
					lean=lerpf(lean,0.18-0.94*drive,envelope)
					bank=lerpf(bank,-0.17,envelope)
					angles=Vector2(95*(1-drive),37-35*drive)
					center.z-=0.46*drive
					f.step+=0.34*drive
					f.knee+=0.22*drive
		if heavy and form=="" and _kind!=ENEMY:
			match slot:
				4: # 沉肩进身
					center.z-=0.24*accent*weight
					lean+=0.21*accent*weight
				5: # 由下向上挑起
					angles.y+=lerpf(-32,42,smoothstep(0.24,0.52,p))
					center.y+=0.19*accent*weight
					lean-=0.29*accent*weight
				6: # 压低重心横扫
					center.y-=0.13*accent*weight
					bank+=0.38*accent*weight
				7: # 拧腰回旋
					turn+=TAU*smoothstep(0.12,0.63,p)
				8: # 举起后重砸
					angles.y+=48*sink-25*accent
					lean+=0.34*accent*weight
					f.wide+=0.21*weight
		if form=="rush":
			lean-=0.36*weight
			f.step+=0.27*weight
			center.z-=0.16*weight
			angles.y+=(-28 if heavy else 19)*sin(PI*u)
			if not heavy:
				turn+=TAU*smoothstep(0.08,0.73,p)
		elif form=="air":
			if heavy:
				var hero_id:=3 if _kind==ZHAO else _kind
				var landing:float=CombatMove.AIR_LAND[hero_id]
				weight=smoothstep(0,0.13,p)*(1-smoothstep(landing+0.05,1,p))
				var fall:=smoothstep(landing-0.21,landing,p)
				f.air=0
				f.knee=0.52*weight*(1-fall)
				f.step=0.47*weight
				f.wide=0.31*weight
				center=Vector3(0,0.892+breath*0.017-0.048*cos(beat*2)*pace-0.22*fall*weight,-0.21*weight)
				reach=weight
				match _kind:
					LIU:
						turn=-2*TAU*smoothstep(0,landing,p)
						yaw=lerpf(yaw,0.0,weight)
						lean=lerpf(lean,-0.08-0.39*fall,weight)
						bank=lerpf(bank,0.21*cos(turn),weight)
						angles=Vector2(93-58*fall,9-25*fall)
						left=left.lerp(Vector2(-93+58*fall,-8+20*fall),weight)
					GUAN:
						var cuts:=smoothstep(0.13,0.33,p)-smoothstep(0.39,0.59,p)
						yaw=lerpf(yaw,-0.82+1.64*cuts,weight)
						lean=lerpf(lean,-0.49,weight)
						bank=lerpf(bank,-0.27+0.54*cuts,weight)
						angles=Vector2(98-196*cuts,57-86*sin(PI*cuts))
					ZHANG:
						yaw=lerpf(yaw,-0.37+0.55*fall,weight)
						lean=lerpf(lean,0.42-1.18*fall,weight)
						bank=lerpf(bank,0.08,weight)
						angles=Vector2(24-16*fall,82-111*fall)
					ZHAO:
						var scoop:=smoothstep(0.50,0.72,p)
						yaw=lerpf(yaw,0.0,weight)
						lean=lerpf(lean,-0.76+1.1*scoop,weight)
						angles=Vector2(0,-30+98*scoop)
			else:
				f.knee+=0.31*weight
				lean-=0.19*weight
				turn-=TAU*smoothstep(0.02,0.81,p)
		right=right.lerp(angles,weight)
		lag=weight*clampf(deg_to_rad(score[YAW].z-score[YAW].x)*0.32,-0.8,0.8)*sin(PI*smoothstep(start,0.87,p))
		wind+=weight*(0.25+0.47*accent+minf(f.air,0.35))
	elif action=="jump":
		var lift:=sin(PI*p)
		f.knee=0.46*lift
		f.step=0.34*lift
		f.wide=0.09*lift
		lean-=0.21*lift
		bank+=0.14*lift
		right+=Vector2(28,-21)*lift
		left+=Vector2(-31,26)*lift
		wind+=0.63*lift
	elif block:
		yaw=deg_to_rad([-18,8,-26,0,39][_kind])
		lean=-0.23
		bank=deg_to_rad([8,-7,15,0,-12][_kind])
		right=Vector2([-52,92,109,85,74][_kind],[42,6,18,0,59][_kind])
		left=Vector2(51,51)
		f.wide=0.14
		center.y-=0.173
	elif spare:
		var swing:=sin(TAU*p)
		var side:float=[1,-1,1,0,-1][_kind]
		yaw+=weight*deg_to_rad([36,65,-25,0,88][_kind])
		lean-=weight*deg_to_rad([41,26,43,0,34][_kind])
		bank+=weight*side*(0.58+0.27*swing)
		f.step=side*weight*0.31
		f.air=sin(PI*p)*[0.135,0.0,0.035,0.0,0.37][_kind]
		f.knee=0.23*swing
		f.wide=0.123*weight
		center+=Vector3(0.225*side*weight,f.air-weight*0.179,-0.206*weight)
		if _kind==LIU:
			turn=-TAU*smoothstep(0.11,0.93,p)
		right=right.lerp(Vector2([141,39,117,84,129][_kind],[12,26,2,8,16][_kind]),weight)
		left=left.lerp(Vector2(-123,36),weight)
		lag=weight*side*0.63
		wind+=weight*0.91
	f.turn=turn+facing*0.36
	var rot:=Basis.from_euler(Vector3(lean,yaw+turn,bank))
	var bulk:=1.108 if _kind==ZHANG else 1.0
	f.body=Transform3D(rot.scaled_local(Vector3(bulk,1,1)*_size),center*_size)
	f.head=Vector3(-lean*(0.57-0.43*f.fall)-0.047+breath*0.023,-clampf(yaw*0.71,-0.92,0.92),-bank*0.46)
	var ripple:=sin(t*5.6)*0.041+sin(beat-0.7)*0.052*pace
	f.cloth=Vector3((-0.28-wind+ripple-lean*0.38)*(1.0-f.fall),-lag,0.115*f.stride-lag*0.21)
	f.hem=Vector3((-0.124+sin(t*5.6-1.4)*0.112+f.stride*0.1)*(1.0-f.fall),-lag*0.22,lag*0.43)
	match costume:
		LIU:f.silk=Vector3(-0.43-wind+ripple,-lag,-0.125*f.stride)
		GUAN,ZHANG:f.silk=Vector3(0.32+ripple-wind*0.17,0,0.09*f.stride-lag*0.58)
		ENEMY,ZHAO:
			# 倒地时冠羽向后铺平，不能让垂下的羽尾成为抬高整个人的支点。
			f.silk=Vector3(lerpf(ripple-0.17*wind,-1.55,f.fall),-lag*0.78-0.21*f.stride,0.074*breath)
	f.right=_prop(1,right,f,yaw+turn,reach,block)
	if f.plant>0:
		# 矛尖在落地后钉住，身体后仰时右手沿矛杆滑动，左手松开。
		var tip:=Vector3(0.95,0.03+f.air+0.74*(1-smoothstep(0.55,0.64,p)),-0.74)
		var prop:=f.body*f.right
		var upright:=Basis(Vector3.RIGHT,PI)
		var axis:=prop.basis.orthonormalized().slerp(upright,f.plant)
		var grip:=prop.origin.lerp((tip+Vector3.UP*LENGTH[ZHANG])*_size,f.plant)
		grip.y=maxf(grip.y,maxf(-axis.y.y*LENGTH[ZHANG]*_size+0.02,axis.y.y*1.607*_size+0.02))
		f.right=f.body.affine_inverse()*Transform3D(axis.scaled(Vector3.ONE*_size),grip)
		f.head.x+=0.58*smoothstep(0.64,0.73,p)*f.plant
	if _kind==LIU:
		f.left=_prop(-1,left,f,yaw+turn,reach,block)
	return f
func _prop(side:int,angles:Vector2,f:Frame,yaw:float,reach:float,block:bool)->Transform3D:
	var a:=deg_to_rad(angles.x)-yaw
	var b:=deg_to_rad(angles.y)
	var horizontal:=Vector3(sin(a),0,-cos(a))
	var inverse:=f.body.basis.inverse().scaled(Vector3.ONE*_size)
	var y:=inverse*(horizontal*cos(b)+Vector3.UP*sin(b))
	var point:=Vector3(-0.047+0.13*y.z,0.365+0.39*sin(b)+0.08*reach,-0.558-0.094*reach)
	if _kind==LIU:
		point=Vector3(side*0.65,0.101+side*0.08,-0.49-side*f.stride*0.226)
		point=point.lerp(Vector3(side*0.46,0.51,-0.341)+y*0.409,reach)
	if block:
		point=Vector3(side*0.426,0.48,-0.56+side*0.076) if _kind==LIU else Vector3(0,0.601,-0.561)
	# 低身与落地时按实际离地高度修正两端，躯干缩放不再传递到道具。
	var length:float=1.706 if side<0 else LENGTH[_kind]
	var base:=0.417 if _kind==LIU else 1.607
	var height:float=(f.body*point).y/_size
	var raise:=clampf(maxf(base*sin(b),-length*sin(b))+0.09-height,0.0,0.128)
	point+=inverse.y*raise
	if _kind!=LIU:
		for s:int in [-1,1]:
			var offset:=point+y*(s*0.375)-Vector3(s*0.479,0.637,0)
			point+=offset.limit_length(0.98)-offset
	var clearance:=maxf(0.0,(f.body*point).y/_size-0.09)
	b=asin(clampf(sin(b),-clearance/length,clearance/base))
	y=horizontal*cos(b)+Vector3.UP*sin(b)
	var x:=horizontal*sin(b)-Vector3.UP*cos(b)
	return Transform3D(inverse*Basis(x,y,x.cross(y)),point)
func _link(joint:MeshInstance3D,start:Vector3,end:Vector3)->void:
	var axis:=end-start
	var local:=Basis(Quaternion(Vector3.DOWN,axis.normalized()))
	local.x*=0.82
	local.z*=0.83
	local.y*=axis.length()/0.382
	joint.transform=Transform3D(local,start)

# 不使用包围盒：冠羽、披风等部件的空角不是真实支点。
func _contact_lift(part:MeshInstance3D,terrain)->float:
	if not _contacts.has(part):
		var unique:Dictionary[Vector3,bool]={}
		for v:Vector3 in part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			unique[v]=true
		_contacts[part]=PackedVector3Array(unique.keys())
	var world:=part.global_transform
	var lift:=-INF
	for v in _contacts[part]:
		var p:=world*v
		lift=maxf(lift,terrain.height(p)-p.y)
	return lift

# 姿态计算在主角局部平面进行。结算时再按真实地形修正落点，不能移动战斗坐标。
func fit_ground(terrain,fall:float,recovering:=false,moving:=false)->void:
	if fall<=0:
		var inverse:=_body.global_transform.affine_inverse()
		for i in 2:
			var boot:=_boots[i]
			# 两脚分别沿坡面旋转，鞋尖与后跟都必须在雪面以上。
			boot.global_basis=Basis(terrain.ground_tilt(boot.global_position))*boot.global_basis
			var lift:=_contact_lift(boot,terrain)+0.018
			# 收招尚未落下的一脚只防穿插，不提前吸到地面。
			boot.position+=inverse.basis*Vector3.UP*(maxf(lift,0) if recovering or (moving and not _planted[i]) else lift)
			_link(_legs[i],_legs[i].position,boot.position)
		return
	# 倒地后沿接触面倾斜，取各部件在坡上的最低支点，避免肩背、头盔陷地。
	var tilt:Quaternion=terrain.ground_tilt(position)
	basis=Basis(Quaternion.IDENTITY.slerp(tilt,smoothstep(0,0.55,fall)))*basis
	var clearance:=-INF
	for part:MeshInstance3D in [_body,_head,_hair,_cape,_hem]+_arms+_cuffs+_boots+_legs+_weapons:
		clearance=maxf(clearance,_contact_lift(part,terrain))
	position.y+=clearance+0.025

func _arm(i:int,hand:Vector3)->void:
	var s:=i*2-1
	var shoulder:=Vector3(s*0.479,0.637,0)
	var reach:=hand-shoulder
	var pole:=Vector3(s*0.81,-0.7,0.64).slide(reach.normalized()).normalized()
	var elbow:=shoulder+reach*0.5+pole*sqrt(maxf(0.006,0.207-reach.length_squared()*0.25))
	_link(_arms[i],shoulder,elbow)
	_link(_cuffs[i],elbow,hand)
func _apply(f:Frame)->void:
	_body.transform=f.body
	_head.rotation=f.head
	_cape.position.z=0.29-0.13*f.fall
	_cape.rotation=f.cloth
	_hem.rotation=f.hem
	_hair.rotation=f.silk
	var inverse:=f.body.affine_inverse()
	for i in 2:
		var side:=i*2-1
		var phase:=fposmod(f.phase+i*0.5,1.0)
		var swing:=clampf((phase-STANCE)/(1.0-STANCE),0,1)
		var stride:=CYCLE*(STANCE*0.5-phase+smoothstep(0,1,swing))
		_planted[i]=phase<=STANCE
		var raise:=sin(PI*swing)*f.pace*0.31+maxf(0,side*f.knee)
		var pitch:=-raise*(2.75-2.6*swing)+1.36*f.fall
		var floor_y:=0.437*cos(pitch)+maxf(0.142*sin(pitch),-0.281*sin(pitch))
		var shift:=0.23 if f.step*side<0.0 else 1.0
		var boot:=Basis.from_euler(Vector3(pitch,f.turn-side*(0.181+f.wide),0))
		var knee:=Vector3(side*(0.242+f.wide*shift),0,side*(0.093*(1-f.pace)-f.step*shift)-0.036)
		knee=knee.rotated(Vector3.UP,f.turn)+_direction*stride*f.pace
		knee.y=floor_y+raise*0.62+f.air
		var hip:=Vector3(side*0.201,0,0).rotated(Vector3.UP,f.turn)
		var anchor:=f.body.origin/_size+hip
		var radius:=sqrt(maxf(0.025,0.38+0.27*f.pace-pow(knee.y-anchor.y,2)))
		var offset:=(knee-anchor).slide(Vector3.UP)
		knee+=offset.limit_length(radius)-offset
		var local:=inverse*Transform3D(boot.scaled_local(Vector3(0.82,1.13,0.9)*_size),knee*_size)
		_boots[i].transform=local
		_link(_legs[i],inverse.basis*hip*_size,local.origin)
		if _kind==LIU:
			var prop:=f.left if i==0 else f.right
			_weapons[i].transform=prop
			_arm(i,prop.origin)
		else:
			var hand:=f.right.origin+side*0.375*f.right.basis.y
			if f.plant>0:
				if i==0:
					hand=hand.lerp(Vector3(-1.17,0.52,0.24),f.plant)
				else:
					hand+=f.right.basis.y*(0.73*f.plant)
			_arm(i,hand)
	if _kind!=LIU:
		_weapons[0].transform=f.right
func _band(path:Array[Transform3D],length:float,width:float,outer:Color,inner:Color)->void:
	_trail.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP,_ink)
	for i in path.size():
		var u:=float(i)/(path.size()-1)
		var taper:=sin(PI*u*0.935)
		var prop:=path[i]
		var tip:=prop.origin+prop.basis.y*length
		_trail.surface_set_color(Color(outer,outer.a*u))
		_trail.surface_add_vertex(tip)
		_trail.surface_set_color(Color(inner,inner.a*u))
		_trail.surface_add_vertex(tip-prop.basis.y*(width*taper))
	_trail.surface_end()
func _light(path:Array[Transform3D],length:float,strength:float,wide:bool)->void:
	var color:Color=COLORS[_kind]
	var bright:=Color("fffbde") if _kind!=ZHAO else Color("e6ffff")
	var width:=length*(0.67 if wide else 0.43)
	_band(path,length,width,Color(color,strength*0.95),Color(color,0.0))
	_band(path,length+0.016,width*0.143,Color(bright,strength),Color(bright,0.73*strength))
	_band(path,length*1.073,width*0.053,Color(color,strength),Color(color,0.15*strength))
func pose(t:float,run:float,action:String,progress:float,combo:int)->void:
	var p:=clampf(progress,0,1)
	var slot:=_slot(action,combo)
	var special:=action=="musou"
	var dodge:=action=="dodge"
	_trail.clear_surfaces()
	_ghost.visible=_kind!=ENEMY and (special or dodge or action=="counter") and p>0.13 and p<0.85
	if _ghost.visible:
		var opacity:=smoothstep(0.13,0.27,p)*(1.0-smoothstep(0.62,0.85,p))
		_tint.albedo_color=Color(COLORS[_kind],0.155*opacity)
		_apply(_sample(t,run,action,p-0.128,slot))
		for i in _copies.size():
			_copies[i].transform=_parts_to_echo[i].transform
		_ghost.position.z=(1.01 if dodge else 0.452)*sin(PI*p)
	_apply(_sample(t,run,action,p,slot))
	if slot<0:
		return
	# 按动画进度回采，命中停顿和低帧率不依赖上一帧缓存。
	var start:=0.091 if special or action=="parry" else 0.21
	var stop:=0.936 if special or form=="air" or _strike_count(slot)>1 or absf(SCORES[_kind][slot][STEP].z)>0 else 0.76
	if p<=start or p>=stop:
		return
	var strength:=smoothstep(start,start+0.13,p)*(1.0-smoothstep(stop-0.18,stop,p))
	var right:Array[Transform3D]=[]
	var left:Array[Transform3D]=[]
	var begin:=maxf(start,p-(0.153 if special else 0.228))
	var segments:=24 if slot>=4 or slot==3 else 16
	for i in segments+1:
		var f:=_sample(t,run,action,lerpf(begin,p,float(i)/segments),slot)
		right.append(f.body*f.right)
		if _kind==LIU:
			left.append(f.body*f.left)
	_light(right,LENGTH[_kind],strength,slot>=4)
	if _kind==LIU:
		_light(left,1.706,strength,slot>=4)
