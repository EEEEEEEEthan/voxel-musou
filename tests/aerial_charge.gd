extends Node
const Battle=preload("res://battle.gd")
const Move=preload("res://moves.gd")
var failures:=0
func _ready()->void:
	_jump()
	_charge()
	_air()
	_moves()
	print("跳跃蓄力空战测试完成，失败：",failures)
	await get_tree().process_frame
	get_tree().current_scene.quit_game(1 if failures else 0)
func check(ok:bool,title:String)->void:
	if not ok:
		push_error(title)
		failures+=1
func _jump()->void:
	var b:=Battle.new(0,1,1)
	var y0:float=b.player.y
	b._control(0.016,Vector3.ZERO,{},{"jump":true})
	check(b.action=="jump" or b.rise>0.0,"起跳动作")
	check(b.air>0.0 or b.rise>=b.JUMP_SPEED*0.5,"起跳初速")
	var peak:float=b.air
	for i in 8:
		b._control(0.04,Vector3.FORWARD,{},{})
		peak=maxf(peak,b.air)
		check(b.player.y>=y0,"腾空不低于地面")
	check(peak>0.35,"腾空升高")
	for i in 80:
		b.advance(0.05,Vector3.ZERO,{},{})
		if b.grounded():
			break
	check(b.grounded() and b.air<=0.04,"落地复位")
	b._control(0.016,Vector3.ZERO,{},{"jump":true})
	for i in 4:
		b._control(0.04,Vector3.ZERO,{},{})
	check(not b.grounded(),"再起跳腾空")
	b._control(0.016,Vector3.ZERO,{},{"dodge":true})
	check(b.action!="dodge","空中不闪避")
func _charge()->void:
	for hero in 3:
		var b:=Battle.new(0,hero,1)
		var held:={"light":true}
		for i in 8:
			b._control(0.05,Vector3.ZERO,held,{})
		check(b.action=="charge" and b.charge_level>=1,"轻蓄进入：%d"%hero)
		var level:int=b.charge_level
		b._control(0.016,Vector3.ZERO,{},{})
		check(b.action=="charge" and b.move_set!=null and b.last_move==Move.CHARGE_LIGHT[hero][level-1],"轻蓄释放：%d"%hero)
		b=Battle.new(0,hero,1)
		held={"heavy":true}
		for i in 18:
			b._control(0.05,Vector3.ZERO,held,{})
		check(b.charge_level>=2,"重蓄分段：%d"%hero)
		level=b.charge_level
		b._control(0.016,Vector3.ZERO,{},{})
		check(b.action=="charge" and b.last_move==Move.CHARGE_HEAVY[hero][level-1],"重蓄释放：%d"%hero)
		var snap:=b.snapshot()
		b._control(0.2,Vector3.ZERO,{},{})
		b.restore(snap)
		check(b.action==snap.action and b.charge_level==snap.charge_level,"蓄力快照：%d"%hero)
func _air()->void:
	var b:=Battle.new(0,0,1)
	b._control(0.016,Vector3.ZERO,{},{"jump":true})
	for i in 6:
		b._control(0.04,Vector3.ZERO,{},{})
	check(not b.grounded(),"空中状态")
	b._control(0.016,Vector3.ZERO,{},{"light":true})
	check(b.action=="air" and b.last_move==Move.AIR[0][0],"空中轻击")
	for i in 30:
		b.advance(0.05,Vector3.ZERO,{},{})
		if b.grounded() and b.action=="idle":
			break
	b._control(0.016,Vector3.ZERO,{},{"jump":true})
	for i in 5:
		b._control(0.04,Vector3.ZERO,{},{})
	b._control(0.016,Vector3.ZERO,{},{"heavy":true})
	check(b.action=="dive","空中下劈")
	for i in 60:
		b.advance(0.05,Vector3.ZERO,{},{})
		if b.action=="land" or (b.grounded() and b.impact>0.0):
			break
	check(b.action=="land" or b.impact>0.0 or b.last_move in Move.AIR[0],"坠击落地冲击")
func _moves()->void:
	var titles:={}
	for hero in 3:
		for stage in range(1,4):
			var light:=Move.new(hero,"charge",stage)
			var heavy:=Move.new(hero,"charge",stage+10)
			check(light.title!=heavy.title,"蓄力轻重异名：%d %d"%[hero,stage])
			check(not titles.has(light.title),"轻蓄去重 "+light.title)
			check(not titles.has(heavy.title),"重蓄去重 "+heavy.title)
			titles[light.title]=true
			titles[heavy.title]=true
		var air:=Move.new(hero,"air",0)
		var dive:=Move.new(hero,"dive",0)
		var land:=Move.new(hero,"land",0)
		check(air.title!=dive.title and dive.power>air.power,"空中招式分层：%d"%hero)
		check(land.spread<=-1.0 and land.radius>5.0,"落地冲击波：%d"%hero)
