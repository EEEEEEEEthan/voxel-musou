extends Node
const Battle=preload("res://battle.gd")
var failures:=0

func check(ok:bool,label:String)->void:
	if not ok:
		failures+=1
		push_error(label)

func _ready()->void:
	var b:=Battle.new(0,0,1,1)
	for u in b.units:
		u.hp=0
	var sounds:Array[String]=[]
	b.sound.connect(func(event:String):sounds.append(event))
	b._start_move("light",1)
	for i in 30:
		b._control(1.0/60,Vector3.ZERO,{}, {})
	check(sounds.count("swish")==1 and not sounds.has("hit"),"轻击挥空破风")
	b.player=b.campaign.terrain.at(0,9)
	b.face=Vector3.FORWARD
	for hero in 4:
		b.hero=hero
		for k in 4:
			var u:=Battle.Unit.new(k,b.player+b.face*2,0)
			b.units[1]=u
			b._start_move("musou",0)
			for beat in b.move_set.beats:
				b._next_beat=beat
				b._attack()
			check(u.hp>0 and u.recoil.length()>8,"完整无双留下残血并强于普攻击退")
			b._start_move("light",1)
			b._attack()
			check(u.hp==0,"一次轻击完成补刀")
	for cmd in ["light","heavy"]:
		var u:=Battle.Unit.new(0,b.player+b.face*2,0)
		b.units[1]=u
		b.run_time=1
		b._start_move(cmd,0)
		for beat in b.move_set.beats:
			b._next_beat=beat
			b._attack()
		var origin:=u.pos
		var peak:=0.0
		for i in 20:
			peak=maxf(peak,u.launch_height())
			b._advance_unit(1,u,1.0/60)
		print(cmd," 高度 ",peak," 击退距离 ",origin.distance_to(u.pos))
		check(origin.distance_to(u.pos)>5,"强击退实际位移")
		check(peak>1.8 and u.launch_height()<peak and u.stun>0,"腾空后开始下落")
		for i in 14:
			b._advance_unit(1,u,1.0/60)
		check(u.launch_height()==0 and u.stun==0,"落地恢复行动")
	var shield:=Battle.Unit.new(1,b.player+b.face*2,0)
	shield.face=-b.face
	shield.braced=true
	b.units[1]=shield
	var full:=shield.hp
	b._start_move("musou",0)
	for beat in b.move_set.beats:
		b._next_beat=beat
		b._attack()
	check(shield.hp>full*0.9 and shield.launch==0 and shield.recoil.is_zero_approx(),"正面盾墙抵挡无双各段")
	_bursts()
	_guards(b)
	_techniques(b)
	print("破风、击退和亲卫测试，失败 ",failures)
	await get_tree().process_frame
	get_tree().current_scene.quit_game(1 if failures else 0)

func _guards(b:Battle)->void:
	var guard:=b.units[b.escort.first+1]
	guard.hp=60
	guard.wait=0
	guard.pos=b.player+Vector3.BACK*5
	var foe:=Battle.Unit.new(0,b.player+Vector3.FORWARD*8,10)
	b.units[1]=foe
	var nearby:=Battle.Unit.new(0,guard.pos+Vector3.BACK*1.8,10)
	b.units[2]=nearby
	foe.pos=b.player+Vector3.FORWARD*1.5
	b._orders()
	b._contacts(0.016)
	b._follow(b.escort,0.016,true)
	check(guard.target==2 and guard.intercept==-2,"优先迎击身边敌兵，不占护主名额")
	nearby.pos=guard.pos+Vector3.BACK*2.1
	b._contacts(0.016)
	b._follow(b.escort,0.016,true)
	check(guard.local_foe==-1 and guard.intercept==1,"两米以外恢复护主优先级")
	nearby.hp=0
	foe.pos=b.player+Vector3.FORWARD*8
	guard.pos=b.player+Vector3.BACK
	b._orders()
	b._contacts(0.016)
	b._follow(b.escort,0.016,true)
	check(guard.intercept==1,"近敌阵亡后转去护主")
	var hp:=foe.hp
	for tick in 180:
		b._follow(b.escort,1.0/60,tick%18==0)
	check(foe.hp<hp,"主动拦截将领八米内的敌兵并造成伤害")
	foe.pos=b.player+Vector3.FORWARD*16
	b._follow(b.escort,0.016,true)
	check(guard.intercept==-2,"目标离开后回防")
	b.detachments.update(b)
	var tested:=false
	for group in b.squads:
		if group.task!="追击":
			continue
		var leader:=b.units[group.first]
		leader.pos=b.player+Vector3.FORWARD*8
		var follower:=b.units[group.first+4]
		follower.pos=leader.pos+Vector3.FORWARD
		b._guard_orders(group,leader.pos,group.first+1)
		check(follower.intercept==b.escort.first+1,"优先拦截离敌将更近的亲卫")
		guard.hp=0
		b._guard_orders(group,leader.pos,group.first+1)
		check(follower.intercept==-1,"敌将亲卫主动拦截玩家")
		tested=true
		break
	check(tested,"场上存在追击队伍")
func _bursts()->void:
	var peaks:Array[float]=[]
	var pushes:Array[float]=[]
	for hero in 4:
		var b:=Battle.new(0,hero,1,1)
		b.player=b.campaign.terrain.at(0,9)
		b.face=Vector3.FORWARD
		for unit in b.units:
			unit.hp=0
		var foe:=Battle.Unit.new(0,b.player+b.face*2,0)
		b.units[1]=foe
		var shield:=Battle.Unit.new(1,b.player+b.face*3,0)
		shield.face=-b.face
		shield.braced=true
		b.units[2]=shield
		var shield_hp:=shield.hp
		b._start_move("musou",0)
		var opening_hp:=foe.hp
		b._control(b.duration*(b.move_set.beat_time(0)-0.01),Vector3.ZERO,{},{})
		check(foe.hp==opening_hp,"蓄势不提前结算伤害")
		var peak:=0.0
		var resumed:=false
		var previous_hp:=foe.hp
		var impacts:=0
		var final_push:=0.0
		while b.action=="musou":
			b._advance_unit(1,foe,1.0/120)
			b._control(1.0/120,Vector3.ZERO,{},{})
			peak=maxf(peak,foe.launch_height())
			if foe.hp<previous_hp:
				impacts+=1
				previous_hp=foe.hp
				final_push=foe.recoil.length()
			if foe.launch>0 and not resumed:
				var copy:=Battle.Unit.new(0,Vector3.ZERO,0)
				copy.restore(foe.snapshot())
				check(is_equal_approx(copy.launch_height(),foe.launch_height()) and copy.launch_duration==foe.launch_duration,"浮空续战保留时长与高度")
				resumed=true
		check(impacts==b.move_set.beats and foe.hp>0,"实时时序吃满无双各段并保留补刀")
		check(shield.hp>shield_hp*0.9 and shield.launch==0 and shield.recoil.is_zero_approx(),"各武将无双都保留正面盾墙保护")
		if hero==3:
			check(foe.launch==0,"突进结束后受击士兵落地")
		peaks.append(peak)
		pushes.append(final_push)
		var officer:=Battle.Unit.new(0,b.player+b.face*20,0)
		officer.technique=Battle.Move.new(hero,"musou",0)
		b._release(officer,0,null)
		check(is_equal_approx(officer.pose_phase(),officer.technique.beat_time(0)),"同兵器武将首击动作与伤害同步")
		officer.recovery=0
		check(is_equal_approx(officer.pose_phase(),1),"武将收招完成")
		b._start_move("musou",0)
		var beats:=b.move_set.beats
		b._control(b.duration,Vector3.ZERO,{},{})
		check(b._next_beat==beats,"低帧率跨越打点不丢失多段结算")
	check(peaks[3]>peaks[0] and peaks[2]>peaks[1],"突进与震地具备更高浮空")
	check(pushes[2]>pushes[0] and pushes[2]>pushes[3],"震地有最强向外冲击")

func _techniques(b:Battle)->void:
	var origin:Vector3=b.campaign.terrain.at(0,9)
	for unit in b.units:
		unit.hp=0
	var sounds:Array[String]=[]
	b.sound.connect(func(event:String):sounds.append(event))
	for hero in 4:
		b.hero=hero
		b.player=origin
		b.face=Vector3.FORWARD
		b.speed=Vector3.ZERO
		b.action="idle"
		b._control(0.01,Vector3.ZERO,{},{"jump":true})
		b._control(Battle.JUMP_TIME*0.5,Vector3.ZERO,{},{})
		check(is_equal_approx(b.air_height,Battle.JUMP_PEAK) and b.air_height>3,"跳跃高度")
		var foe:=Battle.Unit.new(3,origin+b.face*[3,9,2,8][hero],0)
		var rear:=Battle.Unit.new(3,origin-b.face,0)
		var shield:=Battle.Unit.new(1,foe.pos,0)
		if hero==0:
			shield.pos=origin+b.face*7
		shield.braced=true
		shield.face=-b.face
		b.units[1]=foe
		b.units[2]=rear
		b.units[3]=shield
		var full:=foe.hp
		b._start_move("heavy",0)
		var move:=b.move_set
		b._control(move.duration*0.17,Vector3.ZERO,{},{})
		var height:=b.air_height
		b._control(move.duration*0.20,Vector3.ZERO,{},{})
		match hero:
			0:check(foe.hp<full and foe.launch==0 and b.player.z<origin.z,"双剑向前飘，旋转先伤后飞")
			1:check(b.crescents.size()==1 and foe.hp==full,"第一道剑气尚未飞到远敌")
			2:check(foe.hp==full and height==b.air_height and b.player==origin,"蛇矛停在空中聚气")
			3:check(foe.hp==full and b.player.z<origin.z and b.air_height<height,"银枪俯冲未落地")
		b._control(move.duration*0.17,Vector3.ZERO,{},{})
		if hero==1:
			check(b.crescents.size()==2 and b.crescents[0].pos.y<b.crescents[1].pos.y,"双月斩先后斜向下飞行")
			b.restore(b.snapshot())
			check(b.crescents.size()==2,"续战保留飞行中的两道剑气")
			foe=b.units[1]
			shield=b.units[3]
			rear=b.units[2]
		b._control(move.duration*0.46,Vector3.ZERO,{},{})
		check(foe.hp<full and foe.launch>0 and b.air_height==0,"空中重击结算并落地 %d"%hero)
		check(shield.braced and shield.launch==0 and shield.hp>Battle.VITALITY[1]*0.9,"正面盾墙抵挡空中重击 %d"%hero)
		if hero==1:
			check(is_equal_approx(full-foe.hp,move.power*0.32),"两道剑气各命中一次")
		if hero==2:
			check(rear.launch>0,"蛇矛落地震飞身后目标")
		if hero==3:
			check(rear.hp==full,"向前挑枪不命中后方")
		b._control(0.2,Vector3.ZERO,{},{})
		b.player=origin
		foe.pos=origin+b.face*8
		foe.hp=full
		foe.launch=0
		rear.hp=full
		rear.launch=0
		shield.hp=0
		var side:=Battle.Unit.new(3,origin+Vector3.RIGHT*4+b.face*3,0)
		b.units[4]=side
		sounds.clear()
		b._start_move("musou",0)
		b._control(b.duration*0.5,Vector3.ZERO,{},{})
		if hero==2:
			check("roar" not in sounds,"张飞收势前不提前怒吼")
		if hero==3:
			check(foe.hp<full and b.player.z<origin.z,"银枪沿突进路径逐步命中")
			b.restore(b.snapshot())
			foe=b.units[1]
			rear=b.units[2]
			side=b.units[4]
		b._control(b.duration*0.5,Vector3.ZERO,{},{})
		check(foe.hp<full and foe.launch>0,"无双打到前方目标 %d"%hero)
		if hero!=2:
			check(rear.hp==full and rear.launch==0,"定向无双不误伤背后近敌 %d"%hero)
		match hero:
			0:check(side.hp<full and side.launch>0,"双剑交错剪开两翼")
			1:check(side.hp<full and side.launch>0,"关刀横扫前方宽扇面")
			2:check(sounds.count("roar")==1 and rear.launch>0,"扎矛时怒吼并击飞背后敌人")
			3:
				check(foe.hp>0 and side.hp==full,"枪路上只命中一次，不波及侧方")
				check(is_equal_approx((b.player-origin).dot(b.face),b.move_set.radius),"突进走完整条路径")
		side.hp=0
