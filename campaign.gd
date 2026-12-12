extends RefCounted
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
	[Vector2(-88,-84),-92,"寻回左军牙旗","简雍：坡下有面倒旗，或有夫人的消息。"],
	[Vector2(84,-132),92,"重击东岭烽车","斥候：敌人靠烽火合围，先断了那团火！"],
	[Vector2(0,-188),0,"夺回中军鼓","军士：鼓声一响，走散的弟兄就知道往哪去。"],
	[Vector2(-92,-184),-92,"夺青釭剑","夏侯恩：识得丞相的青釭剑么？"],
	[Vector2(92,-236),92,"井旁寻阿斗","糜夫人：孩子交给将军了，莫再回头！"],
	[Vector2(-8,-252),0,"重击曹军大纛","赵云：斩了中军大纛，乱其号令！"],
	[Vector2(92,-152),92,"击退追将","张飞：子龙，桥头交给我，你去断他追兵！"]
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
const FIELDS:=["won","objective","dialogue","progress","boss_name","boss_active","duel","ram_z","ram_hits","ram_kick","_timer","_work","_arena","_opened","_charge","_wind","_stagger","_line","_reply","volley","impact_at","_salvo","_ambush","mount","_post_clock"]
var terrain
var stockade:=false
var fire_broken:=false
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
var ram_z:=-48.0
var ram_hits:=0
var ram_kick:=0.0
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
var _station:=PackedInt32Array()
var posts:Array=[]
var packs:Array=[]
var mount:=false
var _post_clock:=0.0
var arena:Vector3:
	get:return _arena
var charge_direction:Vector3:
	get:return _line
var warning:float:
	get:return _wind
func setup(b)->void:
	terrain=load("res://terrain.gd").new(b.stage)
	b.player=terrain.at(0,35)
	b.boss.hp=0
	b.boss.pos=terrain.at(0,-296)
	b.point=0
	b.phase=0
	_gate_health=b.gate
	posts.clear()
	packs.clear()
	mount=false
	_post_clock=0
	_deploy(b)
	_seed_posts(b)
	match b.stage:
		0:
			objective="夺西坡烽台 · 近台压制守兵"
			_say("孙坚：关下飞矢如雨！谁替我夺下西坡？","军士：走左边山道，先断敌人的号火！")
		1:
			objective="择一路 · 东岭断骑兵 / 西营断齐射"
			_say("公孙瓒：东岭战鼓催骑，西营旗号引箭。","张飞：先拔一处！想稳妥，就把两翼都挑了！")
		2:
			_rival(b)
		3:
			_ride(b)
func _post(label:String,x:float,z:float,side:int,cap:=14)->Dictionary:
	return {"label":label,"pos":terrain.at(x,z),"side":side,"capture":0.0,"spawn":2.0+randf()*3.0,"supply":6.0+randf()*5.0,"troops":0,"cap":cap}
func _seed_posts(b)->void:
	match b.stage:
		0:
			posts=[_post("南营",0,45,1,10),_post("山道哨",-40,-20,-1,12),_post("西坡烽台",-76,-72,-1,16),_post("左翼营",-90,-120,-1,12),_post("官道营寨",19,-136,-1,14),_post("中道据点",0,-180,-1,12),_post("关前拒马",0,-211,-1,16),_post("侧门营",50,-240,-1,12),_post("关城内寨",0,-275,-1,12)]
		1:
			posts=[_post("谷口大营",0,40,1,10),_post("中军牙旗",0,-68,-1,12),_post("东岭战鼓",76,-76,-1,14),_post("东谷哨",40,-110,-1,12),_post("西营号旗",-92,-108,-1,14),_post("西谷哨",-50,-140,-1,12),_post("雪谷辎重",0,-160,-1,12),_post("谷底营",20,-240,-1,12)]
		2:
			posts=[_post("东岭关",-28,-19,-1,12),_post("岭间哨",0,-50,-1,10),_post("洛阳南",28,-83,-1,12),_post("官道驿",-10,-115,-1,10),_post("汜水关前",-28,-147,-1,14),_post("关外营",28,-180,-1,12),_post("荥阳驿",28,-211,-1,12),_post("渡口前哨",0,-245,-1,10),_post("黄河渡口",-28,-275,-1,10)]
		3:
			posts=[_post("西桥大营",-92,13,1,10),_post("中桥大营",0,13,1,10),_post("东桥大营",92,13,1,10),_post("坡南哨",-40,-60,-1,12),_post("桥北敌营",0,-100,-1,12),_post("东岭敌营",84,-132,-1,14),_post("长坂坡寨",0,-160,-1,16),_post("中坡营",-30,-200,-1,12),_post("井亭营",92,-236,-1,12)]
	for post in posts:
		if post.side<0:
			b.reinforce(post.pos,1 if b.stage!=3 else 0,post.cap)
			post.troops=post.cap
func _deploy(b)->void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=360+b.stage
	for i in b.ENEMIES:
		var rank:float=float(i)/b.ENEMIES
		var wing:=1.0 if i%2 else -1.0
		var col:=float((i/2)%19)
		var x:=wing*(4.0+col*6.7)+rng.randf_range(-1.4,1.4)
		var z:=-rank*216.0+rng.randf_range(-2.4,2.4)
		var post:=-1
		match b.stage:
			0:
				if col<4:
					x*=0.68
				elif col>10:
					z=-48.0-rank*120.0+wing*32
			1:
				x*=0.8+rank*0.22
				z-=absf(x)*0.23
			2:
				post=mini(4,int(rank*5))
				var gate:Vector2=terrain.PASSES[post]
				z=gate.y+4.8+fmod(rank*5,1.0)*44.0
				x=clampf(x*0.8+gate.x,-130.0,130.0)
			3:
				z=-44.0-rank*236.0
				if i%5<2:
					x=wing*(68.0+fmod(col,10.0)*5.6)
		var u=b.units[i]
		u.pos=terrain.constrain(Vector3(x,0,z),0.5)
		_ranks.append(u.pos)
		_station.append(post)
	for i in range(b.ENEMIES,b.ENEMIES+b.ALLIES):
		var u=b.units[i]
		var side:=-1 if i%32<16 else 1
		if b.stage==2:
			u.pos=terrain.at(side*(52.0+(i%16)*1.9),44.0+float(i%5)*4.0)
		else:
			u.pos=terrain.at(side*(13.0+(i%16)*4.5),29.0+floorf((i-b.ENEMIES)/32.0)*5.1)
func hold(b,i:int,u)->bool:
	if b.stage==2 and u.kind==4:
		u.moving=false
		return true
	if i>=_ranks.size():
		return false
	if _station[i]>_opened or (u.pos.distance_squared_to(b.player)>83*83 and u.pos.distance_squared_to(_ranks[i])<26):
		u.moving=false
		return true
	return false
func pace(b,direction:Vector3)->float:
	var rate:float=terrain.pace(b.player,direction)
	return rate*(1.12 if mount and rate>1.05 else 1.0)
func _say(text:String,reply:="")->void:
	dialogue=text
	_reply=reply
	_timer=4.5
func _boss(b,title:String,p:Vector3,health:float)->void:
	boss_active=true
	boss_name=title
	health*=b.enemy_scale()
	b.enemy_hp=health
	_boss_health=health
	b.phase=0
	b._phase_seen=0
	var u=b.boss
	u.pos=p
	u.hp=health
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
	var x:float=92.0 if i==2 else (-64.0 if i==4 else gate.x)
	fire_broken=false
	stockade=false
	_work=0
	_boss(b,COLUMN[i],terrain.at(x,gate.y+10),[1080,1190,1140,1260,1350,1830][i])
	b.boss.sequence=[1,0,2,3,1,2][i]
	var reply:="关羽：封金挂印，只为今日兄弟重逢！" if i==0 else ""
	if i in [2,4]:
		reply="斥候：击破侧翼火台，便能断箭开门！"
		objective+=" · 破火台"
		b.reinforce(fire_post(i),2,48)
	_say(SALUTES[i],reply)
func fire_post(i:int)->Vector3:
	return terrain.at(-84,-60) if i==2 else terrain.at(96,-184)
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
			b.reinforce(terrain.at(raid[1],-54),3 if i%2==0 else 1,36)
		return
	_say(raid[3])
	objective=ORDINAL[i]+"进 · "+raid[2]
	if i>=2:
		b.reinforce(terrain.at(p.x,p.y+24),[0,0,1,2,3,1,2][i],84)
	if i==3 or i==6:
		_boss(b,"夏侯恩" if i==3 else "张郃",terrain.at(p.x,p.y),1240 if i==3 else 1860)
func _target(b)->Vector3:
	if boss_active:
		return b.boss.pos
	match b.stage:
		0:
			match b.point:
				0:return terrain.at(-76,-72)
				1,2:return terrain.at(0,ram_z+10)
				_:return terrain.at(0,-275)
		1:
			match b.point:
				0:return wing(b.player.x>=-16)
				2:return terrain.at(88*flank,-208)
				3:return terrain.at(0,-68)
				_:return terrain.at(0,-168)
		2:
			if stockade:
				return fire_post(b.point)
			return terrain.at(-28,-304)
	var raid:Array=RAIDS[mini(6,b.point/2)]
	var p:Vector2=raid[0]
	return terrain.at(raid[1],12.0) if b.point%2 else terrain.at(p.x,p.y)
func wing(east:bool)->Vector3:
	return terrain.at(76,-76) if east else terrain.at(-92,-108)
func goal(b)->Vector3:
	if b.stage==1:
		if b.point==0 and b.player.x<-16 and b.player.z>-52 and b.player.x>-76:
			return terrain.at(-84,-36)
		if b.point==1 and b.player.z>-124 and b.player.x>8 and flank==1:
			return terrain.at(0,-104)
		if b.point==3 and b.player.z<-116 and b.player.x>12:
			return terrain.at(0,-136)
	if b.stage==2 and _opened>0:
		var gate:Vector2=terrain.PASSES[_opened-1]
		if b.player.z>gate.y-3.2:
			return terrain.at(gate.x,gate.y-14)
	if b.stage==3:
		var bridge:float=RAIDS[mini(6,b.point/2)][1]
		if b.point%2==0 and b.player.z>-36:
			return terrain.at(bridge,-50 if absf(b.player.x-bridge)<16 or b.player.z<0 else 0)
	return _target(b)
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
func _outpost(b,power:float,radius:float)->bool:
	var east:bool=b.player.x>=0
	var p:=wing(east)
	if b.player.distance_to(p)>minf(radius+0.5,6.5) or (drum if east else beacon)>=WING_POWER:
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
	if not east:
		volley=0
	_flip_post_near(b,p,1)
	if flank==0:
		flank=1 if east else -1
		b.point=1
		progress=0
		objective="穿越雪谷 · 击破"+("西" if east else "东")+"阵臧霸"
		_boss(b,"臧霸",terrain.at(-88*flank,-192),1450)
		if east:
			_say("斥候：敌骑已断！小心西营齐射，瞄准雪地红圈。","臧霸：想过雪谷，先过我这一关！")
		else:
			_say("斥候：敌弓已哑，东岭铁骑从侧翼杀来了！","臧霸：东阵听令，绕后截断退路！")
			b.reinforce(terrain.at(28,-88),3,84)
	else:
		_say("军士：鼓旗尽折，西凉军两翼都断了！")
	b.sound.emit("kill")
	return true
func strike(b,power:float,radius:float)->bool:
	if b.stage==2 and b.point in [2,4] and not fire_broken:
		var post:=fire_post(b.point)
		if b.player.distance_to(post)<=minf(radius+0.5,5.5):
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
				_flip_post_near(b,post,1)
			return true
	if b.stage==1 and b.point<4 and _outpost(b,power,radius):
		return true
	if won or boss_active:
		return false
	var target:=_target(b)
	var distance:float=b.player.distance_to(target)
	var heavy:bool=b.action=="heavy" or b.action=="musou"
	if b.stage==0 and b.point==2 and distance<=5 and heavy and ram_kick<=0:
		ram_kick=0.54
		ram_hits+=1
		b.gate=_gate_health*(3-ram_hits)/3.0
		progress=ram_hits/3.0
		b.effect.emit("slam",terrain.at(0,-244),Vector3.FORWARD,6.0)
		b.sound.emit("heavy")
		if ram_hits>=3:
			_open(b)
			b.point=3
			b.breached.emit()
			objective="冲入关城 · 迎战华雄"
			_say("华雄：好胆量！竟敢撞开我汜水关！")
			progress=0
			_flip_post_near(b,terrain.at(0,-211),1)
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
			b.reinforce(terrain.at(0,-56),1,105)
			_flip_post_near(b,terrain.at(flank*88,-208),1)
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
	if b.player.distance_to(_target(b))>4.8:
		return false
	var pressure:=0
	for u in b.units:
		if u.hp>0 and u.kind!=4 and u.pos.distance_squared_to(b.player)<25:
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
func _flip_post_near(b,p:Vector3,side:int)->void:
	var best:Dictionary={}
	var nearest:=INF
	for post in posts:
		var d:float=post.pos.distance_squared_to(p)
		if d<nearest:
			nearest=d
			best=post
	if not best.is_empty() and nearest<2300:
		_claim(b,best,side)
func _claim(b,post:Dictionary,side:int)->void:
	if post.side==side:
		return
	post.side=side
	post.capture=0
	post.troops=0
	post.spawn=0.4
	post.supply=1.0
	if side>0:
		if not mount:
			mount=true
			b.message("夺得战马 · 官道缓行")
		b.message("占领 · "+post.label)
		_spawn_garrison(b,post,true,mini(8,post.cap))
		b.effect.emit("spark",post.pos+Vector3.UP*2,Vector3.UP,5.0)
		b.sound.emit("kill")
	else:
		b.message("阵地易主 · "+post.label+" 失守")
		_spawn_garrison(b,post,false,mini(10,post.cap))
		b.effect.emit("slam",post.pos,Vector3.DOWN,3.5)
func _spawn_garrison(b,post:Dictionary,ally:bool,count:int)->void:
	if not ally:
		b.reinforce(post.pos,1 if count>4 else 0,count)
		post.troops=mini(post.cap,post.troops+count)
		return
	var sent:=0
	for i in range(b.ENEMIES,b.ENEMIES+b.ALLIES):
		var u=b.units[i]
		if u.hp>0 or u.fall>0:
			continue
		var p:Vector3=terrain.constrain(post.pos+Vector3((sent%8-3.5)*1.35,0,floorf(sent/8.0)*1.4-1.2),0.45)
		u.kind=4
		u.pos=p
		u.hp=60
		u.wait=0.35
		u.fall=0
		u.wind=0
		u.dash=0
		u.stun=0
		u.target=-1
		u.face=(b.player-p).slide(Vector3.UP).normalized()
		sent+=1
		post.troops=mini(post.cap,post.troops+1)
		if sent>=count:
			break
func _count_near(b,p:Vector3,ally:bool,radius:float)->int:
	var n:=0
	var r2:=radius*radius
	for u in b.units:
		if u.hp<=0:
			continue
		var is_ally:bool=u.kind==4
		if is_ally!=ally:
			continue
		if u.pos.distance_squared_to(p)<=r2:
			n+=1
	if not ally and b.boss.hp>0 and b.boss.pos.distance_squared_to(p)<=r2:
		n+=1
	return n
func _tick_posts(b,dt:float)->void:
	if duel or won:
		return
	_post_clock+=dt
	for i in range(packs.size()-1,-1,-1):
		var pack:Dictionary=packs[i]
		pack.life-=dt
		if pack.life<=0 or b.player.distance_squared_to(pack.pos)<2.4*2.4:
			if pack.life>0:
				_recover(b,38)
				b.rage=minf(100,b.rage+18)
				b.effect.emit("spark",pack.pos+Vector3.UP,Vector3.UP,2.5)
			packs.remove_at(i)
	for post in posts:
		post.spawn=maxf(0,post.spawn-dt)
		post.supply=maxf(0,post.supply-dt)
		var allies:=_count_near(b,post.pos,true,12.0)
		var foes:=_count_near(b,post.pos,false,12.0)
		var hero:bool=b.player.distance_squared_to(post.pos)<12.0*12.0
		if post.side<0:
			var push:=(1.35 if hero else 0.0)+allies*0.22-foes*0.12
			if push>0.05:
				post.capture=minf(1.0,post.capture+dt*push/4.2)
			elif foes>allies:
				post.capture=maxf(0.0,post.capture-dt*0.35)
			if post.capture>=1.0:
				_claim(b,post,1)
		else:
			var push:=foes*0.28-(1.1 if hero else 0.0)-allies*0.18
			if push>0.08:
				post.capture=minf(1.0,post.capture+dt*push/5.0)
			else:
				post.capture=maxf(0.0,post.capture-dt*0.4)
			if post.capture>=1.0:
				_claim(b,post,-1)
		if post.spawn<=0 and post.troops<post.cap:
			var batch:=mini(3,post.cap-post.troops)
			_spawn_garrison(b,post,post.side>0,batch)
			post.spawn=7.5 if post.side>0 else 6.2
		if post.side>0 and post.supply<=0 and packs.size()<8:
			var spot:Vector3=terrain.constrain(post.pos+Vector3(randf_range(-2.5,2.5),0,randf_range(-2.5,2.5)),0.4)
			packs.append({"pos":spot,"life":28.0})
			post.supply=12.0
			b.effect.emit("spark",spot+Vector3.UP*0.5,Vector3.UP,1.5)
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
				b._incoming(null,21 if b.point==4 else 14)
			_salvo=2.7 if signal_fire else 1.8
		return
	if signal_fire and (absf(b.player.x)>30 or b.player.z>8):
		return
	if pass_fire and b.point==1 and b.player.distance_squared_to(b.boss.pos)>72*72:
		return
	_salvo-=dt
	if _salvo<=0:
		volley=1.18
		impact_at=b.player
		b.sound.emit("bow")
func _counterattack(b)->void:
	var trigger:=19.0 if b.point==5 else 44.0
	if _ambush or b.boss.pos.distance_squared_to(b.player)>trigger*trigger:
		return
	_ambush=true
	if b.point==3:
		var count:=0
		for i in b.ENEMIES:
			var u=b.units[i]
			if _station[i]!=_opened or u.hp<=0 or u.kind==2:
				continue
			var p:Vector3=b.player+Vector3((1 if count%2 else -1)*(10.0+count*0.4),0,3.75+count%5)
			u.pos=terrain.constrain(p,0.45)
			u.wind=0
			u.dash=0
			u.target=-1
			u.wait=0.75
			count+=1
			if count>=12:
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
			if _capture(b,dt,2.6):
				b.point=1
				_work=0
				progress=0
				objective="随冲车前行 · 清开车前守军"
				_say("军士：烽台已夺！靠近冲车，沿官道直抵城门！")
				_recover(b,45)
				_flip_post_near(b,terrain.at(-76,-72),1)
		1:
			if b.player.distance_to(_target(b))>6.0:
				return
			var defenders:=0
			for u in b.units:
				if u.hp>0 and u.kind!=4 and absf(u.pos.x)<10 and u.pos.z<ram_z and u.pos.z>ram_z-24:
					defenders+=1
					if defenders>=3:
						break
			ram_z=maxf(-230.0,ram_z-dt*(0.95 if defenders>=3 else 5.3))
			progress=(-48.0-ram_z)/182.0
			if ram_z<=-230.0:
				b.point=2
				progress=0
				objective="冲车旁重击三次 · 撞开城门"
				_say("军士：举槌！听将军号令，合力撞门！")
		3:
			if b.player.z<-252:
				b.point=4
				_boss(b,"华雄",terrain.at(0,-296),2080)
				_recover(b,70)
				objective="温酒尚热 · 斩华雄"
				_say("关羽：且把酒斟下，某去便来。")
func _challenge(b)->void:
	duel=true
	_arena=terrain.at(0,-168)
	b.reinforce(terrain.at(0,-216),1,60)
	_boss(b,"吕布",terrain.at(0,-184),5450)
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
		if d.length_squared()<48*48:
			var edge:Vector3=Vector3.RIGHT.rotated(Vector3.UP,i*2.4)*(48.8+(i%7)*2.1)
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
	b.player=_ring(b.player,42.0)
	var u=b.boss
	u.pos=_ring(u.pos,42.0)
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
		u.pos=_ring(u.pos+_line*dt*28,42.0)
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
		if b.player.distance_to(_target(b))<=4.0:
			b.point+=1
			_recover(b,60)
			if b.point==RAIDS.size()*2:
				won=true
				_say("刘备：子龙一身是胆！")
			else:
				_ride(b)
		return
	if b.point in [0,4,8] and _capture(b,dt,1.6 if b.point!=4 else 3.0):
		_return_to_bridge(b)
		_flip_post_near(b,_target(b),1)
func _victory(b)->void:
	boss_active=false
	duel=false
	progress=1
	if b.stage==1 and b.point==1:
		b.point=2
		progress=0
		_work=0
		objective="横穿后营 · 重击摧毁"+("东" if flank==1 else "西")+"营辎重"
		_say("臧霸：拦住他们，莫让后营失火！")
		b.reinforce(terrain.at(64*flank,-192),3 if drum<WING_POWER else 1,102)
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
				if b.point-1<_opened and b.point-1<posts.size():
					_claim(b,posts[mini(posts.size()-1,CROSSING[b.point-1])],1)
			else:
				objective="六将已斩 · 奔赴黄河渡口"
				_say("船家：关将军！船在这里，快上船！")
		3:
			_return_to_bridge(b)
func tick(b,dt:float)->void:
	if won or b.hp<=0:
		return
	_timer-=dt
	if _timer<=0 and dialogue!="":
		_say(_reply)
	ram_kick=maxf(0,ram_kick-dt)
	_defense(b,dt)
	_tick_posts(b,dt)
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
			if b.point==3 and _capture(b,dt,2.0):
				b.point=4
				progress=0
				volley=0
				objective="雪谷赴约 · 入阵单挑吕布"
				_say("吕布：尔等既夺我军旗，可敢入谷一战？")
				_flip_post_near(b,terrain.at(0,-68),1)
			if b.point==4 and b.player.distance_to(_target(b))<6.5:
				_challenge(b)
		2:
			if stockade:
				if fire_broken:
					_victory(b)
			elif b.player.distance_to(_target(b))<3.5:
				won=true
				progress=1
				_say("关羽：大哥，云长来了！")
		3:_sortie(b,dt)
func snapshot()->Dictionary:
	var data:={"boss_health":_boss_health,"drum":drum,"beacon":beacon,"flank":flank}
	data.stockade=stockade
	data.fire_broken=fire_broken
	data.posts=posts.duplicate(true)
	data.packs=packs.duplicate(true)
	for field in FIELDS:
		data[field]=get(field)
	return data
func restore(b,data:Dictionary)->void:
	for field in FIELDS:
		set(field,data[field])
	_boss_health=data.boss_health
	stockade=data.stockade
	fire_broken=data.fire_broken
	drum=data.drum
	beacon=data.beacon
	flank=data.flank
	posts=data.get("posts",[]).duplicate(true)
	packs=data.get("packs",[]).duplicate(true)
	if boss_active:
		b.enemy_hp=_boss_health
	terrain.opened=_opened
