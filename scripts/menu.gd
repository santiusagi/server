extends Node3D

const GAME_SCENE = "res://main.tscn"
const Intro = preload("res://scripts/intro.gd")
const UISounds = preload("res://scripts/ui_sounds.gd")

# --- Credits ---
const CREDIT_NAME = "USAGI"
const CREDIT_ROLE = "Owner / Main dev"
const CREDIT_QUOTE = "\"this is for you murr🖕\""
# Put your Render address here, e.g. "wss://blackcore.onrender.com"
const SERVER_URL = "https://server-04bu.onrender.com/"

const LOOK_DEGREES = 4.0   # higher = the menu turns more with the mouse
const DEPTH = 6.0          # distance from the camera to the menu
const HOVER = Color(0.7, 0.45, 1.0)
# Panel corners, in pixels on a 1280x720 screen.
const LOGO_PANEL = [Vector2(42, 46), Vector2(451, 111), Vector2(457, 194), Vector2(43, 154)]
const MENU_PANEL = [Vector2(36, 163), Vector2(465, 208), Vector2(453, 674), Vector2(115, 661)]

var camera: Camera3D
var holder: Node3D      # turns with the mouse, like a second camera just for the UI
var screen: Node3D      # top-left corner of the screen
var main_page: Node3D
var multi_page: Node3D
var credits_page: Node3D
var options = []        # every clickable text
var selected: Dictionary = {}
var address_label: Label3D
var status: Label3D
var address = SERVER_URL
var unit = 0.0          # size of one screen pixel in 3D
var logo_font: SystemFont
var menu_font: SystemFont


func _ready():
	# The server has no screen: go straight to the match.
	if Net.is_server:
		set_process(false)
		set_process_unhandled_input(false)
		get_tree().change_scene_to_file.call_deferred(GAME_SCENE)
		return

	logo_font = _font(["Bodoni MT", "Didot", "Playfair Display", "Times New Roman", "serif"], true)
	menu_font = _font(["Consolas", "DejaVu Sans Mono", "Menlo", "monospace"], false)

	# Background: two CPUs fighting.
	var arena = load(GAME_SCENE).instantiate()
	arena.demo = true
	add_child(arena)
	camera = arena.camera
	process_priority = 1   # move the menu after the arena has moved its camera

	unit = 2.0 * DEPTH * tan(deg_to_rad(camera.fov / 2.0)) / 720.0
	holder = Node3D.new()
	camera.add_child(holder)
	screen = Node3D.new()
	holder.add_child(screen)

	_panel(LOGO_PANEL)
	_panel(MENU_PANEL)
	_text(screen, "BLACKCORE", logo_font, 50, Vector2(250, 120), 7.5, 1.05, HORIZONTAL_ALIGNMENT_CENTER)

	main_page = Node3D.new()
	screen.add_child(main_page)
	_option(main_page, "* SINGLEPLAYER", Vector2(66, 202), 7.5, 38, _start_singleplayer)
	_option(main_page, "* MULTIPLAYER", Vector2(73, 259), 7.0, 38, _show_multiplayer)
	_option(main_page, "* CREDITS", Vector2(80, 316), 6.5, 38, _show_credits)
	_option(main_page, "QUIT GAME", Vector2(339, 638), 3.0, 26, get_tree().quit)

	multi_page = Node3D.new()
	screen.add_child(multi_page)
	_text(multi_page, "SERVER (type or Ctrl+V):", menu_font, 20, Vector2(70, 204), 6.5, 0.8)
	address_label = _text(multi_page, "", menu_font, 17, Vector2(73, 238), 6.0, 0.8)
	_option(multi_page, "* FIND MATCH", Vector2(80, 292), 6.0, 36, _join_game)
	_option(multi_page, "BACK", Vector2(375, 640), 3.0, 26, _show_main)
	status = _text(multi_page, "", menu_font, 18, Vector2(92, 345), 5.0, 1.0)
	status.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	status.width = 320
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	credits_page = Node3D.new()
	screen.add_child(credits_page)
	_text(credits_page, "USAGI STUDIOS", menu_font, 34, Vector2(68, 210), 6.5, 0.8)
	_text(credits_page, CREDIT_NAME, menu_font, 30, Vector2(80, 290), 6.0, 0.8).modulate = HOVER
	_text(credits_page, "Role: " + CREDIT_ROLE, menu_font, 22, Vector2(83, 330), 5.5, 0.8)
	var quote_font = menu_font.duplicate()
	var emoji = SystemFont.new()
	emoji.font_names = PackedStringArray(["Segoe UI Emoji", "Apple Color Emoji", "Noto Color Emoji"])
	quote_font.fallbacks = [emoji]
	var quote = _text(credits_page, CREDIT_QUOTE, quote_font, 24, Vector2(88, 385), 5.0, 0.85)
	quote.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	quote.width = 360
	quote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_option(credits_page, "BACK", Vector2(375, 640), 3.0, 26, _show_main)

	_update_address()
	_show_main()
	_place_menu()

	if not Intro.played:
		add_child(Intro.new())

	if Net.notice != "":
		_show_multiplayer()
		status.text = Net.notice
		Net.notice = ""


func _font(names, italic):
	var font = SystemFont.new()
	font.font_names = PackedStringArray(names)
	font.font_weight = 700
	font.font_italic = italic
	return font


# Screen pixels to a position on the 3D menu.
func _at(pixel, forward = 0.0):
	return Vector3(pixel.x * unit, -pixel.y * unit, forward)


# A flat black mesh with four corners.
func _panel(corners):
	var vertices = PackedVector3Array()
	for i in [0, 1, 2, 0, 2, 3]:
		vertices.append(_at(corners[i]))
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color.BLACK
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var node = MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	screen.add_child(node)


func _text(parent, text, font, font_size, pixel, angle, narrow, align = HORIZONTAL_ALIGNMENT_LEFT):
	var label = Label3D.new()
	label.text = text
	label.font = font
	label.font_size = font_size
	label.pixel_size = unit
	label.outline_size = 0
	label.horizontal_alignment = align
	label.position = _at(pixel, 0.01)
	label.rotation_degrees.z = -angle
	label.scale.x = narrow
	parent.add_child(label)
	return label


func _option(parent, text, pixel, angle, font_size, action):
	var label = _text(parent, text, menu_font, font_size, pixel, angle, 0.8)
	var width = menu_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	options.append({"label": label, "width": width, "height": font_size * 1.3, "action": action})


# Which option is under the mouse? Follows the mouse ray onto each text.
func _option_at(mouse) -> Dictionary:
	var from = camera.project_ray_origin(mouse)
	var direction = camera.project_ray_normal(mouse)
	for option in options:
		var label = option["label"]
		if not label.is_visible_in_tree():
			continue
		var inverse = label.global_transform.affine_inverse()
		var start = inverse * from
		var ray = inverse.basis * direction
		if is_zero_approx(ray.z):
			continue
		var hit = start - ray * (start.z / ray.z)
		var x = hit.x / unit
		var y = hit.y / unit
		if x >= 0.0 and x <= option["width"] and abs(y) <= option["height"] / 2.0:
			return option
	return {}


func _select(option: Dictionary):
	if not option.is_empty() and not is_same(option, selected):
		UISounds.play(self, "hover")
	selected = option
	for other in options:
		other["label"].modulate = HOVER if other == option else Color.WHITE


# Keep the menu in the same spot on screen for any window size.
func _place_menu():
	var view = get_viewport().get_visible_rect().size
	var shrink = 720.0 / view.y
	holder.position.x = camera.h_offset
	screen.scale = Vector3(shrink, shrink, 1.0)
	screen.position = Vector3(-view.x / 2.0 * unit * shrink, view.y / 2.0 * unit * shrink, -DEPTH)


func _process(delta):
	_place_menu()
	var view = get_viewport().get_visible_rect().size
	var mouse = get_viewport().get_mouse_position() / view * 2.0 - Vector2.ONE
	mouse = mouse.clamp(-Vector2.ONE, Vector2.ONE)
	var target = Vector3(mouse.y, mouse.x, 0) * deg_to_rad(LOOK_DEGREES)
	holder.rotation = holder.rotation.lerp(target, min(delta * 5.0, 1.0))


func _unhandled_input(event):
	if event is InputEventMouseMotion:
		_select(_option_at(event.position))
	elif event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var option: Dictionary = _option_at(event.position)
			if not option.is_empty():
				_click(option)
	elif event is InputEventKey and event.pressed:
		_key(event)


func _click(option: Dictionary):
	UISounds.play(self, "click")
	option["action"].call()


func _key(event):
	var typing = multi_page.visible
	if event.keycode == KEY_ESCAPE and (typing or credits_page.visible):
		_show_main()
	elif event.keycode == KEY_UP or event.keycode == KEY_DOWN:
		var shown = options.filter(func(o): return o["label"].is_visible_in_tree())
		var index = shown.find(selected)
		if index == -1:
			index = 0
		else:
			index = posmod(index + (1 if event.keycode == KEY_DOWN else -1), shown.size())
		_select(shown[index])
	elif event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
		if not selected.is_empty():
			_click(selected)
		elif typing:
			UISounds.play(self, "click")
			_join_game()
	elif typing:
		if event.keycode == KEY_BACKSPACE:
			address = address.left(-1)
		elif event.keycode == KEY_V and event.ctrl_pressed:
			address = DisplayServer.clipboard_get().strip_edges().left(60)
		elif event.unicode > 32 and address.length() < 60:
			address += char(event.unicode)
		_update_address()


func _update_address():
	address_label.text = address + "_"


func _show_main():
	Net.leave()
	multi_page.hide()
	credits_page.hide()
	main_page.show()
	_select({})


func _show_multiplayer():
	main_page.hide()
	multi_page.show()
	status.text = ""
	_select({})


func _show_credits():
	main_page.hide()
	credits_page.show()
	_select({})


func _start_singleplayer():
	Net.leave()
	get_tree().change_scene_to_file(GAME_SCENE)


func _join_game():
	if Net.join(address):
		status.text = "Connecting... (a sleeping server takes about a minute)"
	else:
		status.text = "That address doesn't look right."
