extends Node

const Battle=preload("res://battle.gd")
const Legion=preload("res://legion.gd")
var failures:=0

func check(ok:bool,label:String)->void:
	if not ok:
		push_error(label)
		failures+=1

func _ready()->void:
	var b:=Battle.new(0,0,1)
	b.player=b.campaign.terrain.at(0,9)
	var origin:=b.player
	for u in b.units:
		u.hp=0
	b.elapsed=5
	var group:=b.squads[0]
	group.station=-1
	for i in 12:
		b.units[i]=Battle.Unit.new(0,origin+Vector3.FORWARD*3,0)
	b._measure(group)
	b._heavy_order(group)
	var selected:=0
	for i in 12:
		if b.units[i].troop_heavy():
			selected+=1
	check(selected in [2,3],"只抽取少数步兵同步重击")
	var saved:=b.snapshot()
	b.restore(saved)
	check(b.squads[0].heavy_at>b.elapsed,"读档保留小队重击冷却")
	for i in 12:
		b.units[i].hp=0
	for n in 4:
		var u:=Battle.Unit.new([0,1,2,0][n],origin+Vector3.FORWARD*3,0)
		u.melee=n==2
		if n==3:
			u.gear=Battle.Move.Weapon.PIKE
		b.units[n]=u
		u.style=4
		u.telegraph=1.16
		u.wind=u.telegraph
		u.aim=origin
		b.action="guard"
		b.guard_time=0.05
		b.invincible=0
		b.player=origin
		for i in 48:
			b._advance_unit(n,u,1.0/60)
		check(u.pos.distance_to(origin)>2.9 and b.action=="guard","蓄力阶段不提前命中")
		for i in 23:
			b._advance_unit(n,u,1.0/60)
		check(u.pos.distance_to(origin)<1.6 and b.action=="hit" and b.hp==b.max_hp and b.parries==0,u.title()+"破防")
		b._control(0.2,Vector3.ZERO,{"guard":true},{"dodge":true})
		check(b.action=="hit","破防后不能立即重新格挡或闪避")
		u.wind=0.58
		u.recovery=0
		u.pos=origin+Vector3.FORWARD*4+Vector3.RIGHT*(n-1.5)*1.8
	var officer:=Battle.Unit.new(0,origin+Vector3.FORWARD,0)
	officer.officer="将领"
	officer.technique=Battle.Move.new(Battle.Move.Weapon.MOON,"heavy",0)
	b.action="idle"
	b.player=origin
	b.invincible=0
	b._weapon_beat(officer)
	b._control(0.3,Vector3.ZERO,{}, {})
	check(b.hp<b.max_hp and b.player.distance_to(origin)>2,"将领重击击退未格挡玩家")
	b.player=origin
	b.action="guard"
	b.invincible=0
	b._weapon_beat(officer)
	check(b.action=="hit" and b.duration>0.7,"将领重击破防")
	b._control(0.8,Vector3.ZERO,{}, {})
	check(b.action=="idle","失衡结束恢复行动")
	b.invincible=0
	b.action="guard"
	b.guard_time=0.6
	b._incoming(b.units[2],5,true)
	check(b.action=="guard","弓手换刀后已射出的箭不能破防")
	for kind in [0,1,3,4]:
		var mesh:=Legion.Actors.troop(kind,false)
		var box:=mesh.get_aabb()
		check(box.position.z<(-1.5 if kind in [3,4] else -1.0),"待机兵器朝前 "+str(kind))
	var renderer:=Legion.new()
	add_child(renderer)
	renderer.build(b)
	var camera:=Camera3D.new()
	add_child(camera)
	camera.position=origin+Vector3(0,3,6)
	camera.look_at(origin+Vector3.FORWARD*4)
	renderer.draw_army(0,0.016,camera)
	check(renderer._gold.visible_instance_count==36,"四名步兵各九束聚气光")
	for i in 4:
		b.units[i].wind=0
	renderer.draw_army(1,0.016,camera)
	check(renderer._gold.visible_instance_count==0,"出招后聚气光消失")
	print("重击与破防测试，失败 ",failures)
	await get_tree().process_frame
	get_tree().current_scene.quit_game(1 if failures else 0)
