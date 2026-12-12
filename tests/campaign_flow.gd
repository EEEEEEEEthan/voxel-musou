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
	field.free()
	await get_tree().process_frame
	get_tree().current_scene.quit_game()
func _check_land(b,c)->void:
	var land=c.terrain
	var highest:float=b.player.y
	var lowest:float=b.player.y
	for u in b.units:
		assert(is_equal_approx(u.pos.y,land.height(u.pos)),"部署时单位应贴合脚下地形")
		highest=maxf(highest,u.pos.y)
		lowest=minf(lowest,u.pos.y)
	assert(highest>lowest,"阵地应存在高差")
	var road:Vector3=land.at(land.road_x(-72),-72)
	var field:Vector3=land.at(120,-72)
	assert(land.pace(road,Vector3.ZERO)>land.pace(field,Vector3.ZERO),"官道必须比野地快")
	assert(land.HALF>=130 and land.Z_MIN<=-300 and land.SCALE>=3.9,"战役地图须约四倍线性放大")
	var hills:=0
	for z in range(-190,-40):
		var start:Vector3=land.at(-48,z)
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
		assert(land.pace(land.at(0,land.FORD_Z),Vector3.FORWARD)>land.pace(land.at(40,land.FORD_Z),Vector3.FORWARD),"过桥快于涉水")
	assert(c.posts.size()>=7,"每关应加密中途阵地")
	var origin:Vector3=c.posts[0].pos
	var span:=0.0
	for post in c.posts:
		span=maxf(span,origin.distance_to(post.pos))
	var march:float=span/(9.2*1.18*1.12)
	assert(march>=20.0 and march<=45.0,"据点纵深乘骑行军应约 20–40 秒")
	if b.stage==0:
		var spawn:Vector3=b.player
		var vitality:float=b.hp
		b.player=land.at(-72,-16)
		c.tick(b,2)
		assert(c.volley<=0,"侧翼不能引来主路齐射")
		b.player=land.at(0,-16)
		c.tick(b,2)
		assert(c.volley>0,"烽台应能压制官道")
		c.tick(b,c.volley)
		assert(b.hp<vitality,"不躲开齐射会受伤")
		b.player=spawn
		_check_posts(b,c)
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
		if stuck>220 or marched>16000:
			assert(false,"目标路线阻塞：%s，位置 %s，目标 %s"%[c.objective,b.player,c.goal(b)])
			return
	assert(c.terrain.opened==c.terrain.doors.size(),"结束时所有关门均应可通行")
	for gate:AABB in c.terrain.doors:
		assert(not c.terrain.blocked(gate.get_center()),"开门后不得残留碰撞")
	match b.stage:
		0:assert(b.gate<=0 and attacks==c.ram_hits and not seen.is_empty())
		1:assert(was_duel and attacks>0)
		2:assert(seen==c.COLUMN)
		3:assert(returning==c.RAIDS.size() and attacks>0 and not seen.is_empty())
	print("战役 ",b.stage," 通行 ",roundi(marched)," 米，交战主将 ",seen,"，回桥 ",returning)
func _check_posts(b,c)->void:
	var enemy=null
	for post in c.posts:
		if post.side<0:
			enemy=post
			break
	assert(enemy!=null,"应有敌军阵地")
	var before:int=enemy.troops
	enemy.spawn=0
	c._tick_posts(b,0.05)
	assert(enemy.troops>=before,"敌军阵地应定期刷兵")
	enemy.supply=0
	c.packs.clear()
	c._tick_posts(b,0.05)
	assert(c.packs.is_empty(),"敌阵不刷补给")
	var ally=c.posts[0]
	assert(ally.side>0)
	ally.supply=0
	c._tick_posts(b,0.05)
	assert(not c.packs.is_empty(),"友方阵地应刷血包")
	var pack:Dictionary=c.packs[0]
	var hurt:float=maxi(40.0,b.hp-90)
	b.hp=hurt
	var rage:float=b.rage
	b.player=pack.pos
	c._tick_posts(b,0.05)
	assert(b.hp>hurt or b.rage>rage,"拾取补给应回血或回无双")
	var side:int=enemy.side
	b.player=enemy.pos
	for u in b.units:
		if u.kind!=4 and u.hp>0 and u.pos.distance_squared_to(enemy.pos)<64:
			u.hp=0
	for i in 80:
		c._tick_posts(b,0.2)
		if enemy.side!=side:
			break
	assert(enemy.side>0 and enemy.capture==0,"玩家可占领敌阵")
	assert(b.result!="lose","据点易主不得判负")
	var held:int=enemy.side
	enemy.capture=0.92
	for u in b.units:
		if u.kind==4:
			u.hp=0
	var planted:=0
	for u in b.units:
		if u.kind>=4 or planted>=18:
			continue
		u.hp=50
		u.fall=0
		u.pos=c.terrain.constrain(enemy.pos+Vector3((planted%6-2.5)*1.1,0,floorf(planted/6.0)*1.1),0.4)
		planted+=1
	b.player=c.terrain.at(0,22)
	assert(c._count_near(b,enemy.pos,false,7.5)>=10,"夺回前敌军应压住阵地")
	for i in 40:
		c._tick_posts(b,0.25)
		if enemy.side!=held:
			break
	assert(enemy.side<0,"敌军可夺回阵地")
	assert(b.result=="","丢失阵地绝不判负")
