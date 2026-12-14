extends Node
const Battle=preload("res://battle.gd")
var failures:=0

func check(ok:bool,label:String)->void:
	if not ok:
		failures+=1
		push_error(label)

func _ready()->void:
	for stage in 4:
		var b:=Battle.new(stage,0,1)
		b.advance(0.016,Vector3.ZERO,{}, {})
		var generals:=0
		var friendly:=0
		for group in b.squads:
			var leader:=b.units[group.first]
			if leader.officer=="":
				continue
			generals+=1
			friendly+=int(group.ally)
			check(group.size==13 and group.task!="","将领带队")
			if not group.ally:
				check(leader.pos.distance_to(b.player)>8,"敌将留出反应距离")
		check(generals==5 and friendly==3,"开场双方将领")
		if stage==2:
			check(b.detachments.events.has("亲卫孔秀"),"守将亲卫")
		var before:=b.units.size()
		b.point=1
		b.detachments.update(b)
		check(b.units.size()==before+13,"首次伏击")
		b.point=[5,3,3,6][stage]
		b.detachments.update(b)
		check(b.units.size()==before+26,"第二次伏击")
		var saved:=b.snapshot()
		b.restore(saved)
		b.detachments.update(b)
		check(b.units.size()==before+26 and b.units[-13].officer!="" and b.squads[-1].task=="追击","读档保留任务且不重复刷兵")
		_wall(b)
	print("游军与盾墙测试，失败 ",failures)
	await get_tree().process_frame
	get_tree().current_scene.quit_game(1 if failures else 0)

func _wall(b:Battle)->void:
	var group:=b.squads[-1]
	group.center=b.player+Vector3.FORWARD*8
	b._wall_order(group)
	var u:=b.units[group.first+1]
	u.pos=u.shield_slot
	check(b._wall_step(group,u,0.03) and u.braced,"列阵举盾")
	var fixed:=u.pos
	var forward:=u.face
	b.units[group.first+2].hp=0
	b.player=u.pos+Vector3.RIGHT*0.3
	for i in 8:
		b._wall_order(group)
		b._contacts(0.033)
		b._wall_step(group,u,0.033)
	check(u.pos==fixed and u.face==forward and not u.moving and u.braced,"举盾后碰撞、减员和目标变化均不移动阵位")
	var hp:=u.hp
	b._damage(u,50,-u.face*4,true)
	check(is_equal_approx(hp-u.hp,3) and u.stun==0,"盾墙正面减伤")
	b._damage(u,50,u.face*4,true)
	check(is_equal_approx(hp-u.hp,53) and not u.braced,"背后命中破阵")
