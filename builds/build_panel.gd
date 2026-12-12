class_name CampaignBuildPanel
extends CanvasLayer
signal closed(applied:bool)
var _rules=load("res://builds/build.gd")
var _board=load("res://builds/build_board.tscn").instantiate()
var _data:Dictionary
var _hero:int
var _draft:Dictionary
var _art:int
var _hint:String
var _pad:=false
func _ready()->void:
	layer=10
	add_child(_board)
	hide()
	set_process_input(false)
func open(data:Dictionary,general:int)->void:
	_data=data
	_hero=general
	_draft=_rules.loadout_for(data,general)
	_art=0
	_hint=""
	_pad=false
	_board.hover=KEY_NONE
	_refresh()
	show()
	set_process_input(true)
func _refresh()->void:
	_board.present(_hero,_data.xp[_hero],_draft,_art,_hint)
func _close(applied:bool)->void:
	if applied:
		_rules.normalize(_data)
		_data.builds[_hero]=_rules.sanitize(_draft,_rules.budget(_data.xp[_hero]))
	_data={}
	hide()
	set_process_input(false)
	closed.emit(applied)
func _adjust(delta:int)->void:
	var rank:int=_draft.ranks[_art]
	if rank+delta<0:
		_hint="此项尚未修习"
	elif rank+delta>_rules.MAX_RANK:
		_hint="此项已满阶"
	elif delta>0 and _rules.spent(_draft)>=_rules.budget(_data.xp[_hero]):
		_hint="兵印已用尽，退还其他修习可重新分配"
	else:
		_draft.ranks[_art]+=delta
func key(code:int)->void:
	if not visible:
		return
	_hint=""
	match code:
		KEY_1,KEY_2,KEY_3:
			var style:=code-KEY_1+1
			_draft.style=0 if _draft.style==style else style
		KEY_UP,KEY_W,KEY_DOWN,KEY_S:
			var step:=-1 if code in [KEY_UP,KEY_W] else 1
			_art=posmod(_art+step,_rules.ARTS.size())
		KEY_LEFT,KEY_A:
			_adjust(-1)
		KEY_RIGHT,KEY_D,KEY_SPACE:
			_adjust(1)
		KEY_R:
			_draft=_rules.sanitize({},0)
		KEY_ENTER,KEY_KP_ENTER,KEY_ESCAPE:
			_close(code!=KEY_ESCAPE)
			return
	_refresh()
func _pad_key(code:int)->void:
	match code:
		JOY_BUTTON_X:key(KEY_1)
		JOY_BUTTON_Y:key(KEY_2)
		JOY_BUTTON_RIGHT_SHOULDER:key(KEY_3)
		JOY_BUTTON_DPAD_UP:key(KEY_UP)
		JOY_BUTTON_DPAD_DOWN:key(KEY_DOWN)
		JOY_BUTTON_DPAD_LEFT:key(KEY_LEFT)
		JOY_BUTTON_DPAD_RIGHT:key(KEY_RIGHT)
		JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_BACK:key(KEY_R)
		JOY_BUTTON_A:key(KEY_ENTER)
		JOY_BUTTON_B,JOY_BUTTON_START:key(KEY_ESCAPE)
		_:pass
func _input(event:InputEvent)->void:
	if event is InputEventKey:
		_pad=false
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo:
			_board.hover=KEY_NONE
			key(event.keycode)
	elif event is InputEventJoypadButton:
		_pad=true
		get_viewport().set_input_as_handled()
		if event.pressed:
			_board.hover=KEY_NONE
			_pad_key(event.button_index)
	elif event is InputEventMouseMotion or event is InputEventMouseButton:
		_pad=false
		get_viewport().set_input_as_handled()
		var art:int=_board.art_at(event.position)
		if art>=0:
			_art=art
		_board.hover=_board.key_at(event.position)
		if event is InputEventMouseButton and event.pressed:
			if event.button_index==MOUSE_BUTTON_LEFT and _board.hover!=KEY_NONE:
				key(_board.hover)
				return
			if event.button_index==MOUSE_BUTTON_RIGHT and art>=0:
				key(KEY_LEFT)
				return
		_refresh()
