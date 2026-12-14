extends RefCounted

# 游军与主线守将共享战场，独立记录各自的兵力和军令。
const ALLIES:=[
	["程普","黄盖","韩当"],["公孙瓒","严纲","田楷"],
	["周仓","廖化","关平"],["糜芳","简雍","刘封"]]
const FOES:=[
	["胡车儿","徐荣","李蒙","王方"],
	["魏续","宋宪","侯成","高顺"],
	["蔡阳","杜远","孟达","夏侯惇"],
	["曹纯","夏侯尚","焦触","文聘"]]
const REPORTS:=[
	["烽火熄灭，西凉伏兵从坡后杀出！","冲车受阻，敌将绕到我军背后！"],
	["侧营告急，山道伏兵截击我军！","辎重起火，高顺率部封锁退路！"],
	["首关失守，追兵抄小道赶来！","关前鼓响，夏侯惇绕后追至！"],
	["首批百姓过桥，敌军从河滩包抄！","桥北尘起，文聘率兵截断归路！"]]
const SIZE:=13
var events:Dictionary={}

func _entry(b,direction:Vector3)->Vector3:
	# 优先从侧路或身后入场，避开墙内、水面和封闭关口。
	var best:Vector3=b.player
	var score:=-INF
	for angle:float in [0.0,0.46,-0.46,0.94,-0.94,1.57,-1.57,PI]:
		for d in [23,18,14]:
			var p:Vector3=b.constrain(b.player+direction.rotated(Vector3.UP,angle)*d,3.5)
			var offset:Vector3=(p-b.player).slide(Vector3.UP)
			if offset.length()<12 or not b.campaign.terrain.clear_line(b.player,p):
				continue
			var value:=direction.dot(offset.normalized())*12+offset.length()
			if value>score:
				best=p
				score=value
	return best

func _deploy(b,key:String,title:String,task:String,origin:Vector3,friendly:=false)->void:
	if events.has(key) or b.units.size()+SIZE>b.UNIT_CAP:
		return
	var first:int=b.units.size()
	var heading:Vector3=(b.player-origin).slide(Vector3.UP).normalized()
	if friendly or heading.is_zero_approx():
		heading=Vector3.FORWARD
	for n in SIZE:
		var kind:=4 if friendly else (1 if n in [1,2,3,4,5] else 0)
		b.units.append(b.Unit.new(kind,origin,0.45+n*0.043))
	var group=b.form_squad(first,origin,heading,-1,SIZE)
	group.task=task
	group.reserve=true
	if title!="":
		var captain=b.units[first]
		captain.officer=title
		captain.equip(title)
		captain.hp=650.0 if friendly else 820.0+55*b.stage
	if friendly:
		b.friends+=SIZE
	events[key]=true
	b._orders_in=0

func update(b)->void:
	if b.campaign.duel:
		return
	if b.friends>0 and not events.has("先锋"):
		for i in 3:
			var task:String=["护军","先锋","守营"][i]
			_deploy(b,task,ALLIES[b.stage][i],task,b.campaign.terrain.at((i-1)*9,14+i*2),true)
	if not events.has("追击"):
		_deploy(b,"追击",FOES[b.stage][0],"追击",_entry(b,Vector3.FORWARD))
		_deploy(b,"袭营",FOES[b.stage][1],"袭营",_entry(b,Vector3.LEFT))
	if b.campaign.boss_active and b.boss.hp>0:
		var key:String="亲卫"+b.campaign.boss_name
		if not events.has(key):
			_deploy(b,key,"",key,b.constrain(b.boss.pos-b.boss.face*4,2.5))
	for i in 2:
		var key:="伏兵"+str(i)
		if events.has(key) or b.point<[[1,5],[1,3],[1,3],[1,6]][b.stage][i]:
			continue
		var dir:Vector3=b.face.rotated(Vector3.UP,PI if i else PI/2)
		var entry:=_entry(b,dir)
		if entry==b.player:
			continue
		_deploy(b,key,FOES[b.stage][2+i],"截击" if i==0 else "追击",entry)
		if events.has(key):
			b.message(REPORTS[b.stage][i])
			b.notice_time=3.4
			b.sound.emit("rally")
			b.effect.emit("rally",entry,dir,5)
		break

func goal(b,group)->Vector3:
	match group.task:
		"先锋":return b.campaign.destination(b)
		"护军":return b.player-b.face*3
		"守营","袭营":return b.campaign.terrain.at(0,12)
		"截击":return b.player+b.face*3
	if group.task.begins_with("亲卫") and b.campaign.boss_active and group.task=="亲卫"+b.campaign.boss_name:
		return b.boss.pos
	return b.player
