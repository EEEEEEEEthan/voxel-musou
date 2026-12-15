extends Node

const Battle=preload("res://battle.gd")
const Legion=preload("res://legion.gd")
var failures:=0

func check(ok:bool,label:String)->void:
	if not ok:
		failures+=1
		push_error(label)

func _ready()->void:
	var b:=Battle.new(0,0,1)
	_personal_marks(Battle.new(0,0,1))
	var c=b.campaign
	var worker:=b.units[b.ENEMIES+1]
	worker.pos=c.destination(b)
	c._siege(b,5.2)
	check(b.point==1,"友军夺取烽台")
	worker.pos=c.destination(b)
	c._siege(b,0.1)
	check(c.ram_z<-12,"士兵独立推车")
	c.intercept=c.INTERCEPTS.size()
	c.ram_z=-437.4
	worker.pos=c.destination(b)
	worker.stun=1
	c._siege(b,0.1)
	check(b.point==1,"无人操作冲车暂停")
	worker.stun=0
	c._siege(b,0.1)
	check(b.point==2,"抵达关门")
	for i in 50:
		c.tick(b,0.1)
	check(b.point==3 and c.ram_hits==3,"士兵独立撞开城门")
	var fort=c.terrain.forts[0]
	worker.pos=fort.gate+Vector3.BACK
	for i in 10:
		b._forts(1.25)
	check(fort.hp<=0 and not fort.ally,"友军破门后仍须进砦")
	worker.pos=fort.flag
	b._forts(fort.CAPTURE)
	check(fort.ally and b.celebration==0,"异地夺旗不打断玩家")
	var army:=Legion.new()
	add_child(army)
	army.build(b)
	b.invincible=0
	b._incoming(null,10)
	check(b.blood_time>0 and army.drops.size()>0,"受伤产生屏幕与世界溅血")
	var n:=army.drops.size()
	b._incoming(null,10)
	check(army.drops.size()==n,"无敌期间不溅血")
	for i in 50:
		army._draw_blood(0.02)
	check(army.drops[0].stain>0,"落地留下血迹")
	for i in 100:
		army.burst("blood",b.player+Vector3.UP,Vector3.RIGHT,1.5)
	army._draw_blood(0.01)
	check(army.blood.visible_instance_count==army.BLOOD_CAP,"血花数量有上限")
	for i in 60:
		army._draw_blood(0.1)
	check(army.blood.visible_instance_count==0,"血迹消退")
	army.free()
	print("友军交互和血迹测试，失败 ",failures)
	await get_tree().process_frame
	get_tree().current_scene.quit_game(1 if failures else 0)

func _personal_marks(b:Battle)->void:
	var soldier:=b.units[b.ENEMIES+3]
	var foe:=b.units[4]
	check(soldier.stains()==Vector2.ZERO,"新兵没有血渍")
	b._damage(foe,foe.hp,Vector3.ZERO,false,soldier)
	check(soldier.takedowns==1 and soldier.stains().x>0 and b.kills==0,"个人斩数独立")
	b._damage(soldier,5,Vector3.ZERO,false)
	check(soldier.stains().y>0,"受伤染血")
	b._wound(null,20)
	b.hp=b.max_hp
	var wear:=b.hero_stains()
	var saved:=b.snapshot()
	b.restore(saved)
	check(wear.y>0 and b.hero_stains()==wear and b.units[b.ENEMIES+3].takedowns==1,"回血和续战保留血渍")
	for hero in 4:
		var move:=Battle.Move.new(hero,"musou",0)
		check(is_equal_approx(move.radius,[9.8,11.5,10.6,20.0][hero]),"无双基础范围或突进距离")
