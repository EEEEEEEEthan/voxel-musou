extends Camera3D

const Battle = preload("res://battle.gd")
var yaw := 0.0
var tilt := 0.0
var zoom := 1.0
var shoulder := 1.0
var opening := 0.0
var center := Vector3.ZERO
var _offset := Vector3.ZERO
var _arm := 1.0
var _last_yaw := 0.0
var _end_offset := Vector3.ZERO
var _end_focus := Vector3.ZERO
var _end_start := 0.0
var _end_yaw := 0.0
var _end_fov := 0.0
var _end_lift := 0.0
var _end_land := 0.0
var _last_hand := 1.0
var _event_side := 1.0
var _focus_pull := Vector3.ZERO
var _framed := false
var _tracking := false
var _warning_bias:=Vector3.ZERO

func orbit(motion: Vector2):
	yaw -= motion.x * 0.003
	tilt = clampf(tilt + motion.y * 0.003, -0.38, 0.84)

func begin(b: Battle, resume: bool):
	yaw = 0.0
	tilt = 0.0
	near = 0.07
	far = 500
	center = b.player
	_last_yaw = yaw
	_offset = Vector3.ZERO
	_focus_pull = Vector3.ZERO
	_framed = false
	_tracking = false
	_warning_bias=Vector3.ZERO
	_arm = 1.0
	opening = 0 if resume else 1.0
	fov = 61.0 if resume else 68.0

func portrait(b: Battle, time: float, close_up: bool):
	var swing := sin(time*0.21)
	b.face = Vector3(-0.44 + swing*0.12,0,1).normalized()
	fov = 37.5
	var dist := 5.4 if close_up else 4.9
	position = b.player + Vector3(0.3 + swing*0.51,1.57+0.12*swing,dist)
	look_at(b.player + Vector3(-1.43 if close_up else -1.28,1.43,0))

func follow(b: Battle, dt: float):
	var locked := b.lock >= 0
	var aim := Vector3.ZERO
	if locked:
		aim = b.units[b.lock].pos - b.player
		if aim.length() > 1.1:
			var error := angle_difference(yaw,atan2(-aim.x,-aim.z))
			yaw += clampf(error*(1-exp(-5.7*dt)),-dt*3.7,dt*3.7)
	var forward := Vector3.FORWARD.rotated(Vector3.UP,yaw)
	var side := forward.cross(Vector3.UP)
	opening = maxf(0.0,opening - dt / (1.4 if b.speed.length() > 0.1 else 2.4))
	var wide := smoothstep(0,1,opening)
	var rush := smoothstep(3,9,b.speed.length())
	var dodge := sin(b.progress*PI)*side.dot(b.face) if b.action == "dodge" else 0.0
	var punch := b.strike * b.strike
	var kick := b.impact * b.impact
	var boom := sin(TAU * b.blast) * b.blast
	var turn := clampf(angle_difference(_last_yaw,yaw),-0.14,0.14)
	_last_yaw = yaw
	var distance := (5.95 + 0.8*rush + boom*2.3 - punch*0.55 + kick*0.47)*zoom
	var lateral := shoulder * (0.9 + 0.65*dodge - 0.22*punch) + turn * 3
	if locked:
		lateral += 1.8*(1-smoothstep(3.0,12.0,aim.length()))
	# 重心随跑动略滞后；转向输入直接作用于机臂，避免指针粘滞。
	center = center.lerp(b.player,1-exp(-13*dt))
	var high := 2.15 + 0.42*rush + b.blast*0.4
	var pull := Vector3.ZERO
	var lens := 0.0
	# 特写仅偏移取景机臂，绝不修改输入的朝向或锁定轴线。
	if b.closeup > 0:
		var k := 1.0-b.closeup
		var blend := smoothstep(0.0,0.28,k)*(1.0-smoothstep(0.43,1.0,k))
		if not _framed or k < 0.06:
			_event_side = -1 if side.dot(b.focus-b.player) < -0.1 else 1
		_framed = true
		var target := (b.focus-b.player).limit_length(3.6)
		match b.precision:
			"parry":
				pull = target * (0.31*blend)
				lateral += 1.55*blend*_event_side
				distance -= 2.25*blend
				high -= 1.73*blend
				lens -= 8.5*blend
			"evade":
				pull = target * (0.24*blend)
				lateral -= 2.7*blend*_event_side
				distance -= 0.85*blend
				high -= 1.15*blend
				lens += 3.5*blend
	else:
		_framed = false
	_focus_pull = _focus_pull.lerp(pull,1-exp(-17*dt))
	var desired := Vector3(lateral, high, distance).rotated(Vector3.RIGHT,-tilt)
	desired = desired.lerp(Vector3(-4.5,13.0,15.5),wide)
	var fanfare:=0.0
	if b.celebration>0:
		var phase:=1.0-b.celebration/b.FANFARE
		fanfare=smoothstep(0,0.31,phase)*(1-smoothstep(0.63,1,phase))
		var sweep:=Vector3(0,19.0,15.5).rotated(Vector3.UP,lerpf(-0.82,0.84,phase))
		desired=desired.lerp(sweep,fanfare)
		lens+=6*fanfare
	_offset = _offset.lerp(desired,1-exp(-12*dt)) if not _offset.is_zero_approx() else desired
	var burst_lift:float=b.Move.burst_height(b.hero,b.progress) if b.action=="musou" else 0.0
	var pivot:=center+Vector3.UP*(1.52+(b.air_height+burst_lift)*0.49)
	var look := pivot + forward*(1.1+wide*17) + side*0.34 + _focus_pull
	if locked:
		look += aim.limit_length(6)*0.28
	var danger:=b.danger.slide(Vector3.UP)
	var bias:=Vector3.ZERO
	if danger.length_squared()>4 and not b.campaign.duel and fanfare<=0:
		var heading:=danger.normalized()
		var weight:=0.54 if locked else 1.0
		var turn_to:=clampf(side.dot(heading)*1.98,-1.64,1.64)
		var lift:=0.38 if b.incoming_riders else 1.12
		bias=(side*turn_to+Vector3.UP*lift)*weight
	_warning_bias=_warning_bias.lerp(bias,1-exp(-dt*(6 if bias!=Vector3.ZERO else 4)))
	look+=_warning_bias
	lens+=_warning_bias.length()*2.5
	if fanfare>0:
		var flag:Vector3=b.campaign.terrain.forts[b.claimed].flag
		look=look.lerp(flag+Vector3.UP*2.5,fanfare)
	var camera_pos := pivot + _offset.rotated(Vector3.UP,yaw)
	camera_pos.y = maxf(camera_pos.y,b.campaign.terrain.height(camera_pos)+0.66)
	camera_pos += side*kick*sin(kick*9)*0.11
	_last_hand = -1.0 if b.combo%2 else 1.0
	camera_pos += (side*_last_hand+Vector3.UP*0.6)*sin(b.shake*11)*b.shake*0.078
	fov = lerpf(fov,61.0+3.0*rush+wide*7.0+boom*5.0-kick*2.0+lens,1-exp(-11*dt))
	if b.finish<=0:
		_previous_finish=0
	if b.finish>0:
		_finisher(b,dt,pivot,camera_pos,look)
		return
	if b.burst_time>0:
		_burst(b,dt,camera_pos,look)
		return
	_move_camera(b,pivot,camera_pos,look,dt)
	rotate_object_local(Vector3.FORWARD,turn*0.11-dodge*0.032+kick*0.014)

# 运镜走实时时钟，保留玩家的移动轴和原始机位。
var _shot_origin:Vector3
var _shot_look:Vector3
var _shot_lens:float
var _previous_finish:=0.0
func _finisher(b:Battle,dt:float,pivot:Vector3,normal:Vector3,look:Vector3)->void:
	if _previous_finish<=0 or b.finish>_previous_finish:
		_shot_origin=position
		_shot_look=position-basis.z*maxf(2,position.distance_to(pivot))
		_shot_lens=fov
	_previous_finish=b.finish
	var t:=b.FINISH_LENGTH-b.finish
	var enter:=smoothstep(0,0.24,t)
	var leave:=smoothstep(b.FINISH_HOLD,b.FINISH_LENGTH,t)
	var turn:=smoothstep(0,b.FINISH_LENGTH,t)
	var span:=b.finish_focus-b.player
	var aim:=b.player+span*0.48+Vector3.UP*1.25
	var back:=(_shot_origin-aim).slide(Vector3.UP).normalized()
	if back.is_zero_approx():
		back=-b.face
	var sign_side:=1.0 if back.cross(span).y>=0 else -1.0
	back=back.rotated(Vector3.UP,sign_side*lerpf(0.08,0.53,turn))
	var eye:=aim+back*(4.6+span.length()*0.65-turn*0.65)+Vector3.UP*(1.1-turn*0.65)
	var goal:=_shot_origin.lerp(eye,enter).lerp(normal,leave)
	var target:=_shot_look.lerp(aim,enter).lerp(look,leave)
	fov=lerpf(lerpf(_shot_lens,49,enter),61,leave)
	_move_camera(b,pivot,goal,target,dt)
	rotate_object_local(Vector3.FORWARD,sign_side*0.035*enter*(1-leave))

func _burst(b:Battle,dt:float,normal:Vector3,look:Vector3)->void:
	var t:=b.burst_time
	var reveal:=smoothstep(b.FREEZE,b.FREEZE+0.70,t)
	var back:=smoothstep(b.FREEZE+0.96,b.BURST_SHOT,t)
	var front:=b.face.slide(Vector3.UP).normalized()
	if front.is_zero_approx():
		front=Vector3.FORWARD
	var sweep:=lerpf(-0.22,0.18,smoothstep(0,b.FREEZE,t))
	var angle:=atan2(front.x,front.z)+sweep
	var goal_angle:=atan2(normal.x-b.player.x,normal.z-b.player.z)
	var axis:=Vector3.BACK.rotated(Vector3.UP,lerp_angle(angle,goal_angle,reveal))
	var focus:=b.player+Vector3.UP*lerpf(1.91,0.72,reveal)
	var radius:=Battle.Move.new(b.hero,"musou",0).radius+b.build.radius("musou")+(2.0 if b.level>=3 else 0.0)
	if b.hero==Battle.Move.Weapon.SILVER:
		# 沿枪路向前取景，避免把整段突进长度当作镜头半径。
		focus+=front*minf(4.0,radius*0.2)*reveal
		radius=Battle.Move.DASH_WIDTH*2.8
	var reach:=lerpf(1.90-0.22*smoothstep(0,b.FREEZE,t),radius*0.89,reveal)
	var shot:=focus+axis*reach+Vector3.UP*lerpf(-0.09,radius*1.48,reveal)
	fov=lerpf(lerpf(38,72,reveal),fov,back)
	_tracking=false
	_arm=1
	_move_camera(b,focus.lerp(b.player+Vector3.UP*1.52,back),shot.lerp(normal,back),focus.lerp(look,back),dt)

func _move_camera(b: Battle, pivot: Vector3, goal: Vector3, focus: Vector3, dt: float):
	# 扩张遮挡盒，缩臂立即响应，离开障碍再柔和回弹。
	var arm := 1.0
	for box in b.obstacles:
		var hit = box.grow(0.24).intersects_segment(pivot,goal)
		if hit is Vector3:
			arm = minf(arm,pivot.distance_to(hit)/maxf(0.001,pivot.distance_to(goal)))
	# 山脊有时在主角和镜头之间而非镜头脚下，沿臂逐段采样。
	for i in range(1,13):
		var ratio := arm*i/12.0
		var p := pivot.lerp(goal,ratio)
		if p.y < b.campaign.terrain.height(p)+0.32:
			arm = arm*(i-1)/12.0
			break
	_arm = minf(arm,lerpf(_arm,arm,1-exp(-6*dt)))
	position = pivot.lerp(goal,maxf(0.02,_arm))
	position.y = maxf(position.y,b.campaign.terrain.height(position)+0.34)
	if position.distance_squared_to(focus) > 0.001:
		var previous := basis.get_rotation_quaternion()
		look_at(focus)
		# 闸门收臂和近身交错时视线可能瞬间翻转；机位立即避障，朝向限速跟进。
		if _tracking:
			var target := basis.get_rotation_quaternion()
			var arc := previous.angle_to(target)
			var limit := deg_to_rad(420)*dt
			if arc>limit:
				basis=Basis(previous.slerp(target,limit/arc))
		_tracking=true

func end_shot(b: Battle):
	var anchor := b.player + Vector3.UP*1.5
	_end_offset = position - anchor
	_end_focus = position - basis.z * _end_offset.length()
	_end_start = atan2(_end_offset.x,_end_offset.z)
	_end_yaw = atan2(b.face.x,b.face.z) + 0.38
	_end_fov = fov
	_end_lift = 0.0
	_end_land = 0.0
	if b.result != "win":
		return
	# 环绕前预扫整条弧线，以左右脚为近端，镜头两侧为远端。
	# 一次求出整段摇臂高度，避免逐帧跨越坡脊时突然缩臂或上下跳动。
	var terrain = b.campaign.terrain
	var start_radius := Vector2(_end_offset.x,_end_offset.z).length()
	for step in 21:
		var k := step/20.0
		var angle := lerp_angle(_end_start,_end_yaw,k)+k*0.08
		var side := Vector3.RIGHT.rotated(Vector3.UP,angle)
		var back := Vector3.BACK.rotated(Vector3.UP,angle)
		var distance := lerpf(start_radius,5.4,k)
		for flank:int in [-1,0,1]:
			var foot:Vector3 = b.player+side*flank*0.53
			foot.y = terrain.height(foot)+0.15
			var eye := b.player+back*distance+side*flank*0.85
			for slice in range(1,13):
				var t := slice/12.0
				var point := foot.lerp(eye,t)
				var rise:float = terrain.height(point)+0.12+t*1.80-point.y
				_end_lift = maxf(_end_lift,rise/t)
				if k>=0.70:
					_end_land = maxf(_end_land,rise/t)

func epilogue(b: Battle, dt: float, time: float):
	var k := smoothstep(0.0,2.45,time)
	var victory := b.result == "win"
	var pivot := b.player+Vector3.UP*1.5
	var y := lerp_angle(_end_start,_end_yaw,k)+sin(time*0.41)*k*0.08
	var radius := lerpf(Vector2(_end_offset.x,_end_offset.z).length(),5.4 if victory else 3.5,k)
	var height := lerpf(_end_offset.y,1.35 if victory else 6.0,k)
	if victory:
		# 越过山脊再平缓落回英雄视角，收尾保留地平线。
		var boom := lerpf(_end_lift,_end_land,smoothstep(0.70,1.0,k))
		var clearance := maxf(boom-1.5,1.35)
		height = lerpf(height,maxf(height,clearance),smoothstep(0.0,0.48,time))
	var target := Vector3(-1.51 if victory else -1.0,-0.18 if victory else -1.1,0).rotated(Vector3.UP,y)
	var focus := _end_focus.lerp(pivot+target,k)
	fov = lerpf(_end_fov,41.0,k)
	_move_camera(b,pivot,pivot + Vector3(0,height,radius).rotated(Vector3.UP,y),focus,dt)
