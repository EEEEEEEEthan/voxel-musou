extends Node
const Battle=preload("res://battle.gd")
const Director=preload("res://director.gd")
var failures:=0

func check(ok:bool,label:String)->void:
	if not ok:
		failures+=1
		push_error(label)

func _ready()->void:
	var b:=Battle.new(0,1,1)
	var events:Array[String]=[]
	b.sound.connect(func(event:String):events.append(event))
	var cam:=Director.new()
	add_child(cam)
	cam.begin(b,true)
	cam.follow(b,0.016)
	var soldier:=b.units[3]
	b._damage(soldier,999,Vector3.ZERO,true)
	var officer:=b.units[4]
	officer.officer="徐荣"
	b._damage(officer,999,Vector3.ZERO,false)
	check(b.finish==0 and not events.has("defeat"),"小兵及非本人击杀不触发报捷")
	var captain:=b.units[5]
	captain.officer="李蒙"
	captain.pos=b.player+Vector3.RIGHT*3
	b.burst_time=1.4
	b._damage(captain,999,Vector3.ZERO,true)
	check(b.finish>0 and b.burst_time==0 and events.count("defeat")==1,"无双击败副将")
	b.point=4
	b.campaign._boss(b,"华雄",b.player+Vector3.FORWARD*3,1)
	b._damage(b.boss,999,Vector3.ZERO,true)
	check(b.finish_focus==b.boss.pos and events.count("defeat")==1,"同一击优先主将且不叠音")
	b.invincible=100
	var start:=b.elapsed
	var origin:=cam.position
	for i in 65:
		b.advance(1.0/60,Vector3.RIGHT,{}, {})
		cam.follow(b,1.0/60)
	check(b.elapsed==start and b.time_scale==0 and b.boss.fall==0.55 and b.result=="","定格期间延迟结算")
	check(origin.distance_to(cam.position)>0.3,"定格时镜头继续移动")
	var previous:=0.0
	for i in 61:
		b.advance(1.0/60,Vector3.ZERO,{}, {})
		cam.follow(b,1.0/60)
		check(b.time_scale>=previous,"平滑恢复")
		previous=b.time_scale
		if i==30:
			check(previous>0.2 and previous<0.8,"恢复中段为慢动作")
	b.advance(0.02,Vector3.ZERO,{}, {})
	check(b.result=="win" and b.time_scale==1 and b.finish==0,"主将报捷后正常胜利")
	cam.free()
	print("斩将演出测试，失败 ",failures)
	await get_tree().process_frame
	get_tree().current_scene.quit_game(1 if failures else 0)
