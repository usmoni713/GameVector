class_name CampaignUIController
extends RefCounted

var game
var political_window
var diplomatic_window


func setup(p_game, p_political_window, p_diplomatic_window) -> void:
	game = p_game
	political_window = p_political_window
	diplomatic_window = p_diplomatic_window


func open_political() -> void:
	if political_window != null:
		if game != null:
			game.paused_by_menu = true
		political_window.open()


func open_diplomatic(dialogue_id: String = "") -> void:
	if diplomatic_window == null:
		return
	if game != null:
		game.paused_by_menu = true
	if dialogue_id.is_empty():
		diplomatic_window.open()
	else:
		diplomatic_window.open_dialogue(dialogue_id)


func close_all() -> void:
	if political_window != null:
		political_window.close()
	if diplomatic_window != null:
		diplomatic_window.close()
	if game != null:
		game.paused_by_menu = false
