extends Node
var _rules=load("res://builds/build.gd")
var _panel=load("res://builds/build_panel.gd").new()
var _closed:Array=[]
var _errors:=0
func _ready()->void:
	add_child(_panel)
	_panel.closed.connect(_closed.append)
	await get_tree().process_frame
	_test_profile()
	_test_effects()
	_test_snapshot()
	await _test_input()
	print("战前兵法测试结束，失败 %d 项"%_errors)
	get_tree().current_scene.quit_game(int(_errors>0))
func _check(ok:bool,detail:String)->void:
	if not ok:
		_errors+=1
		push_error(detail)
func _test_profile()->void:
	var data:={"xp":[0,199,900],"forge":[1,2,0],"battle":{"hp":37}}
	var old:=data.duplicate(true)
	_rules.normalize(data)
	for field in old:
		_check(data[field]==old[field],"旧档字段被改写："+field)
	_check(_rules.loadout_for(data,0)==_rules.effects({}).loadout,"旧档应保持原战斗数值")
	_check(_rules.budget(data.xp[1])<_rules.budget(data.xp[1]+1),"跨过百点战功未获得兵印")
	_check(_rules.budget(data.xp[2])==_rules.budget(data.xp[2]*10),"成长超过上限")
	data.builds=[{"style":55,"ranks":[999,999,-3,true,"bad"]},null]
	_rules.normalize(data)
	_check(_rules.spent(data.builds[0])<=_rules.budget(data.xp[0]),"异常构筑超出预算")
	_check(data.builds[0].style==data.builds[1].style,"异常流派未回退")
	var clean:=data.duplicate(true)
	_rules.normalize(data)
	_check(data==clean,"多次加载不应改变已校正的配置")
func _test_effects()->void:
	var base=_rules.effects({})
	var wind=_rules.effects({"style":1,"ranks":[1,1,0,1]})
	var stone=_rules.effects({"style":2,"ranks":[0,0,2]})
	var fire=_rules.effects({"style":3,"ranks":[0,0,0,0,1,2]})
	_check(wind.damage("light")>base.damage("light") and wind.damage("heavy")<base.damage("heavy"),"疾风轻重攻取舍失效")
	_check(wind.radius("light")>base.radius("light") and wind.radius("heavy")>base.radius("heavy"),"轻重攻扩域失效")
	_check(wind.dodge_cd<base.dodge_cd and base.dodge_cd<stone.dodge_cd,"闪避冷却未随流派变化")
	_check(stone.taken<base.taken and base.taken<fire.taken,"磐山和烈火受伤修正失效")
	_check(stone.vitality>base.vitality and stone.parry()>base.parry(),"磐山或弹反回复失效")
	_check(fire.rage_gain>base.rage_gain and fire.initial_rage>base.initial_rage,"振奋与烈火蓄能失效")
	_check(fire.damage("musou")>base.damage("musou") and fire.radius("musou")>base.radius("musou"),"无双加成失效")
func _test_snapshot()->void:
	var data:={"xp":[100],"builds":[{"style":2,"ranks":[0,0,2,0,2]}]}
	var b={"hero":0,"level":2,"max_hp":302.0,"hp":302.0,"rage":35.0,"build":_rules.effects({})}
	var base_hp:float=b.max_hp
	var base_rage:float=b.rage
	_rules.apply(b,data)
	_check(b.hp==b.max_hp and b.max_hp>base_hp and b.rage>base_rage,"未应用出征加成")
	var max_hp:float=b.max_hp
	var rage:float=b.rage
	_rules.apply(b,data)
	_check(b.max_hp==max_hp and b.rage==rage,"重复初始化叠加了加成")
	var snapshot:Dictionary=bytes_to_var(var_to_bytes({"build":b.build.loadout}))
	data.builds[0].style=3
	_rules.apply(b,data)
	_check(b.build.loadout!=snapshot.build,"改配污染了已保存战斗")
	b.hp=base_hp-30
	b.rage=base_rage-10
	_rules.restore(b,snapshot)
	_check(b.build.loadout==snapshot.build and b.max_hp==max_hp,"续战未锁定出征时的兵法")
	_check(b.hp==base_hp-30 and b.rage==base_rage-10,"续战重复回复气血或发放无双")
	_rules.restore(b,{})
	_check(b.max_hp==base_hp and b.build.loadout==_rules.effects({}).loadout,"旧断点误用新构筑")
func _click(point:Vector2,button:MouseButton)->void:
	var event:=InputEventMouseButton.new()
	event.button_index=button
	event.position=point
	event.pressed=true
	get_viewport().push_input(event,true)
func _press(code:Key)->void:
	var event:=InputEventKey.new()
	event.keycode=code
	event.pressed=true
	get_viewport().push_input(event,true)
func _test_input()->void:
	var data:={"xp":[0,345,0]}
	var old:=data.duplicate(true)
	_panel.open(data,0)
	_press(KEY_2)
	_press(KEY_RIGHT)
	_press(KEY_ESCAPE)
	_check(data==old and _closed.back()==false and not _panel.visible,"取消操作污染了原档")
	_panel.open(data,0)
	for i in _rules.MAX_RANK+1:
		_panel.key(KEY_RIGHT)
	_panel.key(KEY_DOWN)
	_panel.key(KEY_RIGHT)
	_panel.key(KEY_ENTER)
	_check(_rules.spent(data.builds[0])==_rules.budget(data.xp[0]),"满阶或兵印耗尽后仍允许加点")
	var first:Dictionary=data.builds[0].duplicate(true)
	_panel.open(data,1)
	_click(Vector2(200,210),MOUSE_BUTTON_LEFT)
	_click(Vector2(740,200),MOUSE_BUTTON_LEFT)
	_click(Vector2(740,200),MOUSE_BUTTON_RIGHT)
	_panel.key(KEY_ENTER)
	_check(data.builds[1].style==1 and _rules.spent(data.builds[1])==0,"鼠标切流派或退还操作失效")
	_panel.open(data,1)
	for code in [KEY_3,KEY_RIGHT,KEY_DOWN,KEY_RIGHT,KEY_DOWN,KEY_RIGHT,KEY_DOWN,KEY_DOWN,KEY_RIGHT,KEY_RIGHT,KEY_DOWN,KEY_RIGHT]:
		_press(code)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--build-shot=") and DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
			var path:=arg.trim_prefix("--build-shot=")
			_check(get_viewport().get_texture().get_image().save_png(path)==OK,"无法保存兵法实机画面")
	_click(Vector2(1070,660),MOUSE_BUTTON_LEFT)
	_check(_closed.back()==true and not _panel.visible and first==data.builds[0],"确认未关闭面板或跨武将污染")
	var saved:Dictionary=bytes_to_var(var_to_bytes(data))
	_rules.normalize(saved)
	_check(saved==data and saved.builds[1].style==3 and _rules.spent(saved.builds[1])==_rules.budget(saved.xp[1]),"保存读回未保留所选构筑")
	_panel.open(saved,1)
	for code in [KEY_R,KEY_2,KEY_DOWN,KEY_DOWN,KEY_RIGHT,KEY_ENTER]:
		_panel.key(code)
	_check(saved.xp==old.xp and _rules.spent(saved.builds[1])<_rules.spent(data.builds[1]) and saved.builds[1].style!=data.builds[1].style,"重置改配后战功或流派异常")
