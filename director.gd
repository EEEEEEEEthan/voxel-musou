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
			yaw = lerp_angle(yaw,atan2(-aim.x,-aim.z), 1-exp(-5.7*dt))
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
	var distance := (5.95 + 0.8*rush + boom*2.3 - punch*0.55 + kick*0.47 + b.finish*0.9)*zoom
	var lateral := shoulder * (0.9 + 0.65*dodge - 0.22*punch) + turn * 3
	if locked:
		lateral += 1.8*(1-smoothstep(3.0,12.0,aim.length()))
	# 重心随跑动略滞后；转向输入直接作用于机臂，避免指针粘滞。
	center = center.lerp(b.player,1-exp(-13*dt))
	var high := 2.15 + 0.42*rush + b.blast*0.4
	var desired := Vector3(lateral, high, distance).rotated(Vector3.RIGHT,-tilt)
	desired = desired.lerp(Vector3(-4.5,13.0,15.5),wide)
	_offset = _offset.lerp(desired,1-exp(-12*dt)) if not _offset.is_zero_approx() else desired
	var pivot := center + Vector3.UP*1.52
	var look := pivot + forward*(1.1+wide*17) + side*0.34
	if locked:
		look += aim.limit_length(6)*0.36
	var camera_pos := pivot + _offset.rotated(Vector3.UP,yaw)
	camera_pos.y = maxf(camera_pos.y,0.7)
	camera_pos += side*kick*sin(kick*9)*0.11
	fov = lerpf(fov,61.0+3.0*rush+wide*7.0+boom*5.0-kick*2.0,1-exp(-9*dt))
	_move_camera(b,pivot,camera_pos,look,dt)
	rotate_object_local(Vector3.FORWARD,turn*0.11-dodge*0.032+kick*0.014)

func _move_camera(b: Battle, pivot: Vector3, goal: Vector3, focus: Vector3, dt: float):
	# 扩张遮挡盒，缩臂立即响应，离开障碍再柔和回弹。
	var arm := 1.0
	for box in b.obstacles:
		var hit = box.grow(0.24).intersects_segment(pivot,goal)
		if hit is Vector3:
			arm = minf(arm,pivot.distance_to(hit)/maxf(0.001,pivot.distance_to(goal)))
	_arm = minf(arm,lerpf(_arm,arm,1-exp(-6*dt)))
	position = pivot.lerp(goal,maxf(0.02,_arm))
	if position.distance_squared_to(focus) > 0.001:
		look_at(focus)

func end_shot(b: Battle):
	var anchor := b.player + Vector3.UP*1.5
	_end_offset = position - anchor
	_end_focus = position - basis.z * _end_offset.length()
	_end_start = atan2(_end_offset.x,_end_offset.z)
	_end_yaw = atan2(b.face.x,b.face.z) + 0.38
	_end_fov = fov

func epilogue(b: Battle, dt: float, time: float):
	var k := smoothstep(0.0,2.45,time)
	var victory := b.result == "win"
	var pivot := b.player+Vector3.UP*1.5
	var y := lerp_angle(_end_start,_end_yaw,k)+sin(time*0.41)*k*0.08
	var radius := lerpf(Vector2(_end_offset.x,_end_offset.z).length(),5.1 if victory else 3.5,k)
	var height := lerpf(_end_offset.y,0.06 if victory else 6.0,k)
	var target := Vector3(-1.51 if victory else -1.0,0 if victory else -1.1,0).rotated(Vector3.UP,y)
	var focus := _end_focus.lerp(pivot+target,k)
	fov = lerpf(_end_fov,41.0,k)
	_move_camera(b,pivot,pivot + Vector3(0,height,radius).rotated(Vector3.UP,y),focus,dt)
