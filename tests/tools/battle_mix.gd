extends SceneTree
var music:=load("res://score.gd").new()as Node
var frame:=0
func _initialize()->void:
	root.add_child(music)
func _process(_delta:float)->bool:
	match frame:
		90,2040:music.battle(true)
		300:music.fx("hit")
		420,1380:music.duel(true)
		570:music.duel(false)
		780:music.fx("musou")
		1740,2160:
			music.battle(false)
			music.fx("win" if frame==1740 else "lose")
		2430:music.silence()
	if frame>=1020 and frame<1560:
		if frame%3==0:
			music.fx("hit")
		if frame%8==0:
			music.fx("kill")
		if frame%12==0:
			music.fx("heavy")
		if frame%19==0:
			music.fx("hurt")
		if frame%27==0:
			music.fx("parry")
		if frame%90==0:
			music.fx("musou")
	frame+=1
	return frame>=2460
