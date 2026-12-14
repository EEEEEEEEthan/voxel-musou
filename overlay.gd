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
const CAMPAIGNS=preload("res://campaigns.png")
var font: Font = SystemFont.new()
var bold: Font = SystemFont.new()
var game
var fade := GradientTexture2D.new()
var transition: ImageTexture
var transition_time := 0.0
var _label_boxes:Array[Rect2]=[]
var _chart_stage:=-1
var _chart:ImageTexture
var _circle:=PackedVector2Array()
var _contour_stage:=-1
var _contours:=PackedVector2Array()

func dissolve():
	var image := get_viewport().get_texture().get_image()
	if image and not image.is_empty():
		transition = ImageTexture.create_from_image(image)
		transition_time = game.clock

func _ready():
	size = Vector2(1280,720)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bind_fonts()
	fade.width = 512
	fade.height = 4
	fade.gradient = Gradient.new()
	fade.gradient.offsets = PackedFloat32Array([0.0,0.52,1.0])
	fade.gradient.colors = PackedColorArray([Color(INK,0.99),Color(INK,0.87),Color(INK,0)])

func _bind_fonts() -> void:
	if OS.has_feature("web"):
		var cjk: Font = load("res://fonts/DroidSansFallback.ttf")
		var face := SystemFont.new()
		var strong := SystemFont.new()
		for f in [face,strong]:
			f.font_names = PackedStringArray(["sans-serif"])
			if cjk:
				f.fallbacks = [cjk]
		strong.font_weight = 850
		font = face
		bold = strong
		return
	for f in [font,bold]:
		f.font_names = PackedStringArray(["Noto Sans CJK SC","Microsoft YaHei","PingFang SC","WenQuanYi Micro Hei","Droid Sans Fallback","sans-serif"])
	bold.font_weight = 850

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
		spacing = 37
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
				_battle_map()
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
		elif mode == "settings" and i < 3:
			var opt: String = ("精细" if g.data.high else "流畅") if i == 0 else (str(g.data.volume*10)+" %" if i == 1 else str(roundi(g.data.deadzone*100))+" %")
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
			text("左摇杆移动   ·   右摇杆镜头   ·   R3 锁定/解除   ·   LT 格挡   ·   键鼠输入切回键盘提示",87,663,15,MUTED)
		else:
			text("鼠标左 / 右键轻重攻   ·   中键锁定   ·   滚轮调距   ·   手柄输入会切换提示",87,663,15,MUTED)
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
	text("友军   %d 人    ·    %s"%[b.friends,status],88,259,18,MUTED)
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

func _contour_map(land,bounds:Rect2,shift:Vector2,zoom:float)->void:
	if _contour_stage!=land.stage:
		_contour_stage=land.stage
		_contours.clear()
		for z in range(ceili(bounds.position.y),floori(bounds.end.y)):
			for x in range(ceili(bounds.position.x),floori(bounds.end.x)):
				if land.margin_at(x,z)>-2:
					continue
				var p:=Vector2(x,z)
				var h:=floori(land.height(Vector3(x,0,z))/3.5)
				if floori(land.height(Vector3(x+1,0,z))/3.5)!=h:
					_contours.append(p)
					_contours.append(p+Vector2.DOWN)
				if floori(land.height(Vector3(x,0,z+1))/3.5)!=h:
					_contours.append(p)
					_contours.append(p+Vector2.RIGHT)
	if not _contours.is_empty():
		draw_set_transform(shift,0,Vector2.ONE*zoom)
		draw_multiline(_contours,Color(MUTED,0.13))
		draw_set_transform(Vector2.ZERO)
func _map_label(pos:Vector2,label:String,side:float,tint:=WHITE)->void:
	var width:=bold.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x
	var p:=pos+Vector2(side*26,-19)
	for offset in [-19,18,-43,42,-67,66]:
		p.y=pos.y+offset
		var rect:=Rect2(p+Vector2(5 if side>0 else -width-5,-13),Vector2(width,20))
		var overlaps:=false
		for box_rect in _label_boxes:
			if box_rect.intersects(rect.grow(3)):
				overlaps=true
				break
		if not overlaps:
			_label_boxes.append(rect)
			break
	draw_line(pos,p,Color(tint,0.72),1.2,true)
	draw_circle(pos,3,tint)
	text(label,p.x+5 if side>0 else p.x-width-5,p.y+5,15,tint,true,3)
func _battle_map()->void:
	_label_boxes.clear()
	var b=game.b
	var land=b.campaign.terrain
	var rect:=Rect2(size*Vector2(0.448,0.063),size*Vector2(0.505,0.87))
	var area:=rect.grow_individual(-26,-74,-26,-68)
	var bounds:=Rect2(Vector2.ZERO,Vector2.ZERO)
	for line:Vector4 in land.lanes:
		bounds=bounds.expand(Vector2(line.x,line.y)).expand(Vector2(line.z,line.w))
	bounds=bounds.grow(15)
	var zoom:=minf(area.size.x/bounds.size.x,area.size.y/bounds.size.y)
	var center:=area.get_center()
	var shift:=center-bounds.get_center()*zoom
	var left:=rect.position.x+26
	var right:=rect.end.x-26
	draw_rect(rect,Color("101821f5"))
	draw_rect(rect,Color(GOLD,0.48),false,1.2)
	text("战 场 全 图",left,rect.position.y+41,23,GOLD,true)
	text(b.campaign.objective,left+148,rect.position.y+40,17,WHITE)
	draw_line(Vector2(left,area.position.y-15),Vector2(right,area.position.y-15),Color(GOLD,0.38))
	for i in range(-4,5):
		var x:=center.x+i*area.size.x/10
		var y:=center.y+i*area.size.y/10
		draw_line(Vector2(x,area.position.y),Vector2(x,area.end.y),Color(MUTED,0.07))
		draw_line(Vector2(left,y),Vector2(right,y),Color(MUTED,0.07))
	_contour_map(land,bounds,shift,zoom)
	_map_land(center,bounds.get_center(),0,zoom,land,area.size.x)
	var player:=shift+Vector2(b.player.x,b.player.z)*zoom
	_label_boxes.append(Rect2(player-Vector2.ONE*13,Vector2.ONE*26))
	for fort in land.forts:
		var pos:=shift+Vector2(fort.flag.x,fort.flag.z)*zoom
		_label_boxes.append(Rect2(pos-Vector2.ONE*9,Vector2.ONE*18))
	var allies:=0
	var enemies:=0
	var fighting:=0
	for squad in b.squads:
		if squad.alive<=0:
			continue
		var pos:=shift+Vector2(squad.center.x,squad.center.z)*zoom
		var tint:=JADE if squad.ally else Color("e86b50")
		var radius:float=2.0+2.1*float(squad.alive)/squad.size
		if squad.ally:
			allies+=1
		else:
			enemies+=1
		if squad.opponent>=0 and not squad.marching:
			if squad.ally:
				fighting+=1
			draw_arc(pos,radius+3,0,TAU,16,Color(GOLD,0.85),1.2,true)
		if squad.marching:
			draw_line(pos,pos+Vector2(squad.facing.x,squad.facing.z)*10,tint,1.6,true)
		draw_circle(pos,radius+1.2,INK)
		draw_circle(pos,radius,tint)
	match b.stage:
		0:
			_map_label(shift+Vector2(-19,-18)*zoom,"西坡烽台",-1)
			_map_label(shift+Vector2(0,-442)*zoom,"汜水关",1)
			_map_label(shift+Vector2(land.road_x(b.campaign.ram_z),b.campaign.ram_z)*zoom,"冲车",1)
		1:
			_map_label(shift+Vector2(-86,-94)*zoom,"西营号旗" if b.campaign.beacon<b.campaign.WING_POWER else "西营已破",-1)
			_map_label(shift+Vector2(19,-19)*zoom,"东岭战鼓" if b.campaign.drum<b.campaign.WING_POWER else "东岭已破",1)
			_map_label(shift+Vector2(0,-361)*zoom,"雪谷",1)
		2:
			for i in land.PASSES.size():
				_map_label(shift+land.PASSES[i]*zoom,b.campaign.STATIONS[[0,1,3,4,5][i]],1 if i%2 else -1)
		3:
			for i in land.BRIDGES.size():
				_map_label(shift+Vector2(land.BRIDGES[i],land.FORD_Z)*zoom,["西桥","中桥","东桥"][i],-1 if i==0 else 1)
	for fort in land.forts:
		var pos:=shift+Vector2(fort.flag.x,fort.flag.z)*zoom
		var tint:=JADE if fort.ally else Color("ff9770")
		var side:float=1 if fort.flag.x>=0 else -1
		var label:String=fort.title+(" · 我军" if fort.ally else (" · 破门" if fort.hp>0 else " · 夺旗"))
		_map_label(pos,label,side,tint)
		_fort_icon(pos,tint)
	for group in b.squads:
		var leader=b.units[group.first]
		if leader.hp>0 and leader.officer!="" and not b.campaign.duel:
			var pin:=shift+Vector2(leader.pos.x,leader.pos.z)*zoom
			_map_label(pin,leader.officer+" · "+group.task,-1 if group.ally else 1,JADE if group.ally else RED)
	var target:Vector3=b.campaign.destination(b)
	var goal:=shift+Vector2(target.x,target.z)*zoom
	var cursor:Vector3=b.player
	for i in 40:
		var next:Vector3=land.waypoint(cursor,target,true)
		var a:=shift+Vector2(cursor.x,cursor.z)*zoom
		var end:=shift+Vector2(next.x,next.z)*zoom
		if end.distance_to(a)<0.2:
			break
		draw_dashed_line(a,end,GOLD,2.0,5.0)
		if next.is_equal_approx(target):
			break
		cursor=next
	draw_circle(goal,9,INK)
	draw_arc(goal,8,0,TAU,24,GOLD,2.2,true)
	draw_circle(goal,3.4,GOLD)
	var dir:=Vector2(b.face.x,b.face.z).normalized()
	draw_circle(player,9,INK)
	draw_colored_polygon([player+dir*12,player+dir.orthogonal()*7-dir*7,player-dir*3,player-dir.orthogonal()*7-dir*7],WHITE)
	mid("北",right-15,area.position.y+22,16,MUTED)
	text("我军  %d 队"%allies,left,area.end.y+40,16,JADE,true)
	text("敌军  %d 队"%enemies,left+137,area.end.y+40,16,Color("fa927a"),true)
	text("接战友军  %d 队"%fighting,left+288,area.end.y+40,16,GOLD,true)
	text("▲  主将",right-80,area.end.y+40,16,WHITE,true)
func _map_strip(c:Vector2,a:Vector2,b:Vector2,r:float,tint:Color,extent:=80.0)->void:
	if a==b:
		if a.length()+r<=extent:
			draw_circle(c+a,r,tint)
		return
	var axis:=(b-a).normalized()
	var closest:=a-axis*a.dot(axis)
	var limit:=extent-r
	if closest.length_squared()>limit*limit:
		return
	var span:=sqrt(limit*limit-closest.length_squared())
	var start:=maxf(-span,a.dot(axis))
	var end:=minf(span,b.dot(axis))
	if start>end:
		return
	var first:=c+closest+axis*start
	var last:=c+closest+axis*end
	draw_circle(first,r,tint)
	if first!=last:
		draw_line(first,last,tint,2*r)
		draw_circle(last,r,tint)
func prepare_map(land)->void:
	if _chart_stage==land.stage:
		return
	_chart_stage=land.stage
	_circle.resize(64)
	for i in _circle.size():
		_circle[i]=Vector2.UP.rotated(TAU*i/_circle.size())
	var canvas:=Image.create(land.WIDTH,land.WIDTH,false,Image.FORMAT_RGBA8)
	var base:=Vector2i(land.OX,land.OZ)
	if land.stage==3:
		for x in range(-land.LIMIT,land.LIMIT+1):
			var z:=roundi(land.river_z(x))
			canvas.fill_rect(Rect2i(base+Vector2i(x,z-6),Vector2i(1,13)),Color("30647a"))
	for layer in 2:
		for i in land.lanes.size():
			var line:Vector4=land.lanes[i]
			var a:=Vector2(line.x,line.y)
			var b:=Vector2(line.z,line.w)
			if layer==1 and a==b:
				continue
			var r:=roundi(land.widths[i]) if layer==0 else 1
			var tint:=Color("635845") if layer==0 else Color("a28e65")
			var count:=ceili(a.distance_to(b)/maxf(1,r*0.25))
			for j in count+1:
				var center:=base+Vector2i(a.lerp(b,float(j)/maxi(1,count)).round())
				for dz in range(-r,r+1):
					var span:=roundi(sqrt(r*r-dz*dz))
					canvas.fill_rect(Rect2i(center+Vector2i(-span,dz),Vector2i(span*2+1,1)),tint)
	_chart=ImageTexture.create_from_image(canvas)
func _map_land(c:Vector2,origin:Vector2,angle:float,zoom:float,land,extent:=80.0)->void:
	prepare_map(land)
	var offset:=(-origin).rotated(angle)*zoom
	var transform:=Transform2D(angle,offset).scaled_local(Vector2.ONE*zoom)
	var base:=Vector2(land.OX+0.5,land.OZ+0.5)
	var to_uv:=transform.affine_inverse()
	var vertices:=PackedVector2Array()
	var uvs:=PackedVector2Array()
	vertices.resize(_circle.size())
	uvs.resize(_circle.size())
	for i in _circle.size():
		var point:=_circle[i]*extent
		vertices[i]=c+point
		uvs[i]=(to_uv*point+base)/land.WIDTH
	draw_polygon(vertices,PackedColorArray([Color.WHITE]),uvs,_chart)
	for wall:AABB in land.walls:
		var q:=wall.get_center()
		var half:=Vector2(wall.size.x*0.5,0)
		if land.stage==2:
			half.x=minf(half.x,6)
			q.x=wall.end.x-half.x if wall.position.x<-70 else wall.position.x+half.x
		_map_strip(c,transform*(Vector2(q.x,q.z)-half),transform*(Vector2(q.x,q.z)+half),1.1,Color("241f22"),extent)
	for i in range(land.opened,land.doors.size()):
		var door:AABB=land.doors[i]
		var q:=door.get_center()
		var half:=Vector2(door.size.x*0.5,0)
		_map_strip(c,transform*(Vector2(q.x,q.z)-half),transform*(Vector2(q.x,q.z)+half),2.0,RED,extent)
func _radar():
	var b = game.b
	var c := Vector2(1159,118)
	draw_circle(c,84,PLATE)
	draw_arc(c,83,0,TAU,64,GOLD,1.6,true)
	draw_arc(c,46,0,TAU,64,Color(WHITE,0.15),1,true)
	var angle: float = game.camera.yaw
	var origin := Vector2(b.player.x,b.player.z)
	_map_land(c,origin,angle,0.81,b.campaign.terrain)
	for group in b.squads:
		if group.alive<=0:
			continue
		var d:=(Vector2(group.center.x,group.center.z)-origin).rotated(angle)*0.81
		if d.length_squared()<77*77:
			var tint:=JADE if group.ally else Color("f4523a")
			if group==b.escort or b.units[group.first].officer!="":
				draw_arc(c+d,4.4,0,TAU,16,GOLD,1.2,true)
			draw_circle(c+d,1.9,tint)
			if group.opponent>=0 and not group.marching:
				draw_arc(c+d,3.5,0,TAU,10,GOLD,0.7)
	for fort in b.campaign.terrain.forts:
		var site:=(Vector2(fort.flag.x,fort.flag.z)-origin).rotated(angle)*0.81
		if site.length()<76:
			_fort_icon(c+site,JADE if fort.ally else Color("ff8062"))
	for wave in b.volleys:
		var aim:Vector3=wave[1]
		var d:=(Vector2(aim.x,aim.z)-origin).rotated(angle)*0.81
		if d.length()<73:
			draw_arc(c+d,b.VOLLEY_RADIUS*0.81,0,TAU,24,Color("ff5629"),2,true)
	var campaign=b.campaign
	if b.stage==1 and campaign.rock_time>=0 and campaign.rock_time<campaign.ROCK_DELAY+campaign.ROCK_TRAVEL:
		var rock:Vector3=campaign.rock_position(campaign.rock_time)
		var end:Vector3=campaign.rock_position(campaign.ROCK_DELAY+campaign.ROCK_TRAVEL)
		var start:=(Vector2(rock.x,rock.z)-origin).rotated(angle)*0.81
		_map_strip(c,start,(Vector2(end.x,end.z)-origin).rotated(angle)*0.81,2.4,RED)
		draw_circle(c+start.limit_length(76),4,WHITE)
	if campaign.volley>0:
		var aim:Vector3=campaign.impact_at
		var danger:=(Vector2(aim.x,aim.z)-origin).rotated(angle)*0.81
		if danger.length()<72:
			draw_arc(c+danger,3.3,0,TAU,24,Color("ff5629"),2,true)
	var p:Vector3=b.goal()
	var marker := (Vector2(p.x,p.z)-origin).rotated(angle)*0.81
	var route:=marker.limit_length(76)
	for j in range(10,int(route.length()),6):
		draw_circle(c+route.normalized()*j,1.4,GOLD)
	draw_circle(c+route,4,GOLD)
	draw_colored_polygon([c+Vector2(0,-9),c+Vector2(6,6),c+Vector2(0,3),c+Vector2(-6,6)],WHITE)
	var north := c+Vector2.UP.rotated(angle)*92
	mid("北",north.x,north.y+5,14,GOLD,3)

func _target(p: Vector3, caption: String, locked: bool):
	var cam = game.camera
	var where: Vector2 = cam.unproject_position(p)
	if cam.is_position_behind(p):
		where.x = 70 if where.x > 640 else 1210
	where.y = clampf(where.y,128,524)
	where.x=clampf(where.x,87,1189)
	if not locked:
		if where.x<480:
			where.y=maxf(where.y,194)
		elif where.x>1000:
			where.y=maxf(where.y,258)
	if locked:
		draw_arc(where,16,0,TAU,24,WHITE,2,true)
	else:
		mid(caption,where.x,where.y-18,17,GOLD,5)
		var diamond := PackedVector2Array([where+Vector2.UP*9,where+Vector2.RIGHT*8,where+Vector2.DOWN*9,where+Vector2.LEFT*8,where+Vector2.UP*9])
		draw_polyline(diamond,INK,6)
		draw_polyline(diamond,GOLD,3)

func _fort_icon(p:Vector2,tint:Color)->void:
	draw_circle(p,8,INK)
	draw_rect(Rect2(p-Vector2(5,3),Vector2(10,8)),tint)
	for j in 3:
		draw_rect(Rect2(p+Vector2(-5+4*j,-5),Vector2(2,3)),tint)
	draw_rect(Rect2(p+Vector2(-2,1),Vector2(4,4)),INK)
func _strongholds(b)->bool:
	var closest
	var best:=46.0
	for fort in b.campaign.terrain.forts:
		var distance:float=b.player.distance_to(fort.gate)
		if distance<best and fort.station<=b.campaign.terrain.opened:
			closest=fort
			best=distance
	for wave in b.volleys:
		if b.player.distance_squared_to(wave[1])<13*13:
			mid("弓阵齐射  ·  离开红圈",size.x*0.5,size.y*0.29,22,GOLD,5)
			break
	if not closest:
		return false
	var fort=closest
	var tint:=JADE if fort.ally else Color("ff9676")
	var ratio:float=fort.capture
	var title:String=fort.title
	var next:String="我军" if fort.ally else "敌军"
	if fort.hp>0:
		ratio=fort.hp/fort.MAX_HP
		title+="  ·  击破砦门  %d%%"%ceili(100*ratio)
	elif not fort.ally:
		title+="  ·  站入旗圈  %d%%"%floori(100*ratio)
		tint=GOLD
	else:
		title+="  ·  我军驻守"
	var origin:=size*Vector2(0.03,0.365)
	var width:=size.x*0.224
	var height:=size.y*0.108
	panel(origin.x,origin.y,width,height,PLATE)
	panel(origin.x,origin.y,7,height,tint,3)
	text(title,origin.x+20,origin.y+25,18,tint,true)
	bar(origin.x+20,origin.y+33,width-44,10,ratio,tint)
	var timer:String="正在出兵" if fort.sortie>0 else "%d 秒后出兵"%ceili(fort.timer)
	if fort.full:
		timer="前线满编 · 待命"
	text(next+"  ·  %s  ·  %d 人"%[timer,b.SQUAD_SIZE],origin.x+20,origin.y+65,16,WHITE)
	var p:Vector3=fort.gate if fort.hp>0 else fort.flag
	if best>15 and not game.camera.is_position_behind(p):
		_target(p+Vector3.UP*7.5,"%s  %d m"%[fort.title,ceili(p.distance_to(b.player))],false)
	return true
func _capture_shot(b)->void:
	var f:float=1.0-b.celebration/b.FANFARE
	var blend:=smoothstep(0,0.13,f)*(1-smoothstep(0.82,1,f))
	var h:=size.y*0.09*blend
	draw_rect(Rect2(0,0,size.x,h),INK)
	draw_rect(Rect2(0,size.y-h,size.x,h),INK)
	var anchor:=size*Vector2(0.5,0.21)
	draw_set_transform(anchor,-0.035,Vector2.ONE*maxf(0.01,blend*(1.0+0.14*sin(PI*clampf(f*4,0,1)))))
	var span:=size.x*0.19
	panel(-span,-44,span*2,85,Color("092935ec"),31)
	panel(-span+12,-45,span*2,4,GOLD,2)
	panel(-span-8,39,span*2,3,JADE,1)
	for side in [-1,1]:
		for j in 3:
			panel(side*(span+10+j*10)-10,-36,6,68,GOLD,18)
	mid("阵  地  占  领",0,18,48,GOLD,4)
	mid(b.campaign.terrain.forts[b.claimed].title+"  ·  我军援兵出阵",0,77,22,JADE,5)
	draw_set_transform(Vector2.ZERO)
	mid("此阵地，被我占领了！",size.x*0.5,size.y*0.87,25,WHITE,5)
func _blood_edges(seed_id:int,remaining:float)->void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_id
	var fade:=smoothstep(0,0.85,remaining)
	for i in 6:
		var side:=1 if i%2==0 else -1
		var anchor:=Vector2(0 if side==1 else 1280,rng.randf_range(100,635))
		for j in 16:
			var v:=Vector2(rng.randf(),rng.randf_range(-1,1))
			var p:=anchor+Vector2(side*v.x*165,v.y*82)
			var r:=rng.randf_range(3,28)*(1.1-v.x)
			p.y+=pow(1.15-remaining,2)*r*1.6
			var color:=Color("890d1b",fade*(0.7-0.46*v.x))
			draw_rect(Rect2(p,Vector2(r*side,r*1.3)).abs(),color)
			if r>10:
				draw_rect(Rect2(p+Vector2(r*side*0.3,r*1.3),Vector2(r*side*0.4,r*0.6)).abs(),color)

func _hud():
	if game.b.burst_time>0 and game.b.burst_time<game.b.FREEZE+0.38:
		return
	var g = game
	var b = g.b
	var mode: int = b.stage
	if b.celebration>0:
		_capture_shot(b)
		return
	var near_fort:bool=not b.campaign.duel and _strongholds(b)
	if b.blood_time>0:
		_blood_edges(b.blood_seed,b.blood_time)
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
		elif b.combo > 0:
			sub = "轻 × %d"%b.combo + ("   强" if b.action == "heavy" else "")
		panel(35,171,218,75,PLATE)
		panel(35,171,7,75,GOLD,3)
		text(sub,60,196,16,JADE,true)
		text(label,58,232,26,GOLD,true)
	panel(33,44,394,68,PLATE)
	panel(35,44,7,68,RED,3)
	text(g.MISSIONS[mode],60,71,21,GOLD,true)
	var target: String = b.campaign.objective
	text(target,60,98,mini(17,int(352.0/maxi(1,target.length()))))
	var friend_state := "失守" if b.camp_lost else ("溃退" if b.routed else "交战")
	text("亲卫  %d / %d     友军  %d 人  ·  %s"%[b.escort.alive,b.ESCORT_SIZE,b.friends,friend_state],49,139,17,WHITE,true,4)
	bar(51,108,354,9,clampf(b.campaign.progress,0,1),GOLD)
	if b.campaign.boss_active and b.boss.hp > 0:
		mid(("单 挑" if b.campaign.duel else "敌 将")+"   /   "+b.campaign.boss_name,640,59,19,WHITE,5)
		bar(460,69,360,13,b.boss.hp/b.enemy_hp,Color("ed4739"))
	if b.incoming_riders:
		var attack:Vector3=b.incoming_riders.center-b.player
		var side:float=game.camera.basis.x.dot(attack.normalized())
		var direction:="左侧" if side<-0.4 else ("右侧" if side>0.4 else ("背后" if game.camera.basis.z.dot(attack)>0 else "前方"))
		mid(direction+"骑兵冲阵 · 闪出红线",size.x*0.5,size.y*0.21,22,GOLD,4)
	elif mode==1 and b.campaign.rock_time>=0 and b.campaign.rock_time<b.campaign.ROCK_DELAY:
		mid("东岭滚石 · 让开红线",640,154,22,GOLD,4)
	elif mode==0 and b.campaign.volley>0:
		mid("崖上齐射 · 离开红圈",640,154,22,GOLD,4)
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
				_target(post+Vector3.UP*5.5,("东鼓 · 停滚石断骑 " if east else "西旗 · 断箭 ")+str(dist)+"m",false)
	if goal.distance_to(b.player)>5.8 and not (mode==1 and b.point==0):
		_target(goal + Vector3.UP*3.6,"%d m"%ceili(goal.distance_to(b.player)),false)
	if b.lock >= 0:
		_target(b.units[b.lock].pos+Vector3.UP*1.65,"",true)
	_radar()
	_threats()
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
		var baseline:=size.y*(0.565 if near_fort else 0.47)
		text("%d"%b.hits,53,baseline,48,GOLD,true,6)
		text("连  击",59,baseline+28,20,WHITE,true,5)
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

func _threats():
	var b = game.b
	var cam = game.camera
	var count := 0
	for group in b.squads:
		if group.task=="" or b.campaign.duel:
			continue
		var leader=b.units[group.first]
		if leader.officer=="" or leader.hp<=0 or leader.pos.distance_squared_to(b.player)>38*38:
			continue
		var above:Vector3=leader.pos+Vector3.UP*3.7
		if cam.is_position_in_frustum(above):
			var pos:Vector2=cam.unproject_position(above)
			var color:=JADE if group.ally else RED
			mid(leader.officer+" · "+group.task,pos.x,pos.y,16,color,4)
			bar(pos.x-43,pos.y+5,86,5,leader.hp/(650.0 if group.ally else 820.0+55*b.stage),color)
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
	if not game or game.screen == "build":
		return
	modulate.a = 1.0
	if not game.b:
		var tile:=CAMPAIGNS.get_size()*0.5
		var origin:=Vector2(game.mission%2,game.mission/2)*tile
		draw_texture_rect_region(CAMPAIGNS,Rect2(0,0,1280,720),Rect2(origin,tile).grow(-2))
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
