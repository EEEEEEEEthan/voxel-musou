extends RefCounted

## 所有战斗规则只在此处推进，渲染、菜单和存档不负责判断胜负。
signal sound(event: String)
signal effect(event: String, at: Vector3, direction: Vector3, power: float)
signal breached

const Move = preload("res://moves.gd")
const Campaign = preload("res://campaign.gd")
const Build = preload("res://builds/build.gd")
const Detachments=preload("res://detachments.gd")
var detachments:=Detachments.new()
const SQUAD_SIZE:=60
const ESCORT_SIZE:=30
const ENEMIES:=36*SQUAD_SIZE
const ALLIES:=6*SQUAD_SIZE+ESCORT_SIZE
const GATE_HP = 1270.0
const VITALITY = [42, 92, 35, 112, 60, 980]
const REACH = [2.1, 2.4, 24.0, 12.0, 1.8, 4.8]
const TELL = [0.69, 0.84, 1.08, 1.05, 0.39, 0.85]
const FORCE = [6, 10, 5, 17, 12, 24]
const SPEED = [3.6, 2.6, 3.5, 5.6, 4.0, 5.5]
const TECHNIQUES = [
	["劈斩","突刺"],["盾击","震地"],["瞄射","连珠"],["驰突","破阵"],
	["协击","合击"],["横扫","追风突","震营","回马连斩"]
]
const PARRY_WINDOW = 0.19
const DODGE_WINDOW = 0.20

const UNIT_CAP:=ENEMIES+ALLIES+1+24*SQUAD_SIZE+13*Detachments.SIZE
const FANFARE:=2.8
const FORM_TIME:=1.45
const IMPACT_TIME:=0.74
const STAGGER_TIME:=0.78
const PUSH_TIME:=0.46
const HEAVY_DRIVE:=0.34
const RIDE_SPEED:=19.0
const HEAVY_TARGETS:=8
const LIGHT_TARGETS:=4
const VOLLEY_TIME:=1.75
const VOLLEY_RADIUS:=7.6
const ORDER_INTERVAL:=0.32
const CONTACT_STEP:=1.0/30
const CONTACT_RANGE:=2.2
const GUARD_LOCAL_RANGE:=2.0
const DRAW_DISTANCE:=3.5
const SHEATHE_DISTANCE:=4.4
const RECOVERY:=0.48
const BOSS_RECOVERY:=0.68
const Land=preload("res://terrain.gd")
const GRID_WIDTH:=int(Land.WIDTH/CONTACT_RANGE)+4
const AROUND:=[-GRID_WIDTH-1,-GRID_WIDTH,-GRID_WIDTH+1,-1,0,1,GRID_WIDTH-1,GRID_WIDTH,GRID_WIDTH+1]
const REMOTE_DISTANCE:=48.0
class Squad:
	var size:=SQUAD_SIZE
	var riders:=false
	var charge:=-1.0
	var heavy_at:=1.2
	var length:=0.0
	var origin:=Vector3.ZERO
	var collided:=false
	var archers:=false
	var task:=""
	var wall_until:=0.0
	var wall_anchor:=Vector3.ZERO
	var wall_face:=Vector3.BACK
	var reload:=0.0
	var base:=-1
	var departing:=false
	var first:int
	var station:int
	var ally:bool
	var center:=Vector3.ZERO
	var facing:=Vector3.BACK
	var waypoint:=Vector3.ZERO
	var opponent:=-1
	var alive:=0
	var radius:=3.0
	var hidden:=false
	var marching:=false
	var remote:=false
	var nearby:=false
	var resting:=false
	var damage_credit:=0.0
	var reserve:=false
	var narrow:=false
	func _init(index:int,gate:int,friendly:bool)->void:
		first=index
		station=gate
		ally=friendly
	func slot(index:int,direction:Vector3,total:=-1)->Vector3:
		var offset:=index-first
		if total<0:
			total=size
		var side:=Vector3(-direction.z,0,direction.x)
		var columns:=4 if narrow else (6 if size==ESCORT_SIZE else 10)
		var row:=floori(float(offset)/columns)
		var rows:=ceili(float(total)/columns)
		var width:=mini(columns,total-row*columns)
		return side*(offset%columns-(width-1)*0.5)*(1.42 if narrow else 1.78)+direction*((rows-1)*0.5-row)*1.82
class Unit:
	var takedowns:=0
	var wounds:=0.0
	func stains()->Vector2:
		return Vector2(0.56*takedowns/(takedowns+2.0),0.68*sqrt(wounds))
	var elite:=false
	var officer:=""
	var gear:=-1
	var technique:Move
	var beat:=0
	var dash_hits:=PackedInt32Array()
	var weapon:int:
		get:
			if gear>=0:
				return gear
			return Move.Weapon.SABER if melee else Move.TROOP_WEAPONS[kind]
	var profile:int:
		get:return Move.TROOP_PROFILE.get(weapon,kind)
	func next_move()->Move:
		var index:=sequence%15
		match index:
			9,10:return Move.new(weapon,"light" if index==9 else "heavy",1,"rush")
			11:return Move.new(weapon,"light",3,"air")
			12:return Move.new(weapon,"heavy",0,"air")
			13:return Move.new(weapon,"counter",0)
			14:return Move.new(weapon,"musou",0)
		return Move.new(weapon,"heavy" if index>=4 else "light",index-4 if index>=4 else index+1)
	func leap()->float:
		if not technique or technique.variant!="air" or (wind<=0 and recovery<=0):
			return 0
		var p:=pose_phase()
		if technique.aerial():
			return technique.air_height(p,JUMP_PEAK)*smoothstep(0,0.18,p)
		return JUMP_PEAK*sin(PI*clampf(p/0.92,0,1))
	func equip(title:String)->void:
		gear=Move.equipment(title)
		technique=null
		beat=0
	func pose_phase()->float:
		var opening:=technique.beat_time(0) if technique else 0.4
		if wind>0:
			return opening*(1-wind/maxf(0.01,telegraph))
		var tail:=technique.duration*(1-opening) if technique else (BOSS_RECOVERY if kind==5 else RECOVERY)
		return 1-(1-opening)*recovery/tail
	var braced:=false
	var shield_slot:=Vector3.ZERO
	var next:=-1
	var local_foe:=-1
	var melee:=false
	var visual_yaw:=INF
	var closest:=INF
	var push:=Vector3.ZERO
	var body:=0.0
	var regroup:=Vector3.ZERO
	var next_route:=0.0
	var radius:float:
		get:return (0.85 if kind==3 else 0.59)+(0.09 if elite else 0.0)
	var force:float:
		get:return 26.0 if officer!="" else FORCE[kind]*(1.55 if elite else 1.0)
	var kind: int
	var pos: Vector3
	var face: Vector3
	var hp: float
	var wait: float
	var wind := 0.0
	var dash := 0.0
	var stun := 0.0
	var recoil := Vector3.ZERO
	var moving := false
	var gait:=0.0
	var target := -1
	var intercept := -2 # -2 待命，-1 拦截玩家，其他值是目标索引
	var fall := 0.0
	var style := 0
	var telegraph := 0.0
	var recovery := 0.0
	var flash := 0.0
	var sequence := 0
	var launch := 0.0
	var launch_peak:=1.85
	var launch_duration:=0.55
	var launch_start:=0.0
	var tilt_start:=0.0
	var down:=0.0
	const RISE:=0.42
	const DOWN_TIME:=0.82
	const LINGER:=2.4

	func soldier()->bool:
		return kind!=5 and officer==""

	func toss(peak:float,seconds:float)->void:
		tilt_start=prone() if launch>0 or down>0 or fall>0 else 0.0
		launch_start=launch_height()
		launch_peak=peak
		launch_duration=seconds
		launch=seconds
		down=DOWN_TIME if soldier() and hp>0 else 0.0
		stun=maxf(stun,seconds+down)
		if hp<=0 and soldier():
			fall=seconds+LINGER

	func prone()->float:
		if launch>0:
			return lerpf(tilt_start,1.0,smoothstep(0,0.78,1-launch/launch_duration))
		return 1.0 if hp<=0 else smoothstep(0,RISE,down)

	func launch_height()->float:
		var phase:=clampf(launch/launch_duration,0,1)
		return launch_start*phase+launch_peak*4.0*phase*(1.0-phase)

	var aim := Vector3.ZERO
	var followup := false

	func promote()->void:
		if not elite:
			elite=true
			hp*=3.4
	# 普通兵的 0、1 为常规招式，4 为小队下令的蓄力重击。
	func troop_heavy()->bool:
		return style==4 and not technique

	func breaks_guard()->bool:
		if technique:
			return technique.mode=="heavy"
		return troop_heavy() or weapon==Move.Weapon.LANCE or (weapon==Move.Weapon.HALBERD and style in [1,2])

	func drive_distance()->float:
		return 3.4 if weapon==Move.Weapon.SHIELD else (2.8 if weapon==Move.Weapon.PIKE else 1.8)

	func title()->String:
		if troop_heavy():
			return "盾冲" if profile==1 else ("突进刺" if profile==4 else "跳劈")
		if technique:
			return technique.title
		return (officer+" · " if officer!="" else ("伍长 · " if elite else ""))+TECHNIQUES[profile][style]

	func range_of_attack() -> float:
		if technique:
			return technique.reach()
		if officer!="":
			return 3.9
		if kind == 5:
			return [5.4, 10.5, 7.1, 5.1][style]
		if troop_heavy():
			return 2.8 if profile==4 else 2.15
		return REACH[profile] + (1.4 if style else 0.5)

	func _init(k: int, p: Vector3, delay: float):
		kind = k
		pos = p
		hp = VITALITY[k]
		wait = delay
		face = Vector3.FORWARD if k == 4 else Vector3.BACK

	func snapshot() -> Array:
		return [pos, face, hp, wait, wind, dash, stun, recoil, moving, target, fall,
			style,telegraph,recovery,flash,sequence,launch,aim,followup,kind,elite,melee,officer,braced,shield_slot,gear,beat,
			[technique.mode,technique.combo,technique.variant] if technique else [],takedowns,wounds,launch_peak,launch_duration,dash_hits,launch_start,down,tilt_start]

	func restore(row: Array):
		intercept=-2
		next_route=0
		takedowns=row[28] if row.size()>28 else 0
		wounds=row[29] if row.size()>29 else 0.0
		pos = row[0]
		face = row[1]
		hp = row[2]
		wait = row[3]
		wind = row[4]
		dash = row[5]
		stun = row[6]
		recoil = row[7]
		moving = row[8]
		target = row[9]
		fall = row[10]
		style = row[11]
		telegraph = row[12]
		recovery = row[13]
		flash = row[14]
		sequence = row[15]
		launch = row[16]
		launch_peak=row[30] if row.size()>30 else 1.85
		launch_duration=row[31] if row.size()>31 else 0.55
		dash_hits=row[32].duplicate() if row.size()>32 and row[32] is PackedInt32Array else PackedInt32Array()
		var offset:=33 if row.size()>32 and row[32] is PackedInt32Array else 32
		launch_start=row[offset] if row.size()>offset else 0.0
		down=row[offset+1] if row.size()>offset+1 else 0.0
		tilt_start=row[offset+2] if row.size()>offset+2 else 0.0
		aim = row[17]
		followup = row[18]
		kind = row[19]
		elite=row.size()>20 and row[20]
		melee=row.size()>21 and row[21]
		officer=row[22] if row.size()>22 else ""
		braced=row.size()>23 and row[23]
		shield_slot=row[24] if row.size()>24 else Vector3.ZERO
		gear=row[25] if row.size()>25 else (Move.equipment(officer) if officer!="" else -1)
		beat=row[26] if row.size()>26 else 0
		technique=Move.new(gear,row[27][0],row[27][1],row[27][2]) if row.size()>27 and not row[27].is_empty() else null

var units:Array[Unit]=[]
var squads:Array[Squad]=[]
var escort:Squad
var claimed:=-1
var celebration:=0.0
var volleys:Array=[]
var _rally_in:=0.0
var airborne:=0.0
var flight:=Vector3.ZERO
const JUMP_TIME:=1.02
const JUMP_PEAK:=3.35
const FREEZE:=0.65
const BURST_SHOT:=FREEZE+1.53
var burst_time:=0.0
var run_time:=0.0
var wind_shell:=0.0
var jumping:=0.0
var air_used:=false
var form:=""
var plunge_height:=0.0
var air_height:float:
	get:
		if airborne>0:
			return 2.45*sin(PI*clampf(airborne/IMPACT_TIME,0,1))
		if form=="air" and action=="heavy":
			return move_set.air_height(progress,plunge_height)
		var t:=jumping/JUMP_TIME
		return 4*JUMP_PEAK*t*(1-t)
var incoming_riders:Squad:
	get:
		if campaign.duel:
			return null
		var closest:Squad
		var distance:=INF
		for group in squads:
			if not group.riders or group.charge<0 or group.collided or group.alive==0:
				continue
			var d:=group.center.distance_squared_to(player)
			if d<distance:
				distance=d
				closest=group
		return closest
var danger:Vector3:
	get:
		var riders:=incoming_riders
		if riders:
			return riders.center-player
		for wave in volleys:
			if player.distance_squared_to(wave[1])<14*14:
				return wave[3]-player
		if campaign.volley>0 and player.distance_squared_to(campaign.impact_at)<14*14:
			if not campaign.salvo_from.is_empty():
				return campaign.salvo_from[0]-player
			if stage==1:
				return campaign.wing(false)-player
			if stage==2:
				return campaign.fire_post(4 if point==4 else 2)-player
		return Vector3.ZERO
var view_planes:Array[Plane]=[]
var _orders_in:=0.0
var _order_dt:=0.0
var boss: Unit
var campaign := Campaign.new()
var build := Build.effects({})
var move_set: Move
var arrows: Array = []
var obstacles: Array[AABB] = []
var stage: int
var hero: int
var level: int
var forge: int
var player := Vector3(0, 0, 9)
var face := Vector3.FORWARD
var speed := Vector3.ZERO
var hp: float
var max_hp: float
var rage := 35.0
var lock := -1
var action := "idle"
var progress := 0.0
var duration := 0.0
var combo := 0
var chain_inputs:=""
var hits := 0
var record := 0
var kills := 0
var wounds:=0.0
func hero_stains()->Vector2:
	return Vector2(0.58*sqrt(kills/(kills+40.0)),0.62*sqrt(wounds))

var friends := ALLIES
var routed := false
var camp_lost := false
var gate := GATE_HP
var phase := 0
var enemy_hp := 980.0
var point := 0
var elapsed := 0.0
var result := ""
var strike := 0.0
var blood_time:=0.0
var blood_seed:=0
var impact := 0.0
var blast := 0.0
const FINISH_HOLD:=1.15
const FINISH_LENGTH:=2.1
var finish := 0.0
var finish_focus:=Vector3.ZERO
var notice := ""
var notice_time := 0.0
var guard_time := 0.0
var invincible := 0.0
var evade_cd := 0.0
var precision := ""
var closeup := 0.0
var focus := Vector3.ZERO
var counter_time := 0.0
var parries := 0
var perfects := 0
var milestone := 0
var banner_time := 0.0
var pulse := 0.0
var shake := 0.0
var last_move := ""
var move_time := 0.0
var play_time := 0.0
var time_scale := 1.0
var threats: Array[Unit] = []
var _dodge_origin := Vector3.ZERO
var _dodge_time := 0.0
var _slow_scale := 1.0
var _parry_time := 0.0
var _rage_budget := 0.0
var _next_beat := 0
var _chain := 0.0
var _hits_time := 0.0
var _buffer := ""
var _buffer_time := 0.0
var _frame := 0
var _camp_clock := 0.0
var _slow := 0.0
var _stop := 0.0
var _rng := RandomNumberGenerator.new()
var _crowd:=PackedInt32Array()
var _active:Array[Unit]=[]
var _contact_dt:=0.0
var _troop_dt:=0.0
var _cut:=PackedInt32Array()
var _dash_objective:=false

func _init(mission: int, general: int, rank: int, temper := 0):
	_crowd.resize(GRID_WIDTH*GRID_WIDTH)
	stage = mission
	hero = general
	level = rank
	forge = temper
	max_hp = [365, 405, 465, 385][hero] + (level - 1) * 22
	if forge == 1:
		max_hp += 115
	hp = max_hp
	_rng.seed = 7980 + stage
	for i in ENEMIES:
		var x := ((i % 42) - 20.5) * 1.51 + _rng.randf_range(-0.38, 0.38)
		var z := -floorf(i / 42.0) * 1.71 - absf(x) * 0.10 + _rng.randf_range(-0.5, 0.5)
		var k := 0
		if i % 19 == 7:
			k = 3
		elif i % 9 == 0:
			k = 2
		elif i % 6 == 0:
			k = 1
		units.append(Unit.new(k, Vector3(x, 0, z), _rng.randf_range(0.3, 4.0)))
	for i in ALLIES:
		var x := (3.0 + i % 16 * 1.8) * (-1 if i % 32 < 16 else 1)
		units.append(Unit.new(4, Vector3(x, 0, 5.0 + floorf(i / 32.0) * 2.1), 0.1))
	boss = Unit.new(5, Vector3.ZERO, 0.9)
	units.append(boss)
	campaign.setup(self)

func goal() -> Vector3:
	return campaign.goal(self)

func message(text: String):
	notice = text
	notice_time = 1.85

func _combo():
	hits += 1
	record = maxi(record, hits)
	_hits_time = 2.5
	if action != "musou" and _rage_budget > 0:
		var gain := minf(_rage_budget, (3.5 if forge == 2 else 2.3) * build.rage_gain)
		_rage_budget -= gain
		rage = minf(100.0, rage + gain)

func _damage(u: Unit, amount: float, impulse: Vector3, by_player: bool, source:Unit=null,lift:=0.0,flight_time:=0.55,incoming:=Vector3.ZERO):
	if u.hp <= 0:
		if by_player and u.fall>0 and u.soldier() and u.kind!=4 and not campaign.duel:
			u.flash=0.091
			u.recoil=impulse
			effect.emit("spark",u.pos+Vector3.UP*(0.45+u.launch_height()),impulse.normalized(),1)
			u.toss(lift if lift>0 else 0.52,flight_time if lift>0 else 0.32)
		return
	if u == boss:
		amount *= campaign.damage_scale(self,by_player)
		if amount <= 0:
			return
	if by_player and campaign.duel and u != boss:
		return
	if incoming.is_zero_approx():
		incoming=impulse.normalized()
	var blocked:=u.braced and u.stun<=0 and u.face.dot(incoming)<-0.45
	if blocked:
		amount*=0.06
		if by_player:
			sound.emit("block")
			effect.emit("spark",u.pos+Vector3.UP,u.face,1)
	# 友军能协助牵制，最后一击留给玩家。
	var previous_hp:=u.hp
	u.hp = maxf(0.0 if by_player or u.kind != 5 else 1.0, u.hp - amount)
	if u.hp<previous_hp:
		u.wounds=1.0-(1.0-u.wounds)*u.hp/previous_hp
		if source and u.hp<=0:
			source.takedowns+=1
	if not blocked and u.hp<previous_hp and player.distance_squared_to(u.pos)<32*32:
		effect.emit("blood",u.pos+Vector3.UP*(1+u.launch_height()),impulse,1.6 if u.hp<=0 else (1.0 if by_player else 0.5))
	if by_player:
		_combo()
		u.flash = 0.091
		if u.hp <= 0:
			kills += 1
			if kills % 25 == 0 and hp > 0 and level >= 2:
				hp = minf(hp + 12, max_hp)
			if kills % 100 == 0:
				milestone = kills
				banner_time = 2.25 if kills % 1000 == 0 else 1.45
				effect.emit("triumph",player,face,9 if kills%1000 else 16)
				sound.emit("kill")
		if u.hp<=0 and (u==boss or (u.kind!=4 and u.officer!="")):
			u.flash=0
			if finish<=0:
				finish=FINISH_LENGTH
				finish_focus=u.pos
				burst_time=0
				blast=0
				closeup=0
				_slow=0
				time_scale=0
				invincible=maxf(invincible,(FINISH_LENGTH-FINISH_HOLD)*0.5)
				sound.emit("kill")
				sound.emit("defeat")
			if u==boss:
				finish_focus=u.pos
				message("敌将已讨取")
		effect.emit("spark", u.pos+Vector3.UP*(1+u.launch_height()),impulse.normalized(), 2 if u.hp <= 0 else 1)
	if blocked and u.hp>0:
		return
	u.braced=false
	if u.officer!="" and u.hp<=0:
		message(u.officer+(" 战死" if u.kind==4 else " 已被击退"))
		effect.emit("triumph",u.pos,u.face,4)
	if u.kind == 4 and u.hp <= 0:
		friends -= 1
	if u.hp <= 0:
		if not u.soldier():
			u.fall = 0.55
	elif u.kind == 5 and (amount < 140 or u.wind > 0 or u.dash > 0):
		return
	u.stun = maxf(u.stun,0.18 if u.kind==5 or u.elite else 0.35)
	if u!=boss and lift>0:
		u.toss(lift,flight_time)
	elif by_player and u.officer!="" and u!=boss and action=="heavy" and combo in [1,4]:
		u.toss(1.85,0.55)
	elif u.hp<=0 and u.soldier():
		u.toss(0.72,0.42)
	u.wind = 0
	u.recovery=0
	u.dash = 0
	u.followup = false
	u.recoil = impulse * (0.22 if u.kind==5 else (0.58 if u.elite else 1.0))

func _cinematic(event: String, subject: Vector3, seconds: float, rate: float):
	precision = event
	focus = subject
	closeup = 1
	_slow = seconds
	_slow_scale = rate

func aura_color()->Color:
	return [Color("ffca64"),Color("5fffd4"),Color("ff8642"),Color("70d9ff")][hero]

func _wound(attacker:Unit,damage:float)->void:
	if damage<=0:
		return
	wounds=minf(1.0,wounds+minf(damage,hp)/max_hp)
	hp=maxf(0,hp-damage)
	if hp<=0 and attacker:
		attacker.takedowns+=1
	blood_time=1.15
	blood_seed+=1
	var direction:=player-attacker.pos if attacker else -face
	effect.emit("blood",player+Vector3.UP*(1.2+air_height),direction,1.5)

func _incoming(attacker: Unit, damage: float, projectile:=false,heavy_impact:=false):
	if (air_height>1.2 and attacker and attacker.kind in [0,1,4] and attacker.officer=="") or hp <= 0 or action == "musou" or (campaign.duel and attacker != boss):
		return
	if _dodge_time > 0 and action == "dodge":
		# 必须有一记实际穿过原落脚点或当前碰撞体的攻击，空翻不触发。
		_dodge_time = 0
		perfects += 1
		counter_time = 1.15
		rage = minf(100,rage + 16)
		_cinematic("evade",attacker.pos if attacker else _dodge_origin,0.34,0.34)
		effect.emit("evade",_dodge_origin,face,3.2)
		sound.emit("dodge")
		return
	if invincible > 0:
		return
	if not projectile and attacker and (heavy_impact or attacker.breaks_guard()):
		var guarded:=action=="guard"
		var away:=(player-attacker.pos).slide(Vector3.UP).normalized()
		if away.is_zero_approx():
			away=attacker.face
		_chain=0
		_buffer_time=0
		counter_time=0
		jumping=0
		run_time=0
		guard_time=0
		impact=1
		shake=0.8
		invincible=0.48 if guarded else 0.72
		speed=away*(4.5 if guarded else 20.0)
		_begin("hit",STAGGER_TIME if guarded else PUSH_TIME)
		if guarded:
			sound.emit("block")
			effect.emit("spark",player+Vector3.UP,away,3)
			message("破防 · 失衡")
		else:
			_wound(attacker,damage*build.taken)
			rage=minf(100,rage+6)
			sound.emit("hurt")
		return
	if action == "guard":
		if guard_time <= PARRY_WINDOW and _parry_time <= 0:
			attack_parry(attacker)
			return
		sound.emit("block")
		invincible = 0.32
		effect.emit("spark", player + Vector3.UP, face, 1)
		rage = minf(100, rage + 2)
		return
	_wound(attacker,damage*build.taken)
	invincible = 0.72
	impact = 1.0
	rage = minf(100, rage + 6)
	sound.emit("hurt")
	if action == "idle":
		_begin("hit", 0.19)

func attack_parry(attacker: Unit):
	parries += 1
	if attacker:
		attacker.stun = 1.45
		attacker.wind = 0
		attacker.dash = 0
		attacker.followup = false
		attacker.recoil = Vector3.ZERO
	counter_time = 1.25
	_parry_time = 0.44
	_begin("parry",0.21)
	_cinematic("parry",attacker.pos if attacker else player+face,0.29,0.26)
	sound.emit("parry")
	hp = minf(max_hp,hp+build.parry())
	rage = minf(100, rage + 25)
	invincible = 0.6
	_stop = 0.065
	pulse = 0.7
	shake = 0.8
	effect.emit("parry", player, face, 4)
	if attacker:
		var repel:=(attacker.pos-player).slide(Vector3.UP).normalized()
		if lock<0:
			face=repel
		_damage(attacker,125,repel*12,true)

func _player_damage(u:Unit,power:float,blade:=false)->float:
	if u==boss or u.officer!="":
		return power*0.78
	if not blade and action=="musou" and not u.elite:
		# 按兵种基础气血计算整招伤害，受伤的士兵仍可直接击败。
		var full:float=VITALITY[u.kind]
		var reserve:=minf(full*0.32,3.5 if u.kind==1 else 15.0)
		var bonus:=power*move_set.beats/move_set.power
		return (full-reserve/bonus)/move_set.beats
	return power*0.32

# 剑气离手后独立推进，保存出招时的方向、伤害与每一道已经击中的目标。
var crescents:Array=[]
func _cast(at:Vector3,direction:Vector3,height:float,beat:int,power:float,source:Unit=null)->void:
	var tilt:=1 if beat==0 else -1
	var heading:=direction.rotated(Vector3.UP,0.105*tilt)
	var start:=at+Vector3.UP*(height+1.1)
	crescents.append({"start":start,"pos":start,"face":heading,"tilt":tilt,"power":power,
		"source":units.find(source) if source else -1,"seen":PackedInt32Array(),"distance":0.0})

func _advance_crescents(dt:float,begin:=0)->void:
	for i in range(crescents.size()-1,begin-1,-1):
		var wave:Dictionary=crescents[i]
		var old:Vector3=wave.pos
		var length:=minf(Move.WAVE_RANGE,wave.distance+dt*Move.WAVE_SPEED)
		var end:Vector3=wave.start+wave.face*length
		var ground:float=campaign.terrain.height(end)
		end.y=lerpf(wave.start.y,ground+0.2,length/Move.WAVE_RANGE)
		# 避免长帧越过墙面或上坡地面。
		var stopped:=false
		var steps:=maxi(1,ceili((length-wave.distance)/0.4))
		for n in steps:
			var point:=old.lerp(end,float(n+1)/steps)
			if point.y<campaign.terrain.height(point) or not campaign.terrain.clear_line(wave.start,point):
				stopped=true
				break
			wave.pos=point
		wave.distance=length
		var source:=units[wave.source] if wave.source>=0 else null
		_path_hits(old,wave.pos,wave.face,wave.power,wave.seen,source,true)
		if stopped or length>=Move.WAVE_RANGE:
			effect.emit("spark",wave.pos,wave.face,3)
			crescents.remove_at(i)

# 突进与剑气都扫过两帧之间的线段。沿实际位移扫过圆形范围，盾墙仍能挡住突进。
func _path_hits(start:Vector3,end:Vector3,forward:Vector3,power:float,seen:PackedInt32Array,source:Unit,blade:bool)->void:
	var width:=Move.WAVE_WIDTH if blade else Move.DASH_WIDTH
	var path:=(end-start).slide(Vector3.UP)
	var length:=path.length()
	var axis:=path/length if length>0.0001 else forward
	var before:=hits
	var first:=seen.is_empty()
	var friendly:=source==null or source.kind==4
	for i in range(-1 if source and source.kind!=4 else 0,units.size()):
		var target:=units[i] if i>=0 else null
		if target and (target.kind==4)==friendly:
			continue
		if target and target.hp<=0 and (source or target.fall<=0 or not target.soldier()):
			continue
		if not source and campaign.duel and target!=boss:
			continue
		var at:=target.pos if target else player
		var delta:=at-start
		var along:=delta.dot(axis)
		if along<(0.0 if blade else -width) or along>length+(0.5 if blade else width) or i in seen:
			continue
		var contact:=start.lerp(end,clampf(along/maxf(0.001,length),0,1))
		var offset:=(at-contact).slide(Vector3.UP)
		if blade:
			if absf(offset.dot(forward.cross(Vector3.UP)))>width:
				continue
			var feet:=at.y+(target.launch_height()+target.leap() if target else air_height)
			if contact.y<feet-1.25 or contact.y>feet+3.15:
				continue
		elif offset.length_squared()>width*width or absf(at.y-contact.y)>3.2:
			continue
		if not campaign.terrain.clear_line(contact,at):
			continue
		seen.append(i)
		var lift:float=Move.AIR_LIFT[Move.Weapon.MOON] if blade else Move.BURST_LIFT[Move.Weapon.SILVER]
		var impulse:=forward*20
		if not blade:
			# 枪路中心向前抛，越靠外侧越向两翼掀开。
			var lateral:=offset.slide(forward)/width
			impulse=(forward+lateral).normalized()*Move.DASH_PUSH
		if not target:
			_incoming(source,power,false,true)
		else:
			var damage:=power if source else _player_damage(target,power,blade)
			_damage(target,damage,impulse,source==null,source,lift*(0.65 if target.elite else 1.0),0.55 if blade else Move.DASH_FLIGHT,forward)
	if not source and (hits>before or (first and not seen.is_empty())):
		# 整段突进只顿一次，避免每经过一名士兵都打断冲刺。
		if first:
			_feedback(true)
		else:
			strike=1

func _move_along(origin:Vector3,direction:Vector3,distance:float,mover:Unit=null)->Vector3:
	var at:=origin
	var parts:=ceili(distance/0.6)
	for i in parts:
		var goal:=at+direction*(distance/parts)
		at=_travel(at,goal,mover.radius if mover else 0.52,mover)
	return at

func _range_bonus()->float:
	return build.radius("musou")+(2.0 if level>=3 else 0.0)

func _power()->float:
	return move_set.power*(1+0.075*(level-1))*(1.09 if forge==0 else 1.0)*build.damage(action)/move_set.beats

func _move_phase(from:float,to:float)->void:
	var bonus:=_range_bonus() if move_set.charges() else 0.0
	var distance:=move_set.travel_at(to,bonus)-move_set.travel_at(from,bonus)
	if distance<=0:
		return
	# 锁定近处武将时在身前落枪，避免越过目标后向空处上挑。
	if move_set.aerial() and hero==Move.Weapon.SILVER and lock>=0:
		distance=minf(distance,maxf(0,(units[lock].pos-player).dot(face)-2.4))
	var old:=player
	player=_move_along(old,face,distance)
	if move_set.charges():
		_path_hits(old,player,face,_power(),_cut,null,false)
		if not _dash_objective:
			_dash_objective=break_gate(_power(),Move.DASH_WIDTH) or campaign.strike(self,_power(),Move.DASH_WIDTH)
			if _dash_objective:
				_combo()

func _feedback(strong:bool,last:=true)->void:
	strike=1
	shake=1.0 if strong else 0.32
	pulse=1.0 if strong else 0.31
	_stop=(0.105 if hero in [1,2] else 0.075) if strong else (0.038 if last else 0.024)
	sound.emit("hit")

func _attack():
	var special:=action=="musou"
	var heavy:=action in ["heavy","counter"]
	var last:=_next_beat+1==move_set.beats
	var power:=_power()
	var radius:=move_set.reach(_next_beat)+(_range_bonus() if special else build.radius(action)*0.5)
	if special and hero==Move.Weapon.SERPENT:
		sound.emit("roar" if last else "voice2")
	elif _next_beat==0:
		sound.emit("roar" if special else "voice"+str(hero))
	if special:
		effect.emit(move_set.burst_effect(_next_beat),player,face,radius)
	elif move_set.aerial():
		if move_set.casts_wave():
			_cast(player,face,air_height,_next_beat,power)
		elif last:
			effect.emit("air_thrust" if hero==Move.Weapon.SILVER else "slam",player,face,radius)
		else:
			effect.emit("air_spin",player+Vector3.UP*air_height,face,radius)
	elif action=="counter" or (heavy and last and hero==2):
		effect.emit(action,player,face,radius)
	if move_set.charges():
		_path_hits(player,player,face,power,_cut,null,false)
		return
	var old:=hits
	var hit_body:=false
	var ordered:Array[Vector2]=[]
	var limited:=not move_set.hits_all()
	var limit:=HEAVY_TARGETS if heavy else LIGHT_TARGETS+int(combo==4)
	for index in (0 if move_set.casts_wave() else units.size()):
		var u:=units[index]
		if u.kind==4 or (campaign.duel and u!=boss) or (u.hp<=0 and (u.fall<=0 or not u.soldier())):
			continue
		var to := u.pos - player
		if to.length_squared()>radius*radius or absf(to.y)>3.2:
			continue
		if not move_set.covers(to,face,_next_beat):
			continue
		if not campaign.terrain.clear_line(player,u.pos):
			continue
		var distance:=to.length_squared()
		if u.hp<=0:
			distance+=radius*radius+1
		elif u==boss or u.officer!="" or index==lock:
			distance-=radius*radius
		ordered.append(Vector2(distance,index))
	ordered.sort()
	for entry in ordered:
		var index:=int(entry.y)
		var u:=units[index]
		if limited and index not in _cut:
			if _cut.size()>=limit:
				continue
			_cut.append(index)
		var d:=(u.pos-player).slide(Vector3.UP).normalized()
		if d.is_zero_approx():
			d=face
		var damage:=_player_damage(u,power)
		var push:=18.0 if heavy else 8.0
		if form=="rush":
			push=86.0 if heavy else 65.0
			d=(face*1.6+d).normalized()
		if u.kind==1 and not u.braced and not heavy and not special and u.face.dot(d)<-0.2:
			damage*=0.24
			if form!="rush":
				push=3
		var lift:=0.0
		var flight_time:=0.55
		var impulse:=d*(push if last else (2.0 if u.braced else -2.0))
		if special:
			impulse=move_set.burst_impulse(_next_beat,d,face)
			lift=move_set.burst_lift(_next_beat)
			if hero==Move.Weapon.SERPENT and last:
				flight_time=0.85
		elif move_set.aerial() and last:
			lift=Move.AIR_LIFT[hero]
			if hero==Move.Weapon.SILVER:
				impulse=(face+d).normalized()*28 if d.dot(face)>0 else d*28
			else:
				impulse=d*(34 if hero==Move.Weapon.SERPENT else 22)
		elif last and form=="rush":
			lift=5.2 if heavy else 3.65
			flight_time=1.05 if heavy else 0.84
		elif last and action=="heavy" and u.soldier():
			if u.pos.distance_squared_to(player)<1.35*1.35:
				d=face
			var profile:Vector3=Move.LAUNCH[combo]
			lift=profile.y
			flight_time=profile.z
			impulse=d*profile.x
			if combo==2:
				impulse+=d.cross(Vector3.UP)*7.0
		if u.elite:
			lift*=0.65
		hit_body=hit_body or u.hp<=0
		_damage(u,damage,impulse,true,null,lift,flight_time,d if special or move_set.aerial() else Vector3.ZERO)
	if break_gate(power,radius) or ((stage!=3 or last) and campaign.strike(self,power,radius)):
		_combo()
	if hits>old or hit_body:
		_feedback(last and (heavy or special or combo==4),last)

func _start_move(mode: String, branch: int):
	var height:=air_height
	form=""
	if mode in ["light","heavy"]:
		if jumping>0:
			form="air"
			air_used=true
			plunge_height=height
			branch=0 if mode=="heavy" else 3
		elif run_time>=1:
			form="rush"
			branch=1
	run_time=0
	combo = branch
	move_set = Move.new(Move.HERO_WEAPONS[hero],mode,branch,form)
	_begin(mode,move_set.duration)
	_next_beat = 0
	_cut.clear()
	_dash_objective=false
	if move_set.aerial():
		jumping=duration*Move.AIR_LAND[hero]
	var ground:=mode in ["light","heavy"] and form==""
	if not ground or _chain<=0 or chain_inputs.length()>=4 and mode=="light":
		chain_inputs=""
	if ground:
		chain_inputs+="轻" if mode=="light" else "重"
	_chain=duration+0.37 if ground and chain_inputs.length()<5 else 0.0
	_rage_budget = (18 if mode == "light" else 25)*build.rage_gain
	last_move = move_set.title
	move_time = 0.69 if mode == "light" else 1.15
	if mode!="light":
		sound.emit("heavy" if mode == "counter" else mode)
	_buffer_time = 0

func _begin(mode: String, seconds: float):
	action = mode
	progress = 0
	duration = seconds

func _lockable(u:Unit)->bool:
	return u.hp>0 and (u==boss or (not campaign.duel and u.kind!=4 and u.officer!=""))

func _nearest() -> int:
	var best:=29.0*29.0
	var index:=-1
	for i in units.size():
		var u:=units[i]
		if not _lockable(u):
			continue
		var dist:=u.pos.distance_squared_to(player)
		if dist<best:
			best=dist
			index=i
	return index

func _control(dt: float, move: Vector3, held: Dictionary, tapped: Dictionary):
	if lock>=0:
		var defending:=held.has("guard") or action in ["guard","parry"] or (action=="hit" and duration==STAGGER_TIME)
		if lock>=units.size() or not _lockable(units[lock]) or (not defending and units[lock].pos.distance_squared_to(player)>36*36):
			lock=-1
	if tapped.has("lock"):
		lock = _nearest() if lock < 0 else -1
	if tapped.has("clear"):
		lock = -1
	_advance_crescents(dt)
	wind_shell=maxf(0,wind_shell-dt)
	if action!="heavy" or form!="air":
		jumping=maxf(0,jumping-dt)
	if airborne>0:
		run_time=0
		airborne=maxf(0,airborne-dt)
		progress=1-airborne/IMPACT_TIME
		speed=flight*(15-10*progress)
		player=_travel(player,player+speed*dt,0.62)
		if airborne<=0:
			speed=Vector3.ZERO
			action="idle"
			shake=0.8
			effect.emit("slam",player,Vector3.UP,2.3)
		return
	if action=="hit" and duration in [STAGGER_TIME,PUSH_TIME]:
		# 重击硬直期间禁止以闪避、无双或持续按住格挡取消失衡。
		progress=minf(1,progress+dt/duration)
		var decay:=exp(-5*dt)
		player=_travel(player,player+speed*((1-decay)/5),0.52)
		speed*=decay
		if progress>=1:
			action="idle"
			speed=Vector3.ZERO
		return
	if tapped.has("jump") and jumping<=0 and action in ["idle","guard"]:
		jumping=JUMP_TIME
		air_used=false
		action="idle"
		run_time=0
		_chain=0
		sound.emit("dodge")
	for cmd in ["light","heavy","dodge","musou"]:
		if tapped.has(cmd):
			_buffer = cmd
			_buffer_time = 0.34
	if action == "guard" and not held.has("guard"):
		action = "idle"
	if _buffer_time > 0 and _buffer == "musou" and action != "musou" and jumping<=0:
		if rage >= 100:
			_start_move("musou",0)
			rage = 0
			blast = 1.0
			burst_time=0.00001
			time_scale=0
			closeup=0
			_stop=0
			_slow=0
			speed=Vector3.ZERO
			return
		else:
			message("无双尚未蓄满")
		_buffer_time = 0
	if _buffer_time > 0 and _buffer == "dodge" and jumping<=0 and evade_cd <= 0 and action != "musou":
		_begin("dodge", 0.34)
		_dodge_origin = player
		_dodge_time = DODGE_WINDOW
		if move.length_squared() > 0:
			face = move
		invincible = maxf(invincible,0.41)
		evade_cd = 0.65*build.dodge_cd
		_buffer_time = 0
		sound.emit("dodge")
	if jumping<=0 and action in ["light","heavy"] and progress > 0.54 and held.has("guard"):
		action = "idle"
	if action == "idle" or action == "guard":
		if lock >= 0:
			face = (units[lock].pos - player).slide(Vector3.UP).normalized()
		elif move.length_squared() > 0:
			face = move.normalized()
		if jumping>0 and air_used:
			_buffer_time=0
		elif jumping>0 and jumping<=JUMP_TIME-0.14 and _buffer_time>0 and _buffer in ["light","heavy"]:
			_start_move(_buffer,0)
		elif jumping>0:
			run_time=0
		elif _buffer_time > 0 and _buffer == "heavy" and counter_time > 0:
			counter_time = 0
			var chase := (focus - player).slide(Vector3.UP)
			if chase.length_squared() > 0.05:
				face = chase.normalized()
			_start_move("counter",0)
			invincible = 0.39
		elif held.has("guard"):
			if action != "guard":
				guard_time = 0
				_begin("guard", 1.0)
			guard_time += dt
		elif (_buffer_time>0 and _buffer=="heavy") or (held.has("heavy") and not (_buffer_time>0 and _buffer=="light")):
			_start_move("heavy",chain_inputs.length() if _chain>0 else 0)
		elif held.has("light") or (_buffer_time > 0 and _buffer == "light"):
			_start_move("light",1 if _chain <= 0 else chain_inputs.length() % 4 + 1)
	if action != "idle" and action != "guard":
		var before:=progress
		var goal:=minf(1.0,progress+dt/duration)
		var scripted:=action=="musou" or (action=="heavy" and form=="air")
		while action in ["heavy","light","musou","counter"] and _next_beat < move_set.beats:
			var impact_at:=move_set.beat_time(_next_beat)
			var sweep_at:=maxf(0.01,impact_at-0.085/duration)
			if before<sweep_at and goal>=sweep_at:
				sound.emit("sweep" if action!="light" or form=="rush" else "swish")
			if goal>=impact_at:
				if scripted:
					_move_phase(before,impact_at)
					before=impact_at
				progress=impact_at
				_attack()
				if move_set.casts_wave() and goal>impact_at:
					_advance_crescents((goal-impact_at)*duration,crescents.size()-1)
				_next_beat+=1
			else:
				break
		if scripted:
			_move_phase(before,goal)
			speed=Vector3.ZERO
			if move_set.aerial():
				jumping=maxf(0,(Move.AIR_LAND[hero]-goal)*duration)
		progress=goal
		if progress>=1:
			action="idle"
		if scripted:
			return
	var running:=action=="idle" and jumping<=0 and move.length_squared()>0.04
	if not running:
		run_time=0
	var desired := move * 9.2 * (1.2 if run_time>=1 else 1.0)
	if action == "dodge":
		desired = face * (23 - 13*progress)
	elif action in ["heavy","light","counter","musou"]:
		# 近身重击限制跨步距离，避免多段招式越过浮空目标。
		var drive:=move_set.step
		if action=="heavy" and form=="" and combo<4:
			drive=minf(drive,3.65/duration)
		var thrust := drive * sin(PI*clampf(progress/0.53,0,1))
		desired = move * (5.9 if action == "light" else 2.5) + face * thrust
	elif action != "idle":
		desired *= 0.23
	speed = speed.lerp(desired, 1 - exp(-dt * 21))
	var previous:=player
	player = _travel(player,player + speed*dt*_crowd_pace(speed)*campaign.terrain.pace(player,speed.normalized()),0.52)
	if running and (player-previous).slide(Vector3.UP).length()>dt*0.6:
		if run_time<1 and run_time+dt>=0.99999:
			wind_shell=0.56
			sound.emit("dodge")
			run_time=1.0
		else:
			run_time=minf(1,run_time+dt)
	else:
		run_time=0

# 按盾兵所在的相邻网格登记碰撞，双方走相同的连续位移判定。
var _shield_cells:Dictionary={}
# 只对迎面挤入人群的地面移动施加阻力，脱离人群时不拖脚。
func _crowd_pace(velocity:Vector3)->float:
	if _active.is_empty() or velocity.is_zero_approx() or air_height>1.2:
		return 1.0
	var direction:=velocity.normalized()
	var cell:=_cell_id(player)
	var drag:=0.0
	for offset:int in AROUND:
		var k:=_crowd[cell+offset]
		while k>=0:
			var u:=units[k]
			k=u.next
			if u.kind==4 or u.braced or u.hp<=0 or u.launch>0 or u.officer!="":
				continue
			var delta:=u.pos-player
			var ahead:=direction.dot(delta)
			if ahead<=0 or delta.length_squared()>4.0:
				continue
			var distance:=delta.length()
			drag+=0.32*(1.0-smoothstep(0.9,1.85,distance))*ahead/distance
			if drag>=0.6:
				return 0.4
	return 1.0-drag

func _blocks_path(u:Unit)->bool:
	return u.hp>0 and (u.braced or (u.kind==1 and u.launch<=0 and u.stun<=0))

func _register_shield(u:Unit)->void:
	var cell:=_cell_id(u.pos)
	for offset:int in AROUND:
		var key:=cell+offset
		if not _shield_cells.has(key):
			_shield_cells[key]=[]
		_shield_cells[key].append(u)

func _travel(origin:Vector3,goal:Vector3,radius:float,mover:Unit=null)->Vector3:
	if origin==goal:
		return origin
	var step:=(goal-origin).slide(Vector3.UP)
	if step.length_squared()>1.0:
		var parts:=ceili(step.length())
		var p:=origin
		for i in parts:
			p=_travel(p,p+step/parts,radius,mover)
		return p
	if _shield_cells.is_empty():
		return constrain(goal,radius)
	var cell:=_cell_id(origin)
	if _shield_cells.has(cell):
		for shield:Unit in _shield_cells[cell]:
			if mover==null and not shield.braced and shield.kind!=4:
				continue
			if shield==mover or not _blocks_path(shield) or absf(origin.y-shield.pos.y)>1.6:
				continue
			var away:=(origin-shield.pos).slide(Vector3.UP)
			var gap:=(0.75 if shield.braced else 0.52)+radius
			var toward:=-away.dot(step)
			if toward<=0:
				continue
			var length_sq:=step.length_squared()
			var c:=away.length_squared()-gap*gap
			var discriminant:=toward*toward-length_sq*c
			if discriminant<=0:
				continue
			var hit:=maxf(0,(toward-sqrt(discriminant))/length_sq)
			if hit<1:
				var normal:=(away+step*hit).normalized()
				step=step*hit+step.slide(normal)*(1-hit)
	return constrain(origin+step,radius)

func constrain(p: Vector3, radius: float) -> Vector3:
	return campaign.terrain.constrain(p,radius)

func _formation_target(u:Unit,contact:Squad)->int:
	if not contact or contact.alive<=0:
		return -1
	var choice:=-1
	var best:=196.0 if u.kind==4 else minf(144,player.distance_squared_to(u.pos))
	for k in range(contact.first,contact.first+contact.size):
		var opponent:=units[k]
		if opponent.hp<=0:
			continue
		var d:=u.pos.distance_squared_to(opponent.pos)
		if d<best:
			best=d
			choice=k
	return choice
func _heavy_order(group:Squad)->void:
	if elapsed<group.heavy_at or group.alive<2 or group.station>campaign.terrain.opened or group.departing:
		return
	if not group.nearby and group.center.distance_squared_to(player)>pow(group.radius+6,2):
		return
	var ready:Array[int]=[]
	var slots:=maxi(0,6-threats.size())
	for i in range(group.first,group.first+group.size):
		var u:=units[i]
		if u.hp<=0 or u.officer!="" or u.braced or u.wind>0 or u.stun>0 or u.recovery>0 or u.wait>0.35:
			continue
		if u.weapon not in [Move.Weapon.SABER,Move.Weapon.SHIELD,Move.Weapon.PIKE] or (u.kind==1 and group.wall_until>elapsed):
			continue
		var k:=u.local_foe
		if k<0 and (group.ally or slots==0):
			continue
		var at:=units[k].pos if k>=0 else player
		if u.pos.distance_squared_to(at)<=pow(u.drive_distance()+1.6,2) and campaign.terrain.clear_line(u.pos,at):
			ready.append(i)
	if ready.is_empty():
		return
	group.heavy_at=elapsed+_rng.randf_range(4.2,6.8)
	var count:=mini(ready.size(),mini(_rng.randi_range(2,3),ceili(group.alive*0.25)))
	for n in count:
		var u:=units[ready.pop_at(_rng.randi_range(0,ready.size()-1))]
		if u.local_foe<0:
			if slots<=0:
				continue
			slots-=1
		u.target=u.local_foe
		u.aim=units[u.target].pos if u.target>=0 else player
		u.face=(u.aim-u.pos).slide(Vector3.UP).normalized()
		u.style=4
		u.technique=null
		u.telegraph=1.16
		u.wind=u.telegraph
		u.moving=false

func _windup(u: Unit, i: int, aim: Vector3):
	u.style = (u.sequence+i) % 2
	u.telegraph = TELL[0 if u.kind==0 and u.weapon==Move.Weapon.PIKE else u.profile]+0.09 + (0.12 if u.style else 0)
	if u.weapon<Move.Weapon.HALBERD:
		# 同一武器共用玩家招式表，AI 留出可辨识的起势。
		u.technique=u.next_move()
		u.dash_hits.clear()
		u.beat=0
		u.style=0
		u.telegraph=maxf(0.54 if u!=boss else 0.72,u.technique.duration*0.75)
	elif u == boss:
		u.style = (u.sequence + stage + phase) % 4
		u.telegraph = [0.82,0.91,1.22,0.67][u.style] - 0.04*phase
		sound.emit("heavy")
	u.sequence += 1
	u.aim = aim
	u.wind = u.telegraph
	u.followup = false

func _connects(u: Unit, at: Vector3, reach: float) -> bool:
	var delta := at-u.pos
	if delta.length_squared() > reach*reach:
		return false
	if u.troop_heavy():
		return u.face.dot(delta.slide(Vector3.UP).normalized())>=0.5
	if u.technique:
		return u.technique.covers(delta,u.face,maxi(0,u.beat-1))
	if (u == boss and u.style == 2) or (u.kind == 1 and u.style == 1):
		return true
	return u.face.dot(delta.normalized()) >= (-0.25 if u.kind == 5 or u.style == 0 else 0.60)

func _release(u: Unit, i: int, target: Unit):
	var reach := u.range_of_attack()
	u.recovery = BOSS_RECOVERY if u==boss else RECOVERY
	if u==boss or (u.officer!="" and u.pos.distance_squared_to(player)<144):
		var planting:=u.technique and u.technique.mode=="musou" and u.weapon==Move.Weapon.SERPENT
		sound.emit("voice2" if planting else "roar")
	elif u.pos.distance_squared_to(player)<81:
		sound.emit("cry")
	u.wait = _rng.randf_range(0.86,1.54)
	if u==boss:
		u.wait=1.04-phase*0.18
	elif u.weapon in [Move.Weapon.LANCE,Move.Weapon.BOW]:
		u.wait=_rng.randf_range(1.7,3.8)
	if u.technique:
		u.recovery=u.technique.duration*(1-u.technique.beat_time(0))
		u.wait+=u.recovery
		_weapon_beat(u)
		return
	if u.weapon==Move.Weapon.LANCE or (u.weapon==Move.Weapon.HALBERD and u.style==1):
		u.dash = 0.55 if u == boss else 0.81
		return
	if u.weapon==Move.Weapon.BOW:
		if arrows.size() < 26:
			var velocity := (u.aim-u.pos-Vector3.UP*0.25).normalized()
			if velocity.is_zero_approx():
				return
			for j in u.style+1:
				arrows.append([u.pos+Vector3.UP*1.4,velocity*(22-6*j),1.7,i,u.target])
			if u.pos.distance_squared_to(player) < 16*16:
				sound.emit("bow")
		return
	if u.troop_heavy():
		u.recovery=0.46
		u.wait+=0.6
		if u.pos.distance_squared_to(player)<24*24:
			effect.emit("heavy",u.pos,u.face,reach)
		if target:
			if _connects(u,target.pos,reach) and campaign.terrain.clear_line(u.pos,target.pos):
				_damage(target,u.force*1.8,u.face*20,false,u)
		elif u.kind!=4 and campaign.terrain.clear_line(u.pos,player) and (_connects(u,player,reach) or (_dodge_time>0 and _connects(u,_dodge_origin,reach))):
			_incoming(u,u.force*1.8)
		return
	if target:
		if _connects(u,target.pos,reach) and campaign.terrain.clear_line(u.pos,target.pos):
			_damage(target,u.force,u.face*4,false,u)
	elif u.kind != 4 and (_connects(u,player,reach) or (_dodge_time>0 and _connects(u,_dodge_origin,reach))):
		_incoming(u, u.force + (phase*4 if u==boss else 0))
	if u == boss and u.stun <= 0:
		effect.emit("slam",u.pos,u.face,reach)
		if u.style == 3 and not u.followup:
			u.followup = true
			u.telegraph = 0.44
			u.wind = u.telegraph
			u.face = (player-u.pos).slide(Vector3.UP).normalized()

func _officer_power(u:Unit)->float:
	return u.force*clampf(u.technique.power/90,0.8,2.4)/u.technique.beats

func _officer_travel(u:Unit,from:float,to:float)->void:
	var move:=u.technique
	var distance:=move.travel_at(to)-move.travel_at(from)
	if distance<=0:
		return
	if move.aerial() and move.weapon==Move.Weapon.SILVER:
		distance=minf(distance,maxf(0,(u.aim-u.pos).dot(u.face)-2.4))
	var old:=u.pos
	u.pos=_move_along(old,u.face,distance,u)
	if move.charges():
		_path_hits(old,u.pos,u.face,_officer_power(u),u.dash_hits,u,false)

func _weapon_beat(u:Unit)->void:
	var move:=u.technique
	var reach:=move.reach(u.beat)
	var damage:=_officer_power(u)
	var beat:=u.beat
	u.beat+=1
	if move.casts_wave():
		_cast(u.pos,u.face,u.leap(),beat,damage,u)
		return
	var special:=move.mode=="musou"
	var last:=u.beat==move.beats
	if u.pos.distance_squared_to(player)<32*32:
		var event:=move.burst_effect(beat) if special else move.mode
		if move.aerial():
			event="air_spin" if not last else ("air_thrust" if move.weapon==Move.Weapon.SILVER else "slam")
		if special and move.weapon==Move.Weapon.SERPENT and last:
			sound.emit("roar")
		effect.emit(event,u.pos+Vector3.UP*u.leap(),u.face,reach)
	if move.charges():
		_path_hits(u.pos,u.pos,u.face,damage,u.dash_hits,u,false)
		return
	if u.kind!=4 and _connects(u,player,reach) and campaign.terrain.clear_line(u.pos,player):
		_incoming(u,damage,false,special and last)
	if u.stun>0 or u.hp<=0:
		return
	var remaining:=units.size() if move.hits_all() else (HEAVY_TARGETS if move.mode in ["heavy","counter"] else LIGHT_TARGETS+int(move.combo==4))
	for other in units:
		if other.hp<=0 or (other.kind==4)==(u.kind==4):
			continue
		if _connects(u,other.pos,reach) and campaign.terrain.clear_line(u.pos,other.pos):
			var d:=(other.pos-u.pos).slide(Vector3.UP).normalized()
			var lift:float=move.burst_lift(beat) if special else (Move.AIR_LIFT[move.weapon] if move.aerial() and last else 0.0)
			var impulse:=move.burst_impulse(beat,d,u.face) if special else (d*22 if lift>0 else u.face*5)
			_damage(other,damage,impulse,false,u,lift*(0.65 if other.elite else 1.0),0.55,d if special or move.aerial() else u.face)
			remaining-=1
			if remaining==0:
				break

func _advance_unit(i:int,u:Unit,dt:float,contact:Squad=null,intercept:=-2):
	u.flash = maxf(0,u.flash-dt)
	var prior:=u.pose_phase() if u.technique and (u.wind>0 or u.recovery>0) else 1.0
	if u!=boss or u.dash<=0:
		u.recovery = maxf(0,u.recovery-dt)
	u.down=maxf(0,u.down-maxf(0,dt-u.launch))
	u.launch = maxf(0,u.launch-dt)
	if u.style==4 and u.wind<=0 and u.recovery<=0:
		u.style=0
	if u.fall > 0 or u.stun > 0:
		var decay:=exp(-6*dt)
		u.pos=_travel(u.pos,u.pos+u.recoil*((1.0-decay)/6.0),0.43,u)
		u.recoil*=decay
		u.fall = maxf(0, u.fall - dt)
		u.stun = maxf(0, u.stun - dt)
		return
	if u.technique and u.wind<=0 and prior<1 and u.beat>0:
		var phase_now:=u.pose_phase()
		while u.beat<u.technique.beats and phase_now>=u.technique.beat_time(u.beat):
			var impact_at:=u.technique.beat_time(u.beat)
			_officer_travel(u,prior,impact_at)
			prior=impact_at
			_weapon_beat(u)
			if u.stun>0 or u.hp<=0:
				return
		_officer_travel(u,prior,phase_now)
	if u.recovery>0 and u.wind<=0 and u.dash<=0 and (u!=boss or u.technique):
		if u.target>=0 and units[u.target].hp<=0:
			u.target=u.local_foe
		u.wait-=dt
		u.moving=false
		return
	var ally := u.kind == 4
	var range_sq := player.distance_squared_to(u.pos)
	var far:=intercept==-2 and range_sq>22*22 and not contact and u.local_foe<0 and u.kind!=5 and not ally and u.dash<=0 and u.wind<=0
	if far:
		if (i + _frame) % 6 != 0:
			return
		dt *= 6
	if u.kind<5 and u.dash<=0:
		var lost:=u.target>=0 and units[u.target].hp<=0
		if lost:
			u.wind=0
			if u.troop_heavy():
				u.style=0
		if u.wind<=0:
			if u.local_foe>=0 and units[u.local_foe].hp>0:
				u.target=u.local_foe
			elif intercept!=-2:
				u.target=intercept
			elif u.melee or (not ally and range_sq<CONTACT_RANGE*CONTACT_RANGE):
				u.target=-1
			elif lost or (i+_frame)%18==0:
				u.target=_formation_target(u,contact)
			if not u.melee and u.target<0 and campaign.hold(self,i,u):
				return
	var target := units[u.target] if u.target >= 0 else null
	var aim := target.pos if target else player
	if contact and not target and (ally or range_sq>16*16):
		aim=contact.center
	if ally and not target and not contact:
		aim=campaign.destination(self)
	var dist := aim.distance_to(u.pos)
	u.wait -= dt
	u.moving = false
	if ally and routed and i>=ENEMIES+ESCORT_SIZE:
		u.face = Vector3.BACK
		u.pos=_travel(u.pos,u.pos + u.face*5*dt,0.45,u)
		u.moving = true
		return
	if u.dash > 0:
		u.dash -= dt
		u.pos=_travel(u.pos,u.pos + u.face*dt*(21 if u == boss else 18),0.48,u)
		u.moving = true
		if dist < 1.95 or (not target and _dodge_time > 0 and _dodge_origin.distance_squared_to(u.pos)<3.8):
			if target:
				_damage(target,38*(1.4 if u.elite else 1.0), u.face * 8, false,u)
			else:
				_incoming(u, u.force)
			u.dash = 0
	elif u.wind > 0:
		if u.troop_heavy():
			# 蓄力锁定方向，最后 0.34 秒沿原朝向突进，允许侧闪。
			var step:=smoothstep(0,HEAVY_DRIVE,u.wind)-smoothstep(0,HEAVY_DRIVE,u.wind-dt)
			var travel:=minf(u.drive_distance()*step,maxf(0,(u.aim-u.pos).dot(u.face)-1.15))
			if travel>0:
				u.pos=_travel(u.pos,u.pos+u.face*travel,u.radius,u)
		if u.technique and u.technique.variant=="rush":
			var stride:=maxf(0,dist-1.6)
			var pace:=u.technique.step*sin(PI*u.pose_phase()/0.53)
			u.pos=_travel(u.pos,u.pos+u.face*minf(stride,pace*dt),u.radius,u)
		if u.wind>0.08 and u.wind-dt<=0.08 and u.weapon!=Move.Weapon.BOW and range_sq<14*14:
			sound.emit("officer_swing" if u==boss or u.officer!="" else "soldier_swing")
		u.wind -= dt
		if u.technique and u.technique.aerial():
			_officer_travel(u,prior,u.pose_phase() if u.wind>0 else u.technique.beat_time(0))
		if u.wind <= 0:
			_release(u,i,target)
	else:
		var heading:Vector3=campaign.terrain.waypoint(u.pos,aim) if u==boss and dist>4 and not campaign.duel else aim
		var direction:=(heading-u.pos).slide(Vector3.UP)
		if direction.length_squared()>0.01:
			u.face=direction.normalized()
		var reach:float=REACH[u.profile]
		if (u==boss or u.officer!="") and u.weapon<Move.Weapon.HALBERD and u.wait<=0:
			var move:=u.next_move()
			reach=move.reach()+(4.0 if move.variant=="rush" else 0.0)
		if (target or (not ally and aim==player)) and dist<reach and u.wait<=0:
			# 限制同时攻击玩家的兵数，保证每个危险动作都能读到前摇。
			if target or u == boss or threats.size() < 6:
				_windup(u,i,aim)
			else:
				u.wait = _rng.randf_range(0.34,1.2)
		else:
			var gap:=minf(reach-0.12,1.25+(i%7)*0.16)
			if u.kind == 5:
				gap = 2.9
			elif u.weapon==Move.Weapon.BOW:
				gap = 12
			elif u.officer=="" and u.kind!=3:
				# Stop outside the separation radius, but always within striking distance.
				var spacing:=u.radius+0.16+(target.radius+0.16 if target else 0.63)
				gap=minf(reach-0.08,maxf(gap,spacing+0.06))
			var resume:=minf(reach-0.02,gap+0.18) if target or not ally else gap+0.18
			if dist>resume and dist>gap:
				var pace: float = SPEED[u.kind]
				if far and target == null:
					pace = 0.40 + (i % 5)*0.17
				if u.kind == 5 and dist > 24:
					pace = 0.38
				var old:=u.pos
				u.pos=_travel(u.pos,u.pos+u.face*minf(dist-gap,dt*pace*campaign.terrain.pace(u.pos,u.face)),minf(u.radius,0.72),u)
				u.moving = u.pos.distance_squared_to(old)>dt*dt*0.16
	if (u.wind>0 or u.dash>0) and u.target < 0 and not ally:
		threats.append(u)

func _cell_id(p:Vector3)->int:
	return (floori((p.z+Land.OZ)/CONTACT_RANGE)+1)*GRID_WIDTH+floori((p.x+Land.OX)/CONTACT_RANGE)+1
func _guard_target(u:Unit,hostile:bool,archer:=false)->void:
	var cell:=_cell_id(u.pos)
	var best:=SHEATHE_DISTANCE*SHEATHE_DISTANCE if archer else GUARD_LOCAL_RANGE*GUARD_LOCAL_RANGE
	if archer:
		best=minf(best,u.pos.distance_squared_to(player))
	var reach:=2 if archer else 1
	for row in range(cell-GRID_WIDTH*reach,cell+GRID_WIDTH*(reach+1),GRID_WIDTH):
		for col in range(row-reach,row+reach+1):
			if col<0 or col>=_crowd.size():
				continue
			var k:=_crowd[col]
			while k>=0:
				var other:=units[k]
				if (other.kind==4)==hostile:
					var d:=u.pos.distance_squared_to(other.pos)
					if d<best and campaign.terrain.clear_line(u.pos,other.pos):
						u.local_foe=k
						best=d
				k=other.next
func _separate(u:Unit,index:int,dt:float)->void:
	var p:=u.pos
	var cell:=_cell_id(p)
	var ally:=u.kind==4
	u.body=u.radius+0.16
	u.local_foe=-1
	u.closest=CONTACT_RANGE*CONTACT_RANGE if ally else minf(CONTACT_RANGE*CONTACT_RANGE,p.distance_squared_to(player))
	u.push=Vector3.ZERO
	for offset:int in AROUND:
		var k:=_crowd[cell+offset]
		while k>=0:
			var other:=units[k]
			var delta:=p-other.pos
			var d:=delta.length_squared()
			if d<CONTACT_RANGE*CONTACT_RANGE:
				if ally!=(other.kind==4) and (d<u.closest or d<other.closest) and campaign.terrain.contact_open(p,other.pos):
					if d<u.closest:
						u.local_foe=k
						u.closest=d
					if d<other.closest:
						other.local_foe=index
						other.closest=d
				var gap:=1.33 if u.braced and other.braced else u.body+other.body
				if d<gap*gap:
					var dist:=sqrt(d)
					var axis:=delta/dist if dist>0.0001 else Vector3.RIGHT.rotated(Vector3.UP,index*2.4)
					var force:=axis*minf(maxf(0,gap-dist-0.015)*0.32,dt*4.0)
					if not u.braced:
						u.push+=force
					if not other.braced:
						other.push-=force
			k=other.next
	u.next=_crowd[cell]
	_crowd[cell]=index
	_active.append(u)
func _contacts(dt:float)->void:
	_shield_cells.clear()
	_crowd.fill(-1)
	for u in _active:
		u.local_foe=-1
	_active.clear()
	for group in squads:
		if group.departing or (group.riders and group.charge>=0) or group.station>campaign.terrain.opened or group.alive<=0:
			continue
		if not group.nearby and group!=escort and group.center.distance_squared_to(player)>pow(21+group.radius,2):
			continue
		for index in range(group.first,group.first+group.size):
			var u:=units[index]
			if u.hp>0 and u.launch<=0 and u.down<=0 and u.dash<=0:
				_separate(u,index,dt)
	for u in _active:
		# Keep a live contact across grid updates unless a much closer threat intervenes.
		if u.target>=0 and u.kind!=3 and (u.kind!=2 or u.melee):
			var previous:=units[u.target]
			var d:=previous.pos.distance_squared_to(u.pos)
			if previous.hp>0 and previous.launch<=0 and d<2.55*2.55 and d<u.closest*(1.55 if u.sequence>0 else 1.15) and campaign.terrain.contact_open(u.pos,previous.pos):
				u.local_foe=u.target
				u.closest=d
		if u.kind==2:
			if u.local_foe<0:
				_guard_target(u,true,true)
			var distance:=u.pos.distance_squared_to(player)
			if u.local_foe>=0:
				distance=minf(distance,u.pos.distance_squared_to(units[u.local_foe].pos))
			var threshold:=SHEATHE_DISTANCE if u.melee else DRAW_DISTANCE
			if distance<threshold*threshold:
				if not u.melee:
					u.wind=0
					u.wait=0.24
					u.recovery=0
				u.melee=true
			else:
				u.local_foe=-1
				if u.melee and u.wind<=0 and u.recovery<=0:
					u.melee=false
					u.target=-1
		if u.kind==4 and boss.hp>0 and u.pos.distance_squared_to(boss.pos)<u.closest and campaign.terrain.contact_open(u.pos,boss.pos):
			u.local_foe=ENEMIES+ALLIES
		var gap:=u.body+0.63
		if _blocks_path(u):
			_register_shield(u)
		if u.braced:
			var away:=(player-u.pos).slide(Vector3.UP)
			if away.length_squared()<gap*gap and absf(player.y-u.pos.y)<1.5 and airborne<=0:
				player=constrain(u.pos+(u.face if away.is_zero_approx() else away.normalized())*gap,0.52)
			continue
		var p:=u.pos+u.push.limit_length(dt*6.0)
		if p.distance_squared_to(player)<gap*gap and action!="dodge":
			var offset:=(p-player).slide(Vector3.UP)
			var target:=player+(offset.normalized() if offset.length_squared()>0.0001 else -face)*gap
			# 避免把正前方的散兵一直推着走。
			p=target if u.kind==4 or u.officer!="" else p.move_toward(target,dt*2.0)
		if p!=u.pos:
			u.pos=_travel(u.pos,p,u.body,u)
	# 先按亲卫自己的位置索敌，余下的人再接受护主指令。
	for group in squads:
		if group.alive<=0 or group.departing or (group!=escort and group.task==""):
			continue
		var first:=group.first
		if group!=escort and not _boss_guard(group):
			if units[first].officer=="" or units[first].hp<=0:
				continue
			first+=1
		for i in range(first,group.first+group.size):
			var guard:=units[i]
			if guard.local_foe>=0 and guard.pos.distance_squared_to(units[guard.local_foe].pos)>GUARD_LOCAL_RANGE*GUARD_LOCAL_RANGE:
				guard.local_foe=-1
			if guard.hp>0 and guard.local_foe<0 and not guard.braced and guard.launch<=0:
				_guard_target(guard,not group.ally)

func form_squad(first:int,origin:Vector3,direction:Vector3,station:int,size:=SQUAD_SIZE)->Squad:
	var group:=Squad.new(first,station,units[first].kind==4)
	group.size=size
	for i in range(first+1,first+size):
		if units[i].kind==0 and (i-first)%4==1 and units[i].gear<0:
			units[i].gear=Move.Weapon.PIKE
	units[first].promote()
	squads.append(group)
	_place(group,origin,direction)
	return group
func _place(group:Squad,origin:Vector3,direction:Vector3)->void:
	group.resting=false
	group.center=constrain(origin,0.5)
	group.waypoint=group.center
	group.facing=direction
	group.alive=0
	group.radius=3
	group.marching=false
	group.narrow=false
	group.opponent=-1
	group.remote=false
	group.damage_credit=0
	for i in range(group.first,group.first+group.size):
		var u:=units[i]
		if u.hp<=0:
			continue
		group.alive+=1
		u.pos=constrain(group.center+group.slot(i,direction),0.48)
		u.face=direction
		u.target=-1
		u.wind=0
		u.dash=0
		u.moving=false
func form_ambush(group:Squad,origin:Vector3)->void:
	_place(group,origin,Vector3.FORWARD)
	group.reserve=true
	_orders_in=0
func break_gate(power:float,radius:float)->bool:
	if campaign.duel:
		return false
	for i in campaign.terrain.forts.size():
		var fort=campaign.terrain.forts[i]
		var to:Vector3=fort.gate-player
		if fort.hp<=0 or to.z>0 or absf(to.x)>5.5:
			continue
		to.x-=clampf(to.x,-3.85,3.85)
		if to.length()>minf(radius+0.6,6.0) or face.dot(to.normalized())<-0.1:
			continue
		_damage_gate(i,power)
		return true
	return false
func _damage_gate(i:int,power:float)->void:
	var fort=campaign.terrain.forts[i]
	fort.hp=maxf(0,fort.hp-power)
	effect.emit("spark",fort.gate+Vector3.UP*1.6,Vector3.BACK,5)
	if fort.hp<=0:
		campaign.terrain.refresh_fort(i)
		fort.smash=0.7
		effect.emit("slam",fort.gate,Vector3.FORWARD,6)
		sound.emit("breach")
		message(fort.title+"门已破 · 入砦夺旗")
		_orders_in=0

# 以实际到场的友军判定，排除倒地、被击飞和溃退中的士兵。
func crew_at(target:Vector3,radius:float)->Unit:
	for group in squads:
		if not group.ally or group.departing or group.station>campaign.terrain.opened or (routed and group!=escort):
			continue
		for index in range(group.first,group.first+group.size):
			var u:=units[index]
			if u.hp>0 and u.kind==4 and u.stun<=0 and u.launch<=0 and u.pos.distance_squared_to(target)<=radius*radius:
				return u
	return null

var _gate_tick:=0.0
func _forts(dt:float)->void:
	if campaign.duel:
		return
	_gate_tick-=dt
	var assault:=_gate_tick<=0
	if assault:
		_gate_tick=1.2
	for i in campaign.terrain.forts.size():
		var fort=campaign.terrain.forts[i]
		fort.smash=maxf(0,fort.smash-dt)
		fort.sortie=maxf(0,fort.sortie-dt)
		if fort.station>campaign.terrain.opened:
			continue
		if assault and not fort.ally and fort.hp>0 and crew_at(fort.gate,4.0):
			_damage_gate(i,60)
		if fort.hp<=0 and not fort.ally:
			var present:=player.distance_squared_to(fort.flag)<4.0*4.0
			if present or crew_at(fort.flag,4.0):
				fort.capture=minf(1.0,fort.capture+dt/fort.CAPTURE)
			else:
				fort.capture=maxf(0.0,fort.capture-dt*0.3)
			if fort.capture>=1:
				fort.ally=true
				if present:
					claimed=i
					celebration=FANFARE
					invincible=maxf(invincible,1.6)
				else:
					message("友军已占领"+fort.title)
				fort.timer=0.0
				fort.sortie=0.0
				effect.emit("triumph",fort.flag,face,14)
				sound.emit("capture")
		fort.timer=maxf(0,fort.timer-dt)
		if fort.timer<=0 and fort.sortie<=0:
			_muster(i,4 if fort.ally else 0)
func dispatch(origin:Vector3,kind:int)->bool:
	var selected:=-1
	var best:=INF
	for i in campaign.terrain.forts.size():
		var fort=campaign.terrain.forts[i]
		if fort.ally or fort.station>campaign.terrain.opened or fort.sortie>0:
			continue
		var d:float=origin.distance_squared_to(fort.flag)
		if d<best:
			best=d
			selected=i
	return selected>=0 and _muster(selected,kind)
func _muster(index:int,kind:int)->bool:
	var fort=campaign.terrain.forts[index]
	var friendly:bool=fort.ally
	var active:=0
	var reuse:Squad
	for group in squads:
		if group.ally!=friendly or group==escort:
			continue
		if group.base==index and group.alive>0:
			active+=1
		if reuse or group.task!="" or group.riders or group.archers or group.first==campaign.LOOKOUT[0] or group.departing:
			continue
		var free:=true
		for k in range(group.first,group.first+group.size):
			if units[k].hp>0 or units[k].fall>0 or lock==k:
				free=false
				break
		if free:
			reuse=group
	var first:=reuse.first if reuse else units.size()
	fort.full=active>=3 or first+SQUAD_SIZE>UNIT_CAP
	if fort.full or fort.sortie>0:
		fort.timer=2.0
		return false
	var wave:=Squad.new(first,-1,friendly)
	if reuse:
		squads[squads.find(reuse)]=wave
	else:
		squads.append(wave)
	wave.base=index
	wave.departing=true
	wave.reserve=true
	wave.center=fort.flag
	wave.alive=SQUAD_SIZE
	for n in SQUAD_SIZE:
		var k:=4 if friendly else (kind if n%3==0 else 0)
		var p:Vector3=fort.flag+Vector3((n%6-2.5)*1.27,0,5.4-floorf(n/6.0)*1.2)
		var member:=Unit.new(k,p,_rng.randf_range(0.5,2.1))
		member.face=Vector3.BACK
		if first+n==units.size():
			units.append(member)
		else:
			units[first+n]=member
	units[first].promote()
	fort.timer=fort.INTERVAL
	fort.sortie=5.0
	if friendly:
		friends+=SQUAD_SIZE
		routed=false
		_camp_clock=0
	if player.distance_squared_to(fort.flag)<44*44:
		effect.emit("rally",fort.flag,Vector3.BACK,6)
		sound.emit("rally")
	_orders_in=0
	return true
func _sortie(group:Squad,dt:float)->void:
	var fort=campaign.terrain.forts[group.base]
	if fort.sortie<=0 or fort.ally!=group.ally or (fort.hp<=0 and not group.ally and player.distance_squared_to(fort.flag)<81):
		group.departing=false
		_orders_in=0
		return
	for i in range(group.first,group.first+group.size):
		var u:=units[i]
		if u.hp<=0 or u.stun>0:
			if u.fall>0 or u.stun>0:
				_advance_unit(i,u,dt)
			continue
		u.pos.z+=dt*3.55
		if u.pos.z>fort.gate.z+1.2:
			u.pos=_travel(u.pos-Vector3.BACK*dt*3.55,u.pos,0.45,u)
		else:
			u.pos.y=campaign.terrain.height(u.pos)
		u.moving=true
func _rally()->void:
	for vacancy in range(escort.first,escort.first+escort.size):
		if units[vacancy].hp>0 or units[vacancy].fall>0:
			continue
		var best:=INF
		var donor:Squad
		var recruit:=-1
		for group in squads:
			if not group.ally or group==escort or group.task!="" or group.departing or group.alive==0:
				continue
			var distance:=player.distance_squared_to(group.center)
			if distance>=best:
				continue
			var nearest:=INF
			for i in range(group.first,group.first+group.size):
				var u:=units[i]
				if u.hp<=0 or u.stun>0 or u.wind>0 or u.elite:
					continue
				var d:=player.distance_squared_to(u.pos)
				if d<nearest:
					nearest=d
					best=distance
					recruit=i
					donor=group
		if recruit<0:
			return
		var member:=units[recruit]
		units[recruit]=units[vacancy]
		units[vacancy]=member
		if vacancy==escort.first:
			member.promote()
		member.target=-1
		member.next_route=0
		for unit in units:
			if unit.local_foe==recruit:
				unit.local_foe=vacancy
			if unit.target==recruit:
				unit.target=vacancy
		for arrow in arrows:
			if arrow[4]==recruit:
				arrow[4]=vacancy
		_measure(donor)
		_measure(escort)
		return
const GUARD_RANGE:=10.0
const GUARD_LEASH:=13.0

# 每次下达军令时按将领位置搜索一次。优先派离威胁最近的亲卫，其余人留守。
func _guard_orders(group:Squad,center:Vector3,first:int)->void:
	var available:Array[int]=[]
	for i in range(first,group.first+group.size):
		var u:=units[i]
		u.intercept=-2
		if u.hp>0 and u.local_foe<0 and not u.braced and u.pos.distance_squared_to(center)<GUARD_LEASH*GUARD_LEASH:
			available.append(i)
	if available.is_empty():
		return
	var targets:Array[Vector2]=[]
	if not group.ally and center.distance_squared_to(player)<GUARD_RANGE*GUARD_RANGE:
		targets.append(Vector2(center.distance_squared_to(player),-1))
	if group.ally and boss.hp>0 and boss.pos.distance_squared_to(center)<GUARD_RANGE*GUARD_RANGE:
		targets.append(Vector2(center.distance_squared_to(boss.pos),ENEMIES+ALLIES))
	for other in squads:
		if other.ally==group.ally or other.alive<=0 or other.departing or other.station>campaign.terrain.opened:
			continue
		if other.center.distance_to(center)>GUARD_RANGE+other.radius:
			continue
		for k in range(other.first,other.first+other.size):
			var foe:=units[k]
			var d:=center.distance_squared_to(foe.pos)
			if foe.hp>0 and foe.launch<=0 and d<GUARD_RANGE*GUARD_RANGE:
				targets.append(Vector2(d,k))
	targets.sort()
	var budget:=mini(available.size(),ceili(group.size*0.65))
	for entry in targets:
		var k:=int(entry.y)
		var at:=player if k<0 else units[k].pos
		if not campaign.terrain.clear_line(center,at):
			continue
		for n in 3:
			var best:=INF
			var pick:=-1
			for i in available:
				var guard:=units[i]
				var distance:=guard.pos.distance_squared_to(at)
				if guard.target==k:
					distance*=0.72
				if distance<best and campaign.terrain.clear_line(guard.pos,at):
					pick=i
					best=distance
			if pick<0:
				break
			units[pick].intercept=k
			available.erase(pick)
			budget-=1
			if budget<=0:
				return

func _intercept(i:int,u:Unit,center:Vector3,dt:float)->bool:
	if u.intercept==-2 or u.local_foe>=0 or u.hp<=0 or u.wind>0 or u.recovery>0 or u.stun>0:
		return false
	var k:=u.intercept
	var at:=player if k<0 else units[k].pos
	if (k>=0 and units[k].hp<=0) or at.distance_squared_to(center)>GUARD_LEASH*GUARD_LEASH or u.pos.distance_squared_to(center)>GUARD_LEASH*GUARD_LEASH:
		u.intercept=-2
		return false
	_advance_unit(i,u,dt,null,k)
	return true

func _follow(group:Squad,dt:float,orders:bool)->void:
	var contact:=squads[group.opponent] if group.opponent>=0 else null
	if orders:
		_guard_orders(group,player,group.first)
		group.facing=face
		group.narrow=campaign.terrain.margin_at(player.x,player.z)<4
		group.waypoint=campaign.terrain.waypoint(group.center,player,true,true)
		group.marching=group.center.distance_squared_to(player)>8*8
	for i in range(group.first,group.first+group.size):
		var u:=units[i]
		if u.hp<=0 and u.fall<=0:
			continue
		if _intercept(i,u,player,dt):
			continue
		var d:=u.pos.distance_to(player)
		if u.fall>0 or u.stun>0 or u.wind>0 or u.recovery>0 or u.local_foe>=0 or (d<9 and contact and contact.center.distance_squared_to(player)<11*11):
			_advance_unit(i,u,dt,contact)
			continue
		var goal:Vector3
		if d>10:
			u.next_route-=dt
			if u.next_route<=0 or u.pos.distance_squared_to(u.regroup)<0.36:
				u.next_route=0.15+0.015*(i%7)
				u.regroup=group.waypoint
				if u.pos.distance_squared_to(u.regroup)>24*24 or not campaign.terrain.clear_line(u.pos,u.regroup):
					u.regroup=campaign.terrain.waypoint(u.pos,group.waypoint)
			goal=u.regroup
		else:
			u.next_route=0
			goal=constrain(player-face*4+group.slot(i,face),u.radius)
			if not campaign.terrain.clear_line(u.pos,goal):
				goal=campaign.terrain.waypoint(u.pos,player)
		var step:=(goal-u.pos).slide(Vector3.UP).limit_length(7.1*dt)
		u.target=-1
		u.wait=maxf(0,u.wait-dt)
		u.recovery=maxf(0,u.recovery-dt)
		u.moving=step.length_squared()>0.0001
		u.face=step.normalized() if u.moving else face
		u.pos=_travel(u.pos,u.pos+step,0.45,u)
func _offscreen(group:Squad)->bool:
	if player.distance_to(group.center)<REMOTE_DISTANCE+group.radius:
		return false
	if view_planes.is_empty():
		return true
	for plane in view_planes:
		if plane.distance_to(group.center)>group.radius+2.5:
			return true
	return false
func _measure(group:Squad)->void:
	group.alive=0
	group.opponent=-1
	group.marching=false
	group.remote=false
	var sum:=Vector3.ZERO
	var low:=Vector3.INF
	var high:=-Vector3.INF
	for i in range(group.first,group.first+group.size):
		var u:=units[i]
		if u.hp<=0:
			continue
		group.alive+=1
		sum+=u.pos
		low=low.min(u.pos)
		high=high.max(u.pos)
	if group.alive==0:
		return
	group.center=sum/group.alive
	group.radius=maxf(low.distance_to(group.center),high.distance_to(group.center))
	group.hidden=_offscreen(group)
func _orders()->void:
	var active_allies:Array[int]=[]
	for n in squads.size():
		var group:=squads[n]
		group.nearby=false
		_measure(group)
		if group.ally and group.alive>0 and not group.departing and (group==escort or not routed):
			active_allies.append(n)
	var destination:Vector3=campaign.destination(self)
	# 分一队攻打附近据点，其他队伍继续推进主线。
	var siege_team:Squad
	var siege_goal:=Vector3.ZERO
	var nearest:=55.0*55.0
	for index in active_allies:
		var team:=squads[index]
		if team==escort or team.task!="" or team.riders:
			continue
		for fort in campaign.terrain.forts:
			if fort.ally or fort.station>campaign.terrain.opened:
				continue
			var goal:Vector3=fort.gate+Vector3.BACK*1.5 if fort.hp>0 else fort.flag
			var distance:=team.center.distance_squared_to(goal)
			if distance<nearest:
				nearest=distance
				siege_team=team
				siege_goal=goal
	for n in squads.size():
		var group:=squads[n]
		if group.alive==0 or group.ally or (group.riders and group.charge>=0) or group.departing or group.station>campaign.terrain.opened:
			continue
		var sentry:=stage==0 and point==0 and group.first==campaign.LOOKOUT[0]
		var best:=26.0*26
		for index in active_allies:
			var ally:=squads[index]
			var d:=group.center.distance_squared_to(ally.center)
			if d<pow(group.radius+ally.radius+7,2) and not (group.hidden and ally.hidden and ally!=escort):
				group.nearby=true
				ally.nearby=true
			if sentry or group.riders or d>=best:
				continue
			if d<12*12 and not campaign.terrain.clear_line(group.center,ally.center):
				continue
			best=d
			group.opponent=index
		if group.opponent>=0:
			var ally:=squads[group.opponent]
			if ally.opponent<0 or best<ally.center.distance_squared_to(squads[ally.opponent].center):
				ally.opponent=n
	for group in squads:
		if group.alive==0 or group==escort or group.departing or group.riders or group.archers or group.station>campaign.terrain.opened:
			continue
		if stage==0 and point==0 and group.first==campaign.LOOKOUT[0]:
			continue
		if group.task!="":
			var goal_pos:=detachments.goal(self,group)
			if group.opponent>=0 and group.center.distance_squared_to(squads[group.opponent].center)<100:
				goal_pos=squads[group.opponent].center
			var lead:=units[group.first]
			var origin:=lead.pos if lead.hp>0 else group.center
			group.waypoint=campaign.terrain.waypoint(origin,goal_pos,true,true)
			group.facing=(group.waypoint-origin).slide(Vector3.UP).normalized()
			group.marching=origin.distance_squared_to(goal_pos)>4
			continue
		var distance:=group.center.distance_to(player)
		var target:=destination if group.ally else player
		if group.ally and routed:
			target=campaign.terrain.at(0,12)
		elif group==siege_team and (group.opponent<0 or group.center.distance_squared_to(squads[group.opponent].center)>=64):
			target=siege_goal
		elif group.opponent>=0:
			var other:=squads[group.opponent]
			var gap:=group.center.distance_to(other.center)
			if gap<8:
				group.remote=group.hidden and other.hidden and other!=escort and not other.archers and other.opponent>=0
				continue
			if group.ally or distance>gap:
				target=other.center
		elif not group.ally and not group.reserve and distance>34:
			continue
		if distance<16 and not group.ally:
			continue
		if group.center.distance_squared_to(target)<16:
			continue
		group.waypoint=campaign.terrain.waypoint(group.center,target,true,true)
		var heading:=(group.waypoint-group.center).slide(Vector3.UP)
		if heading.length_squared()>0.01:
			var room:float=campaign.terrain.margin_at(group.center.x,group.center.z)
			group.narrow=room<5.8 or (group.narrow and room<7.0)
			group.facing=heading.normalized()
			group.marching=true
func _attrition(group:Squad,dt:float)->void:
	var other:=squads[group.opponent]
	if other.alive<=0:
		return
	group.damage_credit+=group.alive*dt*(3.6 if group.ally else 2.7)
	if group.damage_credit<1:
		return
	for i in range(other.first,other.first+other.size):
		var u:=units[i]
		if u.hp<=0:
			continue
		var hit:=minf(u.hp,floorf(group.damage_credit))
		group.damage_credit-=hit
		_damage(u,hit,Vector3.ZERO,false)
		break
func _archery(group:Squad,dt:float)->void:
	var aim:=player
	var d:=group.center.distance_to(player)
	if d>62 or d<11:
		if group.opponent<0:
			return
		aim=squads[group.opponent].center
		d=group.center.distance_to(aim)
		if d<9 or d>62:
			return
	var drawing:=group.reload>0.85
	group.reload=maxf(0,group.reload-dt)
	if drawing and group.reload<=0.85:
		for i in range(group.first,group.first+group.size):
			var u:=units[i]
			if u.melee or u.local_foe>=0 or u.wind>0:
				continue
			u.face=(aim-u.pos).slide(Vector3.UP).normalized()
			u.wait=2.0
	if group.reload>0:
		return
	var origins:=PackedVector3Array()
	for i in range(group.first,group.first+group.size):
		var u:=units[i]
		if u.hp<=0 or u.stun>0 or u.wind>0 or u.local_foe>=0 or u.melee:
			continue
		u.face=(aim-u.pos).slide(Vector3.UP).normalized()
		origins.append(u.pos+Vector3.UP*1.53)
		u.wait=0
		u.recovery=0.38
	if origins.is_empty():
		return
	group.reload=5.0
	volleys.append([origins,aim,VOLLEY_TIME,group.center])
	if player.distance_squared_to(aim)<40*40:
		sound.emit("volley")
func _rain(dt:float)->void:
	for i in range(volleys.size()-1,-1,-1):
		var wave:Array=volleys[i]
		wave[2]-=dt
		if wave[2]>0:
			continue
		var aim:Vector3=wave[1]
		var power:float=22.0*wave[0].size()/SQUAD_SIZE
		if aim.distance_squared_to(player)<VOLLEY_RADIUS*VOLLEY_RADIUS:
			_incoming(null,power)
		for u in units:
			if u.kind==4 and u.hp>0 and u.pos.distance_squared_to(aim)<VOLLEY_RADIUS*VOLLEY_RADIUS:
				_damage(u,power,Vector3.ZERO,false)
		effect.emit("slam",aim,Vector3.DOWN,VOLLEY_RADIUS)
		volleys.remove_at(i)
func _wedge(n:int,heading:Vector3)->Vector3:
	var rank:=0
	var width:=1
	while n>=width:
		n-=width
		rank+=1
		width=mini(9,rank*2+1)
	var side:=Vector3(-heading.z,0,heading.x)
	return heading*(4.8-rank)*2.15+side*(n-(width-1)*0.5)*1.78
func form_wedge(group:Squad)->void:
	group.riders=true
	group.origin=group.center
	group.facing=Vector3.BACK
	group.charge=-1
	group.collided=false
	for n in group.size:
		var u:=units[group.first+n]
		u.pos=constrain(group.origin+_wedge(n,group.facing),u.radius)
		u.face=group.facing
	_measure(group)
func _ram_hit(u:Unit,heading:Vector3)->void:
	_impact(u,heading,32 if u.elite else 22)

func _impact(u:Unit,heading:Vector3,damage:float)->void:
	var before:=hp
	_incoming(u,damage)
	if before<=hp or hp<=0 or action=="guard":
		return
	jumping=0
	airborne=IMPACT_TIME
	flight=heading
	invincible=maxf(invincible,IMPACT_TIME+0.48)
	_buffer_time=0
	_chain=0
	_begin("hit",IMPACT_TIME)
	shake=1.0
	effect.emit("slam",player,heading,3.2)
	sound.emit("breach")
func _charge(group:Squad,dt:float)->void:
	if group.station>campaign.terrain.opened:
		return
	if group.charge<0:
		var toward:=(player-group.origin).slide(Vector3.UP)
		var distance:=toward.length()
		if distance>43 or (stage==0 and player.z>2):
			if group.nearby:
				for i in range(group.first,group.first+group.size):
					var rider:=units[i]
					if rider.local_foe>=0 or rider.wind>0 or rider.stun>0 or rider.fall>0 or rider.dash>0:
						_advance_unit(i,rider,dt)
			return
		if distance<12 or group.alive<6 or (stage==1 and campaign.drum>=campaign.WING_POWER):
			group.riders=false
			_orders_in=0
			return
		if not campaign.terrain.clear_line(group.origin,player):
			return
		group.charge=0
		group.length=distance+19
		group.facing=toward.normalized()
		sound.emit("charge")
	var heading:=group.facing
	group.charge+=dt
	var bracing:=group.charge<FORM_TIME
	var advance:=clampf((group.charge-FORM_TIME)*RIDE_SPEED,0,group.length)
	if not bracing and group.charge-dt<FORM_TIME:
		sound.emit("gallop")
	for n in group.size:
		var i:=group.first+n
		var u:=units[i]
		if u.stun>0 or u.fall>0:
			_advance_unit(i,u,dt)
			continue
		if u.hp<=0:
			continue
		var previous:=u.pos
		var target:=group.origin+_wedge(n,heading)+heading*advance
		var step:=(target-u.pos).slide(Vector3.UP).limit_length((13.5 if bracing else RIDE_SPEED)*dt)
		u.pos=_travel(u.pos,u.pos+step,u.radius,u)
		u.face=heading
		u.moving=step.length_squared()>0.0001
		u.flash=maxf(0,u.flash-dt)
		if bracing or group.collided or previous.is_equal_approx(u.pos):
			continue
		if invincible>0 and action not in ["dodge","guard","musou"]:
			continue
		var hit:=Geometry3D.get_closest_point_to_segment(player,previous,u.pos)
		if hit.distance_squared_to(player)<1.52*1.52:
			group.collided=true
			_ram_hit(u,heading)
	if advance>=group.length:
		group.riders=false
		group.charge=-1
		_orders_in=0
func _wall_order(group:Squad)->void:
	if group.ally or group.archers or group.riders or (stage==0 and group.first==campaign.LOOKOUT[0]) or group.station>campaign.terrain.opened:
		return
	# 阵位和方向只在发令时确定，减员后不横移补位。
	if group.wall_until>0 and elapsed<group.wall_until+3.5:
		return
	var d:=group.center.distance_to(player)
	if d<3 or d>17:
		return
	var shields:Array[Unit]=[]
	for i in range(group.first,group.first+group.size):
		var u:=units[i]
		if u.kind==1 and u.hp>0:
			shields.append(u)
	if shields.size()<3:
		return
	group.wall_face=(player-group.center).slide(Vector3.UP).normalized()
	group.wall_anchor=group.center+group.wall_face*minf(3,d-2)
	group.wall_until=elapsed+4.5
	var side:=Vector3(-group.wall_face.z,0,group.wall_face.x)
	for n in shields.size():
		shields[n].shield_slot=constrain(group.wall_anchor+side*((n-(shields.size()-1)*0.5)*1.38),0.5)

func _wall_step(group:Squad,u:Unit,dt:float)->bool:
	if u.kind!=1:
		return false
	if group.wall_until<=elapsed or u.hp<=0 or u.stun>0 or u.wind>0 or u.recovery>0 or u.dash>0:
		u.braced=false
		return false
	u.target=-1
	u.flash=maxf(0,u.flash-dt)
	u.wait=maxf(0,u.wait-dt)
	if u.braced:
		return true
	var delta:=(u.shield_slot-u.pos).slide(Vector3.UP)
	u.face=group.wall_face
	u.moving=delta.length_squared()>0.10
	if u.moving:
		u.pos=_travel(u.pos,u.pos+delta.limit_length(dt*4.7),0.48,u)
	else:
		u.braced=true
		_register_shield(u)
	return true

func _boss_guard(group:Squad)->bool:
	return group.task.begins_with("亲卫") and group.task=="亲卫"+campaign.boss_name and campaign.boss_active and boss.hp>0

func _detachment(group:Squad,dt:float,orders:bool)->void:
	var captain:=units[group.first]
	var contact:=squads[group.opponent] if group.opponent>=0 else null
	var boss_guard:=_boss_guard(group)
	var protecting:=boss_guard or (captain.hp>0 and captain.officer!="")
	var anchor:=boss.pos if boss_guard else captain.pos
	if orders:
		_wall_order(group)
		if protecting:
			_guard_orders(group,anchor,group.first if boss_guard else group.first+1)
	for n in group.size:
		var i:=group.first+n
		var u:=units[i]
		if u.hp<=0 and u.fall<=0:
			continue
		if _wall_step(group,u,dt):
			continue
		if protecting and (boss_guard or n>0) and _intercept(i,u,anchor,dt):
			continue
		var close:=not group.ally and u.pos.distance_squared_to(player)<6*6
		if u.fall>0 or u.stun>0 or u.wind>0 or u.recovery>0 or u.local_foe>=0 or close or (contact and u.pos.distance_squared_to(contact.center)<64):
			_advance_unit(i,u,dt,contact)
			continue
		u.target=-1
		u.wait=maxf(0,u.wait-dt)
		u.flash=maxf(0,u.flash-dt)
		var dest:=group.waypoint
		if boss_guard:
			dest=anchor+Vector3.RIGHT.rotated(Vector3.UP,n*TAU/group.size)*3.45
		elif n>0 and captain.hp>0:
			dest=captain.pos+Vector3.RIGHT.rotated(Vector3.UP,n*TAU/(group.size-1))*3.45
		var delta:=(dest-u.pos).slide(Vector3.UP)
		u.moving=delta.length_squared()>0.36
		if u.moving:
			u.face=delta.normalized()
			u.pos=_travel(u.pos,u.pos+delta.limit_length(dt*(5.2 if n else 4.4)),0.5,u)

func _advance_squad(group:Squad,dt:float,orders:bool)->void:
	if group.departing:
		_sortie(group,dt)
		return
	if group.task!="":
		_detachment(group,dt,orders)
		return
	if group==escort:
		_follow(group,dt,orders)
		return
	if orders and not group.ally and group.center.distance_squared_to(player)<24*24:
		_wall_order(group)
	if group.archers and group.station<=campaign.terrain.opened and group.alive>0:
		_archery(group,dt)
	var hidden:=_offscreen(group)
	var remote:=group.remote and hidden and _offscreen(squads[group.opponent])
	var garrison:bool=group.station>campaign.terrain.opened
	if remote and orders:
		_attrition(group,_order_dt)
	var quiet:=not group.ally and not group.marching and group.opponent<0 and group.center.distance_to(player)>26+group.radius
	var rest:bool=(quiet or garrison) and not group.nearby and not group.archers and group.wall_until<=elapsed
	if rest and group.resting and not orders:
		return
	group.resting=rest
	if hidden and not orders and not group.nearby and (remote or quiet or garrison or group.marching):
		return
	var step:=_order_dt if hidden and orders and not group.nearby and (remote or quiet or garrison or group.marching) else dt
	var contact:Squad=squads[group.opponent] if group.opponent>=0 and not group.marching else null
	var march:=group.marching and not garrison
	var delta:=Vector3.ZERO
	if march:
		var speed_limit:float=3.85 if group.ally else 3.25
		delta=(group.waypoint-group.center).slide(Vector3.UP).limit_length(speed_limit*step)
		group.center+=delta
	var rank:=group.first-1
	for i in range(group.first,group.first+group.size):
		var u:=units[i]
		if u.hp<=0 and u.fall<=0:
			continue
		if u.hp>0:
			rank+=1
		if _wall_step(group,u,step):
			continue
		if u.melee and u.wind<=0 and u.recovery<=0 and u.local_foe<0 and u.pos.distance_squared_to(player)>=SHEATHE_DISTANCE*SHEATHE_DISTANCE:
			u.melee=false
			u.target=-1
		if u.melee or u.stun>0 or u.fall>0 or u.wind>0 or u.recovery>0 or u.dash>0 or u.local_foe>=0:
			group.resting=false
			_advance_unit(i,u,step,contact)
		elif remote or quiet or garrison or group.archers:
			u.moving=false
			u.target=-1
			u.recovery=maxf(0,u.recovery-step)
			u.flash=maxf(0,u.flash-step)
			u.launch=maxf(0,u.launch-step)
		elif march and (group.ally or u.pos.distance_squared_to(player)>16*16):
			var slot:=group.center+group.slot(rank,group.facing,group.alive)
			var move:=(slot-u.pos).slide(Vector3.UP).limit_length(step*5.0)
			u.pos=_travel(u.pos,u.pos+move,0.45,u)
			u.moving=move.length_squared()>0.0001
			u.face=group.facing
			u.target=-1
			u.wait=maxf(0,u.wait-step)
		else:
			_advance_unit(i,u,dt,contact)
func _troops(dt:float,contacts_ready:=false)->void:
	_frame+=1
	threats.clear()
	_rally_in-=dt
	if _rally_in<=0:
		_rally()
		_rally_in=0.45
	_orders_in-=dt
	_order_dt+=dt
	var orders:=_orders_in<=0
	if orders:
		_orders()
		_orders_in=ORDER_INTERVAL
	if not contacts_ready:
		_contact_dt+=dt
	if not contacts_ready and (_contact_dt>=CONTACT_STEP-0.00001 or orders):
		_contacts(minf(_contact_dt,0.06))
		_contact_dt=0.0
	for group in squads:
		if not group.riders:
			if orders:
				_heavy_order(group)
			_advance_squad(group,dt,orders)
	if orders:
		_order_dt=0
func _army(dt:float,update_troops:=true)->void:
	if campaign.duel:
		threats.clear()
		if boss.hp>0 or boss.fall>0:
			_advance_unit(ENEMIES+ALLIES,boss,dt)
		return
	_forts(dt)
	_rain(dt)
	_troop_dt+=dt
	# 密集混战时把碰撞和步兵决策错开。低帧率下同帧补齐，不丢失模拟时间。
	if _active.size()>=320 and _orders_in>0:
		_contact_dt+=dt
		if _troop_dt>=CONTACT_STEP-0.00001:
			if _contact_dt>=CONTACT_STEP*1.5-0.00001:
				_contacts(minf(_contact_dt,0.06))
				_contact_dt=0
			_troops(_troop_dt,true)
			_troop_dt=0
		else:
			threats.erase(boss)
			if _contact_dt>=CONTACT_STEP-0.00001:
				_contacts(minf(_contact_dt,0.06))
				_contact_dt=0
	elif update_troops:
		_troops(_troop_dt)
		_troop_dt=0.0
	else:
		threats.erase(boss)
	for group in squads:
		if group.riders:
			_charge(group,dt)
	if boss.hp>0 or boss.fall>0:
		_advance_unit(ENEMIES+ALLIES,boss,dt)
	for i in range(arrows.size()-1, -1, -1):
		var a: Array = arrows[i]
		a[0] += a[1] * dt
		a[2] -= dt
		var at: Vector3 = a[0] - Vector3.UP * 1.4
		if campaign.terrain.blocked(a[0]):
			a[2] = 0
		elif a[4] >= 0:
			var target := units[a[4]]
			if target.pos.distance_squared_to(at) < 1.3:
				_damage(target, 8, a[1] * 0.15, false,units[a[3]])
				a[2] = 0
		elif at.distance_squared_to(player) < 1.3 or (_dodge_time > 0 and at.distance_squared_to(_dodge_origin)<1.3):
			_incoming(units[a[3]],units[a[3]].force,true)
			a[2] = 0
		if a[2] <= 0:
			arrows.remove_at(i)
	if not routed and friends <= ESCORT_SIZE:
		routed = true
		message("友军溃退   ·   继续进攻")
	if not camp_lost:
		var raid:=false
		for group in squads:
			if group.task=="袭营" and units[group.first].hp>0:
				raid=units[group.first].pos.distance_squared_to(campaign.terrain.at(0,12))<25
				break
		if raid or routed or friends < ESCORT_SIZE+SQUAD_SIZE:
			_camp_clock+=dt
		else:
			_camp_clock=maxf(0,_camp_clock-dt)
		if _camp_clock > 8:
			camp_lost = true
			message("后营失守   ·   敌军增援")
			dispatch(campaign.terrain.at(0,12),1)

func advance(real_dt:float,move:Vector3,held:Dictionary,tapped:Dictionary,update_troops:=true):
	if result != "":
		return
	if finish>0:
		finish=maxf(0,finish-real_dt)
		if finish>FINISH_LENGTH-FINISH_HOLD:
			time_scale=0
			return
	if burst_time>0:
		burst_time+=real_dt
		if burst_time<FREEZE:
			time_scale=0
			return
		if burst_time>=BURST_SHOT:
			burst_time=0
	strike = maxf(0, strike - real_dt * 4.0)
	blood_time=maxf(0,blood_time-real_dt)
	impact = maxf(0, impact - real_dt * 4.8)
	blast = maxf(0, blast - real_dt / 1.18)
	closeup = maxf(0,closeup-real_dt/(1.18 if precision == "musou" else 0.62))
	shake = maxf(0,shake-real_dt*6.8)
	pulse = maxf(0,pulse-real_dt*9)
	banner_time -= real_dt
	move_time -= real_dt
	play_time += real_dt
	celebration=maxf(0,celebration-real_dt)
	notice_time -= real_dt
	_slow -= real_dt
	_stop -= real_dt
	time_scale = 0.045 if _stop > 0 else (lerpf(1,_slow_scale,smoothstep(0,0.09,_slow)) if _slow > 0 else 1.0)
	if finish>0:
		time_scale=smoothstep(0,FINISH_LENGTH-FINISH_HOLD,FINISH_LENGTH-FINISH_HOLD-finish)
	elif burst_time>0:
		time_scale*=smoothstep(FREEZE,FREEZE+0.64,burst_time)
	if celebration>0:
		time_scale=minf(time_scale,lerpf(1,0.32,smoothstep(0,0.65,celebration)))
	var dt := real_dt*time_scale
	elapsed += dt
	invincible -= dt
	evade_cd -= dt
	_chain -= dt
	_hits_time -= dt
	_buffer_time -= dt
	_dodge_time -= dt
	_parry_time -= dt
	counter_time -= dt
	if _hits_time < 0:
		hits = 0
	detachments.update(self)
	_control(dt, move, held, tapped)
	if time_scale==0:
		return
	_army(dt,update_troops)
	# Delay victory and boss replacement until the finishing shot has played.
	if finish<=0 or boss.hp>0:
		campaign.tick(self,dt)
	if boss.hp > 0 and action != "dodge" and not (action=="musou" and move_set.charges()):
		var offset := (player-boss.pos).slide(Vector3.UP)
		if offset.length_squared() < 2.35*2.35:
			var push := offset.normalized() if not offset.is_zero_approx() else -face
			player = _travel(player,boss.pos+push*2.35,0.52)
	# 唯一的失败入口；同帧完成目标与阵亡，以玩家生命为准。
	if hp <= 0:
		result = "lose"
	elif campaign.won:
		result = "win"
	if result != "":
		arrows.clear()
		volleys.clear()

func grade() -> String:
	var points := 48 + mini(25, kills / 4) + int(15 * hp/max_hp) + mini(15,int(15.0*friends/ALLIES))
	points -= (6 if routed else 0) + (6 if camp_lost else 0)
	return "S" if points >= 88 else ("A" if points >= 70 else ("B" if points >= 54 else "C"))

const FIELDS = ["player", "face", "hp", "rage", "kills", "record", "friends", "routed",
	"camp_lost", "gate", "point", "elapsed", "_camp_clock", "combo", "action",
	"duration", "progress", "speed", "invincible", "evade_cd", "lock", "arrows", "_frame",
	"phase","enemy_hp","_slow","_stop","blast","finish","_chain","hits","_hits_time",
	"precision","closeup","focus","counter_time","parries","perfects","milestone","banner_time",
	"_slow_scale","_next_beat","_rage_budget","_dodge_origin","_dodge_time","_parry_time","play_time",
	"guard_time","forge","last_move","move_time"]

func snapshot() -> Dictionary:
	var data := {"units": [], "rng": _rng.state,"campaign":campaign.snapshot(),"build":build.loadout}
	data.chain_inputs=chain_inputs
	data.finish_focus=finish_focus
	data.wounds=wounds
	data.motion=[run_time,wind_shell,jumping,air_used,form,plunge_height,burst_time]
	data.airborne=airborne
	data.flight=flight
	data.cut=_cut.duplicate()
	data.crescents=crescents
	data.dash_objective=_dash_objective
	data.forts=[]
	for fort in campaign.terrain.forts:
		data.forts.append(fort.snapshot())
	data.volleys=volleys
	data.claimed=claimed
	data.celebration=celebration
	data.rally_in=_rally_in
	data.events=detachments.events
	data.squads=[]
	for group in squads:
		data.squads.append([group.first,group.station,group.reserve,group.damage_credit,group.narrow,group.size,group.archers,group.reload,group.base,group.departing,group.riders,group.charge,group.length,group.origin,group.collided,group.facing,group.task,group.wall_until,group.wall_anchor,group.wall_face,group.heavy_at])
	for field in FIELDS:
		data[field] = get(field)
	for u in units:
		data.units.append(u.snapshot())
	return data.duplicate(true)

func restore(data: Dictionary):
	_shield_cells.clear()
	_troop_dt=0.0
	for u in _active:
		u.local_foe=-1
		if u.melee and u.wind<=0 and u.recovery<=0 and u.pos.distance_squared_to(player)>SHEATHE_DISTANCE*SHEATHE_DISTANCE:
			if u.target<0 or u.pos.distance_squared_to(units[u.target].pos)>SHEATHE_DISTANCE*SHEATHE_DISTANCE:
				u.melee=false
	_active.clear()
	_contact_dt=0.0
	# 存档中的锻造是开战时的选择。菜单后来换装不能回填旧战斗的气血。
	max_hp += 115 * (int(data.forge == 1) - int(forge == 1))
	for field in FIELDS:
		set(field, data[field])
	chain_inputs=data.get("chain_inputs","轻".repeat(combo) if _chain>0 else "")
	finish_focus=data.get("finish_focus",focus)
	wounds=data.get("wounds",clampf(1.0-hp/max_hp,0,1))
	var motion:Array=data.get("motion",[0,0,0,false,"",0,0])
	run_time=motion[0]
	wind_shell=motion[1]
	jumping=motion[2]
	air_used=motion[3]
	form=motion[4]
	plunge_height=motion[5]
	burst_time=motion[6]
	if action in ["heavy","light","musou","counter"]:
		move_set = Move.new(Move.HERO_WEAPONS[hero],action,combo,form)
	Build.restore(self,data)
	_rng.state = data.rng
	if data.campaign.get("map_revision",1)<4:
		for row in data.units:
			if row[19]==5:
				boss.restore(row)
				break
		for i in data.get("forts",[]).size():
			var fort=campaign.terrain.forts[i]
			fort.restore(data.forts[i])
			fort.sortie=0
			fort.full=false
			campaign.terrain.refresh_fort(i)
		lock=-1
		friends=ALLIES
		routed=false
		campaign.restore(self,data.campaign)
		return
	airborne=data.airborne
	flight=data.flight
	_cut=data.cut.duplicate()
	crescents=data.get("crescents",[]).duplicate(true)
	_dash_objective=data.get("dash_objective",false)
	claimed=data.claimed
	celebration=data.celebration
	volleys=data.volleys.duplicate(true)
	_rally_in=data.rally_in
	for i in data.forts.size():
		var fort=campaign.terrain.forts[i]
		var closed:bool=fort.hp>0
		fort.restore(data.forts[i])
		if closed!=(fort.hp>0):
			campaign.terrain.refresh_fort(i)
	if units.size()>data.units.size():
		units.resize(data.units.size())
	for i in data.units.size():
		if i >= units.size():
			units.append(Unit.new((i-1)%4, Vector3.ZERO, 0))
		units[i].restore(data.units[i])
		if _blocks_path(units[i]):
			_register_shield(units[i])
	campaign.restore(self,data.campaign)
	detachments.events=data.get("events",{}).duplicate()
	squads.clear()
	for row in data.squads:
		var group:=Squad.new(row[0],row[1],units[row[0]].kind==4)
		group.reserve=row[2]
		group.damage_credit=row[3]
		group.narrow=row[4]
		group.size=row[5]
		group.archers=row[6]
		group.reload=row[7]
		group.base=row[8]
		group.departing=row[9]
		group.riders=row[10]
		group.charge=row[11]
		group.length=row[12]
		group.origin=row[13]
		group.collided=row[14]
		group.facing=row[15]
		if row.size()>19:
			group.task=row[16]
			group.wall_until=row[17]
			group.wall_anchor=row[18]
			group.wall_face=row[19]
			group.heavy_at=row[20] if row.size()>20 else 1.2
		if group.first==ENEMIES:
			escort=group
		_measure(group)
		squads.append(group)
	_orders_in=0
	_order_dt=0
