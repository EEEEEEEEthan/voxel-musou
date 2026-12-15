extends RefCounted

## 轻击的节拍、跨步、扇角和打点随武将变化。强击索引 0 为直出，1…4 为已完成的轻重击段数。
enum Weapon { PAIR, MOON, SERPENT, SILVER, HALBERD, SABER, SHIELD, BOW, LANCE, PIKE }
const HERO_WEAPONS:=[Weapon.PAIR,Weapon.MOON,Weapon.SERPENT,Weapon.SILVER]
const RIG:=[0,1,2,4,3]
const TROOP_WEAPONS:=[Weapon.SABER,Weapon.SHIELD,Weapon.BOW,Weapon.LANCE,Weapon.PIKE,Weapon.HALBERD]
const TROOP_PROFILE:={Weapon.SABER:0,Weapon.SHIELD:1,Weapon.BOW:2,Weapon.LANCE:3,Weapon.PIKE:4,Weapon.HALBERD:5}
const ARSENAL:={
	"张郃":Weapon.SILVER,"吕布":Weapon.HALBERD,"秦琪":Weapon.HALBERD,
	"华雄":Weapon.MOON,"臧霸":Weapon.MOON,"韩福":Weapon.MOON,"王植":Weapon.MOON,
	"胡轸":Weapon.SERPENT,"孔秀":Weapon.SERPENT,
	"李肃":Weapon.PAIR,"卞喜":Weapon.PAIR,"夏侯恩":Weapon.PAIR,
	"徐荣":Weapon.MOON,"魏续":Weapon.MOON,"蔡阳":Weapon.MOON,"文聘":Weapon.MOON,
	"胡车儿":Weapon.SERPENT,"宋宪":Weapon.SERPENT,"杜远":Weapon.SERPENT,"曹纯":Weapon.SERPENT,
	"李蒙":Weapon.PAIR,"侯成":Weapon.PAIR,"孟达":Weapon.PAIR,"焦触":Weapon.PAIR,
	"黄盖":Weapon.MOON,"严纲":Weapon.MOON,"关平":Weapon.MOON,"刘封":Weapon.MOON,
	"程普":Weapon.SERPENT,"田楷":Weapon.SERPENT,"周仓":Weapon.SERPENT,"糜芳":Weapon.SERPENT,
	"韩当":Weapon.PAIR,"简雍":Weapon.PAIR}
static func equipment(title:String)->int:
	return ARSENAL.get(title,Weapon.SILVER)

const LIGHT = [
	["开门", "回锋", "燕返", "并莲"],
	["撩云", "拦江", "转月", "断岳"],
	["探路", "崩石", "拨马", "踏营"],
	["点星", "挑帘", "藏锋", "回马"],
]
const TEMPO = [
	[0.24,0.26,0.32,0.41], [0.34,0.38,0.45,0.54],
	[0.37,0.40,0.42,0.60], [0.26,0.29,0.36,0.43],
]
const BRANCH = [
	["双剑合璧","错步穿花","流萤三叠","归燕破围","仁风万里"],
	["拖刀斩","挑袍断流","青龙摆尾","回身望月","水淹七军"],
	["裂地","蛇牙挑空","横扫千军","雷震八方","怒断长桥"],
	["银枪破阵","疾风突","梨花骤雨","回马枪","百鸟朝凤"],
]
const BURST = ["双龙破","青龙啸","裂地吼","龙胆无双"]
const STYLE = ["双剑连舞","长刀横扫","重矛震地","银枪突进"]

## 同一派生序列，武将各有侧重。数值依次是总伤、触及距离、夹角余弦、
## 进身速度、二次打点、动作时长；余弦 -1 表示周身，窄角长距离为直线突击。
const HEAVY = [
	[[128,4.8,0.1,6,1,0.49],[144,6.1,0.48,12,2,0.52],[196,5.2,-0.22,5,3,0.61],
	 [219,6.3,-1,2,2,0.63],[282,7.6,-1,4,3,0.79]],
	[[168,6.4,0.25,5,1,0.64],[176,7.2,0.55,9,1,0.57],[198,7.0,-0.6,3,1,0.64],
	 [242,7.9,-1,3,2,0.76],[321,9.2,-0.45,6,2,0.87]],
	[[187,5.0,-0.25,4,1,0.67],[192,6.4,0.35,8,1,0.61],[231,6.6,-0.9,3,1,0.70],
	 [266,7.1,-1,1,1,0.78],[359,8.3,-1,5,1,0.92]],
	[[141,7.0,0.72,12,1,0.49],[159,8.6,0.68,15,2,0.54],[203,7.8,0.38,8,3,0.61],
	 [224,7.2,-1,2,1,0.62],[295,9.3,-0.21,10,3,0.81]],
]

## 水平初速、挑空高度、滞空秒数。前三段可追击，回旋破围后以远抛收尾。
const LAUNCH:=[Vector3(7,1.65,0.58),Vector3(6,3.25,0.82),Vector3(9,1.35,0.54),
	Vector3(16,2.25,0.69),Vector3(45,4.1,0.94)]

const SPRINT_LIGHT:=["逐风双剪","飞骑横断","奔雷突","流星赶月"]
const SPRINT_HEAVY:=["破阵并莲","踏浪断江","猛虎撞阵","长虹贯日"]
const AIR_LIGHT:=["凌空燕返","云中月","飞雷扫","穿云"]
const AIR_HEAVY:=["旋燕连舞","双月斩","撼山","银龙挑"]
const AIR_BEATS:=[[0.19,0.44,0.74],[0.23,0.49],[0.62],[0.57]]
const AIR_LIFT:=[2.1,2.25,3.1,2.7]
const BURST_LIFT:=[2.2,2.8,4.2,5.6]
const AIR_LAND:=[0.74,0.81,0.62,0.57]
const BURST_BEATS:=[[0.26,0.48,0.76],[0.38,0.74],[0.30,0.64],[0.26]]
const MOON_SPAN:=2.5 # 前方 143 度
const WAVE_RANGE:=13.0
const WAVE_WIDTH:=2.25
const WAVE_SPEED:=23.0
const DASH_END:=0.66
const BURST_CORE:=3.6
const THRUST_CORE:=2.6
const DASH_WIDTH:=4.5 # 突进路径的半宽
const DASH_PUSH:=108.0
const DASH_FLIGHT:=0.88
const BURST_DURATION:=[1.80,1.95,1.85,1.55]
var weapon:int
var mode:String
var combo:int
var variant:=""
var title: String
var power: float
var radius: float
var spread: float
var step: float
var beats: int
var duration: float

func _init(hero: int, action: String, branch: int, form:=""):
	weapon=hero
	mode=action
	combo=branch
	variant=form
	match mode:
		"heavy":
			title = BRANCH[hero][combo]
			var values: Array = HEAVY[hero][combo]
			power = values[0]
			radius = values[1]
			spread = values[2]
			step = values[3]
			beats = values[4]
			duration = values[5]
		"light":
			var index := clampi(combo-1,0,3)
			title = LIGHT[hero][index]
			duration = TEMPO[hero][index]
			radius = [4.35,5.65,4.95,6.25][hero] + 0.28*index
			power = [50,64,76,55][hero] * [1.0,1.10,1.25,1.63][index]
			spread = [[0.1,-0.3,0.22,-1.0],[-0.18,-0.4,-1.0,0.1],
				[0.35,0.1,-0.48,-1.0],[0.5,0.35,-0.65,-1.0]][hero][index]
			step = [5.6,3.7,3.2,7.6][hero]
			beats = 2 if (hero == 0 or hero == 3) and index == 3 else 1
		"counter":
			title = ["追风双剪","飞龙在天","破胆怒击","惊鸿返照"][hero]
			power = 260
			radius = 8.1
			spread = -0.8
			step = 8
			beats = 1
			duration = 0.46
		"musou":
			title = BURST[hero]
			power = [420,478,508,610][hero]
			radius = [9.8,11.5,10.6,20.0][hero]
			spread = [0.38,cos(MOON_SPAN/2),-1.0,0.87][hero]
			step=0
			beats=BURST_BEATS[hero].size()
			duration = 0.88
	# 延长动作时保留每招的进身距离。
	var original:=duration
	duration=duration*1.18+(0.10 if mode=="light" else 0.06)
	step*=original/duration
	if mode=="musou":
		duration=BURST_DURATION[hero]
	var heavy:=mode=="heavy"
	if form=="rush":
		title=SPRINT_HEAVY[hero] if heavy else SPRINT_LIGHT[hero]
		duration=0.76 if heavy else 0.53
		step=32 if heavy else 26
		spread=0.46 if heavy else -0.18
		power*=1.22
		beats=1
	elif form=="air":
		title=AIR_HEAVY[hero] if heavy else AIR_LIGHT[hero]
		duration=[0.98,0.95,0.90,0.78][hero] if heavy else 0.48
		step=0 if heavy else 3
		spread=[-1.0,0.88,-1.0,0.25][hero] if heavy else -0.4
		power*=1.17
		beats=AIR_BEATS[hero].size() if heavy else 1

func hits_all()->bool:
	return mode=="musou" or (aerial() and weapon in [Weapon.PAIR,Weapon.SERPENT])

func reach(beat:=-1)->float:
	# 旋转时按剑身范围结算，落地震波另算，不受地面近战距离上限限制。
	if aerial() and (beat<0 or beat==beats-1):
		if weapon==Weapon.PAIR:
			return 6.0
		if weapon==Weapon.SERPENT:
			return 6.5
	if casts_wave():
		return WAVE_RANGE
	if mode=="musou":
		return radius
	return minf(radius,5.2 if mode in ["heavy","counter"] else 3.85)

func beat_time(i: int) -> float:
	if mode=="musou":
		return BURST_BEATS[weapon][i]
	if aerial():
		return AIR_BEATS[weapon][i]
	return 0.4+i*(0.16 if beats==3 else 0.27)

func aerial()->bool:
	return variant=="air" and mode=="heavy"

func casts_wave()->bool:
	return weapon==Weapon.MOON and aerial()

func charges()->bool:
	return weapon==Weapon.SILVER and mode=="musou"

func air_height(p:float,initial:float)->float:
	var land:float=AIR_LAND[weapon]
	var rise:=smoothstep(0,0.14,p)
	var peak:=maxf(initial,2.65)
	match weapon:
		Weapon.PAIR:return lerpf(initial,peak,rise)*(1-smoothstep(0.18,land,p)*0.35)*(1-smoothstep(0.54,land,p))
		Weapon.MOON:return lerpf(initial,peak,rise)*(1-smoothstep(0.37,land,p))
		Weapon.SERPENT:return lerpf(initial,peak+0.35,rise)*(1-smoothstep(0.43,land,p))
		_:return lerpf(initial,peak,rise)*(1-smoothstep(0.18,land,p))

# 按动作进度积分，低帧率和命中停顿都不会改变总位移。
func travel_at(p:float,bonus:=0.0)->float:
	if charges():
		return (radius+bonus)*smoothstep(beat_time(0),DASH_END,p)
	if aerial():
		match weapon:
			Weapon.PAIR:return 5.4*smoothstep(0,AIR_LAND[weapon],p)
			Weapon.SILVER:return 5.9*smoothstep(0.18,AIR_LAND[weapon],p)
	return 0

func covers(delta:Vector3,forward:Vector3,beat:int)->bool:
	var flat:=delta.slide(Vector3.UP)
	var along:=flat.dot(forward)
	# 扇面和近身圆是同一击，交叠处只算一次。剑气和突进由路径判定。
	if mode=="musou":
		if flat.length_squared()<=BURST_CORE*BURST_CORE:
			return true
		if weapon==Weapon.PAIR:
			# 两侧先后向中线合拢，收势双剑同时剪出。
			var side:=flat.dot(forward.cross(Vector3.UP))
			if beat<2 and side*(1 if beat==0 else -1)>1.8:
				return false
		elif weapon==Weapon.SERPENT and beat==0:
			return along>=0
		return along>=spread*flat.length()
	if aerial():
		return spread<=-1 or flat.length_squared()<=THRUST_CORE*THRUST_CORE or along>=spread*flat.length()
	return delta.length_squared()<=2.6 or along>=spread*flat.length()

static func burst_height(hero:int,p:float)->float:
	match hero:
		Weapon.PAIR:return 0.45*sin(PI*smoothstep(0.16,0.76,p))
		Weapon.MOON:return 0.18*sin(PI*smoothstep(0.2,0.74,p))
		Weapon.SERPENT:return 1.9*sin(PI*smoothstep(0.32,0.64,p))
	return 0.0

func burst_effect(beat:int)->String:
	match weapon:
		Weapon.PAIR:return ["musou_left","musou_right","musou_cross"][beat]
		Weapon.MOON:return "musou_moon"
		Weapon.SERPENT:return "musou_gather" if beat==0 else "musou_thunder"
	return "musou_dash"

func burst_impulse(beat:int,direction:Vector3,forward:Vector3)->Vector3:
	var last:=beat==beats-1
	match weapon:
		Weapon.PAIR:
			if last:return (direction+forward).normalized()*39 if direction.dot(forward)>0 else direction*39
			return -(direction-forward*direction.dot(forward))*22
		Weapon.MOON:return direction*(48.0 if last else 2.0)
		Weapon.SERPENT:return direction*(68.0 if last else -3.0)
		Weapon.SILVER:return forward*DASH_PUSH
	return Vector3.ZERO

func burst_lift(beat:int)->float:
	return BURST_LIFT[weapon] if beat==beats-1 else 0.0
