extends Node

const Battle=preload("res://battle.gd")
const Director=preload("res://director.gd")
const Actors=preload("res://actors.gd")
var failures:=0

func check(ok:bool,label:String)->void:
	if not ok:
		failures+=1
		push_error(label)

func _ready()->void:
	var game=get_tree().current_scene
	game.enter("stage")
	for i in 4:
		game.choose(i)
		game._process(0.016)
		check(game.b==null and game.army==null and game.field.get_child_count()==0,"选关不创建战场")
	var b:=Battle.new(0,0,1)
	_running(b)
	_wall(b)
	_gear(b)
	_camera(b)
	print("移动、招式和选关测试，失败 ",failures)
	await get_tree().process_frame
	game.quit_game(1 if failures else 0)

func _running(b:Battle)->void:
	for cmd:String in ["light","heavy"]:
		b.player=b.campaign.terrain.at(0,9)
		b.action="idle"
		b.speed=Vector3.ZERO
		for tick in 59:
			b._control(1.0/60,Vector3.FORWARD,{}, {})
		check(b.wind_shell==0,"一秒前不加速")
		for tick in 18:
			b._control(1.0/60,Vector3.FORWARD,{}, {})
		check(b.wind_shell>0 and absf(b.speed.length()-11.04)<0.02,"风罩与两成加速")
		b._control(0.016,Vector3.FORWARD,{}, {cmd:true})
		check(b.form=="rush" and b.action==cmd and b.move_set.step>20,"冲刺派生")
		b._control(0.8,Vector3.ZERO,{}, {})
		b._control(0.016,Vector3.ZERO,{}, {"jump":true})
		b._control(0.32,Vector3.ZERO,{}, {})
		check(b.air_height>1.8,"跳跃腾空")
		b._control(0.016,Vector3.ZERO,{}, {cmd:true})
		check(b.form=="air" and b.action==cmd,"空中派生")
		var saved:=b.snapshot()
		b.restore(saved)
		check(b.move_set.variant=="air" and b.air_height>0,"空中续战")
		for tick in 60:
			b._control(1.0/60,Vector3.ZERO,{}, {})
		check(b.air_height==0 and b.action=="idle","落地收招")

	b._control(0.016,Vector3.ZERO,{}, {"jump":true,"heavy":true})
	for tick in 10:
		b._control(0.016,Vector3.ZERO,{}, {})
	check(b.air_height>1 and b.form=="air","同时按跳跃重击先腾空")
	for tick in 70:
		b._control(0.016,Vector3.ZERO,{}, {})
	check(b.air_height==0,"跳劈落地")

func _wall(b:Battle)->void:
	var shield:=b.units[0]
	shield.pos=b.campaign.terrain.at(0,5)
	shield.kind=1
	shield.braced=true
	b._register_shield(shield)
	for unit in [b.units[1],b.units[b.ENEMIES],b.boss,null]:
		for s:int in [-1,1]:
			var start:=shield.pos+Vector3.RIGHT*3*s
			var finish:=shield.pos-Vector3.RIGHT*3*s
			check(b._travel(start,finish,0.52,unit).x*s>1.2,"双方和玩家不能穿盾")
	shield.braced=false
	var start:=shield.pos+Vector3.LEFT*3
	var end:=shield.pos+Vector3.RIGHT*3
	check(b._travel(start,end,0.52,b.units[1]).x<0,"散阵盾兵仍阻挡其他士兵")
	check(b._travel(start,end,0.52).x>2.9,"玩家能穿过散阵盾兵")
	b.player=shield.pos+Vector3.LEFT
	b._crowd.fill(-1)
	b._separate(shield,0,0.016)
	var pace:=b._crowd_pace(Vector3.RIGHT)
	check(pace>0.4 and pace<1 and b._crowd_pace(Vector3.LEFT)==1,"挤入减速，退出无阻")
	for i in [1,2,3]:
		var soldier:=b.units[i]
		soldier.kind=0
		soldier.pos=shield.pos+Vector3.BACK*(i-2)*0.5
		b._separate(soldier,i,0.016)
	check(is_equal_approx(b._crowd_pace(Vector3.RIGHT),0.4),"密集敌兵仍能挤过")
	for u in b._active:
		u.kind=4
	check(b._crowd_pace(Vector3.RIGHT)==1,"友军不减速")
	shield.hp=0
	check(b._travel(shield.pos+Vector3.LEFT*3,shield.pos+Vector3.RIGHT*3,0.52).x>2.9,"破阵后恢复通行")

func _gear(b:Battle)->void:
	var player:=Actors.new()
	var enemy:=Actors.new()
	add_child(player)
	add_child(enemy)
	for i in 4:
		var u:=b.units[2]
		u.equip(["李肃","华雄","胡轸","张郃"][i])
		player.build(Battle.Move.RIG[i])
		enemy.build(Battle.Move.RIG[u.weapon],3)
		for n in 15:
			u.sequence=n
			b._windup(u,2,b.player)
			var move:=u.technique
			var equivalent:=Battle.Move.new(i,move.mode,move.combo,move.variant)
			check(move.title==equivalent.title and move.beats==equivalent.beats and move.reach()==equivalent.reach(),"武器招式表一致")
			for actor in [player,enemy]:
				actor.form=move.variant
				actor.pose(0,0,move.mode,0.4,move.combo)
			check(player._weapons[0].transform.is_equal_approx(enemy._weapons[0].transform),"同武器同姿态")
	player.free()
	enemy.free()

func _camera(b:Battle)->void:
	var cam:=Director.new()
	add_child(cam)
	b.player=b.campaign.terrain.at(0,9)
	b.face=Vector3.FORWARD
	b.rage=100
	cam.begin(b,true)
	b.advance(0.016,Vector3.ZERO,{}, {"musou":true})
	cam.follow(b,0.016)
	var front:=cam.position
	var frozen:=b.elapsed
	check((front-b.player).dot(b.face)>1.75 and cam.fov<40,"无双正面特写")
	b.advance(0.2,Vector3.ZERO,{}, {})
	cam.follow(b,0.2)
	check(b.elapsed==frozen and b.progress==0 and cam.position.distance_to(front)>0.05,"暂停时仅镜头移动")
	b.advance(0.27,Vector3.ZERO,{}, {})
	cam.follow(b,0.27)
	check(b.elapsed==frozen and (cam.position-b.player).dot(b.face)>1.6,"延长正脸特写并保留距离")
	b.advance(0.32,Vector3.ZERO,{}, {})
	check(b.time_scale>0 and b.time_scale<1,"渐进恢复时间")
	for tick in 40:
		b.advance(1.0/60,Vector3.ZERO,{}, {})
		cam.follow(b,1.0/60)
	check(cam.position.distance_to(b.player)>16 and cam.fov>68,"拉远展示无双范围")
	cam.free()
