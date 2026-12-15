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
	_forts()
	_escort()
	_intercept()
	_archers()
	_spacing()
	_front_line()
	_riders()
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
		for sequence in ["重重重重重","轻重轻重重","重轻重轻重"]:
			b.action="idle"
			b._chain=0
			for i in sequence.length():
				var cmd:="light" if sequence[i]=="轻" else "heavy"
				b._control(0.016,Vector3.ZERO,{},{cmd:true})
				check(b.chain_inputs==sequence.left(i+1) and b.action==cmd,"轻重交替输入")
				check(b.combo==(i if cmd=="heavy" else i+1),"按连段选招")
				b._control(b.duration,Vector3.ZERO,{}, {})
			check(b._chain==0,"终结重击结束连段")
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
	check((b.squads.size()-1)*b.SQUAD_SIZE+b.escort.size==b.ENEMIES+b.ALLIES,"双方整队部署且不包含主将")
	for group in b.squads:
		if group!=enemy and group!=ally:
			for i in range(group.first,group.first+group.size):
				b.units[i].hp=0
	var center:Vector3=land.at(-43,-184)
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
	var origin:Vector3=start.campaign.terrain.forts[2].flag
	var total:=start.units.size()
	var sent:=int(start.dispatch(origin,1))
	check(sent>0 and start.units.size()-total==sent*start.SQUAD_SIZE,"增援按完整队伍入场")
	var last:=start.squads.back() as Battle.Squad
	var before:=last.center.distance_to(start.player)
	for group in start.squads:
		if group!=last:
			for i in range(group.first,group.first+group.size):
				start.units[i].hp=0
	for i in 250:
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
	var legacy:=b.snapshot()
	legacy.campaign.map_revision=2
	legacy.units=legacy.units.slice(0,1440)
	legacy.units.append(b.boss.snapshot())
	legacy.erase("forts")
	var migrated:=Battle.new(b.stage,b.hero,b.level,b.forge)
	migrated.restore(legacy)
	check(migrated.boss.hp==b.boss.hp and migrated.hp==b.hp and migrated.campaign.objective==b.campaign.objective,"旧编制续战保留主将与战役进度")
	check(migrated.units.size()==b.units.size() and migrated.escort.alive==b.escort.alive,"旧部队按新版地形重新部署")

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
func _forts()->void:
	var b:=Battle.new(0,1,1)
	var land=b.campaign.terrain
	var fort=land.forts[0]
	var count:=b.units.size()
	b._forts(fort.timer)
	var wave:=b.squads.back() as Battle.Squad
	check(b.units.size()==count+b.SQUAD_SIZE and not wave.ally,"砦中整队出敌兵")
	for i in range(wave.first,wave.first+wave.size):
		check(b.units[i].pos.distance_to(fort.flag)<fort.flag.distance_to(fort.gate),"整队从砦内出现")
	for i in 55:
		b._forts(0.1)
		b._sortie(wave,0.1)
	check(b.units[wave.first+wave.size-1].pos.z>fort.gate.z and land.blocked(fort.gate+Vector3.UP),"守军能出砦，玩家仍需破门")
	b.player=fort.gate+Vector3.BACK*2
	b._start_move("heavy",0)
	b._attack()
	check(fort.hp<fort.MAX_HP and fort.hp>0,"普通攻击能逐次伤害砦门")
	b.break_gate(fort.hp,5)
	b._forts(fort.CAPTURE)
	check(not fort.ally,"破门后须入砦夺旗")
	b.player=fort.flag
	b._forts(fort.CAPTURE*0.5)
	var saved:=b.snapshot()
	var resumed:=Battle.new(0,1,1)
	resumed.restore(saved)
	fort=resumed.campaign.terrain.forts[0]
	check(fort.capture>0 and not fort.ally and not resumed.campaign.terrain.blocked(fort.gate+Vector3.UP),"续战恢复门和夺旗进度")
	var friends:=resumed.friends
	var sounds:Array[String]=[]
	resumed.sound.connect(func(event:String):sounds.append(event))
	resumed._forts(fort.CAPTURE)
	check(fort.ally and resumed.celebration>0 and "capture" in sounds,"夺旗播放占领演出")
	check(resumed.friends==friends+b.SQUAD_SIZE and resumed.squads.back().ally,"夺砦首队改为友军")
	resumed._forts(fort.INTERVAL)
	check(resumed.friends==friends+2*b.SQUAD_SIZE and sounds.count("capture")==1,"占领后持续整队出兵，演出只触发一次")
	b.restore(resumed.snapshot())
	check(b.campaign.terrain.forts[0].ally and b.friends==resumed.friends,"占领归属、人数跨存档保留")
func _escort()->void:
	var b:=Battle.new(1,1,1)
	var squad:=b.escort
	var front:=b.units[squad.first]
	var previous:=front.pos
	var player:=b.player
	b.player=b.campaign.terrain.at(13,4)
	b._follow(squad,0.1,true)
	check(front.pos.distance_to(previous)<9.2*0.1 and front.pos.distance_to(b.player)<previous.distance_to(b.player),"亲卫跟随且慢于主角")
	b.player=player
	var donor:=b.squads[b.squads.find(squad)+2]
	var before:=donor.alive
	b._damage(front,front.hp,Vector3.ZERO,false)
	front.fall=0
	var friends:=b.friends
	b._rally()
	check(donor.alive<before and b.units[squad.first]!=front and b.friends==friends,"最近一队抽调真实士兵，不凭空补人")
	var recruit:=b.units[squad.first]
	var distance:=recruit.pos.distance_to(player)
	for i in 45:
		b._follow(squad,0.05,i%6==0)
	check(distance>recruit.pos.distance_to(player),"补员从原队位置赶到主角身边")
func _intercept()->void:
	var b:=Battle.new(0,1,1)
	var land=b.campaign.terrain
	for u in b.units:
		u.hp=0
	b.player=land.at(0,-267)
	var guard_id:=b.escort.first+1
	var guard:=b.units[guard_id]
	var blocker:=b.units[2]
	var other:=b.units[125]
	var rear:=b.units[3]
	for u in [guard,blocker,other,rear]:
		u.hp=b.VITALITY[u.kind]
		u.wait=0
	guard.pos=land.at(0,-251)
	blocker.pos=land.at(0,-252.4)
	other.pos=land.at(1.65,-251)
	rear.pos=land.at(18,-259)
	guard.target=125
	var initial:=blocker.hp
	b._army(1.0/60)
	check(guard.target==2 and guard.wind>0 and blocker.target==guard_id,"亲卫落后主角时与挡路的最近敌兵互相接战")
	check(b.squads[b.escort.opponent].first!=b.squads[0].first,"贴身敌兵来自队伍目标之外")
	var crossed:=false
	for i in 36:
		b._army(1.0/60)
		crossed=crossed or guard.pos.z<blocker.pos.z
	check(not crossed and blocker.hp<initial,"亲卫在敌阵前停下并实际造成伤害")
	b._damage(blocker,blocker.hp,Vector3.ZERO,false)
	for i in 4:
		b._army(1.0/60)
	check(guard.target==125,"击破后转向身旁的其他敌人")
	b._damage(other,other.hp,Vector3.ZERO,false)
	b._damage(rear,rear.hp,Vector3.ZERO,false)
	var distance:=guard.pos.distance_to(b.player)
	for i in 60:
		b._army(1.0/60)
	check(guard.target<0 and guard.pos.distance_to(b.player)<distance,"没有近敌时亲卫继续追赶主角")
	var line:=b.squads.back() as Battle.Squad
	var soldier:=b.units[line.first+1]
	soldier.hp=b.VITALITY[soldier.kind]
	soldier.pos=land.at(0,-251)
	soldier.wait=0
	blocker.hp=initial
	blocker.pos=land.at(0,-252.4)
	blocker.wait=0
	b._orders()
	line.marching=true
	line.opponent=-1
	b._contacts(b.CONTACT_STEP)
	b._advance_squad(line,b.CONTACT_STEP,false)
	check(soldier.target==2 and soldier.wind>0,"行军中的普通友军也优先攻击脚边的敌人")
func _archer_melee()->void:
	var b:=Battle.new(0,1,1)
	var squad:=b.squads[b.ENEMIES/b.SQUAD_SIZE-4]
	var archer:=b.units[squad.first]
	var ally:=b.units[b.escort.first]
	var land=b.campaign.terrain
	squad.nearby=true
	archer.pos=land.at(0,-252)
	b.player=land.at(0,-253.65)
	b._contacts(0.033)
	check(archer.melee and archer.range_of_attack()<4,"近身弓手拔刀")
	b._advance_unit(squad.first,archer,0.3)
	check(archer.wind>0,"拔刀后向玩家出招")
	b._advance_unit(squad.first,archer,1.2)
	check(b.arrows.is_empty(),"近战不发箭")
	b.player=land.at(0,-260)
	archer.recovery=0
	b._contacts(0.033)
	check(not archer.melee,"脱离近战后换回弓")
	ally.pos=archer.pos+Vector3.RIGHT*2.8
	b._contacts(0.033)
	check(archer.melee and archer.local_foe==b.escort.first,"友军靠近也会迫使弓手拔刀")
	ally.pos=archer.pos+Vector3.RIGHT*3.9
	b._contacts(0.033)
	check(archer.melee,"临界距离保留近战")
func _archers()->void:
	_archer_melee()
	var b:=Battle.new(0,1,1)
	var squad:=b.squads[b.ENEMIES/b.SQUAD_SIZE-4]
	b.player=b.campaign.terrain.at(0,-15)
	b._archery(squad,squad.reload)
	check(b.volleys.size()>0 and b.volleys[0][0].size()==squad.alive,"弓兵全队齐射")
	var camera:=Camera.new()
	add_child(camera)
	camera.begin(b,true)
	camera.follow(b,0.1)
	var shift:=camera._warning_bias
	check(shift.x>0 and shift.y>0 and camera.yaw==0,"齐射时镜头向右上方弓阵偏移，保留操作方向")
	var hp:=b.hp
	b._rain(b.VOLLEY_TIME*0.5)
	check(b.hp==hp,"落箭前留出闪避时间")
	var resumed:=Battle.new(0,1,1)
	resumed.restore(b.snapshot())
	resumed._rain(b.VOLLEY_TIME)
	check(resumed.hp<hp,"飞行中的齐射可重载并结算")
	b.player+=Vector3.BACK*b.VOLLEY_RADIUS*2
	b._rain(b.VOLLEY_TIME)
	check(b.hp==hp,"离开齐射预警圈可躲避")
	camera.follow(b,0.1)
	check(camera._warning_bias.length()<shift.length(),"落箭后镜头回正")
	camera.free()
func _spacing()->void:
	var b:=Battle.new(0,1,1)
	for squad in b.squads:
		var leader:=b.units[squad.first]
		check(leader.elite and leader.hp>b.VITALITY[leader.kind],"每队设强化队长")
		for i in range(squad.first+1,squad.first+squad.size):
			check(not b.units[i].elite,"每队只有一名队长")
	var a:=b.units[1]
	var c:=b.units[2]
	a.pos=b.player+Vector3.FORWARD*2
	c.pos=a.pos
	b._orders()
	b._contacts(0.1)
	check(c.pos.distance_to(a.pos)>0,"重叠单位必须分开")
	_melee_area(b)

func _melee_area(b:Battle)->void:
	for unit in b.units:
		unit.hp=0
	b.player=b.campaign.terrain.at(0,9)
	b.face=Vector3.FORWARD
	# 24 人都在最窄的突刺扇面内，另放一个圈外敌人和一个贴身友军。
	const COUNT:=24
	for i in COUNT:
		var at:=b.player+b.face*(1.9+0.4*(i%4))+Vector3.RIGHT*(floori(i/4.0)-2.5)*0.45
		b.units[i]=Battle.Unit.new(0,at,0)
	var near_pos:=b.units[0].pos
	var far_pos:=b.player+b.face*9
	b.units[COUNT]=Battle.Unit.new(0,far_pos,0)
	var ally:=Battle.Unit.new(4,b.player,0)
	ally.face=b.face
	b.units[COUNT+1]=ally
	for hero in Move.HERO_WEAPONS:
		b.hero=hero
		for mode in ["light","heavy"]:
			for step in (range(1,5) if mode=="light" else range(5)):
				b._start_move(mode,step)
				for beat in b.move_set.beats:
					# 每段交换一名圈内敌人与圈外敌人的位置。
					var outside:=COUNT if beat%2==0 else 0
					b.units[outside].pos=far_pos
					b.units[COUNT-outside].pos=near_pos
					for i in COUNT+1:
						b.units[i].hp=1000
					var prior:=b.hits
					b._attack()
					b._next_beat+=1
					check(b.hits-prior==COUNT,b.move_set.title+" 每段命中全部范围内敌人")
					for i in COUNT+1:
						check((b.units[i].hp<1000)==(i!=outside),b.move_set.title+" 不漏判也不越界")
			b.units[0].pos=near_pos
			b.units[COUNT].pos=far_pos
			var rear:=Battle.Unit.new(0,b.player-b.face*2.5,0)
			b.units[COUNT+2]=rear
			b._start_move(mode,1 if mode=="light" else 0)
			b._attack()
			check(rear.hp==Battle.VITALITY[0],"正面招式不能打到近身圆外的背后敌人")
			rear.hp=0
			# 同兵器友将也应逐个命中。
			ally.technique=b.move_set
			ally.beat=0
			for i in COUNT:
				b.units[i].hp=1000
			b._weapon_beat(ally)
			for i in COUNT:
				check(b.units[i].hp<1000,"同兵器武将的范围伤害不截断")
	check(ally.hp==Battle.VITALITY[4],"范围攻击不误伤友军")

func _riders()->void:
	var b:=Battle.new(0,1,1)
	var riders:=b.squads[b.ENEMIES/b.SQUAD_SIZE-7]
	var leader:=b.units[riders.first]
	var left:=b.units[riders.first+1]
	var right:=b.units[riders.first+4]
	check(riders.riders and leader.pos.z>left.pos.z and left.pos.z>right.pos.z and absf(left.pos.x)<absf(right.pos.x),"骑队按锥形展开")
	b.player=b.campaign.terrain.at(0,-2)
	var health:=b.hp
	b._charge(riders,b.FORM_TIME*0.5)
	check(b.incoming_riders==riders and b.hp==health,"骑兵先警示再冲击")
	var old:=b.player
	var saved:=b.snapshot()
	for i in 90:
		b._charge(riders,1.0/60)
		if b.airborne>0:
			break
	check(b.hp<health and b.airborne>0,"锥阵冲锋能撞飞主角")
	b._control(0.2,Vector3.ZERO,{},{"light":true})
	check(b.air_height>0 and b.player.z>old.z and b.action=="hit","击飞产生高度和位移，不能中途起招")
	b.restore(saved)
	riders=b.incoming_riders
	b.action="guard"
	b.guard_time=0.8
	for i in 90:
		b._charge(riders,1.0/60)
	check(b.hp==health and b.airborne<=0 and riders.collided and b.action=="hit","读档保留冲锋，格挡防止击飞但破防失衡")
	b=Battle.new(0,1,1)
	b.player=b.campaign.terrain.at(0,1)
	old=b.player
	var peak:=0.0
	for i in 120:
		b.advance(1.0/30,Vector3.ZERO,{},{})
		peak=maxf(peak,b.air_height)
	check(peak>0 and b.player.z>old.z and b.airborne<=0,"汜水关正面迎击第一队骑兵，确实被撞飞并落地")

func _front_line()->void:
	var b:=Battle.new(0,0,1)
	var row:Array[int]=[]
	for group in b.squads:
		group.alive=0
	for team in 2:
		var group:=b.escort if team else b.squads[1]
		group.alive=8
		group.nearby=true
		for j in group.size:
			var i:=group.first+j
			var u:=b.units[i]
			if j>=8:
				u.hp=0
				continue
			row.append(i)
			u.kind=4 if team else 0
			u.wait=10
			u.pos=b.campaign.terrain.at((j-3.5)*1.47,0.71 if team else -0.71)
	var drift:=0.0
	var swaps:=0
	var steps:=0
	for tick in 120:
		var positions:=PackedVector3Array()
		for i in row:
			positions.append(b.units[i].pos)
		if tick%2==0:
			b._contacts(1.0/30)
		for j in row.size():
			var u:=b.units[row[j]]
			var old:=u.target
			b._advance_unit(row[j],u,1.0/60)
			if tick>=60:
				drift+=u.pos.distance_to(positions[j])
				steps+=int(u.moving)
				if old!=u.target:
					swaps+=1
	print("两排接战稳定后每兵每秒位移 ",drift/row.size(),"，换目标 ",swaps,"，追击帧 ",steps)
	check(drift/row.size()<0.03 and swaps==0 and steps==0,"接敌待招期间不来回挤动")
	for i in row:
		b.units[i].wait=0
		b._advance_unit(i,b.units[i],1.0/60)
		check(b.units[i].wind>0,"停止挤动后仍能出招")
