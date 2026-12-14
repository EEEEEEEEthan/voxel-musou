extends Node
func _ready()->void:
	var field=load("res://world.gd").new()
	add_child(field)
	for stage in 4:
		var b=load("res://battle.gd").new(stage,1,1)
		var c=load("res://campaign.gd").new()
		c.setup(b)
		field.build(stage,true)
		if "campaign" in b:
			b.campaign=c
			field.tick(0,0,b)
		_check_land(b,c)
		_check_route(b,c,field)
		_check_forts(b,c)
		if stage<2:
			_check_hazards(stage,field)
	field.free()
	await get_tree().process_frame
	get_tree().current_scene.quit_game()
func _check_land(b,c)->void:
	var land=c.terrain
	var highest:float=b.player.y
	var lowest:float=b.player.y
	for u in b.units:
		assert(is_equal_approx(u.pos.y,land.height(u.pos)),"部署时单位应贴合脚下地形")
		for fort in land.forts:
			assert(absf(u.pos.x-fort.flag.x)>11 or absf(u.pos.z-fort.flag.z)>10,"开战时野战编队不能卡在"+fort.title)
		highest=maxf(highest,u.pos.y)
		lowest=minf(lowest,u.pos.y)
	assert(highest>lowest,"阵地应存在高差")
	var road:Vector3=land.at(land.road_x(-18),-18)
	var field:Vector3=land.at(32,-18)
	assert(land.pace(road,Vector3.ZERO)>land.pace(field,Vector3.ZERO),"官道必须比野地快")
	var hills:=0
	for z in range(-50,-10):
		var start:Vector3=land.at(-12,z)
		var rise:float=land.height(start+Vector3.FORWARD)-land.height(start+Vector3.BACK)
		if absf(rise)>0.1:
			var uphill:=Vector3.FORWARD*signf(rise)
			assert(land.pace(start,uphill)<land.pace(start,-uphill),"下坡应快于上坡")
			hills+=1
	assert(hills>0)
	for gate:AABB in land.doors:
		var p:=gate.get_center()
		assert(land.blocked(p) and land.constrain(p,0.45).z!=p.z,"关闭的关门必须阻挡移动和飞行物")
	if b.stage==3:
		assert(land.pace(land.at(0,-6),Vector3.FORWARD)>land.pace(land.at(10,-6),Vector3.FORWARD),"过桥快于涉水")
	if b.stage==0:
		var spawn:Vector3=b.player
		var vitality:float=b.hp
		b.player=land.at(-18,-4)
		c.tick(b,2)
		assert(c.volley<=0,"侧翼不能引来主路齐射")
		b.player=land.at(0,-4)
		c.tick(b,2)
		assert(c.volley>0,"烽台应能压制官道")
		c.tick(b,c.volley)
		assert(b.hp<vitality,"不躲开齐射会受伤")
		b.player=spawn
func _check_route(b,c,field)->void:
	var step:float=0.1
	var prev:=-1
	var seen:=[]
	var stuck:=0
	var marched:=0.0
	var returning:=0
	var was_duel:=false
	var attacks:=0
	while not c.won:
		if b.point!=prev:
			if "campaign" in b:
				field.tick(marched,step,b)
			prev=b.point
			if c.boss_active:
				seen.append(c.boss_name)
			if b.stage==3 and prev%2:
				returning+=1
			var state:Dictionary=c.snapshot()
			var goal:Vector3=c.goal(b)
			c.restore(b,state)
			assert(c.goal(b)==goal and c.snapshot()==state,"重载不能改变战役状态")
			if c.duel:
				was_duel=true
				assert(b.arrows.is_empty() and c.damage_scale(b,false)==0,"单挑不容许外围兵介入")
				for i in 28:
					c.tick(b,step)
				assert(c.warning>0,"单挑必须给出蓄力预警")
				var armor:float=c.damage_scale(b,true)
				for i in 17:
					c.tick(b,step)
				assert(c.damage_scale(b,true)>armor,"突进落空后必须露出破绽")
		var old:Vector3=b.player
		var delta:Vector3=(c.goal(b)-old).slide(Vector3.UP)
		var velocity:Vector3=delta.normalized()*step*8*c.terrain.pace(old,delta.normalized())
		b.player=c.terrain.constrain(old+velocity.limit_length(delta.length()),0.52)
		marched+=b.player.distance_to(old)
		b.action="heavy"
		if b.stage==0 and b.point==2 and c.ram_hits==0:
			b.action="light"
			assert(not c.strike(b,80,5),"轻攻不能开门")
			b.action="heavy"
		if c.boss_active and b.player.distance_to(b.boss.pos)<4.0:
			b.boss.hp=maxf(0,b.boss.hp-150*c.damage_scale(b,true))
		if c.strike(b,150,5.0):
			attacks+=1
		c.tick(b,step)
		stuck=stuck+1 if b.player.is_equal_approx(old) and b.point==prev else 0
		if stuck>100 or marched>c.terrain.WIDTH*(c.RAIDS.size()*2 if b.stage==3 else 5):
			assert(false,"目标路线阻塞：%s，位置 %s，目标 %s"%[c.objective,b.player,c.goal(b)])
			return
	assert(c.terrain.opened==c.terrain.doors.size(),"结束时所有关门均应可通行")
	for gate:AABB in c.terrain.doors:
		assert(not c.terrain.blocked(gate.get_center()),"开门后不得残留碰撞")
	match b.stage:
		0:assert(b.gate<=0 and attacks==c.ram_hits and seen==["胡轸","李肃","华雄"])
		1:assert(was_duel and attacks>0)
		2:assert(seen==c.COLUMN)
		3:assert(returning==c.RAIDS.size() and attacks>0 and not seen.is_empty())
	print("战役 ",b.stage," 通行 ",roundi(marched)," 米，交战主将 ",seen,"，回桥 ",returning)
func _check_hazards(stage:int,field)->void:
	var b=load("res://battle.gd").new(stage,1,1)
	var c=b.campaign
	if stage==0:
		b.player=c.terrain.at(0,-10)
		for i in c.LOOKOUT:
			assert(b.units[i].kind==2 and b.units[i].pos.y>b.player.y)
		c.tick(b,2)
		var strength:int=c.salvo_from.size()
		assert(strength==c.LOOKOUT.size())
		field.tick(1,0,b)
		var ally=b.units[b.ENEMIES]
		ally.pos=b.player
		var health:float=ally.hp
		c.tick(b,c.volley)
		assert(ally.hp<health)
		b.units[c.LOOKOUT.front()].hp=0
		c.tick(b,3)
		assert(c.salvo_from.size()<strength and c.volley>0)
		b.player=c.destination(b)
		for i in 35:
			c.tick(b,0.2)
		assert(b.point>0 and c.volley<=0)
	else:
		b.player=c.rock_position(c.ROCK_DELAY+c.ROCK_TRAVEL*0.5)
		var health:float=b.hp
		c.tick(b,0.1)
		c.tick(b,c.ROCK_DELAY*0.5)
		field.tick(1,0,b)
		assert(c.rock_time>=0 and b.hp==health)
		var state:Dictionary=c.snapshot()
		b.player=c.terrain.at(0,-8)
		c.tick(b,c.ROCK_TRAVEL)
		assert(b.hp==health)
		c.restore(b,state)
		b.player=c.rock_position(c.ROCK_DELAY+c.ROCK_TRAVEL*0.5)
		var foe=b.units[1]
		foe.pos=b.player
		foe.hp=100
		var previous:float=foe.hp
		for i in 30:
			c.tick(b,0.1)
		assert(b.hp<health and c.rock_hit)
		assert(b.airborne>0 and b.flight.z>0 and foe.launch>0,"落石应沿坡击飞玩家与士兵")
		assert(foe.hp<previous and foe.hp>0 and 1 in c.rock_victims)
		c.tick(b,3.0)
		assert(c.rolling_log)
		b.airborne=0
		b.invincible=0
		b.action="idle"
		c.tick(b,0.1)
		field.tick(1,0,b)
		for i in 30:
			c.tick(b,0.1)
		assert(b.airborne>0 and c.rock_hit,"滚木同样击飞玩家")
		b.player=c.wing(true)
		b.action="heavy"
		c.strike(b,c.WING_POWER*2,5)
		c.tick(b,0.1)
		assert(c.drum>=c.WING_POWER and c.rock_time<0)
func _check_forts(b,c)->void:
	var land=c.terrain
	var spawn:Vector3=land.at(0,9)
	for i in land.forts.size():
		var fort=land.forts[i]
		var approach:Vector3=fort.gate+Vector3.BACK*2
		var closed=land.waypoint(approach,fort.flag,true,true)
		assert(closed.distance_to(approach)<1 and land.blocked(fort.gate+Vector3.UP),"破门前不可绕入"+fort.title)
		var cursor:=spawn
		for j in land.WIDTH:
			var next:Vector3=land.waypoint(cursor,approach,true,true)
			if next.distance_to(cursor)<0.1:
				break
			cursor=next
			if cursor.distance_to(approach)<1:
				break
		assert(cursor.distance_to(approach)<1,"通往砦门的路线阻塞"+fort.title)
		b.player=approach
		b.face=Vector3.FORWARD
		assert(b.break_gate(fort.MAX_HP,5) and land.clear_line(b.player,fort.flag),"砦门破坏后应放行"+fort.title)
		assert(not land.blocked(fort.gate+Vector3.UP),"砦门残留碰撞"+fort.title)
