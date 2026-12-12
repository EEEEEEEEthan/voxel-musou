extends Control

const INK = Color("11151d")
const GOLD = Color("ffd37b")
const WHITE = Color("fff3d9")
const MUTED = Color("c8bca7")
const RED = Color("c03629")
const JADE = Color("6cfbd7")
const PLATE = Color(0.045,0.062,0.082,0.86)
const ROMAN = ["I","II","III","IV"]
const BUILD_BOX = Rect2(561,554,630,86)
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
	var y: float = {"home":329,"stage":211,"hero":207,"settings":211,"bindings":118,
		"win":382,"lose":402,"pause":250}.get(game.screen,250)
	var spacing := 60.0
	if game.screen in ["stage","hero"]:
		spacing = 79 if game.screen == "stage" else 74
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
				text("已平定   %d  /  4"% (4-g.data.records.count("")),88,181,19)
			"settings":
				text(("左右或摇杆调整" if g.device == "gamepad" else "左右键调整")+"   ·   自动保存",88,197,18,MUTED)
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
		var detail := mode in ["hero","stage"] and i < 4
		var label: String = options[i]
		if mode == "stage" and i < 4:
			label = ROMAN[i]+"   "+label
		var baseline := y+32 if detail else y+h/2.0+8
		text(label,x+26,baseline,19 if mode == "bindings" else 24,c,true)
		if detail:
			var sub: String = g.OBJECTIVES[i] if mode == "stage" else g.WEAPONS[i]+"   ·   "+g.Battle.Move.STYLE[i]
			var value: String = g.data.records[i] if mode == "stage" else "Lv. %d"%g.level(i)
			text(sub,x+27,y+61,16,c)
			text(value,x+324,y+47,23,c,true)
		elif title and i == 1 and not dim:
			text(g.MISSIONS[g.data.last],x+183,baseline-1,17,c)
		elif mode == "settings" and i < 4:
			var opt: String
			match i:
				0: opt = "精细" if g.data.high else "流畅"
				1: opt = str(g.data.volume*10)+" %"
				2: opt = str(roundi(g.data.deadzone*100))+" %"
				_: opt = g.Battle.DIFF_NAMES[int(g.data.get("difficulty",1))]
			mid("‹   "+opt+"   ›",x+340,baseline,21,c)
		elif mode == "bindings" and i < g.LABELS.size():
			var wait_tip := "按下新按键…" if g.device == "gamepad" else "按下新键…"
			text(wait_tip if focus and g.waiting else g.control_label(g.DEFAULTS.keys()[i]),x+270,baseline,18,c,true)
		elif focus:
			text("›",x+box_rect.size.x-43,baseline+1,29,INK,true)
	if mode == "stage":
		panel(559,506,640,123,PLATE)
		panel(559,506,9,123,GOLD,4)
		text(g.YEARS[g.mission]+"   /   "+g.MISSIONS[g.mission],597,550,25,GOLD,true)
		text(g.BRIEFS[g.mission],597,594,20,WHITE)
	elif mode == "hero":
		text(("← → 或左右" if g.device == "gamepad" else "← →")+"   锻造    /    "+g.FORGES[g.data.forge[g.general]],88,604,18,GOLD)
		text("二级   回春     /     三级   无双扩域",88,632,16,MUTED)
		panel(561,554,630,86,PLATE)
		panel(560,554,202,86,GOLD)
		text(("[ Y ]" if g.device == "gamepad" else "[ B ]")+"   战前构筑",587,605,23,INK,true)
		text(g.Build.summary(g.data,g.general),783,605,18,WHITE,true)
	if mode == "bindings":
		if g.device == "gamepad":
			text("左摇杆移动   ·   右摇杆镜头   ·   R3 锁定/解除   ·   A 跳跃   ·   长按轻重蓄力   ·   LT 格挡",87,663,15,MUTED)
		else:
			text("鼠标左 / 右键轻重攻   ·   空格跳跃   ·   长按蓄力   ·   中键锁定   ·   滚轮调距",87,663,15,MUTED)
	elif g.device == "gamepad":
		text("↑ ↓  选择      A  确认"+("      B  返回" if not title else ""),88,668,17,MUTED)
	else:
		text("↑ ↓  选择      Enter  确认"+("      Esc  返回" if not title else ""),88,668,17,MUTED)
	if title:
		text("第一卷    ·    山 河 如 焰",1024,668,17,WHITE,true,4)
		if g.migrated:
			text("旧版武将成长已继承，原战场从关首重新出征。",87,616,17,GOLD,true)

func _summary():
	var b = game.b
	text(game.MISSIONS[b.stage]+"    /    "+game.NAMES[b.hero],88,181,23,WHITE,true)
	text("斩杀   %d       连击   %d       用时   %d 秒"%[b.kills,b.record,b.play_time],88,224,18)
	var status := "后营失守" if b.camp_lost else ("溃退" if b.routed else "接战中")
	text("友军   %d / 96    ·    %s"%[b.friends,status],88,259,18,MUTED)
	text("弹反 %d    精闪 %d"%[b.parries,b.perfects],316,259,17,GOLD)
	if b.result == "win":
		text("战功  +%d    /    Lv. %d"%[game.reward,game.level(b.hero)],88,302,22,GOLD,true)
		var bonus := "回春已解锁" if b.level == 1 else ("扩域已解锁" if b.level == 2 else "武器精进")
		text(game.WEAPONS[b.hero]+"    ·    "+bonus,88,336,17,JADE)
		text(b.grade(),420,326,78,GOLD,true,2)
		if not game.data.records.has(""):
			mid("四 战 全 捷    /    山 河 一 统",918,625,26,GOLD,5)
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
	var zoom := 0.36
	for i in range(0,b.units.size(),5):
		var u = b.units[i]
		if u.hp <= 0:
			continue
		var d := (Vector2(u.pos.x,u.pos.z)-origin).rotated(angle)*zoom
		if d.length_squared() < 78*78:
			draw_rect(Rect2(c+d,Vector2(3,3)),JADE if u.kind == 4 else Color("f4523a"))
	for post in b.campaign.posts:
		var d := (Vector2(post.pos.x,post.pos.z)-origin).rotated(angle)*zoom
		if d.length_squared() >= 78*78:
			continue
		var tint := JADE if post.side > 0 else Color("f4523a")
		draw_circle(c+d,5,tint)
		if post.capture > 0.02:
			draw_arc(c+d,7,-PI*0.5,-PI*0.5+TAU*post.capture,16,GOLD,2,true)
	for pack in b.campaign.packs:
		var d := (Vector2(pack.pos.x,pack.pos.z)-origin).rotated(angle)*zoom
		if d.length_squared() < 78*78:
			draw_rect(Rect2(c+d-Vector2(2,2),Vector2(4,4)),GOLD)
	var p: Vector3 = b.goal()
	var marker := (Vector2(p.x,p.z)-origin).rotated(angle)*zoom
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
	if b.pulse > 0:
		draw_rect(Rect2(0,0,1280,720),Color(WHITE,b.pulse*0.09))
	if b.closeup > 0:
		var h := minf(33,b.closeup*100)
		draw_rect(Rect2(0,0,1280,h),INK)
		draw_rect(Rect2(0,720-h,1280,h),INK)
	if b.move_time > 0 or b.counter_time > 0:
		var label: String = b.last_move
		var sub := "战 技"
		if b.counter_time > 0:
			label = "完美弹反" if b.precision == "parry" else "精准闪避"
			sub = "[%s] 追击"%g.control_label("heavy")
		elif b.blast>0:
			sub = "无  双"
		elif b.action == "air":
			sub = "空  击"
		elif b.action == "dive" or b.action == "land":
			sub = "坠  击"
		elif b.action == "charge":
			sub = "蓄力 × %d"%maxi(1,b.charge_level)
		elif b.combo > 0:
			sub = "轻 × %d"%b.combo + ("   强" if b.action == "heavy" else "")
		panel(35,171,218,75,PLATE)
		panel(35,171,7,75,GOLD,3)
		text(sub,60,196,16,JADE,true)
		text(label,58,232,26,GOLD,true)
	elif b.action == "charge" or b.charge_level > 0:
		panel(35,171,218,75,PLATE)
		panel(35,171,7,75,GOLD,3)
		text("蓄  力",60,196,16,JADE,true)
		text(["蓄势","充能","满盈"][clampi(b.charge_level-1,0,2)],58,232,26,GOLD,true)
		for i in 3:
			var lit: bool = i < b.charge_level
			draw_rect(Rect2(58+i*42,248,34,8),GOLD if lit else Color(MUTED.r,MUTED.g,MUTED.b,0.45))
	panel(33,44,394,68,PLATE)
	panel(35,44,7,68,RED,3)
	text(g.MISSIONS[mode],60,71,21,GOLD,true)
	var target: String = b.campaign.objective
	text(target,60,98,mini(17,int(352.0/maxi(1,target.length()))))
	var friend_state := "失守" if b.camp_lost else ("溃退" if b.routed else "交战")
	text("友军  %d / 96    ·    %s"%[b.friends,friend_state],49,139,17,WHITE,true,4)
	bar(51,108,354,9,clampf(b.campaign.progress,0,1),GOLD)
	if b.campaign.boss_active and b.boss.hp > 0:
		mid(("单 挑" if b.campaign.duel else "敌 将")+"   /   "+b.campaign.boss_name,640,59,19,WHITE,5)
		bar(460,69,360,13,b.boss.hp/b.enemy_hp,Color("ed4739"))
	var goal: Vector3 = b.goal()
	if mode==2 and b.point in [2,4] and b.campaign.boss_active and not b.campaign.fire_broken:
		var fire:Vector3=b.campaign.fire_post(b.point)
		if fire.distance_to(b.player)>5:
			_target(fire+Vector3.UP*5.5,"断箭 · 火台",false)
	if mode==1 and b.point<4:
		for east in [false,true]:
			var power:float=b.campaign.drum if east else b.campaign.beacon
			if power>=b.campaign.WING_POWER:
				continue
			var post:Vector3=b.campaign.wing(east)
			var dist:=ceili(post.distance_to(b.player))
			if dist>5 and (b.point==0 or dist<23):
				_target(post+Vector3.UP*5.5,("东鼓 · 断骑 " if east else "西旗 · 断箭 ")+str(dist)+"m",false)
	if goal.distance_to(b.player)>5.8 and not (mode==1 and b.point==0):
		_target(goal + Vector3.UP*3.6,"%d m"%ceili(goal.distance_to(b.player)),false)
	for post in b.campaign.posts:
		var dist: float = post.pos.distance_to(b.player)
		if dist < 10.0 or dist > 140:
			continue
		var tag := ("我军 · " if post.side > 0 else "敌军 · ")+str(post.label)
		if post.capture > 0.05:
			tag += "  %d%%"%int(post.capture*100)
		_target(post.pos+Vector3.UP*5.2,tag,false)
	if b.lock >= 0:
		_target(b.units[b.lock].pos+Vector3.UP*1.65,"",true)
	_radar()
	_threats()
	_post_bar()
	if b.banner_time > 0:
		_triumph(b.milestone,b.banner_time)
	var dialogue: String = b.campaign.dialogue
	if dialogue != "":
		var width := clampf(dialogue.length()*19.0+75,360,760)
		panel(640-width/2,601,width,51,PLATE)
		panel(640-width/2,601,6,51,GOLD,2)
		mid(dialogue,640,634,mini(19,int((width-38)/dialogue.length())),WHITE)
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
		text("[%s]  无双就绪"%g.control_label("musou"),106,655,16,GOLD,true,3)
	text("%04d"%b.kills,1048,639,56,GOLD,true,6)
	text("斩",1205,638,29,WHITE,true,5)
	var hints := ""
	for i in range(4,g.LABELS.size()):
		hints += g.control_label(g.DEFAULTS.keys()[i])+" "+g.LABELS[i]+"    "
	mid(hints+("Start 暂停" if g.device == "gamepad" else "Esc 暂停"),640,697,15,WHITE,4)

func _post_bar():
	var b = game.b
	var nearest: Dictionary = {}
	var best := 64.0
	for post in b.campaign.posts:
		var d: float = post.pos.distance_to(b.player)
		if d < best and (post.capture > 0.02 or d < 8.0):
			best = d
			nearest = post
	if nearest.is_empty():
		return
	panel(460,108,360,34,PLATE)
	var tint := JADE if nearest.side > 0 else Color("ed4739")
	text(("我军阵地  " if nearest.side > 0 else "敌军阵地  ")+nearest.label,470,128,16,tint,true)
	bar(470,134,340,8,clampf(nearest.capture,0,1),GOLD if nearest.side < 0 else JADE)

func _threats():
	var b = game.b
	var cam = game.camera
	var count := 0
	for unit in b.threats:
		if unit.wind<=0 or unit.hp<=0 or (count>=5 and unit!=b.boss):
			continue
		var point: Vector3 = unit.pos+Vector3.UP*(3.75 if unit==b.boss else 2.35)
		if not cam.is_position_in_frustum(point):
			continue
		var c: Vector2 = cam.unproject_position(point)
		var f: float = 1-unit.wind/unit.telegraph
		var tint := Color("ff5c3c") if unit.wind<=b.PARRY_WINDOW else GOLD
		draw_circle(c,13,PLATE)
		draw_arc(c,12,-PI*0.5,-PI*0.5+TAU*f,24,tint,3,true)
		mid("!",c.x,c.y+6,16,tint)
		if unit==b.boss:
			mid(unit.title(),c.x,c.y-23,19,tint,5)
		count += 1

func _triumph(value: int, remaining: float):
	var grand := value%1000==0
	var envelope := minf(1.0,remaining*4)
	var fly := pow(maxf(0,remaining-(1.94 if grand else 1.2))*3.0,2)
	draw_set_transform(Vector2(1072+235*fly,350),-0.105,Vector2.ONE*envelope)
	var color := GOLD if grand else WHITE
	for i in 13:
		var ray := Vector2.RIGHT.rotated(i*TAU/13)
		draw_line(ray*97,ray*(101+5*(i%3)),GOLD,2)
	panel(-140,-50,290,90,Color(RED,0.91) if grand else PLATE,22)
	panel(-140,43,270,3,GOLD,1)
	mid("千 人 斩" if grand else "%d 斩"%value,0,17,48,color,4)
	mid("万 夫 莫 当" if grand else "势 如 破 竹",0,76,20,GOLD,4)
	draw_set_transform(Vector2.ZERO)

func _draw():
	if not game or not game.b or game.screen == "build":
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
