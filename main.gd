extends Node3D

const Battle = preload("res://battle.gd")
const Legion = preload("res://legion.gd")
const Director = preload("res://director.gd")
const Landscape = preload("res://world.gd")
const Soundtrack = preload("res://score.gd")
const Overlay = preload("res://overlay.gd")
const Build = preload("res://builds/build.gd")
const BuildPanel = preload("res://builds/build_panel.gd")
const NAMES = ["刘备", "关羽", "张飞", "赵云"]
const WEAPONS = ["雌雄双剑", "青龙偃月刀", "丈八蛇矛", "龙胆亮银枪"]
const MISSIONS = ["汜水关", "虎牢关", "千里走单骑", "长坂坡"]
const OBJECTIVES = ["夺烽台，冲车破关，斩华雄", "两翼破阵，夺旗单挑吕布", "过五关斩六将，抵渡口", "七进七出，再渡长坂桥"]
const YEARS = ["初平元年","初平元年","建安五年","建安十三年"]
const BRIEFS = [
	"雄关当道，先夺山头烽火，引冲车直抵城下。",
	"择东路断骑兵或西路止箭雨，迂回破营，逼吕布出阵。",
	"挂印封金，越五关，向黄河古渡疾行。",
	"乱军之中七次折返，夺旗破阵，归师桥头。"
]
const FORGES = ["锋刃  攻击 +9%", "磐石  气血 +115", "战意  蓄能加速"]
const LABELS = ["前进", "后退", "左移", "右移", "轻攻", "重击", "闪避", "格挡", "无双", "锁定", "清锁"]
const DEFAULTS = {"up": KEY_W, "down": KEY_S, "left": KEY_A, "right": KEY_D, "light": KEY_J,
	"heavy": KEY_K, "dodge": KEY_SPACE, "guard": KEY_L, "musou": KEY_U, "lock": KEY_Q, "clear": KEY_E}
const MENUS = {
	"home": ["开始战役", "继续", "设置", "退出"],
	"stage": MISSIONS + ["返回主菜单"],
	"hero": NAMES + ["返回战役选择"],
	"settings": ["画面品质", "整体音量", "键位设置", "返回"],
	"pause": ["继续战斗", "设置", "重新挑战", "保存并返回主菜单"],
	"win": ["下一战役", "再战一次", "战役选择", "返回主菜单"],
	"lose": ["重新挑战", "战役选择", "返回主菜单"]
}

var b: Battle
var field := Landscape.new()
var camera := Director.new()
var army: Legion
var ui := Overlay.new()
var panel := BuildPanel.new()
var music := Soundtrack.new()
var screen := "home"
var selected := 0
var mission := 0
var general := 1
var back := "home"
var waiting := false
var clock := 0.0
var finale := 0.0
var reward := 0
var data := {"xp": [0,0,0,0], "records": ["","","",""], "high": true, "volume": 7, "keys": DEFAULTS.duplicate(),
	"last": -1, "general": 1, "forge": [0,0,0,0], "battle": {}}
var migrated := false
var keys: Dictionary
var held := {}
var tapped := {}
var save_path := "user://campaign.dat"
var replay
var headless := false
var _world := -1
var _save_timer := 0.0
var _left := false
var _right := false
var save_ok := true
var exiting := false

func _ready():
	get_tree().auto_accept_quit = false
	headless = DisplayServer.get_name() == "headless"
	var args := OS.get_cmdline_user_args()
	if "test" in args or "replay" in args:
		save_path = "user://test_campaign.dat" if "test" in args else "user://replay.dat"
		replay = load("res://playtest.gd").new()
		replay.full = "test" in args
	else:
		load_profile()
	Build.normalize(data)
	keys = data.keys
	volume()
	add_child(field)
	add_child(camera)
	add_child(music)
	add_child(ui)
	add_child(panel)
	panel.closed.connect(_build_closed)
	ui.game = self
	camera.current = true
	preview()

func load_profile():
	if not FileAccess.file_exists(save_path):
		return
	var file := FileAccess.open(save_path,FileAccess.READ)
	if file:
		var profile = file.get_var(false)
		if profile is Dictionary and profile.has_all(["xp","records","high","volume","keys","last","general","forge","battle"]):
			data = profile
			while data.xp.size() < NAMES.size():
				data.xp.append(0)
				data.forge.append(0)
			# 旧关卡空间与目标已替换，保留个人成长、装备、设置、原战绩备份。
			if data.records.size() != MISSIONS.size() or (not data.battle.is_empty() and not data.battle.has("campaign")):
				data.legacy_records = data.records
				data.records = ["","","",""]
				data.battle = {}
				migrated = true
			Build.normalize(data)
			keys = data.keys

func save_profile():
	var file := FileAccess.open(save_path+".tmp",FileAccess.WRITE)
	save_ok = file != null
	if file:
		file.store_var(data)
		file.flush()
		save_ok = file.get_error() == OK
		file.close()
		if save_ok:
			save_ok = DirAccess.rename_absolute(save_path+".tmp",save_path) == OK

func checkpoint():
	if screen == "battle" or screen == "pause":
		data.last = b.stage
		data.general = b.hero
		data.battle = b.snapshot()
		save_profile()
		_save_timer = 15

func volume():
	AudioServer.set_bus_volume_db(0,linear_to_db(maxf(0.001,data.volume/10.0)))
	AudioServer.set_bus_mute(0,data.volume == 0)

func level(i: int) -> int:
	return mini(10,1+int(data.xp[i]/100.0))

func _build(stage: int, who: int):
	b = Battle.new(stage,who,level(who),data.forge[who])
	Build.apply(b,data)
	if not headless:
		if _world != stage:
			field.build(stage,data.high)
			_world = stage
		b.obstacles = field.obstacles
		b.breached.connect(func():
			field.breach()
			_world = -1
		)
		if army:
			remove_child(army)
			army.queue_free()
		army = Legion.new()
		add_child(army)
		army.build(b)
		army.high = data.high
	b.sound.connect(music.fx)

func preview():
	_build(mission,general)
	camera.portrait(b,clock,screen == "hero")

func open_build():
	enter("build")
	panel.open(data,general)

func _build_closed(applied: bool):
	if applied:
		save_profile()
	enter("hero",general)

func enter(mode: String, cursor := 0):
	screen = mode
	selected = cursor
	waiting = false
	held.clear()
	tapped.clear()
	_left = false
	_right = false
	if not headless and not replay:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if mode == "battle" else Input.MOUSE_MODE_VISIBLE
	if mode in ["home","stage","hero"]:
		music.battle(false)
		preview()
	elif mode == "battle":
		music.battle(true)
	elif mode == "pause":
		checkpoint()

func start(resume := false):
	if not headless:
		ui.dissolve()
	if resume:
		mission = data.last
		general = data.general
	_build(mission,general)
	if resume and not data.battle.is_empty():
		b.restore(data.battle)
	migrated = false
	camera.begin(b,resume)
	finale = 0
	enter("battle")
	checkpoint()

func choices() -> Array:
	return LABELS + ["恢复默认","返回"] if screen == "bindings" else MENUS.get(screen,[])

func choose(i: int):
	if i < 0 or i >= choices().size() or selected == i or waiting:
		return
	selected = i
	music.fx("ui")
	if screen == "stage" and i < MISSIONS.size():
		mission = i
		preview()
	if screen == "hero" and i < NAMES.size():
		general = i
		preview()

func accept(direction := 1):
	music.fx("ui")
	match screen:
		"home":
			match selected:
				0: enter("stage",mission)
				1:
					if data.last >= 0:
						start(true)
				2:
					back = "home"
					enter("settings")
				3: quit_game()
		"stage":
			if selected == MISSIONS.size():
				enter("home")
			else:
				mission = selected
				enter("hero",general)
		"hero":
			if selected == NAMES.size():
				enter("stage",mission)
			else:
				general = selected
				start()
		"pause":
			match selected:
				0: enter("battle")
				1:
					back = "pause"
					enter("settings")
				2: start()
				3:
					checkpoint()
					enter("home")
		"win":
			match selected:
				0:
					mission = (mission + 1) % MISSIONS.size()
					enter("hero",general)
				1: start()
				2: enter("stage",mission)
				3: enter("home")
		"lose":
			match selected:
				0: start()
				1: enter("stage",mission)
				2: enter("home")
		"settings":
			match selected:
				0:
					data.high = not data.high
					if not headless:
						field.quality(data.high)
						army.high = data.high
				1:
					data.volume = posmod(data.volume+direction,11)
					volume()
				2: enter("bindings")
				3: enter(back)
			save_profile()
		"bindings":
			if selected == LABELS.size():
				data.keys = DEFAULTS.duplicate()
				keys = data.keys
				save_profile()
			elif selected == LABELS.size()+1:
				enter("settings",2)
			else:
				waiting = true

func cancel():
	match screen:
		"battle": enter("pause")
		"pause": enter("battle")
		"stage": enter("home")
		"hero","lose","win": enter("stage",mission)
		"settings": enter(back)
		"bindings": enter("settings",2)

func key(code: int, pressed: bool):
	if waiting and pressed:
		if code != KEY_ESCAPE:
			var id: String = DEFAULTS.keys()[selected]
			var existing = keys.find_key(code)
			if existing:
				keys[existing] = keys[id]
			keys[id] = code
			save_profile()
		waiting = false
		return
	if pressed and code == KEY_ESCAPE:
		cancel()
	elif screen == "battle":
		var cmd = keys.find_key(code)
		if cmd:
			button(cmd,pressed)
		elif code in [KEY_LEFT,KEY_RIGHT]:
			if code == KEY_LEFT:
				_left = pressed
			else:
				_right = pressed
	elif pressed and choices().size():
		if code in [KEY_W, KEY_UP, KEY_S, KEY_DOWN]:
			var change := -1 if code in [KEY_W,KEY_UP] else 1
			choose(posmod(selected + change,choices().size()))
		elif code in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			accept()
		elif screen == "hero" and code == KEY_B:
			open_build()
		elif screen == "hero" and selected < NAMES.size() and code in [KEY_LEFT,KEY_RIGHT]:
			data.forge[selected] = posmod(data.forge[selected]+(1 if code == KEY_RIGHT else -1),3)
			save_profile()
			music.fx("ui")
		elif screen == "settings" and selected < 2 and code in [KEY_LEFT,KEY_RIGHT]:
			accept(1 if code == KEY_RIGHT else -1)

func button(cmd: String, pressed: bool):
	if pressed:
		held[cmd] = true
		tapped[cmd] = true
	else:
		held.erase(cmd)

func _input(e: InputEvent):
	if replay or screen == "build":
		return
	if e is InputEventKey and not e.echo:
		key(e.keycode,e.pressed)
	elif screen == "battle":
		if e is InputEventMouseMotion:
			camera.orbit(e.relative)
		elif e is InputEventMouseButton:
			match e.button_index:
				MOUSE_BUTTON_LEFT: button("light",e.pressed)
				MOUSE_BUTTON_RIGHT: button("heavy",e.pressed)
				MOUSE_BUTTON_MIDDLE: button("lock",e.pressed)
				MOUSE_BUTTON_WHEEL_DOWN: camera.zoom = minf(1.48,camera.zoom+0.08)
				MOUSE_BUTTON_WHEEL_UP: camera.zoom = maxf(0.67,camera.zoom-0.08)
	elif e is InputEventMouseMotion or e is InputEventMouseButton:
		if screen == "hero" and ui.BUILD_BOX.has_point(e.position):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				open_build()
			return
		var i := ui.hit(e.position)
		if i >= 0 and not waiting:
			choose(i)
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				accept(-1 if screen == "settings" and e.position.x < 290 else 1)

func _notification(what: int):
	if replay:
		return
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		checkpoint()
		quit_game()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT and screen == "battle":
		enter("pause")

func quit_game(code := 0):
	if exiting:
		return
	exiting = true
	set_process(false)
	set_process_input(false)
	music.silence()
	# 留出混音线程释放当前声部的时间。
	if not headless:
		await get_tree().create_timer(0.16).timeout
	get_tree().quit(code)

func settle():
	camera.end_shot(b)
	enter("end")
	music.battle(false)
	music.fx(b.result)
	data.battle = {}
	if b.result == "win":
		reward = 100 + mini(75,b.kills / 3)
		data.xp[general] += reward
		var best: String = data.records[mission]
		if best == "" or "SABC".find(b.grade()) < "SABC".find(best):
			data.records[mission] = b.grade()
		data.last = (mission + 1) % MISSIONS.size()
	save_profile()

func _process(delta: float):
	if replay:
		replay.drive(self)
	var dt := minf(delta,0.12)
	if screen == "pause" or (screen in ["settings","bindings"] and back == "pause"):
		ui.queue_redraw()
		return
	clock += dt
	if screen == "battle":
		camera.yaw += (int(_left)-int(_right)) * dt * 2.5
		var move := Vector3(int(held.has("right"))-int(held.has("left")),0,int(held.has("down"))-int(held.has("up")))
		move = move.normalized().rotated(Vector3.UP,camera.yaw)
		# 分步推进，低帧率下也不穿过闪避判定与箭矢。
		var count := ceili(dt * 60)
		for i in count:
			b.advance(dt/count,move,held,tapped)
			tapped.clear()
		music.duel(b.campaign.duel)
		camera.follow(b,dt)
		_save_timer -= dt
		if b.result != "":
			settle()
		elif _save_timer <= 0:
			checkpoint()
	elif screen in ["end","win","lose"]:
		finale += dt
		camera.epilogue(b,dt,finale)
		if screen == "end" and finale > 2.28:
			enter(b.result)
	elif screen == "stage":
		camera.campaign_view(b,clock)
	else:
		camera.portrait(b,clock,screen in ["hero","build"])
	if not headless:
		field.tick(clock,dt,b)
		army.draw_army(clock,dt,camera,screen not in ["battle","end","win","lose"],finale)
		ui.queue_redraw()
