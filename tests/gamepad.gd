extends Node
var failures:=0
var game
func _ready()->void:
	await get_tree().process_frame
	game=get_tree().current_scene
	game.headless=true
	_legacy_profile()
	_menu_and_settings()
	_bindings()
	_battle_actions()
	_stick_and_look()
	_build_panel()
	_keyboard_still_works()
	print("手柄注入测试完成，失败：",failures)
	game.enter("home")
	game.music.silence()
	await get_tree().process_frame
	get_tree().quit(1 if failures else 0)
func check(ok:bool,title:String)->void:
	if not ok:
		push_error(title)
		failures+=1
func joy_button(code:int,pressed:=true)->void:
	var event:=InputEventJoypadButton.new()
	event.device=0
	event.button_index=code
	event.pressed=pressed
	# 本环境 parse_input_event 不进场景 _input，测试统一走视口注入。
	game.get_viewport().push_input(event,true)
func joy_axis(axis:int,value:float)->void:
	var event:=InputEventJoypadMotion.new()
	event.device=0
	event.axis=axis
	event.axis_value=value
	game.get_viewport().push_input(event,true)
func tap(code:int)->void:
	joy_button(code,true)
	joy_button(code,false)
func _boot_battle()->void:
	game.headless=true
	game.b=game.Battle.new(0,1,1)
	game.camera.begin(game.b,true)
	game.held.clear()
	game.tapped.clear()
	game._axis_held.clear()
	game.move_stick=Vector2.ZERO
	game.look_stick=Vector2.ZERO
	game.screen="battle"
	game.waiting=false
func _legacy_profile()->void:
	var path:String=game.save_path
	var old:={"xp":[10,20,30,40],"records":["","","",""],"high":false,"volume":6,"keys":game.DEFAULTS.duplicate(),
		"last":-1,"general":1,"forge":[0,1,2,0],"battle":{}}
	old.keys.erase("jump")
	var file:=FileAccess.open(path,FileAccess.WRITE)
	file.store_var(old)
	file.close()
	game.load_profile()
	check(game.data.keys.jump==KEY_I and game.data.pads.jump==JOY_BUTTON_A,"旧档补齐跳跃")
	check(game.data.pads.light==game.PAD_DEFAULTS.light and is_equal_approx(game.data.deadzone,0.22),"旧档补齐手柄与死区")
	check(game.data.keys.light==game.DEFAULTS.light and game.data.volume==6 and game.data.high==false,"旧档键鼠设置未改写")
	game.save_profile()
	game.load_profile()
	check(game.data.pads.has("guard") and game.data.pads.guard==game.AXIS_BASE+JOY_AXIS_TRIGGER_LEFT,"手柄绑定持久化")
	check(game.data.pads.lock==JOY_BUTTON_RIGHT_STICK,"缺省档补齐为 R3 锁定")
	game.data.pads.lock=JOY_BUTTON_LEFT_SHOULDER
	game.data.pads.clear=JOY_BUTTON_BACK
	game.ensure_controls()
	check(game.pads.lock==JOY_BUTTON_RIGHT_STICK and game.pads.clear==JOY_BUTTON_LEFT_SHOULDER,"旧默认肩键锁定迁到 R3")
func _menu_and_settings()->void:
	game.enter("home")
	tap(JOY_BUTTON_DPAD_DOWN)
	check(game.device=="gamepad" and game.selected==1,"手柄切换设备并移动光标")
	tap(JOY_BUTTON_DPAD_UP)
	tap(JOY_BUTTON_A)
	check(game.screen=="stage","战役选择")
	tap(JOY_BUTTON_DPAD_DOWN)
	tap(JOY_BUTTON_A)
	check(game.screen=="hero" and game.mission==1,"选关进武将")
	tap(JOY_BUTTON_B)
	check(game.screen=="stage","B 返回战役")
	tap(JOY_BUTTON_B)
	game.enter("home",2)
	tap(JOY_BUTTON_A)
	check(game.screen=="settings","进入设置")
	var zone:float=game.data.deadzone
	tap(JOY_BUTTON_DPAD_DOWN)
	tap(JOY_BUTTON_DPAD_DOWN)
	tap(JOY_BUTTON_DPAD_RIGHT)
	check(game.data.deadzone>zone,"死区可调")
	tap(JOY_BUTTON_START)
	check(game.screen=="home","Start 从设置返回")
func _bindings()->void:
	game.enter("settings",3)
	tap(JOY_BUTTON_A)
	check(game.screen=="bindings","键位设置")
	game.choose(4)
	tap(JOY_BUTTON_A)
	check(game.waiting,"等待重绑")
	check(game.PAD_DEFAULTS.lock==JOY_BUTTON_RIGHT_STICK and game.PAD_DEFAULTS.clear==JOY_BUTTON_LEFT_SHOULDER,"默认 R3 锁定、LB 清锁")
	tap(JOY_BUTTON_LEFT_STICK)
	check(not game.waiting and game.pads.light==JOY_BUTTON_LEFT_STICK,"手柄重绑轻攻")
	game.choose(game.LABELS.size())
	tap(JOY_BUTTON_A)
	check(game.pads.light==game.PAD_DEFAULTS.light and game.pads.lock==JOY_BUTTON_RIGHT_STICK and game.keys.light==game.DEFAULTS.light,"恢复键鼠与手柄默认")
	tap(JOY_BUTTON_B)
	check(game.screen=="settings","返回设置")
func _battle_actions()->void:
	_boot_battle()
	tap(JOY_BUTTON_A)
	game._process(0.016)
	check(game.b.jumping>0,"手柄跳跃")
	_boot_battle()
	var b=game.b
	tap(JOY_BUTTON_X)
	game._process(0.016)
	check(b.action=="light","手柄轻攻")
	for i in 40:
		game._process(0.05)
	tap(JOY_BUTTON_Y)
	game._process(0.016)
	check(b.action=="heavy","手柄重击")
	for i in 40:
		game._process(0.05)
	tap(JOY_BUTTON_B)
	game._process(0.016)
	check(b.action=="dodge" and b.invincible>0,"手柄闪避")
	for i in 80:
		game._process(0.05)
		if b.action=="idle" and b.invincible<=0:
			break
	check(b.action=="idle","闪避后回闲置")
	var life:float=b.hp
	var before:int=b.parries
	joy_axis(JOY_AXIS_TRIGGER_LEFT,1.0)
	game._process(0.016)
	check(game.held.has("guard") and b.action=="guard","LT 格挡按下")
	b._incoming(b.units[1],12)
	check(b.parries>before or is_equal_approx(b.hp,life),"格挡或弹反生效")
	joy_axis(JOY_AXIS_TRIGGER_LEFT,0.0)
	for i in 40:
		game._process(0.05)
		if b.action=="idle":
			break
	b.rage=100
	tap(JOY_BUTTON_RIGHT_SHOULDER)
	game._process(0.016)
	check(b.action=="musou","手柄无双")
	for i in 50:
		game._process(0.05)
	_boot_battle()
	b=game.b
	b.detachments.update(b)
	for unit in b.units:
		if unit.officer!="" and unit.kind!=4:
			unit.pos=b.player+Vector3.FORWARD*55
	b.units[2].pos=b.player+Vector3.FORWARD*2
	b.units[2].promote()
	tap(JOY_BUTTON_RIGHT_STICK)
	game._process(0.016)
	check(b.lock==-1,"不能锁定普通兵或伍长")
	b.units[3].officer="敌将"
	b.units[3].pos=b.player+Vector3.FORWARD*6
	tap(JOY_BUTTON_RIGHT_STICK)
	game._process(0.016)
	check(b.lock==3,"越过近处小兵锁定将领")
	joy_axis(JOY_AXIS_TRIGGER_LEFT,1.0)
	game._process(0.016)
	check(b.action=="guard" and b.lock==3,"按住防御保持锁定")
	b.units[3].pos=b.player+Vector3.FORWARD*37
	game._process(0.016)
	check(b.lock==3,"防御期间不因距离短暂拉开清锁")
	b.units[3].pos=b.player+Vector3.FORWARD*6
	joy_axis(JOY_AXIS_TRIGGER_LEFT,0)
	game._process(0.016)
	check(b.lock==3,"松开防御保持锁定")
	tap(JOY_BUTTON_RIGHT_STICK)
	game._process(0.016)
	check(b.lock==-1,"R3 再次按下解除锁定")
	b.units[2].pos=b.player+Vector3.FORWARD*3
	tap(JOY_BUTTON_RIGHT_STICK)
	game._process(0.016)
	check(b.lock>=0,"R3 再次锁定")
	tap(JOY_BUTTON_LEFT_SHOULDER)
	game._process(0.016)
	check(b.lock==-1,"LB 强制清锁")
	tap(JOY_BUTTON_START)
	check(game.screen=="pause","Start 暂停")
	tap(JOY_BUTTON_A)
	check(game.screen=="battle","暂停继续")
	check(b.result!="lose" or b.hp<=0,"未改只阵亡判负")
func _stick_and_look()->void:
	_boot_battle()
	var yaw:float=game.camera.yaw
	var pos:Vector3=game.b.player
	joy_axis(JOY_AXIS_LEFT_X,0.1)
	joy_axis(JOY_AXIS_LEFT_Y,-0.1)
	game._process(0.05)
	check(game.b.player.distance_to(pos)<0.02,"死区内摇杆不移动")
	joy_axis(JOY_AXIS_LEFT_X,0.0)
	joy_axis(JOY_AXIS_LEFT_Y,-0.95)
	for i in 12:
		game._process(0.05)
	check(game.b.player.distance_to(pos)>0.2,"左摇杆推进")
	joy_axis(JOY_AXIS_LEFT_Y,0.0)
	joy_axis(JOY_AXIS_RIGHT_X,0.95)
	for i in 10:
		game._process(0.05)
	check(not is_equal_approx(game.camera.yaw,yaw),"右摇杆转镜头")
	joy_axis(JOY_AXIS_RIGHT_X,0.0)
func _build_panel()->void:
	game.enter("hero",1)
	tap(JOY_BUTTON_Y)
	check(game.screen=="build" and game.panel.visible,"手柄打开战前配装")
	tap(JOY_BUTTON_X)
	tap(JOY_BUTTON_B)
	check(game.screen=="hero" and not game.panel.visible,"配装 B 取消")
func _keyboard_still_works()->void:
	game.enter("home")
	var press:=InputEventKey.new()
	press.keycode=KEY_S
	press.pressed=true
	game.get_viewport().push_input(press,true)
	var release:=InputEventKey.new()
	release.keycode=KEY_S
	release.pressed=false
	game.get_viewport().push_input(release,true)
	check(game.device=="keyboard" and game.selected==1,"键鼠提示可切回")
	_boot_battle()
	game.key(game.keys.light,true)
	game._process(0.016)
	game.key(game.keys.light,false)
	check(game.b.action=="light","键鼠轻攻未退化")
	game.key(KEY_ESCAPE,true)
	game.key(KEY_ESCAPE,false)
	check(game.screen=="pause","键盘暂停")
	game.enter("home")
