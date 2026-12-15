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
		u.hp=200
		b.units[1]=u
		b.run_time=1
		b._start_move(cmd,0)
		for beat in b.move_set.beats:
			b._next_beat=beat
			b._attack()
		var origin:=u.pos
		var peak:=0.0
		while u.launch>0:
			peak=maxf(peak,u.launch_height())
			b._advance_unit(1,u,1.0/60)
		var distance:=origin.distance_to(u.pos)
		print(cmd," 高度 ",peak," 击退距离 ",distance)
		check(distance>(12 if cmd=="heavy" else 9),"冲刺攻击远抛")
		check(peak>(5.0 if cmd=="heavy" else 3.5),"冲刺攻击高抛")
		check(u.launch_height()==0 and u.stun>0 and u.prone()==1,"落地平躺")
		b._advance_unit(1,u,0.6)
		check(u.prone()>0 and u.prone()<1 and u.stun>0,"起身中无法行动")
		b._advance_unit(1,u,0.25)
		check(u.prone()==0 and u.stun==0,"起身后恢复行动")
	var body:=Battle.Unit.new(0,b.player+b.face*1.5,0)
	b.units[1]=body
	body.hp=1
	b._start_move("light",1)
	b._attack()
	var rewards:=Vector3(b.kills,b.hits,b.rage)
	b._advance_unit(1,body,0.5)
	check(body.hp==0 and body.fall>2 and body.prone()==1,"阵亡落地后保留")
	b._start_move("heavy",0)
	b._attack()
	check(body.launch>0 and body.recoil.length()>0,"阵亡后可被再次击飞")
	check(rewards==Vector3(b.kills,b.hits,b.rage),"追打不重复计奖")
	b._advance_unit(1,body,body.launch)
	check(body.prone()==1 and is_equal_approx(body.fall,body.LINGER),"重新落地后开始计时")
	b._advance_unit(1,body,body.LINGER+0.1)
	b._attack()
	check(body.fall==0 and body.launch==0,"消失后无法追打")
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
	_heavy_chain()
	_bursts()
	_guards(b)
	print("破风、击退和亲卫测试，失败 ",failures)
	await get_tree().process_frame
	get_tree().current_scene.quit_game(1 if failures else 0)

func _heavy_chain()->void:
	for hero in 4:
		var b:=Battle.new(0,hero,1)
		b.player=b.campaign.terrain.at(0,9)
		b.face=Vector3.FORWARD
		for unit in b.units:
			unit.hp=0
		var foe:=Battle.Unit.new(0,b.player+b.face*2,10)
		b.units[1]=foe
		for step in 5:
			b._control(1.0/60,Vector3.ZERO,{"heavy":true},{})
			check(b.combo==step and b.action=="heavy","按住重击连续出招")
			while b.action=="heavy":
				b._advance_unit(1,foe,1.0/60)
				b._control(1.0/60,Vector3.ZERO,{"heavy":true},{})
			check(foe.launch_peak==Battle.Move.LAUNCH[step].y and foe.launch>0,"武将 %d 第 %d 段重击追打击飞"%[hero,step+1])
		check(b.kills==1,"五段重击只记一次击杀")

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
			if hero==3 and b._next_beat==2:
				check(foe.launch>0,"升龙第二击仍在空中")
		check(impacts==b.move_set.beats and foe.hp>0,"实时时序吃满无双各段并保留补刀")
		check(shield.hp>shield_hp*0.9 and shield.launch==0 and shield.recoil.is_zero_approx(),"各武将无双都保留正面盾墙保护")
		if hero==3:
			check(foe.launch==0,"银龙下砸落地")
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
	check(peaks[3]>peaks[0] and peaks[2]>peaks[1],"升龙与震地具备更高浮空")
	check(pushes[2]>pushes[0] and pushes[2]>pushes[3],"震地有最强向外冲击")
