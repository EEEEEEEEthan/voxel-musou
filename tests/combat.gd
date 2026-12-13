extends Node

const Battle = preload("res://battle.gd")
const Move = preload("res://moves.gd")
const Camera = preload("res://director.gd")
var failures := 0

func _ready() -> void:
	_chains()
	_defense()
	_crowds()
	_squads()
	_flanks()
	_fire_post()
	_checkpoint()
	_camera()
	_epilogue()
	print("战斗测试完成，失败：",failures)
	await get_tree().process_frame
	get_tree().current_scene.quit_game(1 if failures else 0)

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
	var soldier := b.units[1]
	soldier.pos = b.player + Vector3.FORWARD*1.8
	soldier.face = Vector3.BACK
	soldier.wait = 0
	b._windup(soldier,1,b.player)
	var original := soldier.title()
	check(soldier.wind>b.PARRY_WINDOW,"前摇覆盖弹反窗口")
	b._control(0.016,Vector3.RIGHT,{},{"dodge":true})
	check(b.perfects==0 and b.closeup==0,"无威胁时空闪")
	b._release(soldier,1,null)
	check(b.perfects==1 and b.counter_time>0 and b.hp==b.max_hp,"闪过真实伤害")
	b._windup(soldier,1,b.player)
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
	b.campaign.won=true
	b.hp=0
	b.advance(0.02,Vector3.ZERO,{}, {})
	check(b.result=="lose","同帧达成主目标时阵亡优先")

func _squads()->void:
	var b:=Battle.new(0,1,1)
	var land=b.campaign.terrain
	var enemy:=b.squads.front() as Battle.Squad
	var ally:=b.squads.back() as Battle.Squad
	check(b.squads.size()*b.SQUAD_SIZE==b.ENEMIES+b.ALLIES,"双方整队部署且不包含主将")
	for group in b.squads:
		if group!=enemy and group!=ally:
			for i in range(group.first,group.first+b.SQUAD_SIZE):
				b.units[i].hp=0
	var center:Vector3=land.at(-16,-88)
	b._place(enemy,center,Vector3.BACK)
	b._place(ally,center+Vector3.BACK*4,Vector3.FORWARD)
	var camera:=Camera3D.new()
	add_child(camera)
	camera.position=b.player+Vector3.UP*5
	camera.look_at(center)
	b.view_planes=camera.get_frustum()
	b._orders()
	check(not enemy.remote and not ally.remote,"远处可见的战斗保留单兵")
	camera.rotate_y(PI)
	b.view_planes=camera.get_frustum()
	b._orders()
	check(enemy.remote and ally.remote,"双方远离玩家且离屏时按队结算")
	var hp:=b.units[ally.first].hp
	var kills:=b.kills
	for i in 26:
		b._army(1.0/60)
	check(b.units[ally.first].hp<hp and b.kills==kills,"离屏接战损耗真实兵力且不算玩家斩数")
	b.player=center
	b._orders()
	check(not enemy.remote and not ally.remote,"玩家接近时恢复单兵")
	camera.free()
	var start:=Battle.new(0,0,1)
	var origin:Vector3=start.campaign.terrain.at(-16,-88)
	var total:=start.units.size()
	var sent:=start.reinforce_squads(origin,1,3)
	check(sent>0 and start.units.size()-total==sent*start.SQUAD_SIZE,"增援按完整队伍入场")
	var last:=start.squads.back() as Battle.Squad
	var before:=last.center.distance_to(start.player)
	for group in start.squads:
		if group!=last:
			for i in range(group.first,group.first+start.SQUAD_SIZE):
				start.units[i].hp=0
	for i in 110:
		start._army(0.32)
	check(last.center.distance_to(start.player)<before*0.5,"长距离编队能绕过山脊抵达前线")
	var state:=start.snapshot()
	var resumed:=Battle.new(0,0,1)
	resumed.restore(state)
	check(resumed.snapshot().squads==state.squads and resumed.units.size()==start.units.size(),"存档保留整队增援和离屏战损")
func _flanks():
	for east in [true,false]:
		var b:=Battle.new(1,1,1)
		var c:=b.campaign
		b.player=c.terrain.at(0,-42)
		c.tick(b,0.1)
		check(not c.duel and not c.boss_active,"未破阵不能直奔吕布")
		for i in 120:
			b.units[i].hp=0
		b.player=c.wing(east)
		b.action="heavy"
		check(c.strike(b,600,5.0) and c.boss_name=="臧霸","首路击破触发对翼反扑")
		c.tick(b,1.3)
		check((c.volley>0)==east,"东路仍有西营齐射")
		check((b.units[0].hp>0 and b.units[0].kind==3)==(not east),"西路仍有东岭援骑")
		var save:=b.snapshot()
		var restored:=Battle.new(1,1,1)
		restored.restore(save)
		check(restored.campaign.snapshot()==c.snapshot() and restored.units[0].kind==b.units[0].kind,"翼侧与增援兵种存档")
		b.player=c.wing(not east)
		check(c.strike(b,600,5.0) and c.volley==0 and c.drum>=c.WING_POWER and c.beacon>=c.WING_POWER,"可绕路同时断两翼")
		b._begin("guard",1)
		var before:=b.boss.hp
		b._incoming(null,20)
		check(b.parries==1 and b.boss.hp==before,"弹开齐射不隔空伤将")

func _fire_post():
	for first in [true,false]:
		var b:=Battle.new(2,2,1)
		var c:=b.campaign
		b.point=2
		c._opened=1
		c._rival(b)
		if not first:
			b.boss.hp=0
			c.tick(b,0.01)
			check(c.stockade and c.terrain.opened<2 and not c.won,"守将先倒，仍需解除侧翼火力")
		b.player=c.fire_post(2)
		c.strike(b,500,5)
		check(c.fire_broken and c.volley==0,"摧毁火台停止齐射")
		if first:
			c.tick(b,2)
			check(c.boss_active and c.volley==0,"先断箭，不能跳过守将")
			b.boss.hp=0
		c.tick(b,0.01)
		check(c.terrain.opened==2 and b.point==3 and c.boss_name=="卞喜","双目标均完成才放行")

func _checkpoint():
	var b:=Battle.new(2,3,2,1)
	var profile:={"xp":[0,0,0,120],"builds":[{},{},{},{"style":2,"ranks":[0,0,2,0,0,2]}]}
	b.Build.apply(b,profile)
	b.hp-=5
	var resumed:=Battle.new(2,3,2,0)
	resumed.restore(b.snapshot())
	check(resumed.hp==b.hp and resumed.max_hp==b.max_hp and resumed.forge==1,"切换锻造不会篡改战斗中的配装")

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

func _epilogue():
	var b:=Battle.new(1,1,1)
	var land=b.campaign.terrain
	var camera:=Camera.new()
	var army:=preload("res://legion.gd").new()
	add_child(camera)
	add_child(army)
	army.build(b)
	# 西路实战重放触发终结的位置，跨过雪谷的陡坡和谷底交界。
	b.player=land.at(-8.902,-36.427)
	b.boss.pos=land.at(-7.425,-34.436)
	b.face=(b.boss.pos-b.player).slide(Vector3.UP).normalized()
	b.boss.face=-b.face
	b.boss.hp=0
	b.boss.fall=0.55
	camera.begin(b,true)
	camera.follow(b,1.0/30)
	b._start_move("counter",0)
	b.progress=0.4
	b.result="win"
	camera.end_shot(b)
	var max_turn:=0.0
	var min_clearance:=INF
	for frame in range(1,91):
		var t:=frame/30.0
		var before:=camera.basis.z
		camera.epilogue(b,1.0/30,t)
		max_turn=maxf(max_turn,rad_to_deg(camera.basis.z.angle_to(before)))
		if t>0.5:
			for index in range(1,20):
				var p:Vector3=(b.player+Vector3.UP*0.2).lerp(camera.position,index/20.0)
				min_clearance=minf(min_clearance,p.y-land.height(p))
		if frame in [1,6,12,14,15,26,32,39,70]:
			army.draw_army(t,1.0/30,camera,false,t)
			if frame==70 and DisplayServer.get_name()!="headless":
				var shade:PackedVector3Array=army.streak.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				check(not shade.is_empty(),"结算保留足下接触投影")
				for vertex in shade:
					check(absf(vertex.y-land.height(vertex)-0.012)<0.001,"结算投影沿地形铺开")
			for boot:MeshInstance3D in army.hero._boots:
				var sole:=INF
				for v:Vector3 in boot.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
					var p:=boot.global_transform*v
					sole=minf(sole,p.y-land.height(p))
				check(sole>=0 and (t<0.5 or sole<0.04),"收招不穿地，左右脚分别贴坡")
				if t>=0.5:
					for index in range(1,40):
						var ray:=boot.global_position.lerp(camera.position,index/40.0)
						min_clearance=minf(min_clearance,ray.y-land.height(ray))
			check(army.enemy.visible,"结算期间倒地敌将不下沉消失")
			var low:=INF
			var back:=INF
			for part:MeshInstance3D in army.enemy.find_children("*","MeshInstance3D",true,false):
				if not part.is_visible_in_tree() or not part.mesh or part.mesh.get_surface_count()==0:
					continue
				var transform:=part.global_transform
				var points:PackedVector3Array=part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				for v in points:
					var world:=transform*v
					var above:float=world.y-land.height(world)
					low=minf(low,above)
					if part==army.enemy._body:
						back=minf(back,above)
			check(low>=0 and low<0.05,"倒地姿态贴坡，最低间隙 %.3f 米"%low)
			if t>=0.86:
				check(back<0.35,"披风贴地后冠羽不可撑起肩背")
	check(max_turn<10 and min_clearance>0.1,"雪坡胜利环绕保持连续和脚部视线")
	print("雪坡环绕最大转角 %.2f 度，脚部视线最小余量 %.2f 米"%[max_turn,min_clearance])
	army.free()
	camera.free()
