extends RefCounted

## 所有战斗规则只在此处推进，渲染、菜单和存档不负责判断胜负。
signal sound(event: String)
signal effect(event: String, at: Vector3, direction: Vector3, power: float)
signal breached

const GATE = Vector3(0, 0, -60.5)
const TOWERS = [Vector3(-10,0,-17),Vector3(10,0,-39)]
const TOWER_HP = 640.0
const GATE_HP = 1270.0
const COMMANDER_HP = 2270.0
const POSTS = [Vector3(-9, 0, -21), Vector3(10, 0, -49)]
const CAPTURE = 7.0
const ENEMIES = 1344
const ALLIES = 96
const LIGHT = [0.0, 0.32, 0.32, 0.39, 0.55]
const VITALITY = [42, 92, 35, 112, 60, 980]
const REACH = [2.1, 2.4, 24.0, 12.0, 1.8, 4.8]
const TELL = [0.54, 0.72, 0.85, 0.78, 0.39, 0.85]
const FORCE = [9, 15, 7, 24, 12, 32]
const SPEED = [3.6, 2.6, 3.5, 5.6, 4.0, 5.5]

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

	func _init(k: int, p: Vector3, delay: float):
		kind = k
		pos = p
		hp = VITALITY[k]
		wait = delay
		face = Vector3.FORWARD if k == 4 else Vector3.BACK

	func snapshot() -> Array:
		return [pos, face, hp, wait, wind, dash, stun, recoil, moving, target, fall]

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

var units: Array[Unit] = []
var boss: Unit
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
var hits := 0
var record := 0
var kills := 0
var friends := ALLIES
var routed := false
var camp_lost := false
var gate := GATE_HP
var towers := [TOWER_HP,TOWER_HP]
var phase := 0
var retreat := 0.0
var enemy_hp := 980.0
var contested := false
var point := 0
var capture := 0.0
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

func _init(mission: int, general: int, rank: int, temper := 0):
	stage = mission
	hero = general
	level = rank
	forge = temper
	max_hp = [280, 320, 375][hero] + (level - 1) * 22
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
	boss = Unit.new(5, Vector3(0, 0, -40 if stage == 1 else -52), 0.9)
	if stage == 1:
		enemy_hp = COMMANDER_HP
		boss.hp = enemy_hp
	units.append(boss)

func goal() -> Vector3:
	if stage == 0:
		if point < 2:
			return TOWERS[point]
		return GATE
	if stage == 1:
		return boss.pos
	return POSTS[mini(point, 1)]

func message(text: String):
	notice = text
	notice_time = 1.85

func _combo():
	hits += 1
	record = maxi(record, hits)
	_hits_time = 2.5
	if action != "musou":
		rage = minf(100.0, rage + (4.0 if forge == 2 else 1.82))

func _damage(u: Unit, amount: float, impulse: Vector3, by_player: bool):
	if u.hp <= 0:
		return
	# 友军能协助牵制，最后一击留给玩家。
	u.hp = maxf(0.0 if by_player or u.kind != 5 else 1.0, u.hp - amount)
	if by_player:
		_combo()
		if u.hp <= 0:
			kills += 1
			if kills % 25 == 0 and level >= 2:
				hp = minf(hp + 20, max_hp)
				message("回春   ·   气血 +20")
		if u.kind == 5 and u.hp <= 0:
			finish = 1.0
			_slow = 0.32
			sound.emit("kill")
			message("敌将已讨取")
		effect.emit("spark", u.pos + Vector3.UP, impulse.normalized(), 2 if u.hp <= 0 else 1)
	if u.kind == 4 and u.hp <= 0:
		friends -= 1
	if u.hp <= 0:
		u.fall = 0.55
	elif u.kind == 5 and (amount < 100 or u.wind > 0 or retreat > 0):
		return
	u.stun = 0.35
	u.wind = 0
	u.dash = 0
	u.recoil = impulse * (0.22 if u.kind == 5 else 1.0)

func _incoming(attacker: Unit, damage: float):
	if hp <= 0 or invincible > 0 or action == "musou":
		return
	if action == "guard":
		if guard_time <= 0.21:
			attacker.stun = 1.65
			attacker.wind = 0
			attacker.dash = 0
			attack_parry(attacker)
			return
		sound.emit("block")
		invincible = 0.22
		effect.emit("spark", player + Vector3.UP, face, 1)
		rage = minf(100, rage + 2)
		return
	hp = maxf(0, hp - damage)
	invincible = 0.56
	impact = 1.0
	rage = minf(100, rage + 6)
	sound.emit("hurt")
	if action == "idle":
		_begin("hit", 0.19)

func attack_parry(attacker: Unit):
	sound.emit("parry")
	rage = minf(100, rage + 25)
	invincible = 0.6
	_stop = 0.065
	effect.emit("parry", player, face, 4)
	if attacker.pos.distance_squared_to(player) < 36:
		_damage(attacker, 130, (attacker.pos - player).normalized() * 18, true)
	message("完美弹反")

func _attack():
	var special := action == "musou"
	var heavy := action == "heavy"
	var power := (335.0 if special else (132.0 if heavy else [0, 50, 58, 70, 106][combo])) as float
	var radius: float = [4.4, 5.5, 4.9][hero]
	power *= [0.94, 1.0, 1.16][hero] * (1 + 0.09 * (level - 1))
	if forge == 0:
		power *= 1.09
	if heavy:
		radius += 1.6
	elif special:
		radius = 13.5 + (2 if level >= 3 else 0)
	strike = 1.0
	effect.emit(action, player, face, radius)
	var old := hits
	for u in units:
		if u.hp <= 0 or u.kind == 4:
			continue
		var to := u.pos - player
		if to.length_squared() > radius * radius:
			continue
		var d := to.normalized()
		if not special and not heavy and combo != 4 and face.dot(d) < -0.18 and to.length_squared() > 2.6:
			continue
		if u.kind == 1 and not heavy and not special and u.face.dot(d) < -0.2:
			_damage(u, power * 0.24, d * 3, true)
		else:
			_damage(u, power, d * (26 if special else (17 if heavy else 9)), true)
	if stage == 0 and player.distance_to(goal()) < radius + 0.4:
		_combo()
		effect.emit("spark", goal() + Vector3.UP * 2, Vector3.BACK, 4)
		if point < 2:
			towers[point] = maxf(0, towers[point] - power)
			if towers[point] <= 0:
				point += 1
				message("西楼已破   ·   进攻东楼" if point == 1 else "双楼已破   ·   击破城门")
				sound.emit("kill")
		else:
			gate = maxf(0, gate - power)
			if gate <= 0:
				breached.emit()
	if hits > old:
		_stop = 0.06 if heavy or special else 0.028
		sound.emit("hit")

func _begin(mode: String, seconds: float):
	action = mode
	progress = 0
	duration = seconds

func _nearest() -> int:
	var best := 29.0 * 29.0
	var index := -1
	for i in units.size():
		var u := units[i]
		if u.hp <= 0 or u.kind == 4:
			continue
		var dist := u.pos.distance_squared_to(player)
		if u.kind == 5 and dist < 29 * 29:
			return i
		if dist < best:
			best = dist
			index = i
	return index

func _control(dt: float, move: Vector3, held: Dictionary, tapped: Dictionary):
	if lock >= 0 and (units[lock].hp <= 0 or units[lock].pos.distance_squared_to(player) > 36*36):
		lock = -1
	if tapped.has("lock"):
		lock = _nearest() if lock < 0 else -1
	if tapped.has("clear"):
		lock = -1
	for cmd in ["heavy", "dodge", "musou"]:
		if tapped.has(cmd):
			_buffer = cmd
			_buffer_time = 0.22
	if action == "guard" and not held.has("guard"):
		action = "idle"
	if _buffer_time > 0 and _buffer == "musou" and action != "musou":
		if rage >= 100:
			_begin("musou", 0.91)
			rage = 0
			blast = 1.0
			_slow = 0.44
			sound.emit("musou")
		else:
			message("无双尚未蓄满")
		_buffer_time = 0
	if _buffer_time > 0 and _buffer == "dodge" and evade_cd <= 0 and action != "musou":
		_begin("dodge", 0.34)
		if move.length_squared() > 0:
			face = move
		invincible = 0.42
		evade_cd = 0.65
		_buffer_time = 0
		sound.emit("dodge")
	if action == "idle" or action == "guard":
		if lock >= 0:
			face = (units[lock].pos - player).normalized()
		elif move.length_squared() > 0:
			face = move
		if held.has("guard"):
			if action != "guard":
				guard_time = 0
				_begin("guard", 1.0)
			guard_time += dt
		elif _buffer_time > 0 and _buffer == "heavy":
			_begin("heavy", 0.65)
			sound.emit("heavy")
			_buffer_time = 0
		elif held.has("light") or tapped.has("light"):
			combo = 1 if _chain <= 0 else combo % 4 + 1
			_begin("light", LIGHT[combo] * [0.84, 1.0, 1.08][hero])
			_chain = 0.87
			sound.emit("light")
	if action != "idle" and action != "guard":
		var prev := progress
		progress = minf(1.0, progress + dt / duration)
		if prev < 0.4 and progress >= 0.4 and action in ["heavy", "light", "musou"]:
			_attack()
		if progress >= 1:
			action = "idle"
	var desired := move * 9.2
	if action == "dodge":
		desired = face * 22
	elif action in ["heavy", "light"]:
		desired = move * 5.9 + face * (3.8 if progress < 0.45 else 0.0)
	elif action != "idle":
		desired *= 0.23
	speed = speed.lerp(desired, 1 - exp(-dt * 21))
	player = constrain(player + speed * dt, 0.52)
	if stage == 0 and point < 2:
		var away := player - goal()
		if away.length_squared() < 4.84:
			player = goal()+away.normalized()*2.2

func constrain(p: Vector3, radius: float) -> Vector3:
	p.x = clampf(p.x, -44, 44)
	p.z = clampf(p.z, -77, 17)
	for box in obstacles:
		if box.position.y > 2.0 or box.end.y < 0.2:
			continue
		if p.x > box.position.x - radius and p.x < box.end.x + radius and p.z > box.position.z - radius and p.z < box.end.z + radius:
			var dx := p.x - box.get_center().x
			var dz := p.z - box.get_center().z
			if absf(dx) - box.size.x/2 > absf(dz) - box.size.z/2:
				p.x = box.end.x + radius if dx > 0 else box.position.x - radius
			else:
				p.z = box.end.z + radius if dz > 0 else box.position.z - radius
	return p

func _target(i: int, u: Unit) -> int:
	var nearest := -1
	var best := 196.0 if u.kind == 4 else minf(64, player.distance_squared_to(u.pos))
	# 友军每次轮询一个小队，避免全军之间的平方级检索。
	var count := 36 if u.kind == 4 else 10
	var offset := _rng.randi_range(0, ENEMIES-1)
	for j in count:
		var k := (offset + j * 37) % ENEMIES if u.kind == 4 else ENEMIES + (i + j * 17) % ALLIES
		var other := units[k]
		if other.hp <= 0:
			continue
		var d := u.pos.distance_squared_to(other.pos)
		if d < best:
			best = d
			nearest = k
	return nearest

func _advance_unit(i: int, u: Unit, dt: float):
	if u.kind == 5 and u.hp > 0 and stage == 1:
		# 两次转阶段变换交战轴线，允许玩家继续追打，无强制演出。
		if phase < 2 and u.hp < COMMANDER_HP * (0.69 - phase*0.36):
			phase += 1
			retreat = 0.74
			u.wind = 0
			u.stun = 0
			u.wait = 0
			message("敌将换阵" if phase == 1 else "敌将背水一战")
			sound.emit("heavy")
		if retreat > 0:
			retreat -= dt
			u.moving = true
			u.pos = constrain(u.pos + Vector3(12 if phase == 1 else -12,0,-8)*dt,0.65)
			u.face = (player-u.pos).normalized()
			return
	if u.fall > 0 or u.stun > 0:
		u.pos += u.recoil * dt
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
	if u.kind != 5 and u.wind <= 0 and u.dash <= 0 and ((i + _frame) % 18 == 0 or u.target >= 0 and units[u.target].hp <= 0):
		u.target = _target(i, u)
	var target := units[u.target] if u.target >= 0 else null
	var aim := target.pos if target else player
	if ally and not target:
		aim = Vector3(u.pos.x, 0, -55)
	var dist := aim.distance_to(u.pos)
	u.wait -= dt
	u.moving = false
	if ally and routed:
		u.face = Vector3.BACK
		u.pos.z = minf(16, u.pos.z + 5 * dt)
		u.moving = true
		return
	if u.dash > 0:
		u.dash -= dt
		u.pos += u.face * dt * 18
		u.moving = true
		if dist < 1.85:
			if target:
				_damage(target, 38, u.face * 8, false)
			else:
				_incoming(u, FORCE[u.kind])
			u.dash = 0
	elif u.wind > 0:
		u.wind -= dt
		if u.wind <= 0:
			if u.kind == 3:
				u.dash = 0.82
			elif u.kind == 2:
				if arrows.size() < 28:
					arrows.append([u.pos + Vector3.UP * 1.4, u.face * 21, 1.4, i, u.target])
					if range_sq < 12*12:
						sound.emit("bow")
			elif dist < REACH[u.kind] + 0.8:
				if target:
					_damage(target, FORCE[u.kind], u.face * 4, false)
				elif not ally:
					_incoming(u, FORCE[u.kind] + (phase * 7 if u.kind == 5 else 0))
			if u.kind == 5:
				effect.emit("slam", u.pos, u.face, 5.6)
			u.wait = _rng.randf_range(1.4, 3.6) if u.kind != 5 else 0.86 - phase*0.18
	else:
		u.face = (aim - u.pos).normalized()
		if (not ally or target) and dist < REACH[u.kind] and u.wait <= 0:
			u.wind = TELL[u.kind]
		else:
			var gap := 1.25 + (i % 7) * 0.16
			if u.kind == 5:
				gap = 2.9
			elif u.kind == 2:
				gap = 12
			if dist > gap:
				var pace: float = SPEED[u.kind]
				if far and target == null:
					pace = 0.40 + (i % 5)*0.17
				if u.kind == 5 and dist > 24:
					pace = 0.38
				u.pos += u.face * dt * pace
				u.moving = true
	# 近景按格分散，避免聚成同一个点。远景保留阵列。
	if not far:
		var cell := Vector2i(floori(u.pos.x), floori(u.pos.z))
		var other: Unit = _crowd.get(cell)
		if other:
			var sep := (u.pos - other.pos).normalized() * dt * 3.8
			u.pos += sep
			other.pos -= sep
		_crowd[cell] = u
		if absf(u.pos.x) >= 34 or u.pos.z <= -57 or u.pos.z > 13:
			u.pos = constrain(u.pos, 0.45)

func _army(dt: float):
	_frame += 1
	_crowd.clear()
	var pressure := 0
	for i in units.size():
		var u := units[i]
		if u.hp > 0 or u.fall > 0:
			_advance_unit(i, u, dt)
			if stage == 2 and u.kind != 4 and u.hp > 0 and u.pos.distance_squared_to(goal()) < 34:
				pressure += 1
	contested = pressure >= 6
	for i in range(arrows.size()-1, -1, -1):
		var a: Array = arrows[i]
		a[0] += a[1] * dt
		a[2] -= dt
		var at: Vector3 = a[0] - Vector3.UP * 1.4
		if a[4] >= 0:
			var target := units[a[4]]
			if target.pos.distance_squared_to(at) < 1.3:
				_damage(target, 8, a[1] * 0.15, false)
				a[2] = 0
		elif at.distance_squared_to(player) < 1.3:
			_incoming(units[a[3]], 7)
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
			for i in 48:
				var p := Vector3((i%16 - 7.5)*1.7, 0, 12 + floorf(i/16.0)*1.5)
				units.append(Unit.new(i%4, p, 1.0))

func advance(real_dt: float, move: Vector3, held: Dictionary, tapped: Dictionary):
	if result != "":
		return
	strike = maxf(0, strike - real_dt * 4.0)
	impact = maxf(0, impact - real_dt * 4.8)
	blast = maxf(0, blast - real_dt / 1.18)
	finish = maxf(0, finish - real_dt / 1.1)
	notice_time -= real_dt
	_slow -= real_dt
	_stop -= real_dt
	var dt := real_dt * (0.12 if _stop > 0 else (0.54 if _slow > 0 else 1.0))
	elapsed += dt
	invincible -= dt
	evade_cd -= dt
	_chain -= dt
	_hits_time -= dt
	_buffer_time -= dt
	if _hits_time < 0:
		hits = 0
	_control(dt, move, held, tapped)
	_army(dt)
	if boss.hp > 0 and action != "dodge":
		var offset := player-boss.pos
		if offset.length_squared() < 2.35*2.35:
			var push := offset.normalized() if not offset.is_zero_approx() else -face
			player = constrain(boss.pos+push*2.35,0.52)
	if stage == 2 and player.distance_to(goal()) <= 5.8:
		capture += dt * (0.3 if contested else 1.0)
		if capture >= CAPTURE:
			point += 1
			capture = 0
			message("前哨已夺   ·   攻取中军")
			sound.emit("parry")
	# 唯一的失败入口；同帧完成目标与阵亡，以玩家生命为准。
	if hp <= 0:
		result = "lose"
	elif (stage == 0 and gate <= 0) or (stage == 1 and boss.hp <= 0) or (stage == 2 and point >= 2):
		result = "win"
	if result != "":
		arrows.clear()

func grade() -> String:
	var points := 48 + mini(25, kills / 4) + int(15 * hp/max_hp) + int(friends * 0.16)
	points -= (6 if routed else 0) + (6 if camp_lost else 0)
	return "S" if points >= 88 else ("A" if points >= 70 else ("B" if points >= 54 else "C"))

const FIELDS = ["player", "face", "hp", "rage", "kills", "record", "friends", "routed",
	"camp_lost", "gate", "point", "capture", "elapsed", "_camp_clock", "combo", "action",
	"duration", "progress", "speed", "invincible", "evade_cd", "lock", "arrows", "_frame",
	"phase","retreat","towers","_slow","_stop","blast","finish","_chain","hits","_hits_time"]

func snapshot() -> Dictionary:
	var data := {"units": [], "rng": _rng.state}
	for field in FIELDS:
		data[field] = get(field)
	for u in units:
		data.units.append(u.snapshot())
	return data

func restore(data: Dictionary):
	for field in FIELDS:
		set(field, data[field])
	_rng.state = data.rng
	for i in data.units.size():
		if i >= units.size():
			units.append(Unit.new((i-1)%4, Vector3.ZERO, 0))
		units[i].restore(data.units[i])
