extends RefCounted

## 所有战斗规则只在此处推进，渲染、菜单和存档不负责判断胜负。
signal sound(event: String)
signal effect(event: String, at: Vector3, direction: Vector3, power: float)
signal breached

const Move = preload("res://moves.gd")
const Campaign = preload("res://campaign.gd")
const Build = preload("res://builds/build.gd")
const ENEMIES = 1344
const ALLIES = 96
const GATE_HP = 1270.0
const VITALITY = [42, 92, 35, 112, 60, 980]
const REACH = [2.1, 2.4, 24.0, 12.0, 1.8, 4.8]
const TELL = [0.69, 0.84, 1.08, 1.05, 0.39, 0.85]
const FORCE = [6, 10, 5, 17, 12, 24]
const SPEED = [3.6, 2.6, 3.5, 5.6, 4.0, 5.5]
const TECHNIQUES = [
	["劈斩","突刺"],["盾击","震地"],["瞄射","连珠"],["驰突","破阵"],
	["协击","合击"],["横扫","冲锋","旋风斩","跃击震地","气浪","回马连斩"]
]
const PARRY_WINDOW = 0.19
const DODGE_WINDOW = 0.20
const JUMP_SPEED = 9.4
const GRAVITY = 26.0
const CHARGE_START = 0.18
const CHARGE_STEP = 0.28
const DIFF_NAMES = ["简单","普通","困难","无双"]
# hp/dmg 敌方倍率；tempo>1 更慢；threat 同时威胁玩家上限；elite 精英军官；wave 增援强度。
const DIFF = [
	{"hp":0.78,"dmg":0.72,"tempo":1.28,"threat":4,"elite":1.05,"wave":0.75},
	{"hp":1.22,"dmg":1.28,"tempo":0.82,"threat":8,"elite":1.35,"wave":1.20},
	{"hp":1.55,"dmg":1.68,"tempo":0.68,"threat":11,"elite":1.70,"wave":1.55},
	{"hp":1.95,"dmg":2.15,"tempo":0.52,"threat":15,"elite":2.15,"wave":2.05},
]

class Unit:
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
	var target := -1
	var fall := 0.0
	var style := 0
	var telegraph := 0.0
	var recovery := 0.0
	var flash := 0.0
	var sequence := 0
	var launch := 0.0
	var aim := Vector3.ZERO
	var followup := false

	func title() -> String:
		return TECHNIQUES[kind][style]

	func range_of_attack() -> float:
		if kind == 5:
			return [5.6, 11.2, 7.4, 8.8, 9.6, 5.2][clampi(style,0,5)]
		return REACH[kind] + (1.4 if style else 0.5)

	func _init(k: int, p: Vector3, delay: float):
		kind = k
		pos = p
		hp = VITALITY[k]
		wait = delay
		face = Vector3.FORWARD if k == 4 else Vector3.BACK

	func snapshot() -> Array:
		return [pos, face, hp, wait, wind, dash, stun, recoil, moving, target, fall,
			style,telegraph,recovery,flash,sequence,launch,aim,followup,kind]

	func restore(row: Array):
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
		aim = row[17]
		followup = row[18]
		kind = row[19]

var units: Array[Unit] = []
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
var difficulty := 1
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
var hits := 0
var record := 0
var kills := 0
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
var impact := 0.0
var blast := 0.0
var finish := 0.0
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
var air := 0.0
var rise := 0.0
var charge_level := 0
var _charge_kind := ""
var _charge_time := 0.0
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
var _crowd := {}
var _diff := DIFF[1]
var _phase_seen := 0
func grounded() -> bool:
	return air <= 0.04 and rise <= 0.0

func _init(mission: int, general: int, rank: int, temper := 0, challenge := 1):
	stage = mission
	hero = general
	level = rank
	forge = temper
	difficulty = clampi(challenge, 0, DIFF.size() - 1)
	_diff = DIFF[difficulty]
	max_hp = [365, 405, 465, 385][hero] + (level - 1) * 22
	if forge == 1:
		max_hp += 115
	hp = max_hp
	_rng.seed = 7980 + stage + difficulty * 17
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
		var grunt := Unit.new(k, Vector3(x, 0, z), _rng.randf_range(0.3, 4.0) * _diff.tempo)
		grunt.hp *= _diff.hp * (_diff.elite if k in [1, 3] else 1.0)
		units.append(grunt)
	for i in ALLIES:
		var x := (3.0 + i % 16 * 1.8) * (-1 if i % 32 < 16 else 1)
		units.append(Unit.new(4, Vector3(x, 0, 5.0 + floorf(i / 32.0) * 2.1), 0.1))
	boss = Unit.new(5, Vector3.ZERO, 0.9)
	units.append(boss)
	campaign.setup(self)

func enemy_scale() -> float:
	return float(_diff.hp)

func enemy_force(u: Unit) -> float:
	var power: float = FORCE[u.kind] + (phase * 5 if u == boss else 0)
	power *= float(_diff.dmg)
	if u.kind in [1, 3]:
		power *= float(_diff.elite)
	if u == boss:
		power *= 1.0 + phase * 0.12
	return power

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

func _damage(u: Unit, amount: float, impulse: Vector3, by_player: bool):
	if u.hp <= 0:
		return
	if u == boss:
		amount *= campaign.damage_scale(self,by_player)
		if amount <= 0:
			return
	if by_player and campaign.duel and u != boss:
		return
	# 友军能协助牵制，最后一击留给玩家。
	u.hp = maxf(0.0 if by_player or u.kind != 5 else 1.0, u.hp - amount)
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
		if u.kind == 5 and u.hp <= 0:
			finish = 1.0
			_cinematic("finish",u.pos,0.35,0.30)
			sound.emit("kill")
			message("敌将已讨取")
		effect.emit("spark", u.pos + Vector3.UP, impulse.normalized(), 2 if u.hp <= 0 else 1)
	if u.kind == 4 and u.hp <= 0:
		friends -= 1
	if u.hp <= 0:
		u.fall = 0.55
	elif u.kind == 5 and (amount < 140 or u.wind > 0 or u.dash > 0):
		return
	u.stun = maxf(u.stun,0.18 if u.kind == 5 else 0.35)
	if by_player and u != boss and action == "heavy" and combo in [1,4]:
		u.launch = 0.55
		u.stun = 0.55
	u.wind = 0
	u.dash = 0
	u.followup = false
	u.recoil = impulse * (0.22 if u.kind == 5 else 1.0)

func _cinematic(event: String, subject: Vector3, seconds: float, rate: float):
	precision = event
	focus = subject
	closeup = 1
	_slow = seconds
	_slow_scale = rate

func _incoming(attacker: Unit, damage: float):
	if hp <= 0 or action == "musou" or (campaign.duel and attacker != boss):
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
	if action == "guard":
		if guard_time <= PARRY_WINDOW and _parry_time <= 0:
			attack_parry(attacker)
			return
		sound.emit("block")
		invincible = 0.32
		effect.emit("spark", player + Vector3.UP, face, 1)
		rage = minf(100, rage + 2)
		if attacker == boss and attacker.style in [2, 3, 4]:
			hp = maxf(0,hp-damage*0.28*build.taken)
			speed = -face * 24
			impact = 0.65
			_begin("hit",0.30)
			message("架势被破")
		return
	hp = maxf(0, hp - damage*build.taken)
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
		face = (attacker.pos-player).slide(Vector3.UP).normalized()
		_damage(attacker, 125, face * 12, true)

func _attack():
	var special := action == "musou"
	var heavy := action in ["heavy","counter","charge","dive","land"]
	var last := _next_beat+1 == move_set.beats
	var power := move_set.power * (1+0.075*(level-1)) / move_set.beats
	var scale_key := "heavy" if action in ["charge","dive","land"] else action
	power *= (1.09 if forge == 0 else 1.0)*build.damage(scale_key)
	var radius := move_set.radius + build.radius(scale_key)
	if special and level >= 3:
		radius += 2.0
	if special or action == "counter" or action == "land" or (heavy and last and hero == 2):
		effect.emit("heavy" if action in ["charge","dive","land"] else action, player, face, radius)
	var old := hits
	var reach_y := 5.4 if action in ["air","dive"] else 3.2
	for u in units:
		if u.hp <= 0 or u.kind == 4 or (campaign.duel and u != boss):
			continue
		var to := u.pos - player
		if to.length_squared() > radius * radius or absf(to.y) > reach_y:
			continue
		var d := to.slide(Vector3.UP).normalized()
		if face.dot(d) < move_set.spread and to.length_squared() > 2.6:
			continue
		if to.length_squared() > 8.0 and campaign.terrain.blocked(player + to*0.5 + Vector3.UP):
			continue
		if u.kind == 1 and not heavy and not special and action != "air" and u.face.dot(d) < -0.2:
			_damage(u, power * 0.24, d * 3, true)
		else:
			var push := 27.0 if special else (18.0 if heavy else 8.0)
			if action == "air":
				push = 6.0
			elif action == "dive" or action == "land":
				push = 22.0
			_damage(u,power,d*(push if last else -2.0),true)
	if (stage!=3 or last) and campaign.strike(self,power,radius):
		_combo()
	if hits > old:
		strike = 1
		var strong := last and (heavy or special or combo == 4 or action == "land")
		shake = 1.0 if strong else 0.32
		pulse = 1.0 if strong else 0.31
		_stop = 0.067 if strong else (0.028 if last else 0.016)
		sound.emit("hit")

func _start_move(mode: String, branch: int):
	combo = branch
	move_set = Move.new(hero,mode,branch)
	_begin(mode,move_set.duration)
	_next_beat = 0
	_chain = duration + 0.37 if mode == "light" else 0.0
	_rage_budget = (18 if mode in ["light","air"] else 25)*build.rage_gain
	last_move = move_set.title
	move_time = 0.69 if mode in ["light","air"] else 1.15
	var fx := mode
	if mode == "charge":
		fx = "heavy" if branch >= 10 else "light"
	elif mode in ["dive","land"]:
		fx = "heavy"
	elif mode == "air":
		fx = "light"
	sound.emit("heavy" if mode == "counter" else fx)
	_buffer_time = 0
	_charge_kind = ""
	_charge_time = 0
	charge_level = 0

func _begin(mode: String, seconds: float):
	action = mode
	progress = 0
	duration = seconds

func _nearest() -> int:
	var best := 29.0 * 29.0
	var index := -1
	for i in units.size():
		var u := units[i]
		if u.hp <= 0 or u.kind == 4 or (campaign.duel and u != boss):
			continue
		var dist := u.pos.distance_squared_to(player)
		if u.kind == 5 and dist < 29 * 29:
			return i
		if dist < best:
			best = dist
			index = i
	return index

func _release_charge():
	if charge_level <= 0 or _charge_kind == "":
		_charge_kind = ""
		_charge_time = 0
		charge_level = 0
		if action == "charge":
			action = "idle"
		return
	var heavy_charge := _charge_kind == "heavy"
	var stage := charge_level
	_start_move("charge",stage+(10 if heavy_charge else 0))

func _control(dt: float, move: Vector3, held: Dictionary, tapped: Dictionary):
	if lock >= 0 and (units[lock].hp <= 0 or units[lock].pos.distance_squared_to(player) > 36*36 or (campaign.duel and units[lock] != boss)):
		lock = -1
	if tapped.has("lock"):
		lock = _nearest() if lock < 0 else -1
	if tapped.has("clear"):
		lock = -1
	for cmd in ["light","heavy","dodge","musou","jump"]:
		if tapped.has(cmd):
			_buffer = cmd
			_buffer_time = 0.34
	if action == "guard" and not held.has("guard"):
		action = "idle"
	if _buffer_time > 0 and _buffer == "musou" and action != "musou":
		if rage >= 100:
			_start_move("musou",0)
			rage = 0
			blast = 1.0
			_cinematic("musou",player+face*2,0.42,0.51)
		else:
			message("无双尚未蓄满")
		_buffer_time = 0
	if _buffer_time > 0 and _buffer == "dodge" and evade_cd <= 0 and action != "musou" and grounded():
		_begin("dodge", 0.34)
		_dodge_origin = player
		_dodge_time = DODGE_WINDOW
		if move.length_squared() > 0:
			face = move
		invincible = maxf(invincible,0.41)
		evade_cd = 0.65*build.dodge_cd
		_buffer_time = 0
		_charge_kind = ""
		charge_level = 0
		sound.emit("dodge")
	if _buffer_time > 0 and _buffer == "jump" and grounded() and action in ["idle","guard","charge"]:
		rise = JUMP_SPEED
		air = 0.08
		_begin("jump",0.28)
		_buffer_time = 0
		_charge_kind = ""
		charge_level = 0
		sound.emit("dodge")
	if action in ["light","heavy","charge"] and progress > 0.54 and held.has("guard"):
		action = "idle"
		_charge_kind = ""
		charge_level = 0
	var can_act := action == "idle" or action == "guard" or action == "charge" or action == "jump"
	if can_act:
		if lock >= 0:
			face = (units[lock].pos - player).slide(Vector3.UP).normalized()
		elif move.length_squared() > 0:
			face = move
		if not grounded():
			if _buffer_time > 0 and _buffer == "heavy" and action != "dive":
				_start_move("dive",0)
				rise = minf(rise,-14.0)
			elif _buffer_time > 0 and _buffer == "light" and action not in ["air","dive","land"]:
				_start_move("air",0)
		elif _buffer_time > 0 and _buffer == "heavy" and counter_time > 0:
			counter_time = 0
			var chase := (focus - player).slide(Vector3.UP)
			if chase.length_squared() > 0.05:
				face = chase.normalized()
			_start_move("counter",0)
			invincible = 0.39
		elif held.has("guard") and grounded():
			_charge_kind = ""
			charge_level = 0
			if action != "guard":
				guard_time = 0
				_begin("guard", 1.0)
			guard_time += dt
		else:
			var holding_light := held.has("light")
			var holding_heavy := held.has("heavy")
			if holding_heavy and not holding_light and grounded():
				if _charge_kind != "heavy":
					_charge_kind = "heavy"
					_charge_time = 0
					charge_level = 0
				_charge_time += dt
				if _buffer == "heavy":
					_buffer_time = 0
				if _charge_time >= CHARGE_START:
					charge_level = clampi(1+int((_charge_time-CHARGE_START)/CHARGE_STEP),1,3)
					if action != "charge":
						_begin("charge",1.0)
			elif holding_light and not holding_heavy and grounded():
				if _charge_kind != "light":
					_charge_kind = "light"
					_charge_time = 0
					charge_level = 0
				_charge_time += dt
				if _buffer == "light":
					_buffer_time = 0
				if _charge_time >= CHARGE_START:
					charge_level = clampi(1+int((_charge_time-CHARGE_START)/CHARGE_STEP),1,3)
					if action != "charge":
						_begin("charge",1.0)
			else:
				if charge_level > 0 and _charge_kind != "":
					_release_charge()
				elif _charge_kind != "" and _charge_time > 0.0 and _charge_time < CHARGE_START:
					var tap_kind := _charge_kind
					_charge_kind = ""
					_charge_time = 0
					charge_level = 0
					if action == "charge":
						action = "idle"
					if tap_kind == "heavy":
						_start_move("heavy",combo if _chain > 0 else 0)
					else:
						_start_move("light",1 if _chain <= 0 else combo % 4 + 1)
				elif _buffer_time > 0 and _buffer == "heavy":
					_start_move("heavy",combo if _chain > 0 else 0)
				elif _buffer_time > 0 and _buffer == "light":
					_start_move("light",1 if _chain <= 0 else combo % 4 + 1)
				elif _charge_kind != "":
					_charge_kind = ""
					_charge_time = 0
					charge_level = 0
					if action == "charge":
						action = "idle"
	if action != "idle" and action != "guard" and action != "charge":
		progress = minf(1.0, progress + dt / duration)
		if action in ["heavy","light","musou","counter","charge","air","dive","land"] and _next_beat < move_set.beats and progress >= move_set.beat_time(_next_beat):
			_attack()
			_next_beat += 1
		if progress >= 1:
			if action == "dive" and not grounded():
				progress = 0.92
			elif action == "dive" and grounded():
				_start_move("land",0)
				impact = 1.0
				blast = 0.72
				shake = 1.0
				_cinematic("finish",player,0.28,0.22)
			else:
				action = "idle"
	elif action == "charge":
		combo = charge_level
		progress = 0.35+0.18*charge_level
	elif action == "jump":
		progress = minf(1.0,progress+dt/duration)
		if progress >= 1.0 or rise < 0.0:
			action = "idle"
	var desired := move * 9.2
	if action == "dodge":
		desired = face * (23 - 13*progress)
	elif action in ["heavy","light","counter","musou","charge","air"]:
		var thrust := move_set.step * sin(PI*clampf(progress/0.53,0,1)) if move_set else 0.0
		desired = move * (5.9 if action in ["light","air"] else 2.5) + face * thrust
	elif action == "dive":
		desired = move * 2.0 + face * 4.0
	elif action == "land":
		desired = Vector3.ZERO
	elif action != "idle" and action != "jump":
		desired *= 0.23
	if not grounded():
		desired *= 0.82 if action != "dive" else 1.0
	speed = speed.lerp(desired, 1 - exp(-dt * 21))
	var pace: float = campaign.terrain.pace(player,speed.normalized())
	player = constrain(player + speed*dt*pace,0.52)
	rise -= GRAVITY * dt
	air = maxf(0.0,air+rise*dt)
	if air <= 0.04:
		if rise < -8.0 and action == "dive":
			_start_move("land",0)
			impact = 1.0
			blast = 0.72
			shake = 1.0
			_cinematic("finish",player,0.28,0.22)
		rise = 0.0
		air = 0.0
	player.y += air

func constrain(p: Vector3, radius: float) -> Vector3:
	return campaign.terrain.constrain(p,radius)

func _target(i: int, u: Unit) -> int:
	var ally := u.kind == 4
	# 保留仍存活的近身目标，避免抽样漏掉正在对砍的对象。
	if u.target >= 0 and u.target < units.size() and units[u.target].hp > 0:
		var keep := u.pos.distance_squared_to(units[u.target].pos)
		if keep < (196.0 if ally else 81.0):
			if ally or keep <= 36.0 or keep <= player.distance_squared_to(u.pos) * 0.9:
				return u.target
	var nearest := -1
	# 友军扫敌军；敌军优先近身友军，玩家贴身才改盯玩家。保持抽样检索。
	var best := 225.0 if ally else 100.0
	var count := 42 if ally else 24
	var offset := _rng.randi_range(0, ENEMIES - 1)
	for j in count:
		var k := (offset + j * 37) % ENEMIES if ally else ENEMIES + (i + j * 17) % ALLIES
		var other := units[k]
		if other.hp <= 0:
			continue
		var d := u.pos.distance_squared_to(other.pos)
		if d < best:
			best = d
			nearest = k
	if not ally:
		var to_player := u.pos.distance_squared_to(player)
		if to_player < 7.5 * 7.5 and (nearest < 0 or to_player < best * 0.62):
			return -1
	return nearest

func _windup(u: Unit, i: int, aim: Vector3):
	u.style = (u.sequence + i) % 2
	u.telegraph = (TELL[u.kind] + (0.12 if u.style else 0)) * float(_diff.tempo)
	if u == boss:
		var moves := 4 + mini(phase, 2)
		u.style = (u.sequence + stage + phase * 2) % moves
		u.telegraph = ([0.78, 0.92, 1.18, 1.08, 1.26, 0.58][u.style] - 0.05 * phase) * float(_diff.tempo)
		u.flash = 0.16
		effect.emit("mark", aim if u.style in [1, 3, 4] else u.pos, u.face, u.range_of_attack())
		sound.emit("heavy")
		if u.style == 3:
			aim = player + (player - u.pos).slide(Vector3.UP).normalized() * 0.4
		elif u.style == 4:
			aim = u.pos
	u.sequence += 1
	u.aim = aim
	u.wind = u.telegraph
	u.followup = false

func _connects(u: Unit, at: Vector3, reach: float) -> bool:
	var delta := at - u.pos
	if delta.length_squared() > reach * reach:
		return false
	if (u == boss and u.style in [2, 3, 4]) or (u.kind == 1 and u.style == 1):
		return true
	return u.face.dot(delta.normalized()) >= (-0.25 if u.kind == 5 or u.style == 0 else 0.60)

func _boss_blast(u: Unit, radius: float, power: float, juice := true):
	if juice:
		effect.emit("slam", u.pos, u.face, radius)
		shake = maxf(shake, 0.85 + phase * 0.12)
		pulse = maxf(pulse, 0.7)
	if _connects(u, player, radius) or (_dodge_time > 0 and _connects(u, _dodge_origin, radius)):
		_incoming(u, power)
	for j in units.size():
		var other := units[j]
		if other == u or other.hp <= 0 or other.kind == 5:
			continue
		if other.pos.distance_squared_to(u.pos) <= radius * radius:
			_damage(other, power * (0.55 if other.kind == 4 else 0.4), u.face * 6, false)

func _release(u: Unit, i: int, target: Unit):
	var reach := u.range_of_attack()
	u.recovery = 0.38 if u != boss else ([0.42, 0.34, 0.62, 0.48, 0.55, 0.36][clampi(u.style, 0, 5)])
	u.wait = (_rng.randf_range(1.7, 3.8) if u != boss else 0.92 - phase * 0.16) * float(_diff.tempo)
	if u.kind == 3 or (u == boss and u.style == 1):
		u.dash = 0.58 if u == boss else 0.81
		if u == boss:
			effect.emit("mark", u.pos + u.face * 6, u.face, 3.2)
		return
	if u == boss and u.style == 3:
		u.launch = 0.48
		u.dash = 0.36
		u.face = (u.aim - u.pos).slide(Vector3.UP).normalized()
		effect.emit("mark", u.aim, u.face, 4.6)
		return
	if u.kind == 2:
		if arrows.size() < 26:
			var velocity := (u.aim - u.pos - Vector3.UP * 0.25).normalized()
			if velocity.is_zero_approx():
				return
			for j in u.style + 1:
				arrows.append([u.pos + Vector3.UP * 1.4, velocity * (22 - 6 * j), 1.7, i, u.target])
			if u.pos.distance_squared_to(player) < 16 * 16:
				sound.emit("bow")
		return
	if u.kind == 0 and u.style == 1:
		u.pos = constrain(u.pos + u.face * 0.77, 0.45)
	var power: float = enemy_force(u)
	if u == boss and u.style == 2:
		_boss_blast(u, reach, power * 1.15)
		u.followup = true
		return
	if u == boss and u.style == 4:
		_boss_blast(u, reach, power * 1.25)
		if phase >= 1 and not campaign.duel:
			reinforce(u.pos + u.face * 4.5, 0 if phase < 2 else 1, int(10 + phase * 6))
		effect.emit("musou", u.pos, u.face, reach * 0.7)
		_cinematic("heavy", u.pos, 0.22, 0.45)
		return
	if target:
		if _connects(u, target.pos, reach):
			_damage(target, power if u.kind != 4 else FORCE[u.kind], u.face * 4, false)
	elif u.kind != 4 and (_connects(u, player, reach) or (_dodge_time > 0 and _connects(u, _dodge_origin, reach))):
		_incoming(u, power)
	if u == boss and u.stun <= 0:
		effect.emit("slam", u.pos, u.face, reach)
		if u.style == 5 and not u.followup:
			u.followup = true
			u.telegraph = 0.40 - phase * 0.04
			u.wind = u.telegraph
			u.style = 0
			u.face = (player - u.pos).slide(Vector3.UP).normalized()
			effect.emit("mark", player, u.face, 4.2)

func _advance_unit(i: int, u: Unit, dt: float):
	u.flash = maxf(0,u.flash-dt)
	u.recovery = maxf(0,u.recovery-dt)
	u.launch = maxf(0,u.launch-dt)
	if u.fall > 0 or u.stun > 0:
		u.pos = constrain(u.pos + u.recoil*dt,0.43)
		u.recoil *= exp(-6 * dt)
		u.fall = maxf(0, u.fall - dt)
		u.stun = maxf(0, u.stun - dt)
		return
	var ally := u.kind == 4
	var range_sq := player.distance_squared_to(u.pos)
	var far := range_sq > 22 * 22 and u.kind != 5 and not ally and u.dash <= 0 and u.wind <= 0
	if far:
		if (i + _frame) % 6 != 0:
			return
		dt *= 6
	if u.kind < 5 and u.wind <= 0 and u.dash <= 0 and u.target < 0 and campaign.hold(self,i,u):
		return
	if u.kind != 5 and u.wind <= 0 and u.dash <= 0 and ((i + _frame) % 18 == 0 or u.target >= 0 and units[u.target].hp <= 0):
		u.target = _target(i, u)
	var target := units[u.target] if u.target >= 0 else null
	var aim := target.pos if target else player
	if ally and not target:
		aim = goal()
	var dist := aim.distance_to(u.pos)
	u.wait -= dt
	u.moving = false
	if ally and routed:
		u.face = Vector3.BACK
		u.pos = constrain(u.pos + u.face*5*dt,0.45)
		u.moving = true
		return
	if u.dash > 0:
		u.dash -= dt
		var dash_speed := 21.0 if u == boss else 18.0
		if u == boss and u.style == 3 and u.launch > 0:
			dash_speed = 26.0
			u.pos = constrain(u.pos.lerp(u.aim, 1.0 - exp(-dt * 7.5)), 0.48)
		else:
			u.pos = constrain(u.pos + u.face * dt * dash_speed, 0.48)
		u.moving = true
		var hit_player := not target and (dist < 1.95 or (_dodge_time > 0 and _dodge_origin.distance_squared_to(u.pos) < 3.8))
		if u == boss and u.style == 3 and u.dash <= 0:
			u.launch = 0
			_boss_blast(u, u.range_of_attack(), enemy_force(u) * 1.35)
			_cinematic("heavy", u.pos, 0.26, 0.38)
		elif dist < 1.95 or hit_player:
			if target:
				_damage(target, enemy_force(u) * 1.4, u.face * 8, false)
			else:
				_incoming(u, enemy_force(u))
			u.dash = 0
	elif u.wind > 0:
		u.wind -= dt
		if u == boss and u.wind > 0 and u.wind < 0.18:
			u.flash = maxf(u.flash, 0.08)
		if u.wind <= 0:
			_release(u, i, target)
	else:
		var spinning := u == boss and u.style == 2 and u.recovery > 0 and u.followup
		if spinning:
			if (i + _frame) % 4 == 0:
				_boss_blast(u, REACH[5] + 1.6, enemy_force(u) * 0.28, false)
			u.face = u.face.rotated(Vector3.UP, dt * 10.2)
		else:
			u.face = (aim - u.pos).slide(Vector3.UP).normalized()
		var reach_melee: float = REACH[u.kind] + (1.1 if target and not ally else 0.0)
		if (not ally or target) and dist < reach_melee and u.wait <= 0:
			# 限制同时攻击玩家的兵数，保证每个危险动作都能读到前摇；对砍不受此限。
			if target or u == boss or threats.size() < int(_diff.threat):
				_windup(u, i, aim)
			else:
				u.wait = _rng.randf_range(0.34, 1.2) * float(_diff.tempo)
		else:
			var gap := 1.15 + (i % 7) * 0.14
			if u.kind == 5:
				gap = 2.6 - phase * 0.15
			elif u.kind == 2:
				gap = 12
			elif target:
				gap = 1.05
			if dist > gap:
				var pace: float = SPEED[u.kind] * (1.08 if target else 1.0)
				if far and target == null:
					pace = 0.40 + (i % 5) * 0.17
				if u.kind == 5 and dist > 24:
					pace = 0.42 + phase * 0.08
				if u.kind in [1, 3]:
					pace *= 1.0 + (float(_diff.elite) - 1.0) * 0.25
				u.pos += u.face * dt * pace * campaign.terrain.pace(u.pos, u.face)
				u.moving = true
	if (u.wind > 0 or u.dash > 0) and u.target < 0 and not ally:
		threats.append(u)
	# 近景按格分散，避免聚成同一个点。远景保留阵列。
	if not far:
		var cell := Vector2i(floori(u.pos.x), floori(u.pos.z))
		var other: Unit = _crowd.get(cell)
		if other:
			var sep := (u.pos - other.pos).normalized() * dt * 3.8
			u.pos += sep
			other.pos = constrain(other.pos-sep,0.44)
		_crowd[cell] = u
	u.pos = constrain(u.pos,0.45)

func reinforce(origin: Vector3, kind: int, count: int):
	# 重用退场单位的槽位，不打乱锁定和友军引用，也不增加实例上限。
	var sent := 0
	var quota := int(ceili(count * float(_diff.wave)))
	for i in ENEMIES:
		if units[i].hp > 0 or units[i].fall > 0 or i == lock:
			continue
		var p := origin + Vector3((sent % 12 - 5.5) * 1.15, 0, -floorf(sent / 12.0) * 1.22)
		if p.distance_squared_to(player) < 7 * 7:
			continue
		var breed := kind if sent % 3 == 0 else 0
		if difficulty >= 2 and sent % 5 == 0:
			breed = 3 if kind != 2 else 1
		var next := Unit.new(breed, constrain(p, 0.5), _rng.randf_range(0.4, 1.8) * float(_diff.tempo))
		next.hp *= float(_diff.hp) * (float(_diff.elite) if breed in [1, 3] else 1.0)
		next.face = (player - p).slide(Vector3.UP).normalized()
		units[i] = next
		sent += 1
		if sent >= quota:
			break

func _army(dt: float):
	_frame += 1
	_crowd.clear()
	threats.clear()
	if campaign.duel:
		if boss.hp > 0 or boss.fall > 0:
			_advance_unit(ENEMIES+ALLIES,boss,dt)
		return
	for i in units.size():
		var u := units[i]
		if u.hp > 0 or u.fall > 0:
			_advance_unit(i, u, dt)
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
				_damage(target, 8, a[1] * 0.15, false)
				a[2] = 0
		elif at.distance_squared_to(player) < 1.3 or (_dodge_time > 0 and at.distance_squared_to(_dodge_origin)<1.3):
			_incoming(units[a[3]], enemy_force(units[a[3]]))
			a[2] = 0
		if a[2] <= 0:
			arrows.remove_at(i)
	if not routed and friends < 32:
		routed = true
		message("友军溃退   ·   继续进攻")
	if not camp_lost:
		_camp_clock += dt if routed or friends < 56 else 0.0
		if _camp_clock > 8:
			camp_lost = true
			message("后营失守   ·   敌军增援")
			var wave := int(48 * float(_diff.wave))
			for i in wave:
				var p := constrain(player + Vector3((i % 16 - 7.5) * 1.7, 0, 13 + floorf(i / 16.0) * 1.5), 0.45)
				var breed := i % 4
				var grunt := Unit.new(breed, p, 0.8 * float(_diff.tempo))
				grunt.hp *= float(_diff.hp) * (float(_diff.elite) if breed in [1, 3] else 1.0)
				units.append(grunt)

func _boss_phase_shift():
	var titles := ["敌将变招", "敌将蓄势", "敌将狂暴"]
	message(titles[clampi(phase, 0, 2)])
	boss.flash = 0.28
	boss.wait = 0.28
	boss.stun = 0
	boss.wind = 0
	boss.dash = 0
	boss.followup = false
	boss.sequence = phase * 2
	effect.emit("slam", boss.pos, boss.face, 7.5 + phase * 2.2)
	effect.emit("musou", boss.pos, face, 5.0 + phase)
	shake = 1.0
	pulse = 1.0
	_cinematic("finish" if phase >= 2 else "heavy", boss.pos, 0.32, 0.36)
	sound.emit("heavy")
	_boss_blast(boss, 6.5 + phase * 1.5, enemy_force(boss) * 0.7)

func advance(real_dt: float, move: Vector3, held: Dictionary, tapped: Dictionary):
	if result != "":
		return
	strike = maxf(0, strike - real_dt * 4.0)
	impact = maxf(0, impact - real_dt * 4.8)
	blast = maxf(0, blast - real_dt / 1.18)
	finish = maxf(0, finish - real_dt / 1.1)
	closeup = maxf(0,closeup-real_dt/(1.18 if precision == "musou" else (0.81 if precision == "finish" else 0.62)))
	shake = maxf(0,shake-real_dt*6.8)
	pulse = maxf(0,pulse-real_dt*9)
	banner_time -= real_dt
	move_time -= real_dt
	play_time += real_dt
	notice_time -= real_dt
	_slow -= real_dt
	_stop -= real_dt
	time_scale = 0.045 if _stop > 0 else (lerpf(1,_slow_scale,smoothstep(0,0.09,_slow)) if _slow > 0 else 1.0)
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
	_control(dt, move, held, tapped)
	_army(dt)
	campaign.tick(self,dt)
	if campaign.boss_active and boss.hp > 0 and phase != _phase_seen:
		_phase_seen = phase
		if phase > 0:
			_boss_phase_shift()
	if boss.hp > 0 and action != "dodge":
		var offset := (player-boss.pos).slide(Vector3.UP)
		if offset.length_squared() < 2.35*2.35:
			var push := offset.normalized() if not offset.is_zero_approx() else -face
			player = constrain(boss.pos+push*2.35,0.52)
	# 唯一的失败入口；同帧完成目标与阵亡，以玩家生命为准。
	if hp <= 0:
		result = "lose"
	elif campaign.won:
		result = "win"
	if result != "":
		arrows.clear()

func grade() -> String:
	var points := 48 + mini(25, kills / 4) + int(15 * hp/max_hp) + int(friends * 0.16)
	points -= (6 if routed else 0) + (6 if camp_lost else 0)
	return "S" if points >= 88 else ("A" if points >= 70 else ("B" if points >= 54 else "C"))

const FIELDS = ["player", "face", "hp", "rage", "kills", "record", "friends", "routed",
	"camp_lost", "gate", "point", "elapsed", "_camp_clock", "combo", "action",
	"duration", "progress", "speed", "invincible", "evade_cd", "lock", "arrows", "_frame",
	"phase","enemy_hp","_slow","_stop","blast","finish","_chain","hits","_hits_time",
	"precision","closeup","focus","counter_time","parries","perfects","milestone","banner_time",
	"_slow_scale","_next_beat","_rage_budget","_dodge_origin","_dodge_time","_parry_time","play_time",
	"guard_time","forge","last_move","move_time","air","rise","charge_level","_charge_kind","_charge_time",
	"difficulty","_phase_seen"]

func snapshot() -> Dictionary:
	var data := {"units": [], "rng": _rng.state,"campaign":campaign.snapshot(),"build":build.loadout}
	for field in FIELDS:
		data[field] = get(field)
	for u in units:
		data.units.append(u.snapshot())
	return data.duplicate(true)

func restore(data: Dictionary):
	# 存档中的锻造是开战时的选择。菜单后来换装不能回填旧战斗的气血。
	max_hp += 115 * (int(data.forge == 1) - int(forge == 1))
	for field in FIELDS:
		if data.has(field):
			set(field, data[field])
	difficulty = clampi(difficulty, 0, DIFF.size() - 1)
	_diff = DIFF[difficulty]
	if action in ["heavy","light","musou","counter","charge","air","dive","land"]:
		move_set = Move.new(hero,action,combo)
	Build.restore(self,data)
	_rng.state = data.rng
	for i in data.units.size():
		if i >= units.size():
			units.append(Unit.new((i-1)%4, Vector3.ZERO, 0))
		units[i].restore(data.units[i])
	campaign.restore(self,data.campaign)
