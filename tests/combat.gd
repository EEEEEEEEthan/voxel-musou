extends Node

const Battle = preload("res://battle.gd")
const Move = preload("res://moves.gd")
const Camera = preload("res://director.gd")
var failures := 0

func _ready() -> void:
	_chains()
	_defense()
	_crowds()
	_camera()
	print("战斗测试完成，失败：",failures)
	get_tree().quit(1 if failures else 0)

func check(ok: bool, title: String):
	if not ok:
		push_error(title)
		failures += 1

func _chains():
	for hero in Move.LIGHT.size():
		var b := Battle.new(0,hero,1)
		var names := {}
		for n in range(5):
			b.action = "idle"
			b._chain = 0
			for step in n:
				b._control(0.016,Vector3.ZERO,{},{"light":true})
				check(b.action=="light" and b.combo==step+1,"轻击推进")
				b._control(b.duration,Vector3.ZERO,{}, {})
			b._control(0.016,Vector3.ZERO,{},{"heavy":true})
			check(b.action=="heavy" and b.combo==n,"重击分支")
			check(not names.has(b.last_move),"派生招式去重")
			names[b.last_move]=true
			var saved := b.snapshot()
			b._control(0.6*b.duration,Vector3.ZERO,{}, {})
			b.restore(saved)
			check(b.move_set.title==b.last_move and b.progress==saved.progress,"战中派生快照")

func _defense():
	var b := Battle.new(0,1,1)
	var soldier := b.units[0]
	soldier.pos = b.player + Vector3.FORWARD*1.8
	soldier.face = Vector3.BACK
	soldier.wait = 0
	b._windup(soldier,0,b.player)
	var original := soldier.title()
	check(soldier.wind>b.PARRY_WINDOW,"前摇覆盖弹反窗口")
	b._control(0.016,Vector3.RIGHT,{},{"dodge":true})
	check(b.perfects==0 and b.closeup==0,"无威胁时空闪")
	b._release(soldier,0,null)
	check(b.perfects==1 and b.counter_time>0 and b.hp==b.max_hp,"闪过真实伤害")
	b._windup(soldier,0,b.player)
	check(soldier.title()!=original,"步兵交替起手")
	b = Battle.new(0,0,1)
	b._control(0.016,Vector3.ZERO,{"guard":true},{})
	b._incoming(b.units[2],10)
	check(b.parries==1 and b.precision=="parry","精准格挡")
	b._control(0.25,Vector3.ZERO,{},{"heavy":true})
	b._control(0.016,Vector3.ZERO,{}, {})
	check(b.action=="counter","精准后追击")
	for i in 84:
		b.advance(1.0/60.0,Vector3.ZERO,{}, {})
	check(b.closeup<=0 and b.time_scale==1.0,"短慢动作后恢复")

func _crowds():
	var b := Battle.new(1,1,1)
	for n in [99,999]:
		b.kills = n
		var u := b.units[n]
		u.hp = 5
		b._damage(u,9,Vector3.ZERO,true)
		check(b.milestone==n+1 and b.banner_time>0 and u.flash>0,"百人斩、千人斩及命中闪白")
	b.campaign.duel = true
	var other := b.units[3]
	var before := other.hp
	b._damage(other,20,Vector3.ZERO,true)
	check(other.hp==before,"单挑不伤场外兵")
	var pos := other.pos
	b._army(0.16)
	check(other.pos==pos,"单挑冻结外围士兵")
	b.campaign.duel = false
	for ally in range(b.ENEMIES,b.ENEMIES+b.ALLIES):
		b._damage(b.units[ally],999,Vector3.ZERO,false)
	b._camp_clock = 8.5
	b.advance(0.02,Vector3.ZERO,{}, {})
	check(b.friends==0 and b.routed and b.camp_lost and b.result=="","后营与友军不判负")

func _camera():
	var b := Battle.new(0,1,1)
	var camera := Camera.new()
	add_child(camera)
	camera.begin(b,true)
	b.obstacles.append(AABB(b.player+Vector3(-3,-1,1.8),Vector3(6,12,2)))
	camera.follow(b,0.033)
	check(camera.position.z<b.obstacles[0].position.z,"墙边缩臂")
	var short := camera.position.z
	b.obstacles.clear()
	for i in 24:
		camera.follow(b,0.033)
	check(camera.position.z>short,"离墙回弹")
	check(camera.position.y>b.campaign.terrain.height(camera.position),"镜头高于地表")
	camera.free()
