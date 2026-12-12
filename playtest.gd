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
	var b = g.Battle.new(2,1,1)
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
	check(b.hp == b.max_hp and b.units[1].stun > 0,"弹反与免伤")
	b.invincible = 0
	b.guard_time = 0.8
	b._incoming(b.units[1],15)
	check(b.hp == b.max_hp,"持续格挡")
	b.advance(0.016,Vector3.ZERO,{},{"lock":true})
	check(b.lock >= 0,"索敌")
	b.advance(0.016,Vector3.ZERO,{},{"clear":true})
	check(b.lock == -1,"解除锁定")
	b.advance(0.016,Vector3.FORWARD,{},{"dodge":true})
	check(b.invincible > 0,"闪避无敌帧")
	g.choose(2)
	g.accept()
	g.accept()
	g.choose(1)
	g.accept()
	g.choose(2)
	g.accept()
	g.choose(4)
	g.accept()
	press(g,KEY_H)
	g.load_profile()
	check(not g.data.high and g.data.volume == 8 and g.data.keys.light == KEY_H,"画质、音量、改键读档")
	g.keys = g.data.keys
	g.cancel()
	g.cancel()

func drive(g):
	frame += 1
	if frame == 1 and full:
		run_rules(g)
	if frame > 5400:
		push_error("测试超时")
		g.quit_game(1)
		return
	if not full and frame < 43:
		return
	if state != g.screen:
		state = g.screen
		step = 0
		print("F",frame," ",state," 关卡 ",g.mission," 斩杀 ",g.b.kills," 生命 ",int(g.b.hp)," 敌将 ",int(g.b.boss.hp))
	step += 1
	var b = g.b
	if g.army:
		max_visible = maxi(max_visible,g.army.visible_soldiers)
	if not full and state in ["battle","end","win"]:
		var forward: Vector3 = -g.camera.basis.z
		if not last_forward.is_zero_approx():
			peak_turn = maxf(peak_turn,rad_to_deg(forward.angle_to(last_forward)))
		last_forward = forward
	match state:
		"home":
			if full and fight == 1:
				g.load_profile()
				g.choose(1)
			press(g,KEY_ENTER)
			if full and fight == 1:
				check(is_equal_approx(paused_at,g.b.elapsed) and g.save_ok,"战中进度读取")
				fight = 2
		"stage":
			var stage := round_id if full else 1
			if step == 1:
				g.choose(stage)
			if step >= (1 if full else 26):
				press(g,KEY_ENTER)
		"hero":
			if step == 1:
				g.choose(round_id if full else 1)
			if step >= (1 if full else 28):
				press(g,KEY_ENTER)
		"pause":
			if step == 4:
				check(is_equal_approx(paused_at,b.elapsed),"暂停冻结")
				g.choose(3)
				g.accept()
		"battle":
			if step == 6 and not full and g.army:
				var in_view := 0
				for u in b.units:
					if u.kind != 5 and g.camera.is_position_in_frustum(u.pos+Vector3.UP):
						in_view += 1
				check(in_view >= 1000,"开场视锥内士兵 %d 名"%in_view)
			if step == 15 and not full and g.army:
				g.get_viewport().get_texture().get_image().save_png("user://battle.png")
			if full and fight == 0 and step == 69:
				paused_at = b.elapsed
				press(g,KEY_ESCAPE)
				fight = 1
				return
			if full and fight == 2:
				return
			if not full and step < 45:
				return
			if step%60 == 0:
				print("F",frame," pos ",b.player," KO ",b.kills," hp ",int(b.hp)," rage ",int(b.rage)," boss ",int(b.boss.hp)," gate ",int(b.gate))
			var diff: Vector3 = (b.goal() - b.player).rotated(Vector3.UP,-g.camera.yaw)
			var range_to_goal := diff.length()
			var walk := range_to_goal > (2.7 if b.stage == 1 else 2.0)
			change(g,"up",walk and diff.z < -1.8)
			change(g,"down",walk and diff.z > 1.8)
			change(g,"left",walk and diff.x < -1.7)
			change(g,"right",walk and diff.x > 1.7)
			change(g,"light",true)
			if b.stage == 1 and range_to_goal < 18 and b.lock == -1:
				press(g,g.keys.lock)
			if step == 60:
				press(g,g.keys.dodge)
			if b.rage >= 100 and ((b.stage != 1 and (b.stage != 0 or range_to_goal < 10)) or (b.stage == 1 and range_to_goal < 8 and (b.boss.hp < 336 or cast == 0))):
				press(g,g.keys.musou)
				cast += 1
			elif step % 52 == 0 and b.action != "musou":
				press(g,g.keys.heavy)
		"lose":
			check(full and fight == 2 and b.hp == 0,"实战阵亡与重试")
			if not full or fight != 2:
				g.quit_game(1)
			fight = 3
			g.accept()
		"win":
			if not full:
				if step == 28 and g.army:
					g.get_viewport().get_texture().get_image().save_png("user://victory.png")
				if step == 65:
					check(peak_turn < 15,"战斗至结算最大单帧转角 %.2f 度"%peak_turn)
					print("预告结束: ",frame," 帧，最大提交士兵数 ",max_visible,"，无双 ",cast)
					g.quit_game(1 if failures else 0)
				return
			check(g.data.records[round_id] != "" and g.level(round_id) >= 2,"目标达成、结算和升级 "+str(round_id))
			round_id += 1
			g.choose(2)
			g.accept()
			check(g.screen == "stage","战役回流")
			if round_id >= 3:
				g.load_profile()
				check(not g.data.records.has(""),"三战通关记录持久化")
				print("TEST COMPLETE failures=",failures)
				g.quit_game(1 if failures else 0)
