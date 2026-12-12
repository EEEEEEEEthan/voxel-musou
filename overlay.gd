extends Control

const INK = Color("11151d")
const GOLD = Color("ffd37b")
const WHITE = Color("fff3d9")
const MUTED = Color("c8bca7")
const RED = Color("c03629")
const JADE = Color("6cfbd7")
const PLATE = Color(0.045,0.062,0.082,0.86)
const ROMAN = ["I","II","III"]
const HEADINGS = {"stage":"选择战役", "hero":"选择武将", "pause":"暂 停", "settings":"设 置",
	"bindings":"键位设置","win":"战役大捷","lose":"武将阵亡"}
const SUB = {"stage":"CAMPAIGNS", "hero":"GENERALS", "pause":"PAUSED", "settings":"OPTIONS",
	"bindings":"CONTROLS","win":"VICTORY","lose":"DEFEAT"}
var font := SystemFont.new()
var bold := SystemFont.new()
var game
var fade := GradientTexture2D.new()
var transition: ImageTexture
var transition_time := 0.0

func dissolve():
	var image := get_viewport().get_texture().get_image()
	if image and not image.is_empty():
		transition = ImageTexture.create_from_image(image)
		transition_time = game.clock

func _ready():
	size = Vector2(1280,720)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for f in [font,bold]:
		f.font_names = PackedStringArray(["Noto Sans CJK SC","Microsoft YaHei","PingFang SC","WenQuanYi Micro Hei","Droid Sans Fallback","sans-serif"])
	bold.font_weight = 850
	fade.width = 512
	fade.height = 4
	fade.gradient = Gradient.new()
	fade.gradient.offsets = PackedFloat32Array([0.0,0.52,1.0])
	fade.gradient.colors = PackedColorArray([Color(INK,0.99),Color(INK,0.87),Color(INK,0)])

func text(s: String, x: float, y: float, px := 20, c := WHITE, strong := false, stroke := 0):
	var f := bold if strong else font
	var p := Vector2(roundf(x),roundf(y))
	if stroke:
		draw_string_outline(f,p,s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,stroke,Color(INK,0.88))
	draw_string(f,p,s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,c)

func mid(s: String,x: float,y: float,px: int,c := WHITE,stroke := 0):
	text(s,x-bold.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x*0.5,y,px,c,true,stroke)

func panel(x: float,y: float,w: float,h: float,c: Color, slant := 10.0):
	draw_colored_polygon(PackedVector2Array([Vector2(x+slant,y),Vector2(x+w,y),Vector2(x+w-slant,y+h),Vector2(x,y+h)]),c)

func bar(x: float,y: float,w: float,h: float,f: float,c: Color):
	panel(x,y,w,h,Color("10131b"),4)
	panel(x+2,y+2,w-4,h-4,Color("4f4950"),3)
	if f > 0.01:
		panel(x+2,y+2,(w-4)*f,h-4,c,3)
		panel(x+4,y+2,(w-6)*f,2,Color(WHITE,0.5),1)

func box(i: int) -> Rect2:
	var y: float = {"home":329,"stage":224,"hero":246,"settings":241,"bindings":118,
		"win":382,"lose":402,"pause":250}.get(game.screen,250)
	var spacing := 60.0
	if game.screen in ["stage","hero"]:
		spacing = 85
	elif game.screen == "bindings":
		spacing = 40
	return Rect2(82,y+i*spacing,433 if game.screen != "home" else 342,spacing-5)

func hit(pos: Vector2) -> int:
	for i in game.choices().size():
		if box(i).has_point(pos):
			return i
	return -1

func seal(p: Vector2, s: String):
	draw_rect(Rect2(p,Vector2(35,39)),RED)
	draw_rect(Rect2(p+Vector2(2,2),Vector2(31,35)),Color(WHITE,0.7),false,1)
	text(s,p.x+6,p.y+29,22,WHITE,true)

func _menu():
	var g = game
	var mode: String = g.screen
	if mode == "pause" or mode in ["settings","bindings"] and g.back == "pause":
		draw_rect(Rect2(0,0,1280,720),Color(INK,0.44))
	draw_texture_rect(fade,Rect2(0,0,848,720),false)
	var title := mode == "home"
	if title:
		text("东 汉 末 年    /    群 雄 战 记",88,134,17,GOLD,true)
		draw_line(Vector2(353,127),Vector2(492,127),GOLD,1.0)
		draw_set_transform(Vector2(78,239),-0.038)
		text("体素",0,0,99,WHITE,true,2)
		text("无双",199,0,99,GOLD,true,2)
		seal(Vector2(416,-75),"汉")
		draw_set_transform(Vector2.ZERO)
		text("V O X E L    /    M U S O U",90,278,19,MUTED,true)
	else:
		var top := 73 if mode == "bindings" else 117
		seal(Vector2(86,top-34),"战")
		text(HEADINGS[mode],137,top,48,GOLD,true)
		text(SUB[mode],368,top-2,17,MUTED,true)
		draw_line(Vector2(86,top+23),Vector2(502,top+23),Color(GOLD,0.7),1)
		match mode:
			"hero":
				text(ROMAN[g.mission]+"    /    "+g.MISSIONS[g.mission],88,193,25,WHITE,true)
			"stage":
				text("已平定   %d  /  3"% (3-g.data.records.count("")),88,189,19)
			"settings":
				text("左右键调整   ·   自动保存",88,197,18,MUTED)
			"pause":
				text(g.MISSIONS[g.mission]+"    /    "+g.OBJECTIVES[g.mission],88,197,20)
			"win","lose": _summary()
	var options: Array = g.choices()
	for i in options.size():
		var box_rect := box(i)
		var x := box_rect.position.x
		var y := box_rect.position.y
		var h := box_rect.size.y
		var focus: bool = g.selected == i
		var dim: bool = title and i == 1 and g.data.last < 0
		var c := INK if focus else (Color("8b8c89") if dim else WHITE)
		if focus:
			panel(x-7,y,box_rect.size.x+12,h,GOLD,11)
			panel(x-15,y,7,h,RED,3)
		else:
			panel(x,y,box_rect.size.x,h,Color(INK,0.34))
		var detail := mode in ["hero","stage"] and i < 3
		var label: String = options[i]
		if mode == "stage" and i < 3:
			label = ROMAN[i]+"   "+label
		var baseline := y+32 if detail else y+h/2.0+8
		text(label,x+26,baseline,19 if mode == "bindings" else 24,c,true)
		if detail:
			var sub: String = g.OBJECTIVES[i] if mode == "stage" else g.WEAPONS[i]+"   ·   "+["迅捷","横扫","强攻"][i]
			var value: String = g.data.records[i] if mode == "stage" else "Lv. %d"%g.level(i)
			text(sub,x+27,y+61,16,c)
			text(value,x+324,y+47,23,c,true)
		elif title and i == 1 and not dim:
			text(g.MISSIONS[g.data.last],x+183,baseline-1,17,c)
		elif mode == "settings" and i < 2:
			var opt: String = ("精细" if g.data.high else "流畅") if i == 0 else str(g.data.volume*10)+" %"
			mid("‹   "+opt+"   ›",x+340,baseline,21,c)
		elif mode == "bindings" and i < g.LABELS.size():
			var key_name := OS.get_keycode_string(g.keys[g.DEFAULTS.keys()[i]])
			text("按下新键…" if focus and g.waiting else key_name,x+270,baseline,18,c,true)
		elif focus:
			text("›",x+box_rect.size.x-43,baseline+1,29,INK,true)
	if mode == "hero":
		text("← →   锻造    /    "+g.FORGES[g.data.forge[g.general]],88,606,18,GOLD)
		text("二级   回春     /     三级   无双扩域",88,634,16,MUTED)
	if mode == "bindings":
		text("鼠标左 / 右键轻重攻   ·   中键锁定   ·   滚轮调距",87,663,15,MUTED)
	else:
		text("↑ ↓  选择      Enter  确认"+("      Esc  返回" if not title else ""),88,668,17,MUTED)
	if title:
		text("第一卷    ·    山 河 如 焰",1024,668,17,WHITE,true,4)

func _summary():
	var b = game.b
	text(game.MISSIONS[b.stage]+"    /    "+game.NAMES[b.hero],88,181,23,WHITE,true)
	text("斩杀   %d       连击   %d       用时   %d 秒"%[b.kills,b.record,b.elapsed],88,224,18)
	var status := "后营失守" if b.camp_lost else ("溃退" if b.routed else "接战中")
	text("友军   %d / 96    ·    %s"%[b.friends,status],88,259,18,MUTED)
	if b.result == "win":
		text("战功  +%d    /    Lv. %d"%[game.reward,game.level(b.hero)],88,302,22,GOLD,true)
		var bonus := "回春已解锁" if b.level == 1 else ("扩域已解锁" if b.level == 2 else "武器精进")
		text(game.WEAPONS[b.hero]+"    ·    "+bonus,88,336,17,JADE)
		text(b.grade(),420,326,78,GOLD,true,2)
		if not game.data.records.has(""):
			mid("三 战 全 捷    /    山 河 一 统",918,625,26,GOLD,5)
	else:
		text("武将阵亡，整军再战。",88,318,22,GOLD)

func _radar():
	var b = game.b
	var c := Vector2(1159,118)
	draw_circle(c,84,PLATE)
	draw_arc(c,83,0,TAU,64,GOLD,1.6,true)
	draw_arc(c,46,0,TAU,64,Color(WHITE,0.15),1,true)
	var angle: float = game.camera.yaw
	var origin := Vector2(b.player.x,b.player.z)
	for i in range(0,b.units.size(),3):
		var u = b.units[i]
		if u.hp <= 0:
			continue
		var d := (Vector2(u.pos.x,u.pos.z)-origin).rotated(angle)*1.45
		if d.length_squared() < 78*78:
			draw_rect(Rect2(c+d,Vector2(3,3)),JADE if u.kind == 4 else Color("f4523a"))
	var p: Vector3 = b.goal()
	var marker := (Vector2(p.x,p.z)-origin).rotated(angle)*1.45
	draw_circle(c+marker.limit_length(76),6,GOLD)
	draw_colored_polygon([c+Vector2(0,-9),c+Vector2(6,6),c+Vector2(0,3),c+Vector2(-6,6)],WHITE)
	var north := c+Vector2.UP.rotated(angle)*92
	mid("北",north.x,north.y+5,14,GOLD,3)

func _target(p: Vector3, caption: String, locked: bool):
	var cam = game.camera
	var where: Vector2 = cam.unproject_position(p)
	if cam.is_position_behind(p):
		where.x = 70 if where.x > 640 else 1210
	where.y = clampf(where.y,128,524)
	where.x = clampf(where.x,87,1189)
	if locked:
		draw_arc(where,16,0,TAU,24,WHITE,2,true)
	else:
		mid(caption,where.x,where.y-18,17,GOLD,5)
		var diamond := PackedVector2Array([where+Vector2.UP*9,where+Vector2.RIGHT*8,where+Vector2.DOWN*9,where+Vector2.LEFT*8,where+Vector2.UP*9])
		draw_polyline(diamond,INK,6)
		draw_polyline(diamond,GOLD,3)

func _hud():
	var g = game
	var b = g.b
	var mode: int = b.stage
	if b.impact > 0:
		draw_rect(Rect2(0,0,1280,720),Color(RED,b.impact*0.16))
	if b.blast > 0.1 or b.finish > 0:
		var h := minf(34,maxf(b.blast,b.finish)*100)
		draw_rect(Rect2(0,0,1280,h),INK)
		draw_rect(Rect2(0,720-h,1280,h),INK)
		if b.blast > 0.31:
			panel(35,181,196,62,PLATE)
			panel(35,181,7,62,GOLD,3)
			mid(["双 龙 破","青 龙 啸","裂 地 吼"][b.hero],133,224,32,GOLD)
	panel(33,44,305,68,PLATE)
	panel(35,44,7,68,RED,3)
	text(g.MISSIONS[mode],60,71,21,GOLD,true)
	var target: String = g.OBJECTIVES[mode]
	if mode == 0:
		target = ["摧毁西楼","摧毁东楼","攻破城门"][b.point]
	elif mode == 2:
		target = "占领%s   ·   %d%%"%["前哨" if b.point == 0 else "中军",b.capture*100/b.CAPTURE]
		if b.contested:
			target += "   争夺中"
	text(target,60,98,17)
	var friend_state := "失守" if b.camp_lost else ("溃退" if b.routed else "交战")
	text("友军  %d / 96    ·    %s"%[b.friends,friend_state],49,139,17,WHITE,true,4)
	if mode == 0:
		bar(51,108,270,9,b.gate/b.GATE_HP if b.point == 2 else b.towers[b.point]/b.TOWER_HP,GOLD)
	if mode == 1 or (b.boss.hp > 0 and b.player.distance_to(b.boss.pos) < 19):
		mid("敌 将    /    玄 甲 督 军",640,59,18,WHITE,5)
		bar(460,69,360,13,b.boss.hp/b.enemy_hp,Color("ed4739"))
	var goal: Vector3 = b.goal()
	if goal.distance_to(b.player) > 6:
		_target(goal + Vector3.UP*(3.6 if mode == 1 else 6.8),"%d m"%ceili(goal.distance_to(b.player)),false)
	if b.lock >= 0:
		_target(b.units[b.lock].pos+Vector3.UP*1.65,"",true)
	_radar()
	if b.notice_time > 0:
		mid(b.notice,640,558,22,GOLD,5)
	if b.hits > 1 and b._hits_time > 0:
		text("%d"%b.hits,53,338,48,GOLD,true,6)
		text("连  击",59,366,20,WHITE,true,5)
	panel(29,568,348,91,PLATE,14)
	seal(Vector2(55,591),g.NAMES[b.hero].substr(0,1))
	text(g.NAMES[b.hero]+"   Lv. %d"%b.level,109,595,20,WHITE,true)
	text("%d / %d"%[ceili(b.hp),b.max_hp],256,594,16)
	bar(101,603,250,17,b.hp/b.max_hp,JADE)
	bar(101,625,250,13,b.rage/100.0,GOLD)
	text("无双",55,648,14,GOLD,true)
	if b.rage >= 100:
		text("[%s]  无双就绪"%OS.get_keycode_string(g.keys.musou),106,655,16,GOLD,true,3)
	text("%04d"%b.kills,1024,639,58,GOLD,true,6)
	text("斩",1195,638,32,WHITE,true,5)
	var hints := ""
	for i in range(4,g.LABELS.size()):
		hints += OS.get_keycode_string(g.keys[g.DEFAULTS.keys()[i]])+" "+g.LABELS[i]+"    "
	mid(hints+"Esc 暂停",640,697,15,WHITE,4)

func _draw():
	if not game or not game.b:
		return
	modulate.a = 1.0
	if game.screen == "battle":
		_hud()
		if transition:
			var k := smoothstep(0.0,0.38,game.clock-transition_time)
			draw_texture_rect(transition,Rect2(0,0,1280,720),false,Color(Color.WHITE,1-k))
			if k == 1:
				transition = null
	elif game.screen != "end":
		if game.screen in ["win","lose"]:
			modulate.a = smoothstep(2.26,2.56,game.finale)
		_menu()
	elif game.finale < 0.25:
		modulate.a = 1-smoothstep(0,0.25,game.finale)
		_hud()
	else:
		modulate.a = smoothstep(0.25,0.49,game.finale)*(1-smoothstep(2.03,2.28,game.finale))
		var h := 49.0*sin(PI*clampf(game.finale/2.28,0,1))
		draw_rect(Rect2(0,0,1280,h),INK)
		draw_rect(Rect2(0,720-h,1280,h),INK)
		if game.finale > 0.24:
			mid("关 城 已 破" if game.b.stage == 0 and game.b.result == "win" else ("战 役 大 捷" if game.b.result == "win" else "武 将 阵 亡"),640,563,42,GOLD,8)
	if not game.save_ok:
		mid("本地存档写入失败",640,35,18,WHITE,5)
