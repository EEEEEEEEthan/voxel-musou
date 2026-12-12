@tool
class_name CampaignBuild
extends RefCounted
enum Style{NONE,WIND,STONE,FIRE}
enum Art{LIGHT,HEAVY,PARRY,DODGE,RAGE,MUSOU}
const STYLES:=["无流派","疾风","磐山","烈火"]
const ARTS:=["连锋","破军","回澜","踏影","振奋","燎原"]
const START_POINTS:=3
const MAX_POINTS:=9
const MAX_RANK:=3
const XP_STEP:=100
static func budget(xp:int)->int:
	return START_POINTS+mini(MAX_POINTS-START_POINTS,floori(maxi(0,xp)/float(XP_STEP)))
static func spent(loadout:Dictionary)->int:
	var total:=0
	for rank in loadout.ranks:
		total+=rank
	return total
static func sanitize(raw:Variant,points:int)->Dictionary:
	var row:Dictionary=raw if raw is Dictionary else {}
	var style:Variant=row.get("style")
	if not style is int or style<0 or style>=STYLES.size():
		style=Style.NONE
	var ranks:Array=[]
	var saved:Variant=row.get("ranks")
	var remaining:=clampi(points,0,MAX_POINTS)
	for i in ARTS.size():
		var value:Variant=saved[i] if saved is Array and i<saved.size() else 0
		var rank:=clampi(value,0,mini(MAX_RANK,remaining)) if value is int else 0
		ranks.append(rank)
		remaining-=rank
	return {"style":style,"ranks":ranks}
static func loadout_for(data:Dictionary,hero:int)->Dictionary:
	var rows:Variant=data.get("builds")
	var raw:Variant=rows[hero] if rows is Array and hero<rows.size() else {}
	return sanitize(raw,budget(data.xp[hero]))
static func normalize(data:Dictionary)->void:
	var builds:Array=[]
	for i in data.xp.size():
		builds.append(loadout_for(data,i))
	data.builds=builds
static func summary(data:Dictionary,hero:int)->String:
	var row:=loadout_for(data,hero)
	return "%s  %d/%d"%[STYLES[row.style],spent(row),budget(data.xp[hero])]
static func effects(row:Dictionary)->Modifiers:
	return Modifiers.new(sanitize(row,MAX_POINTS))
static func apply(battle,data:Dictionary)->void:
	var next:=Modifiers.new(loadout_for(data,battle.hero))
	battle.max_hp+=next.vitality-battle.build.vitality
	battle.hp=battle.max_hp
	battle.rage=clampf(battle.rage+next.initial_rage-battle.build.initial_rage,0,100)
	battle.build=next
static func restore(battle,snapshot:Dictionary)->void:
	var next:=Modifiers.new(sanitize(snapshot.get("build"),budget((battle.level-1)*XP_STEP)))
	battle.max_hp+=next.vitality-battle.build.vitality
	battle.hp=minf(battle.hp,battle.max_hp)
	battle.build=next
class Modifiers:
	var loadout:Dictionary
	var vitality:int
	var initial_rage:int
	var rage_gain:float
	var taken:float
	var dodge_cd:float
	var _damage:Dictionary
	var _radius:Dictionary
	var _heal:int
	func _init(row:Dictionary)->void:
		loadout=row
		var ranks:Array=row.ranks
		var wind:=int(row.style==Style.WIND)
		var stone:=int(row.style==Style.STONE)
		var fire:=int(row.style==Style.FIRE)
		vitality=60*stone+15*ranks[Art.PARRY]
		initial_rage=10*ranks[Art.RAGE]
		rage_gain=1.0+0.20*fire+0.12*ranks[Art.RAGE]
		taken=1.0-0.15*stone+0.15*fire
		dodge_cd=1.0-0.10*wind+0.25*stone-0.06*ranks[Art.DODGE]
		_heal=7*ranks[Art.PARRY]
		_damage={
			"light":1.0+0.25*wind+0.08*ranks[Art.LIGHT],
			"heavy":1.0-0.20*wind+0.12*ranks[Art.HEAVY],
			"musou":1.0+0.30*fire+0.08*ranks[Art.MUSOU]
		}
		_radius={"light":0.3*ranks[Art.LIGHT],"heavy":0.5*ranks[Art.HEAVY],"musou":1.0*ranks[Art.MUSOU]}
	func damage(action:String)->float:
		return _damage.get(action,1.0)
	func radius(action:String)->float:
		return _radius.get(action,0.0)
	func parry()->int:
		return _heal
