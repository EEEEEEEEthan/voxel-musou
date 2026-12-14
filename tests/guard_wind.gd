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
			check(u.hp>0 and u.recoil.length()>50,"完整无双留下残血并击退")
			b._start_move("light",1)
			b._attack()
			check(u.hp==0,"一次轻击完成补刀")
	for cmd in ["light","heavy","musou"]:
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
	_guards(b)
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
