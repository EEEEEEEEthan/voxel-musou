extends RefCounted
const LOOKOUT:=[60,61,62,63,64]
const INTERCEPTS:=[[-76.0,"胡轸",1250],[-324.0,"李肃",1620]]
const ROCK_DELAY:=1.35
const ROCK_TRAVEL:=2.2
const COLUMN:=["孔秀","孟坦","韩福","卞喜","王植","秦琪"]
const STATIONS:=["东岭关","洛阳","洛阳","汜水关","荥阳","黄河渡"]
const CROSSING:=[0,1,1,2,3,4]
const SALUTES:=[
	"孔秀：没有丞相文书，谁也过不得东岭！",
	"韩福：孟坦，引他到关前，我在高处接应！",
	"韩福：孟坦休矣！弓手，放箭！",
	"普净：将军，且看堂上！伏兵藏在帷后。",
	"胡班：王植要烧驿馆！趁火未起，从北门走！",
	"秦琪：渡船在此，你敢从我面前过河？"
]
const RAIDS:=[
	[Vector2(-87,-65),-87,"寻回左军牙旗","简雍：坡下有面倒旗，或有夫人的消息。"],
	[Vector2(96,-93),82,"重击东岭烽车","斥候：敌人靠烽火合围，先断了那团火！"],
	[Vector2(-6,-143),0,"夺回中军鼓","军士：鼓声一响，走散的弟兄就知道往哪去。"],
	[Vector2(-101,-330),-87,"夺青釭剑","夏侯恩：识得丞相的青釭剑么？"],
	[Vector2(113,-366),82,"井旁寻阿斗","糜夫人：孩子交给将军了，莫再回头！"],
	[Vector2(-64,-371),0,"重击曹军大纛","赵云：斩了中军大纛，乱其号令！"],
	[Vector2(99,-128),82,"击退追将","张飞：子龙，桥头交给我，你去断他追兵！"]
]
const ORDINAL:=["一","二","三","四","五","六","七"]
const RALLY:=[
	"军士：牙旗在此！东岭上却又点起狼烟了。",
	"斥候：烟灭了！听，那边还有我军的鼓声！",
	"简雍：西坡一骑佩剑，正往村庄去！",
	"村人：将军找的人，在东边老井旁！",
	"赵云：小主人，且在我怀里睡一会儿。",
	"张飞：敌旗已倒，可还有追兵？",
	"张飞：我乃燕人张翼德也！谁敢来决一死战？"
]
const FIELDS:=["won","objective","dialogue","progress","boss_name","boss_active","duel","ram_z","ram_hits","ram_kick","_timer","_work","_arena","_opened","_charge","_wind","_stagger","_line","_reply","volley","impact_at","_salvo","_ambush"]
var terrain
var stockade:=false
var fire_broken:=false
# 首攻的翼侧决定后续切入方向；绕到另一翼可消灭第二种支援。
var flank:=0
var drum:=0.0
var beacon:=0.0
const WING_POWER:=520.0
var won:=false
var objective:=""
var dialogue:=""
var progress:=0.0
var boss_name:=""
var boss_active:=false
var duel:=false
var ram_z:=-12.0
var ram_hits:=0
var intercept:=0
var ram_kick:=0.0
var rock_time:=-1.0
var rock_hit:=false
var rolling_log:=false
var rock_victims:=PackedInt32Array()
var salvo_from:=PackedVector3Array()
var volley:=0.0
var impact_at:=Vector3.ZERO
var _salvo:=1.2
var _ambush:=false
var _timer:=0.0
var _work:=0.0
var _arena:=Vector3.ZERO
var _opened:=0
var _charge:=0.0
var _wind:=0.0
var _stagger:=0.0
var _line:=Vector3.ZERO
var _reply:=""
var _ranks:=PackedVector3Array()
var _boss_health:=0.0
var _gate_health:=0.0

var arena:Vector3:
	get:return _arena
var charge_direction:Vector3:
	get:return _line
var warning:float:
	get:return _wind
func setup(b)->void:
	terrain=load("res://terrain.gd").new(b.stage)
	terrain.prepare_routes()
	b.player=terrain.at(0,9)
	b.boss.hp=0
	b.boss.pos=terrain.at(0,-455)
	b.point=0
	b.phase=0
	_gate_health=b.gate
	_deploy(b)
	match b.stage:
		0:
			objective="沿西坡夺烽台 · 解除崖上弓阵"
			_say("孙坚：关下飞矢如雨！谁替我夺下西坡？","军士：走左边山道！斩弓手能削弱齐射，夺旗就能停箭！")
		1:
			objective="择一路 · 东岭断骑兵 / 西营断齐射"
			_say("公孙瓒：东岭战鼓催骑，西营旗号引箭。","张飞：东坡有滚石！躲开红线，破鼓就能断了它！")
		2:
			_rival(b)
		3:
			_ride(b)
func _deploy(b)->void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=360+b.stage
	_ranks.clear()
	b.squads.clear()
	var occupied:=PackedVector2Array()
	for p:Vector2 in terrain.cavalry:
		occupied.append(p)
	for p:Vector2 in terrain.archers:
		occupied.append(p)
	for fort in terrain.forts:
		occupied.append(Vector2(fort.flag.x,fort.flag.z))
	for first in range(0,b.ENEMIES,b.SQUAD_SIZE):
		var group:int=first/b.SQUAD_SIZE
		var station:=-1
		var camp:Vector2=terrain.musters[group%terrain.musters.size()]
		if b.stage==2:
			station=group%terrain.PASSES.size()
			if station==0 and group>0:
				station=terrain.PASSES.size()-1
			camp=terrain.musters[station]
			if group%3==0 and station in [1,3]:
				camp=terrain.musters[(5 if station==1 else 7)+group%2]
		var center:=camp
		var best:=-INF
		for attempt in (96 if b.stage==2 else 32):
			var q:=camp+Vector2(rng.randf_range(-17,17),rng.randf_range(-14,14))
			if b.stage==2 and group>=terrain.PASSES.size():
				var line:Vector4=terrain.lanes[rng.randi_range(0,terrain.lanes.size()-1)]
				q=Vector2(line.x,line.y).lerp(Vector2(line.z,line.w),rng.randf())
			elif group%3==0 and b.stage!=2:
				var line:Vector4=terrain.lanes[rng.randi_range(0,terrain.lanes.size()-1)]
				q=Vector2(line.x,line.y)+Vector2(rng.randf_range(-4,4),rng.randf_range(-4,4))
			var room:float=terrain.margin_at(q.x,q.y)
			if room<5.8 or q.y>0 or (b.stage==3 and q.y>-15):
				continue
			if b.stage==0 and (q.distance_squared_to(Vector2(0,9))<20*20 or q.y<-430 or (q.x<-10 and q.y>-23 and group%4!=0)):
				continue
			if b.stage==0 and absf(q.x)<15 and q.y>-44:
				continue
			if b.stage==1 and q.y>-18 and q.x>10:
				continue
			if station>=0 and (q.y<terrain.PASSES[station].y+6 or (station>0 and q.y>terrain.PASSES[station-1].y-6)):
				continue
			var inside:=false
			for fort in terrain.forts:
				if absf(q.x-fort.flag.x)<20.4 and absf(q.y-fort.flag.z)<19.4:
					inside=true
					break
			if inside:
				continue
			var separation:=196.0
			for other in occupied:
				separation=minf(separation,q.distance_squared_to(other))
			var score:=separation+minf(room,9)
			if score>best:
				best=score
				center=q
			if score>190:
				break
		var archer_index:int=group-(b.ENEMIES/b.SQUAD_SIZE-terrain.archers.size())
		var rider_index:int=archer_index+terrain.cavalry.size()
		var cavalry:bool=rider_index>=0 and archer_index<0
		if cavalry:
			center=terrain.cavalry[rider_index]
			station=[1,2,4][rider_index] if b.stage==2 else -1
			for i in range(first,first+b.SQUAD_SIZE):
				b.units[i].kind=3
				b.units[i].hp=b.VITALITY[3]
		if archer_index>=0:
			center=terrain.archers[archer_index]
			station=archer_index+1 if b.stage==2 else -1
			for i in range(first,first+b.SQUAD_SIZE):
				b.units[i].kind=2
				b.units[i].hp=b.VITALITY[2]
		if b.stage==0 and first==LOOKOUT[0]:
			center=Vector2(-22,-18)
		occupied.append(center)
		var heading:=Vector3(rng.randf_range(-0.6,0.6),0,1).normalized()
		var squad=b.form_squad(first,terrain.at(center.x,center.y),heading,station)
		if cavalry:
			b.form_wedge(squad)
		if archer_index>=0:
			squad.archers=true
			squad.reload=2.6+archer_index*0.7
	if b.stage==0:
		for i in LOOKOUT:
			var u=b.units[i]
			u.kind=2
			u.gear=-1
			u.hp=b.VITALITY[2]*(3.4 if u.elite else 1.0)
			u.pos=terrain.at(-14.6,-20.4+LOOKOUT.find(i)*1.2)
			u.face=Vector3.RIGHT
	b.escort=b.form_squad(b.ENEMIES,terrain.at(0,13),Vector3.FORWARD,-1,b.ESCORT_SIZE)
	for first in range(b.ENEMIES+b.ESCORT_SIZE,b.ENEMIES+b.ALLIES,b.SQUAD_SIZE):
		var group:int=(first-b.ENEMIES-b.ESCORT_SIZE)/b.SQUAD_SIZE
		var x:float=(group%3-1)*13.6
		var z:=20.8+floorf(group/3.0)*8.4
		b.form_squad(first,terrain.at(x,z),Vector3.FORWARD,-1)
	for i in b.ENEMIES+b.ALLIES:
		_ranks.append(b.units[i].pos)
func hold(b,i:int,u)->bool:
	if b.stage==0 and b.point==0 and i in LOOKOUT:
		u.face=(b.player-u.pos).slide(Vector3.UP).normalized()
		u.moving=false
		return true
	return false
func _say(text:String,reply:="")->void:
	dialogue=text
	_reply=reply
	_timer=4.5
func _boss(b,title:String,p:Vector3,health:float)->void:
	boss_active=true
	boss_name=title
	b.enemy_hp=health
	_boss_health=health
	b.phase=0
	var u=b.boss
	u.equip(title)
	u.pos=p
	u.hp=health
	u.wounds=0
	u.takedowns=0
	u.face=(b.player-p).slide(Vector3.UP).normalized()
	u.wind=0
	u.wait=0.9
	u.stun=0
	u.dash=0
	u.fall=0
	u.recovery=0
	u.telegraph=0
	u.flash=0
	u.sequence=0
	u.followup=false
	u.style=0
	u.launch=0
	u.recoil=Vector3.ZERO
	u.target=-1
	_wind=0
	_charge=0
	_stagger=0
	_line=Vector3.ZERO
func _rival(b)->void:
	var i:int=b.point
	var gate:Vector2=terrain.PASSES[CROSSING[i]]
	objective="%s · 斩%s  %d/6"%[STATIONS[i],COLUMN[i],i]
	_salvo=0.25
	_ambush=false
	volley=0
	var x:float=85.0 if i==2 else (-119.0 if i==4 else gate.x)
	fire_broken=false
	stockade=false
	_work=0
	_boss(b,COLUMN[i],terrain.at(x,-78 if i==2 else (-218 if i==4 else gate.y+5)),[1080,1190,1140,1260,1350,1830][i])
	b.boss.sequence=[1,0,2,3,1,2][i]
	var reply:="关羽：封金挂印，只为今日兄弟重逢！" if i==0 else ""
	if i in [2,4]:
		reply="斥候：击破侧翼火台，便能断箭开门！"
		objective+=" · 破火台"
		b.dispatch(fire_post(i),2)
	_say(SALUTES[i],reply)
func fire_post(i:int)->Vector3:
	return terrain.at(-78,-79) if i==2 else terrain.at(-20,-214)
func _ride(b)->void:
	var i:int=b.point/2
	var raid:Array=RAIDS[i]
	var p:Vector2=raid[0]
	_work=0
	progress=0
	if b.point%2==1:
		_say(RALLY[i])
		objective=ORDINAL[i]+"出 · 回到"+["西","中","东"][signi(raid[1])+1]+"桥南岸"
		if i>=2:
			b.dispatch(terrain.at(raid[1],-13.5),3 if i%2==0 else 1)
		return
	_say(raid[3])
	objective=ORDINAL[i]+"进 · "+raid[2]
	if i>=2:
		# 桥头追骑、岭上弓阵和据点盾阵交替出现，已经击溃的阵地不原地复活。
		b.dispatch(terrain.at(p.x,p.y+6),[0,0,1,2,3,1,2][i])
	if i==3 or i==6:
		_boss(b,"夏侯恩" if i==3 else "张郃",terrain.at(p.x,p.y),1240 if i==3 else 1860)
func destination(b)->Vector3:
	if boss_active:
		return b.boss.pos
	match b.stage:
		0:
			match b.point:
				0:return terrain.at(-19,-18)
				1,2:return terrain.at(terrain.road_x(ram_z+2.5),ram_z+2.5)
				_:return terrain.at(0,-451)
		1:
			match b.point:
				0:return wing(b.player.x>=-4)
				2:return terrain.at(131*flank,-391)
				3:return terrain.at(-15,-118)
				_:return terrain.at(0,-361)
		2:
			if stockade:
				return fire_post(b.point)
			return terrain.at(-13,-484)
	var raid:Array=RAIDS[mini(6,b.point/2)]
	var p:Vector2=raid[0]
	return terrain.at(raid[1],3.0) if b.point%2 else terrain.at(p.x,p.y)
func wing(east:bool)->Vector3:
	return terrain.at(19,-19) if east else terrain.at(-86,-94)
func goal(b)->Vector3:
	var target:=destination(b)
	if b.stage==3 and b.point%2==0 and b.player.z>-9:
		var bridge:float=RAIDS[mini(6,b.point/2)][1]
		target=terrain.at(bridge,-12.5 if absf(b.player.x-bridge)<2 else 3)
	return terrain.waypoint(b.player,target,true)
func damage_scale(b,by_player:bool)->float:
	if not boss_active or (duel and not by_player):
		return 0
	if duel:
		if _wind>0 or _charge>0:
			return 0.18
		if b.boss.stun>0 or _stagger>0:
			return 1.62
		if b.boss.wind>0:
			return 0.36
		if b.action=="light" and b.boss.face.dot(b.player-b.boss.pos)>0:
			return 0.49
		return 0.88
	if b.stage==2 and b.point==0 and b.action=="light" and b.boss.face.dot(b.player-b.boss.pos)>0:
		return 0.48
	if b.stage==3 and b.point>=8:
		return 1.3
	return 1.0
func _outpost(b,power:float,radius:float,origin:Vector3)->bool:
	var east:bool=origin.x>=0
	var p:=wing(east)
	if origin.distance_to(p)>minf(radius+0.5,6.5) or (drum if east else beacon)>=WING_POWER:
		return false
	if east:
		drum+=power
	else:
		beacon+=power
	var effort:=drum if east else beacon
	if b.point==0:
		progress=clampf(effort/WING_POWER,0,1)
	b.effect.emit("spark",p+Vector3.UP*2,Vector3.UP,4.0)
	if effort<WING_POWER:
		return true
	if east:
		rock_time=-1
	else:
		volley=0
	if flank==0:
		flank=1 if east else -1
		b.point=1
		progress=0
		objective="穿越雪谷 · 击破"+("西" if east else "东")+"阵臧霸"
		_boss(b,"臧霸",terrain.at(-131*flank,-387),1450)
		if east:
			_say("斥候：敌骑已断！小心西营齐射，瞄准雪地红圈。","臧霸：想过雪谷，先过我这一关！")
		else:
			_say("斥候：敌弓已哑，东岭铁骑从侧翼杀来了！","臧霸：东阵听令，绕后截断退路！")
			b.dispatch(terrain.at(86,-110),3)
	else:
		_say("军士：鼓旗尽折，西凉军两翼都断了！")
	b.sound.emit("kill")
	return true
func strike(b,power:float,radius:float,operator=null)->bool:
	var origin:Vector3=b.player if operator==null else operator.pos
	# 火台与守将可任选先后。先毁台能提前熄灭齐射，斩将不会自动清空守备。
	if b.stage==2 and b.point in [2,4] and not fire_broken:
		var post:=fire_post(b.point)
		if origin.distance_to(post)<=minf(radius+0.5,5.5):
			_work+=power
			b.effect.emit("spark",post+Vector3.UP,Vector3.UP,3.0)
			if stockade:
				progress=minf(1.0,_work/365)
			if _work>=365:
				fire_broken=true
				volley=0
				b.effect.emit("slam",post,Vector3.DOWN,4.2)
				_say("军士：火台已毁，箭雨停了！")
				objective="%s · 斩%s  %d/6"%[STATIONS[b.point],COLUMN[b.point],b.point]
			return true
	if b.stage==1 and b.point<4 and _outpost(b,power,radius,origin):
		return true
	if won or boss_active:
		return false
	var target:=destination(b)
	var distance:float=origin.distance_to(target)
	var heavy:bool=operator!=null or b.action=="heavy" or b.action=="musou"
	if b.stage==0 and b.point==2 and distance<=5 and heavy and ram_kick<=0:
		ram_kick=0.54
		ram_hits+=1
		b.gate=_gate_health*(3-ram_hits)/3.0
		progress=ram_hits/3.0
		b.effect.emit("slam",terrain.at(0,-441),Vector3.FORWARD,6.0)
		b.sound.emit("heavy")
		if ram_hits>=3:
			_open(b)
			b.point=3
			b.breached.emit()
			objective="冲入关城 · 迎战华雄"
			_say("华雄：好胆量！竟敢撞开我汜水关！")
			progress=0
		return true
	if distance>minf(radius+0.5,6.5):
		return false
	if b.stage==1 and b.point==2 and heavy:
		_work+=power
		progress=minf(1.0,_work/420.0)
		if progress>=1:
			b.point=3
			_work=0
			progress=0
			objective="回师谷口 · 夺中军牙旗"
			_say("张飞：后营已经断了！回谷口夺旗，引吕布出阵！")
			b.dispatch(terrain.at(-15,-112),1)
	elif b.stage==3 and b.point in [2,10] and heavy:
		_work+=1
		progress=_work/2.0
		if _work>=2:
			_return_to_bridge(b)
	else:
		return false
	b.effect.emit("spark",target+Vector3.UP,Vector3.BACK,4.0)
	return true
func _open(b)->void:
	_opened+=1
	terrain.opened=_opened
	b.sound.emit("kill")
func _capture(b,dt:float,seconds:float)->bool:
	var target:=destination(b)
	if b.player.distance_to(target)>4.8 and not b.crew_at(target,4.8):
		return false
	var pressure:=0
	for u in b.units:
		if u.hp>0 and u.kind!=4 and u.pos.distance_squared_to(target)<25:
			pressure+=1
			if pressure>=6:
				break
	_work+=dt*(0.42 if pressure>=6 else 1.0)
	progress=minf(1,_work/seconds)
	return progress>=1.0
func _recover(b,amount:float)->void:
	b.hp=minf(b.max_hp,b.hp+amount)
	b.rage=minf(100,b.rage+22)
	b.sound.emit("parry")
func rock_position(elapsed:float)->Vector3:
	var t:=clampf((elapsed-ROCK_DELAY)/ROCK_TRAVEL,0,1)
	var f:=t*(0.4+0.6*t)
	return terrain.at(lerpf(19,15.5,f),lerpf(-17,-2.5,f))
func _rockfall(b,dt:float)->void:
	if b.point>=4 or drum>=WING_POWER:
		rock_time=-1
		return
	if rock_time<0:
		if b.player.x<12 or b.player.x>23 or b.player.z>1 or b.player.z<-18:
			return
		rock_time=0
		rock_hit=false
		rock_victims.clear()
		b.sound.emit("heavy")
		return
	var previous:=rock_time
	rock_time+=dt
	if previous>=ROCK_DELAY+ROCK_TRAVEL:
		if rock_time>=ROCK_DELAY+ROCK_TRAVEL+2:
			rock_time=-1
			rolling_log=not rolling_log
		return
	var before:=rock_position(previous)
	if rock_time<ROCK_DELAY:
		return
	var after:=rock_position(rock_time)
	var nearest:=Geometry3D.get_closest_point_to_segment(b.player,before,after) if before!=after else after
	if not rock_hit and nearest.distance_squared_to(b.player)<3.24:
		rock_hit=true
		b._impact(null,Vector3(-3.5,0,14.5).normalized(),28)
	if after==before:
		return
	for i in b.units.size():
		var unit=b.units[i]
		if unit==b.boss:
			continue
		if unit.hp<=0 or absf(unit.pos.x-after.x)>5.5 or i in rock_victims:
			continue
		var hit:=Geometry3D.get_closest_point_to_segment(unit.pos,before,after)
		if hit.distance_squared_to(unit.pos)<3.24:
			rock_victims.append(i)
			b._damage(unit,48,Vector3(-5,0,21),false)
			if unit.hp>0:
				unit.launch_peak=1.85
				unit.launch=0.55
				unit.stun=maxf(unit.stun,0.55)
			b.effect.emit("spark",unit.pos+Vector3.UP,Vector3.UP,1.5)
func _in_barrage(p:Vector3)->bool:
	return absf(p.x)<6 and p.z<=2 and p.z>=-31
func _defense(b,dt:float)->void:
	var pass_fire:bool=b.stage==2 and b.point in [1,2,4] and not fire_broken and (boss_active or stockade)
	var signal_fire:bool=b.stage==0 and b.point==0
	var west_fire:bool=b.stage==1 and b.point in [1,2,3] and beacon<WING_POWER
	if not signal_fire and not pass_fire and not west_fire:
		volley=0
		return
	if volley>0:
		volley=maxf(0,volley-dt)
		if volley<=0:
			b.effect.emit("slam",impact_at,Vector3.DOWN,4.0)
			if b.player.distance_squared_to(impact_at)<16 or (b._dodge_time>0 and b._dodge_origin.distance_squared_to(impact_at)<16):
				var damage:=3*salvo_from.size() if signal_fire else (21 if b.point==4 else 14)
				b._incoming(null,damage)
			if signal_fire:
				for ally in b.units:
					if ally.kind==4 and ally.hp>0 and ally.pos.distance_squared_to(impact_at)<16:
						b._damage(ally,3*salvo_from.size(),Vector3.ZERO,false)
			_salvo=2.7 if signal_fire else 1.8
		return
	if signal_fire and b.incoming_riders:
		return
	var aim:Vector3=b.player
	if signal_fire and not _in_barrage(aim):
		for ally in b.units:
			if ally.kind==4 and ally.hp>0 and _in_barrage(ally.pos):
				aim=ally.pos
				break
		if not _in_barrage(aim):
			return
	if pass_fire and b.point==1 and b.player.distance_squared_to(b.boss.pos)>18*18:
		return
	_salvo-=dt
	if _salvo<=0:
		salvo_from.clear()
		if signal_fire:
			for i in LOOKOUT:
				var archer=b.units[i]
				if not archer.melee and archer.hp>0 and archer.stun<=0 and archer.pos.distance_to(_ranks[i])<3:
					salvo_from.append(archer.pos+Vector3.UP*1.45)
			if salvo_from.is_empty():
				_salvo=0.4
				return
		volley=1.18
		impact_at=aim
		b.sound.emit("bow")
func _counterattack(b)->void:
	var trigger:=4.8 if b.point==5 else 11.0
	if _ambush or b.boss.pos.distance_squared_to(b.player)>trigger*trigger:
		return
	_ambush=true
	if b.point==3:
		for group in b.squads:
			if group.ally or group.riders or group.archers or group.station!=_opened or group.alive<=0:
				continue
			b.form_ambush(group,b.player+Vector3.BACK*5)
			break
		_say("卞喜：伏兵何在？截住他的退路！")
	elif b.point==5:
		b.boss.wait=0
		b.boss.stun=0
		b.boss.face=(b.player-b.boss.pos).slide(Vector3.UP).normalized()
		b.boss.wind=0.48
		b.boss.telegraph=b.boss.wind
		b.boss.style=3
		_say("秦琪：休走！且接我这一击！")
func _siege(b,dt:float)->void:
	match b.point:
		0:
			if _capture(b,dt,2.15):
				volley=0
				salvo_from.clear()
				for i in LOOKOUT:
					var archer=b.units[i]
					if archer.hp>0:
						archer.hp=0
						archer.fall=0.55
				b.point=1
				_work=0
				progress=0
				objective="随冲车前行 · 清开车前守军"
				_say("军士：烽台已夺！靠近冲车，沿官道直抵城门！")
				_recover(b,45)
		1:
			var leading:bool=b.player.distance_to(destination(b))<=6.0
			if not leading and not b.crew_at(destination(b),6.0):
				return
			var defenders:=0
			for u in b.units:
				if u.hp>0 and u.kind!=4 and absf(u.pos.x-terrain.road_x(u.pos.z))<2.5 and u.pos.z<ram_z and u.pos.z>ram_z-6:
					defenders+=1
					if defenders>=3:
						break
			ram_z=maxf(-437.5,ram_z-dt*(2.25 if defenders>=3 else (6.5 if leading else 3.6)))
			progress=(-12.0-ram_z)/425.5
			if intercept<INTERCEPTS.size() and ram_z<=INTERCEPTS[intercept][0]:
				var encounter:Array=INTERCEPTS[intercept]
				b.point=5+intercept
				var z:=ram_z-8.0
				_boss(b,encounter[1],terrain.at(terrain.road_x(z),z),encounter[2])
				b.boss.sequence=1 if intercept==0 else 2
				objective="冲车受阻 · 斩"+boss_name
				_say("胡轸：西凉铁骑，随我冲散敌阵！" if intercept==0 else "李肃：关门就在身后，寸土不让！")
				return
			if ram_z<=-437.5:
				b.point=2
				progress=0
				objective="友军可撞门 · 重击协助破关"
				_say("军士：举槌！听将军号令，合力撞门！")
		3:
			if b.player.z<-443:
				b.point=4
				_boss(b,"华雄",terrain.at(0,-455),2080)
				_recover(b,70)
				objective="温酒尚热 · 斩华雄"
				_say("关羽：且把酒斟下，某去便来。")
func _challenge(b)->void:
	duel=true
	_arena=terrain.at(0,-361)
	b.volleys.clear()
	_boss(b,"吕布",terrain.at(0,-365),5450)
	b.point=5
	b.arrows.clear()
	b.threats.clear()
	b.lock=b.units.find(b.boss)
	b.invincible=maxf(b.invincible,0.8)
	for i in b.units.size():
		var u=b.units[i]
		if u==b.boss or u.hp<=0:
			continue
		u.wind=0
		u.dash=0
		u.moving=false
		var d:Vector3=(u.pos-_arena).slide(Vector3.UP)
		if d.length_squared()<12*12:
			var edge:Vector3=Vector3.RIGHT.rotated(Vector3.UP,i*2.4)*(12.2+(i%7)*0.52)
			u.pos=terrain.constrain(_arena+edge,0.45)
		u.face=(_arena-u.pos).slide(Vector3.UP).normalized()
	_recover(b,90)
	objective="单挑吕布 · 避开突进再反击"
	_say("吕布：诸军退下！今日只问你我高低！","军士：他冲锋时难以撼动，收势再打！")
	_charge=0
	_work=2.6
func _ring(p:Vector3,r:float)->Vector3:
	return terrain.constrain(_arena+(p-_arena).slide(Vector3.UP).limit_length(r),0.65)
func _duel_tick(b,dt:float)->void:
	b.player=_ring(b.player,10.6)
	var u=b.boss
	u.pos=_ring(u.pos,10.6)
	_work-=dt
	_stagger=maxf(0,_stagger-dt)
	if _wind>0:
		_wind=maxf(0,_wind-dt)
		u.face=_line
		u.moving=false
		if _wind<=0:
			_charge=0.47
			b.sound.emit("heavy")
	elif _charge>0:
		_charge=maxf(0,_charge-dt)
		u.pos=_ring(u.pos+_line*dt*28,10.6)
		u.moving=true
		u.face=_line
		if u.pos.distance_squared_to(b.player)<3.1*3.1 or (b._dodge_time>0 and u.pos.distance_squared_to(b._dodge_origin)<3.1*3.1):
			b._incoming(u,38+b.phase*6)
			_charge=0
		if _charge<=0:
			_stagger=1.2 if b.phase==0 else 0.92
			u.stun=maxf(u.stun,_stagger)
			u.recoil=Vector3.ZERO
			b.effect.emit("slam",u.pos,_line,3.0)
			_work=4.2-b.phase*0.65
	elif _work<=0 and u.wind<=0 and u.stun<=0:
		_wind=1.05-b.phase*0.12
		_line=(b.player-u.pos).slide(Vector3.UP).normalized()
		u.stun=_wind+0.5
		u.recoil=Vector3.ZERO
		u.wait=1.0
		b.sound.emit("heavy")
func _return_to_bridge(b)->void:
	b.point+=1
	boss_active=false
	_ride(b)
func _sortie(b,dt:float)->void:
	if b.point%2==1:
		if b.player.distance_to(destination(b))<=4.0:
			b.point+=1
			_recover(b,60)
			if b.point==RAIDS.size()*2:
				won=true
				_say("刘备：子龙一身是胆！")
			else:
				_ride(b)
		return
	if b.point in [0,4,8] and _capture(b,dt,1.35 if b.point!=4 else 2.5):
		_return_to_bridge(b)
func _victory(b)->void:
	boss_active=false
	duel=false
	progress=1
	if b.stage==0 and b.point>=5:
		intercept+=1
		b.point=1
		progress=(-12-ram_z)/425.5
		objective="随冲车前行 · 清开车前守军"
		_recover(b,65)
		_say("军士："+boss_name+"已伏诛，护住冲车！")
		return
	if b.stage==1 and b.point==1:
		b.point=2
		progress=0
		_work=0
		objective="横穿后营 · 重击摧毁"+("东" if flank==1 else "西")+"营辎重"
		_say("臧霸：拦住他们，莫让后营失火！")
		b.dispatch(terrain.at(112*flank,-386),3 if drum<WING_POWER else 1)
		return
	match b.stage:
		0,1:
			won=true
			_say("曹操：酒犹温，华雄已伏诛！" if b.stage==0 else "吕布：今日且收兵，来日再战！")
		2:
			if b.point in [2,4] and not fire_broken:
				stockade=true
				progress=_work/365
				objective="摧毁"+("西" if b.point==2 else "东")+"侧火台 · 解除封锁"
				_say("军士：守将已死，火台却还在发令！")
				return
			if b.point!=1:
				_open(b)
			b.point+=1
			progress=0
			_recover(b,45)
			if b.point<COLUMN.size():
				_rival(b)
			else:
				objective="六将已斩 · 奔赴黄河渡口"
				_say("船家：关将军！船在这里，快上船！")
		3:
			_return_to_bridge(b)
var _crew_wait:=0.0
func _crew_action(b,dt:float)->void:
	_crew_wait=maxf(0,_crew_wait-dt)
	if _crew_wait>0 or duel:
		return
	var ram:bool=b.stage==0 and b.point==2
	var post:bool=b.stage==2 and b.point in [2,4] and not fire_broken
	if not (ram or post or (b.stage==1 and b.point in [0,2]) or (b.stage==3 and b.point in [2,10])):
		return
	var target:=fire_post(b.point) if post else destination(b)
	var worker=b.crew_at(target,4.5)
	if worker and strike(b,65,4.5,worker):
		_crew_wait=2.0 if ram else 1.25
	else:
		_crew_wait=0.2

func tick(b,dt:float)->void:
	if won or b.hp<=0:
		return
	_timer-=dt
	if _timer<=0 and dialogue!="":
		_say(_reply)
	ram_kick=maxf(0,ram_kick-dt)
	_crew_action(b,dt)
	if b.stage==1:
		_rockfall(b,dt)
	_defense(b,dt)
	if b.hp<=0:
		return
	if boss_active:
		if b.boss.hp<=0:
			_victory(b)
			return
		progress=1.0-b.boss.hp/b.enemy_hp
		var phase:=int(progress>=0.33)+int(progress>=0.68)
		if b.phase!=phase:
			b.phase=phase
			if duel:
				_say("吕布：再接我一招！" if phase==1 else "吕布：好！这才配称天下英雄！")
				b.boss.sequence=3 if phase==1 else 0
				_work=minf(_work,0.75)
		if duel:
			_duel_tick(b,dt)
		elif b.stage==2:
			_counterattack(b)
		return
	match b.stage:
		0:_siege(b,dt)
		1:
			if b.point==3 and _capture(b,dt,1.6):
				b.point=4
				progress=0
				volley=0
				objective="雪谷赴约 · 入阵单挑吕布"
				_say("吕布：尔等既夺我军旗，可敢入谷一战？")
			if b.point==4 and b.player.distance_to(destination(b))<6.5:
				_challenge(b)
		2:
			if stockade:
				if fire_broken:
					_victory(b)
			elif b.player.distance_to(destination(b))<3.5:
				won=true
				progress=1
				_say("关羽：大哥，云长来了！")
		3:_sortie(b,dt)
func snapshot()->Dictionary:
	var data:={"boss_health":_boss_health,"drum":drum,"beacon":beacon,"flank":flank}
	data.map_revision=4
	data.intercept=intercept
	data.rock_time=rock_time
	data.rolling_log=rolling_log
	data.rock_hit=rock_hit
	data.rock_victims=rock_victims.duplicate()
	data.salvo_from=salvo_from.duplicate()
	data.stockade=stockade
	data.fire_broken=fire_broken
	for field in FIELDS:
		data[field]=get(field)
	return data
func restore(b,data:Dictionary)->void:
	for field in FIELDS:
		set(field,data[field])
	_boss_health=data.boss_health
	rock_time=data.get("rock_time",-1.0)
	rolling_log=data.get("rolling_log",false)
	rock_hit=data.get("rock_hit",false)
	rock_victims=data.get("rock_victims",PackedInt32Array())
	salvo_from=data.get("salvo_from",PackedVector3Array())
	stockade=data.stockade
	fire_broken=data.fire_broken
	drum=data.drum
	beacon=data.beacon
	flank=data.flank
	if boss_active:
		b.enemy_hp=_boss_health
	terrain.opened=_opened
	intercept=data.get("intercept",0)
	if data.get("map_revision",1)<4:
		_relocate(b,data.get("map_revision",1))
func _relocate(b,previous:int)->void:
	b.arrows.clear()
	volley=0
	for i in _ranks.size():
		b.units[i].pos=_ranks[i]
	if b.stage==0:
		ram_z=lerpf(-12,-437.5,clampf((-12-ram_z)/(275.5 if previous==3 else (115.5 if previous==2 else 45.5)),0,1))
		for encounter in INTERCEPTS:
			if ram_z<=encounter[0]:
				intercept+=1
		b.boss.pos=terrain.at(0,-455)
	elif b.stage==1:
		_arena=terrain.at(0,-361)
		b.boss.pos=terrain.at(0,-365) if duel else terrain.at(-131*flank,-387)
	elif b.stage==2 and boss_active:
		var gate:Vector2=terrain.PASSES[CROSSING[b.point]]
		b.boss.pos=terrain.at(85,-78) if b.point==2 else (terrain.at(-119,-218) if b.point==4 else terrain.at(gate.x,gate.y+5))
	elif b.stage==3 and boss_active:
		var raid:Vector2=RAIDS[b.point/2][0]
		b.boss.pos=terrain.at(raid.x,raid.y)
	if b.point==0:
		b.player=terrain.at(0,9)
	elif b.stage==2:
		var gate:Vector2=terrain.PASSES[maxi(_opened-1,0)]
		b.player=terrain.at(gate.x,gate.y-3)
	elif b.stage==3:
		var raid:Array=RAIDS[mini(6,b.point/2)]
		b.player=terrain.at(raid[0].x,raid[0].y) if b.point%2 else terrain.at(raid[1],3)
	else:
		b.player=terrain.constrain(destination(b)+Vector3.BACK*5,0.52)
