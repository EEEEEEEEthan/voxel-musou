extends Node
func _ready()->void:
	await get_tree().process_frame
	var game:=get_tree().current_scene
	assert(game.screen=="home" and game.choices().size()==4)
	game.quit_game()
