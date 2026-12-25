extends Control

const GAME_SCENE = "res://main.tscn"
# Put your Render address here, e.g. "wss://blackcore.onrender.com"
const SERVER_URL = ""

var main_page: VBoxContainer
var multi_page: VBoxContainer
var address: LineEdit
var status: Label


func _ready():
	var background = ColorRect.new()
	background.color = Color(0.04, 0.02, 0.07)
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center = CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var column = VBoxContainer.new()
	column.custom_minimum_size.x = 360
	column.add_theme_constant_override("separation", 30)
	center.add_child(column)

	var title = _label(column, "BLACKCORE", 64)
	title.add_theme_color_override("font_color", Color(0.7, 0.45, 1.0))

	main_page = _page(column)
	_button(main_page, "Singleplayer", _start_singleplayer)
	_button(main_page, "Multiplayer", _show_multiplayer)
	_button(main_page, "Quit", get_tree().quit)

	multi_page = _page(column)
	address = LineEdit.new()
	address.text = SERVER_URL
	address.placeholder_text = "Server address (blank = this PC)"
	address.alignment = HORIZONTAL_ALIGNMENT_CENTER
	address.custom_minimum_size.y = 44
	multi_page.add_child(address)
	_button(multi_page, "Find Match", _join_game)
	_button(multi_page, "Back", _show_main)
	status = _label(multi_page, "", 18)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_show_main()

	if Net.is_server:
		get_tree().change_scene_to_file.call_deferred(GAME_SCENE)
	elif Net.notice != "":
		_show_multiplayer()
		status.text = Net.notice
		Net.notice = ""


func _page(parent):
	var page = VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	parent.add_child(page)
	return page


func _label(parent, text, font_size):
	var label = Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label


func _button(parent, text, action):
	var button = Button.new()
	button.text = text
	button.custom_minimum_size.y = 52
	button.add_theme_font_size_override("font_size", 24)
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _show_main():
	Net.leave()
	multi_page.hide()
	main_page.show()
	main_page.get_child(0).grab_focus()


func _show_multiplayer():
	main_page.hide()
	multi_page.show()
	status.text = ""
	multi_page.get_child(1).grab_focus()


func _unhandled_input(event):
	if event.is_action_pressed("ui_cancel") and multi_page.visible:
		_show_main()


func _start_singleplayer():
	Net.leave()
	get_tree().change_scene_to_file(GAME_SCENE)


func _join_game():
	if Net.join(address.text):
		status.text = "Connecting... (a sleeping server takes about a minute)"
	else:
		status.text = "That address doesn't look right."
