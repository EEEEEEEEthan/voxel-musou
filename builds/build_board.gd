@tool
class_name CampaignBuildBoard
extends Control
const GOLD:=Color("ffcf7b")
const WHITE:=Color("fff3db")
const MUTED:=Color("b6b7b5")
const INK:=Color("101721")
const JADE:=Color("79ead1")
const RED:=Color("ff9074")
const TINTS:=[JADE,Color("a8caff"),RED]
const HEROES:=["刘备","关羽","张飞","赵云"]
@export_file("*.svg") var crest_sheet:String
@export var regular:Font
@export var bold:Font
@export var header:Rect2
@export var styles:Rect2
@export var training:Rect2
@export var report:Rect2
@export var reset:Rect2
@export var cancel:Rect2
@export var confirm:Rect2
var hover:=KEY_NONE
var _rules=load("res://builds/build.gd")
var _crests:Texture2D
var _hero:=1
var _xp:=250
var _draft:={"style":1,"ranks":[2,0,0,1,1,0]}
var _art:=0
var _hint:=""
var _benefits:Array[String]
var _costs:Array[String]
var _tips:Array[String]
func _ready()->void:
	if OS.has_feature("web"):
		var cjk:Font=load("res://fonts/DroidSansFallback.ttf")
		var face:=SystemFont.new()
		var strong:=SystemFont.new()
		for f in [face,strong]:
			f.font_names=PackedStringArray(["sans-serif"])
			if cjk:
				f.fallbacks=[cjk]
		strong.font_weight=850
		regular=face
		bold=strong
	if OS.has_feature("editor"):
		var image:=Image.new()
		image.load_svg_from_string(FileAccess.get_file_as_string(crest_sheet))
		_crests=ImageTexture.create_from_image(image)
	else:
		_crests=load(crest_sheet)
	var wind=_rules.effects({"style":_rules.Style.WIND})
	var stone=_rules.effects({"style":_rules.Style.STONE})
	var fire=_rules.effects({"style":_rules.Style.FIRE})
	_benefits=[
		"轻攻 %s  ·  闪避冷却 %s"%[_percent(wind.damage("light")),_percent(wind.dodge_cd)],
		"气血 %+d  ·  受伤 %s"%[stone.vitality,_percent(stone.taken)],
		"无双 %s  ·  蓄能 %s"%[_percent(fire.damage("musou")),_percent(fire.rage_gain)]
	]
	_costs=["重击伤害 "+_percent(wind.damage("heavy")),"闪避冷却 "+_percent(stone.dodge_cd),"受到伤害 "+_percent(fire.taken)]
	var step=_rules.effects({"ranks":[1,1,1,1,1,1]})
	_tips=[
		"轻攻伤害 %s  ·  半径 %+.1f"%[_percent(step.damage("light")),step.radius("light")],
		"重击伤害 %s  ·  半径 %+.1f"%[_percent(step.damage("heavy")),step.radius("heavy")],
		"弹反回血 %+d  ·  气血 %+d"%[step.parry(),step.vitality],
		"闪避冷却 "+_percent(step.dodge_cd),
		"初始无双 %+d  ·  蓄能 %s"%[step.initial_rage,_percent(step.rage_gain)],
		"无双伤害 %s  ·  半径 %+.1f"%[_percent(step.damage("musou")),step.radius("musou")]
	]
func _percent(factor:float)->String:
	return "%+d%%"%roundi((factor-1)*100)
func present(hero:int,xp:int,row:Dictionary,art:int,hint:String)->void:
	_hero=hero
	_xp=xp
	_draft=row
	_art=art
	_hint=hint
	queue_redraw()
func _row(column:Rect2,i:int,count:int)->Rect2:
	var gap:=6 if column==training else 12
	var step:=(column.size.y+gap)/count
	return Rect2(column.position+Vector2(0,step*i),Vector2(column.size.x,step-gap))
func art_at(point:Vector2)->int:
	for i in _rules.ARTS.size():
		if _row(training,i,_rules.ARTS.size()).has_point(point):
			return i
	return -1
func key_at(point:Vector2)->int:
	for i in TINTS.size():
		if _row(styles,i,TINTS.size()).has_point(point):
			return KEY_1+i
	if art_at(point)>=0:
		var dx:=training.end.x-point.x
		return KEY_LEFT if dx>=51 and dx<=98 else KEY_RIGHT
	if reset.has_point(point):
		return KEY_R
	if cancel.has_point(point):
		return KEY_ESCAPE
	if confirm.has_point(point):
		return KEY_ENTER
	return KEY_NONE
func _text(s:String,p:Vector2,px:int,c:=WHITE,strong:=false,right:=false)->void:
	var font:=bold if strong else regular
	if right:
		p.x-=font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	draw_string(font,p.round(),s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,c)
func _center(s:String,rect:Rect2,px:int,c:Color)->void:
	var width:=bold.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	_text(s,rect.get_center()+Vector2(-width*0.5,px*0.34),px,c,true)
func _draw()->void:
	draw_rect(Rect2(Vector2.ZERO,size),INK)
	for i in ceili(size.x/12):
		var height:=roundf(7+3*sin(i*0.22)+2*sin(i*0.53)+cos(i*1.26))*12
		draw_rect(Rect2(i*12,0,12,height),Color(GOLD,0.028))
		draw_rect(Rect2(i*12,size.y-height,12,height),Color(JADE,0.024))
	_draw_header()
	_caption(styles,"流派","三选一  ·  再选卸下")
	_caption(training,"修习","每阶消耗 1 兵印")
	_caption(report,"兵法加成",_rules.STYLES[_draft.style])
	for i in TINTS.size():
		_draw_style(i,_row(styles,i,TINTS.size()))
	for i in _rules.ARTS.size():
		_draw_art(i,_row(training,i,_rules.ARTS.size()))
	_draw_report(_rules.effects(_draft))
	_draw_footer()
func _draw_header()->void:
	var p:=header.position
	var seal:=Rect2(p+Vector2(0,10),Vector2(39,43))
	draw_rect(seal,Color("b73c2f"))
	draw_rect(seal.grow(-3),Color(WHITE,0.7),false)
	_center("武",seal,24,WHITE)
	_text("战前兵法",p+Vector2(54,46),44,GOLD,true)
	_text("／  "+HEROES[_hero],p+Vector2(250,44),27,WHITE,true)
	var points:int=_rules.budget(_xp)
	var available:int=points-_rules.spent(_draft)
	_text("战功  %d"%_xp,p+Vector2(390,28),22,WHITE,true)
	var next:int=_rules.XP_STEP-_xp%_rules.XP_STEP
	var progress:="再获 %d 战功得 1 兵印"%next if points<_rules.MAX_POINTS else "兵印已达上限"
	_text(progress,p+Vector2(390,54),16,MUTED)
	_text("可用兵印",p+Vector2(720,39),19,MUTED)
	_text("%d / %d"%[available,points],p+Vector2(820,42),27,GOLD,true)
	for i in _rules.MAX_POINTS:
		var origin:=p+Vector2(925+28*i,32)
		var c:=GOLD if i<available else Color("796a51")
		draw_set_transform(origin,PI/4)
		draw_rect(Rect2(-7,-7,14,14),c if i<points else Color("535963"),i<points,1 if i>=points else -1)
	draw_set_transform(Vector2.ZERO)
	draw_line(Vector2(p.x,header.end.y),header.end,Color(GOLD,0.45))
func _caption(column:Rect2,title:String,sub:String)->void:
	_text(title,column.position+Vector2(0,-18),24,GOLD,true)
	_text(sub,Vector2(column.end.x,column.position.y-19),16,MUTED,false,true)
func _draw_style(i:int,rect:Rect2)->void:
	var active:bool=_draft.style==i+1
	var tint:Color=TINTS[i]
	var p:=rect.position
	draw_rect(rect,Color(tint,0.15 if active else 0.052))
	draw_rect(rect,Color(tint,1.0 if active or hover==KEY_1+i else 0.19),false,2 if active else 1)
	if active:
		draw_rect(Rect2(p,Vector2(5,rect.size.y)),tint)
	var tile:=_crests.get_height()
	var region:=Rect2(tile*i,0,tile,tile)
	draw_texture_rect_region(_crests,Rect2(p+Vector2(22,33),Vector2(65,65)),region,tint)
	_text(_rules.STYLES[i+1],p+Vector2(105,39),25,tint,true)
	if active:
		_text("已装备",p+Vector2(183,38),16,tint,true)
	var number:=Rect2(p+Vector2(rect.size.x-46,15),Vector2(28,28))
	draw_rect(number,Color(tint,0.42),false)
	_center(str(i+1),number,16,tint)
	_text(_benefits[i],p+Vector2(105,75),17,WHITE)
	_text(_costs[i],p+Vector2(105,104),17,RED)
func _draw_art(i:int,rect:Rect2)->void:
	var selected:=i==_art
	var p:=rect.position
	var rank:int=_draft.ranks[i]
	draw_rect(rect,Color(GOLD,0.14) if selected else Color(WHITE,0.047))
	if selected:
		draw_rect(rect,GOLD,false,1)
	_text(_rules.ARTS[i],p+Vector2(16,27),20,GOLD if selected else WHITE,true)
	for j in _rules.MAX_RANK:
		draw_rect(Rect2(p+Vector2(75+j*27,15),Vector2(22,9)),GOLD if j<rank else Color("505259"))
	_text(_tips[i],p+Vector2(16,53),16,MUTED)
	for side in 2:
		var box:=Rect2(Vector2(rect.end.x-94+46*side,p.y+13),Vector2(38,40))
		var enabled:bool=rank>0 if side==0 else rank<_rules.MAX_RANK and _rules.spent(_draft)<_rules.budget(_xp)
		var hot:=selected and hover==(KEY_LEFT if side==0 else KEY_RIGHT)
		var color:=GOLD if enabled else Color("74777c")
		draw_rect(box,Color(color,0.3 if hot else 0.075))
		draw_rect(box,Color(color,0.62 if enabled else 0.22),false)
		_center("−" if side==0 else "+",box,24,color)
func _draw_report(mods)->void:
	draw_rect(report,Color(WHITE,0.048))
	var p:=report.position+Vector2(20,30)
	var rows:=[
		["轻攻伤害",mods.damage("light")-1,"%"],["轻攻半径",mods.radius("light"),""],
		["重击伤害",mods.damage("heavy")-1,"%"],["重击半径",mods.radius("heavy"),""],
		["无双伤害",mods.damage("musou")-1,"%"],["无双半径",mods.radius("musou"),""],
		["气血上限",mods.vitality,""],["弹反回血",mods.parry(),""],
		["初始无双",mods.initial_rage,""],["命中蓄能",mods.rage_gain-1,"%"],
		["受到伤害",mods.taken-1,"%"],["闪避冷却",mods.dodge_cd-1,"%"]
	]
	for i in rows.size():
		var value:float=rows[i][1]
		var delta:="—"
		var tint:=MUTED
		if not is_zero_approx(value):
			tint=JADE if (value>0)==(i<10) else RED
			delta="%+d%%"%roundi(value*100) if rows[i][2]=="%" else "%+.1f"%value if value!=roundf(value) else "%+d"%roundi(value)
		_text(rows[i][0],p,18,WHITE)
		_text(delta,Vector2(report.end.x-20,p.y),19,tint,true,true)
		if i in [5,9]:
			draw_line(p+Vector2(0,15),Vector2(report.end.x-20,p.y+15),Color(MUTED,0.25))
			p.y+=11
		p.y+=33
func _draw_footer()->void:
	var p:=Vector2(header.position.x,reset.position.y)
	draw_line(p-Vector2(0,22),Vector2(header.end.x,p.y-22),Color(GOLD,0.45))
	var pad:bool=get_parent()!=null and bool(get_parent().get("_pad"))
	_text("X / Y / RB  流派     ↑ ↓  修习     ← →  退还 / 修习" if pad else "1 / 2 / 3  切换流派     ↑ ↓  选择修习     ← →  退还 / 修习",p+Vector2(0,18),17,WHITE)
	var hint:="切换和重置不损失战功，保存后下次出征生效" if _hint.is_empty() else _hint
	_text(hint,p+Vector2(0,49),16,MUTED if _hint.is_empty() else RED)
	for entry in [[reset,"LB   重置" if pad else "R   重置",KEY_R],[cancel,"B   取消" if pad else "Esc   取消",KEY_ESCAPE],[confirm,"A   保存兵法" if pad else "Enter   保存兵法",KEY_ENTER]]:
		var rect:Rect2=entry[0]
		var focused:bool=hover==entry[2]
		var primary:bool=entry[2]==KEY_ENTER
		draw_rect(rect,GOLD if primary else Color(GOLD,0.18 if focused else 0.045))
		draw_rect(rect,WHITE if focused else Color(GOLD,0.4),false,2 if focused else 1)
		_center(entry[1],rect,20,INK if primary else WHITE)
