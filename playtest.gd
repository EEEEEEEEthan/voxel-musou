extends RefCounted

## 使用独立存档和正式输入入口。预告模式不会改写战斗数据。
var full := false
var frame := 0
var fight := 0
var state := ""
var round_id := 0
var step := 0
var paused_at := 0.0
var failures := 0
var cast := 0
var max_visible := 0
var last_forward := Vector3.ZERO
var peak_turn := 0.0
var captured := false
var inspected_build := false
var west := false
var last_checkpoint := -1
var previous_position := Vector3.ZERO
var detour := 0
var walk_frames := 0
var baseline_hp := 0.0
var cast_frame := -120
var travels := 0.0
var defenses := 0

func check(ok: bool, caption: String):
	if not ok:
		failures += 1
		push_error("FAIL: "+caption)
	else:
		print("PASS: ",caption)

func press(g, code: int):
	g.key(code,true)
	g.key(code,false)

func change(g, action: String, down: bool):
	if g.held.has(action) != down:
		g.key(g.keys[action],down)

func run_rules(g):
	var initial: Dictionary = g.data.duplicate(true)
	g.data.xp=[100,304,151]
	g.data.forge=[2,1,0]
	g.data.records=["S","B","A"]
	g.data.battle={"hp":125}
	g.data.erase("builds")
	g.save_profile()
	g.load_profile()
	check(g.migrated and g.data.xp==[100,304,151,0] and g.data.forge==[2,1,0,0] and g.data.legacy_records==["S","B","A"] and g.data.battle.is_empty() and g.data.builds.size()==4,"旧版存档继承成长并重建四场战役")
	g.data=initial
	g.keys=g.data.keys
	g.migrated=false
	var b = g.Battle.new(0,1,1)
	for i in range(b.ENEMIES,b.ENEMIES+b.ALLIES):
		b._damage(b.units[i],999,Vector3.ZERO,false)
	b._camp_clock = 8.1
	b.advance(0.016,Vector3.ZERO,{}, {})
	check(b.friends == 0 and b.camp_lost and b.routed and b.result == "","友军全灭、溃退、失守不判负")
	b.hp = 0
	b.advance(0.016,Vector3.ZERO,{}, {})
	check(b.result == "lose","仅阵亡失败")
	b = g.Battle.new(0,2,1)
	b.advance(0.016,Vector3.ZERO,{"guard":true},{})
	b._incoming(b.units[1],15)
	check(b.hp == b.max_hp and b.units[1].stun > 0 and b.parries>0 and b.closeup>0,"弹反与免伤")
	b = g.Battle.new(0,2,1)
	b.advance(0.016,Vector3.ZERO,{"guard":true},{})
	b.invincible = 0
	b.guard_time = 0.8
	b._incoming(b.units[1],15)
	check(b.hp == b.max_hp,"持续格挡")
	b.units[3].officer="敌将"
	b.units[3].pos = b.player + Vector3.FORWARD*4
	b.advance(0.016,Vector3.ZERO,{},{"lock":true})
	check(b.lock >= 0,"索敌")
	b.advance(0.016,Vector3.ZERO,{},{"clear":true})
	check(b.lock == -1,"解除锁定")
	b.advance(0.016,Vector3.FORWARD,{},{"dodge":true})
	check(b.invincible>0 and b.perfects==0,"空闪有无敌帧，但不触发精闪")
	b._incoming(b.units[3],24)
	check(b.perfects==1 and b.counter_time>0 and b.precision=="evade","命中时精准闪避")
	g.choose(2)
	g.accept()
	g.accept()
	g.choose(1)
	g.accept()
	g.choose(3)
	g.accept()
	g.choose(4)
	g.accept()
	press(g,KEY_H)
	g.load_profile()
	check(not g.data.high and g.data.volume == 8 and g.data.keys.light == KEY_H and g.data.pads.has("musou") and g.data.deadzone > 0,"画质、音量、改键读档")
	g.keys = g.data.keys
	g.pads = g.data.pads
	g.cancel()
	g.cancel()

func drive(g):
	frame += 1
	if frame == 1 and not full:
		west="west" in OS.get_cmdline_user_args()
		for arg in OS.get_cmdline_user_args():
			if arg.is_valid_int():
				round_id = clampi(arg.to_int(),0,3)
	if frame == 1 and full:
		run_rules(g)
	if frame > (90000 if full else 16000):
		push_error("测试超时")
		g.quit_game(1)
		return
	if not full and frame < 31:
		return
	if state != g.screen:
		state = g.screen
		step = 0
		if g.b:
			print("F",frame," ",state," 关卡 ",g.mission," 斩杀 ",g.b.kills," 生命 ",int(g.b.hp)," 敌将 ",int(g.b.boss.hp))
	step += 1
	var b = g.b
	if g.army:
		max_visible = maxi(max_visible,g.army.visible_soldiers)
	if not full and state in ["battle","end","win"]:
		var forward: Vector3 = -g.camera.basis.z
		if not last_forward.is_zero_approx() and not (b.burst_time>0 and b.burst_time<=b.FREEZE):
			peak_turn = maxf(peak_turn,rad_to_deg(forward.angle_to(last_forward)))
		last_forward = forward
	match state:
		"home":
			if full and fight == 1:
				g.load_profile()
				g.choose(1)
			press(g,KEY_ENTER)
			if full and fight == 1:
				check(is_equal_approx(paused_at,g.b.elapsed) and g.save_ok and g.b.build.loadout.style==2 and g.b.max_hp==440,"战中进度与兵法读取")
				fight = 2
		"stage":
			if step == 1:
				g.choose(round_id)
			if step == 23 and not full and not g.headless:
				g.get_viewport().get_texture().get_image().save_png("user://campaign.png")
			if step >= (1 if full else 47):
				press(g,KEY_ENTER)
		"hero":
			if step == 1:
				g.choose(round_id if full else [1,1,1,3][round_id])
			if not inspected_build and step >= (1 if full else 24):
				inspected_build = true
				press(g,KEY_B)
			elif inspected_build and step >= (1 if full else 20):
				press(g,KEY_ENTER)
		"build":
			if step == 1:
				g.panel.key(KEY_2)
				g.panel.key(KEY_RIGHT)
				g.panel.key(KEY_DOWN)
				g.panel.key(KEY_RIGHT)
				g.panel.key(KEY_DOWN)
				g.panel.key(KEY_RIGHT)
			if step == 24 and not full and g.army:
				g.get_viewport().get_texture().get_image().save_png("user://build.png")
			if step == (2 if full else 48):
				g.panel.key(KEY_ENTER)
				check(g.screen=="hero" and g.data.builds[g.general].style==2 and g.b.max_hp>g.Battle.new(g.mission,g.general,g.level(g.general)).max_hp,"战前构筑保存并生效")
		"pause":
			if step == 4:
				check(is_equal_approx(paused_at,b.elapsed),"暂停冻结")
				g.choose(3)
				g.accept()
		"battle":
			if not full and b.parries+b.perfects > defenses:
				defenses = b.parries+b.perfects
				print("F",frame," 防反 ",b.precision," 进度 ",b.point)
			if step==1:
				baseline_hp = b.hp
				previous_position = b.player
				last_checkpoint = -1
				travels = 0
			if step == 15 and not full and g.army:
				var in_view := 0
				for u in b.units:
					if u.kind != 5 and g.camera.is_position_in_frustum(u.pos+Vector3.UP):
						in_view += 1
				print("开场视锥内士兵 ",in_view)
			if not full and not captured and g.army and b.blast > 0.25 and b.blast<0.52:
				g.get_viewport().get_texture().get_image().save_png("user://combat.png")
				captured = true
			if full and fight == 0 and step == 142:
				paused_at = b.elapsed
				press(g,KEY_ESCAPE)
				fight = 1
				return
			if full and fight == 2:
				if step%300==0:
					print("待机受击测试 ",step," hp ",b.hp)
				if step > 210 and b.hp==baseline_hp:
					_walk(g,b.goal()-b.player)
				return
			if not full and step < 35:
				return
			if b.point!=last_checkpoint or step%300==0:
				print("F",frame," ",b.point," ",b.campaign.objective," pos ",b.player," → ",b.goal()," KO ",b.kills," hp ",int(b.hp)," boss ",int(b.boss.hp)," 路线 ",b.campaign.flank)
				last_checkpoint = b.point
			_play(g)
		"lose":
			check(full and fight == 2 and b.hp == 0,"实战阵亡与重试")
			if not full or fight != 2:
				g.quit_game(1)
			fight = 3
			g.accept()
		"win":
			if step==1:
				print("CLEAR ",round_id," 用时 %.1f s 行程 %.1f m 斩杀 %d 弹反 %d 精闪 %d"%[b.play_time,travels,b.kills,b.parries,b.perfects])
				check(b.play_time>30,"战役通过完整推进而非开局直杀")
				if b.stage==1:
					check(b.campaign.flank==(-1 if west else 1) and b.point==5,"两翼择路、断粮、夺旗、单挑")
			if not full:
				if step == 28 and g.army:
					g.get_viewport().get_texture().get_image().save_png("user://victory.png")
				if step == 55:
					check(peak_turn < 15,"战斗至结算最大单帧转角 %.2f 度"%peak_turn)
					print("预告结束: ",frame," 帧，最大提交士兵数 ",max_visible,"，无双 ",cast)
					g.quit_game(1 if failures else 0)
				return
			check(g.data.records[round_id] != "" and g.level(round_id) >= 2,"目标达成、结算和升级 "+str(round_id))
			round_id += 1
			g.choose(2)
			g.accept()
			check(g.screen == "stage","战役回流")
			if round_id >= 4:
				g.load_profile()
				check(not g.data.records.has(""),"四战通关记录持久化")
				print("TEST COMPLETE failures=",failures)
				g.quit_game(1 if failures else 0)

func _walk(g, diff: Vector3):
	var relative := diff.slide(Vector3.UP).rotated(Vector3.UP,-g.camera.yaw)
	var near_boss: bool = g.b.campaign.boss_active and diff.length()<3.2
	var walk := relative.length()>1.6 and not near_boss
	if detour > 0:
		detour -= 1
		relative = relative.rotated(Vector3.UP,1.4)
	if walk and g.b.lock < 0 and detour<=0:
		var error := atan2(-relative.x,-relative.z)
		g.camera.orbit(Vector2(-clampf(error*0.18,-0.073,0.073)/0.003,0))
	var axis := relative.normalized()
	change(g,"up",walk and axis.z < -0.39)
	change(g,"down",walk and axis.z > 0.39)
	change(g,"left",walk and axis.x < -0.39)
	change(g,"right",walk and axis.x > 0.39)

func _play(g):
	var b = g.b
	var dist: float = previous_position.distance_to(b.player)
	travels += dist
	previous_position = b.player
	var delta: Vector3 = b.goal()-b.player
	if west and b.stage==1 and b.point==0 and b.player.x>=-4.5:
		delta=b.campaign.terrain.at(-22,-9)-b.player
	if dist < 0.045 and delta.length()>4 and b.action not in ["musou","guard","parry"]:
		walk_frames += 1
		if walk_frames>26:
			detour = 19
			walk_frames = 0
	else:
		walk_frames = 0
	_walk(g,delta)
	if b.campaign.boss_active and b.boss.hp>0 and b.boss.pos.distance_to(b.player)<14:
		if b.lock==-1:
			press(g,g.keys.lock)
	elif b.lock>=0:
		press(g,g.keys.clear)
	var danger := false
	for u in b.threats:
		if u.wind>0 and u.wind<0.145 and u.kind!=2 and u.pos.distance_to(b.player)<u.range_of_attack():
			danger = true
			break
	if danger and b.action not in ["parry","dodge","musou","counter"] and b.invincible<=0:
		if b.evade_cd<=0 and b.perfects<=b.parries and not b.campaign.duel:
			press(g,g.keys.dodge)
			return
		change(g,"guard",true)
		return
	change(g,"guard",false)
	if b.counter_time>0 and b.action!="counter":
		press(g,g.keys.heavy)
		return
	change(g,"light",true)
	if b.rage>=100 and frame-cast_frame>120 and (not b.campaign.boss_active or delta.length()<8):
		press(g,g.keys.musou)
		cast += 1
		cast_frame = frame
	elif b.action=="light" and b.combo>=2+(cast%3) and b.progress>0.67:
		press(g,g.keys.heavy)
