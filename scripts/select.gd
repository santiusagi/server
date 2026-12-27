extends Node3D
# The 3D character select menu. It is a child of the arena camera.

signal chosen(id)

const Characters = preload("res://scripts/characters.gd")
const Fighter = preload("res://scripts/fighter.gd")
const UISounds = preload("res://scripts/ui_sounds.gd")

const LOOK_DEGREES = 3.0   # how much the menu turns with the mouse
const DEPTH = 6.0
const HOVER = Color(0.7, 0.45, 1.0)
const GREY = Color(0.5, 0.5, 0.5)
const TABS = ["light", "heavy", "special"]
const CYCLE = 2.4          # seconds each move preview lasts

# What the preview presses for each attack. "gap" is how far away the dummy stands.
const DEMOS = {
	"light": [{"keys": "J", "move": "light", "press": ["light"]}],
	"heavy": [
		{"keys": "K", "move": "heavy_side", "press": ["heavy", "right"]},
		{"keys": "W + K", "move": "heavy_up", "press": ["heavy", "up"]},
		{"keys": "S + K", "move": "heavy_down", "press": ["heavy", "down"]},
	],
	"special": [
		{"keys": "L", "aim": "neutral", "press": ["special"]},
		{"keys": "A/D + L", "aim": "side", "press": ["special", "right"]},
		{"keys": "W + L", "aim": "up", "press": ["special", "up"]},
		{"keys": "S + L", "aim": "down", "press": ["special", "down"]},
	],
}

const MOVE_TEXT = {
	"light": ["Jab", "Quick and safe."],
	"heavy_side": ["Smash", "Hold K to charge."],
	"heavy_up": ["Up Smash", "Launches upward."],
	"heavy_down": ["Sweep", "Hits both sides."],
	"core_shot": ["Core Shot", "Fires a projectile."],
	"spark": ["Spark", "Fast, weak projectile."],
	"hook": ["Hook", "Pulls the enemy in."],
	"counter": ["Counter", "Get hit during it to strike back."],
	"dash_strike": ["Dash Strike", "Rushes forward."],
	"bull_charge": ["Bull Charge", "Armored rush."],
	"blink": ["Blink", "Teleports forward."],
	"rise": ["Rise", "Recovery."],
	"sky_blink": ["Sky Blink", "Teleport recovery."],
	"core_burst": ["Core Burst", "Hits all around."],
	"meteor": ["Meteor Slam", "Dives down hard."],
}

var camera: Camera3D
var holder: Node3D
var screen: Node3D
var unit = 0.0
var font: SystemFont
var options = []       # clickable rectangles, in screen pixels
var hovered = -1
var index = 0          # selected character
var tab = 0
var step = 0           # which direction of the tab is showing
var clock = 0.0
var locked = false     # online: already chose

var title: Label3D
var name_label: Label3D
var role_label: Label3D
var stats_label: Label3D
var move_label: Label3D
var fight_label: Label3D
var arrow: MeshInstance3D
var tab_labels = []
var viewports = []

var showcase            # the big idle model
var actor               # preview fighter
var dummy               # preview target


func setup(arena_camera):
	camera = arena_camera
	camera.add_child(self)
	process_priority = 1
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED
	if Net.is_server:
		return

	font = SystemFont.new()
	font.font_names = PackedStringArray(["Playfair Display", "Noto Serif Display", "Times New Roman", "serif"])
	font.font_weight = 700
	unit = 2.0 * DEPTH * tan(deg_to_rad(camera.fov / 2.0)) / 720.0

	# Darkens the stage behind the menu.
	var shade = _quad(self, Vector2(40, 25), Color(0.05, 0.02, 0.09, 0.85))
	shade.position.z = -DEPTH - 1.0
	shade.material_override.render_priority = -2

	holder = Node3D.new()
	add_child(holder)
	screen = Node3D.new()
	holder.add_child(screen)

	_box(Rect2(16, 28, 1248, 170))    # top bar
	_box(Rect2(16, 214, 394, 490))    # info panel

	title = _text("CHOOSE A BRAWLER", 26, Vector2(640, 54), HORIZONTAL_ALIGNMENT_CENTER)
	_build_portraits()

	name_label = _text("", 54, Vector2(30, 252))
	role_label = _text("", 20, Vector2(28, 286))
	stats_label = _text("", 15, Vector2(28, 352), HORIZONTAL_ALIGNMENT_LEFT, GREY)
	for label in [role_label, stats_label]:
		label.width = 370
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP

	for i in TABS.size():
		var x = 30 + i * 126
		var label = _text(TABS[i].to_upper(), 24, Vector2(x, 424))
		tab_labels.append(label)
		_add_option(Rect2(x, 408, 115, 32), "tab", i, label)

	_build_preview()
	_build_showcase()

	move_label = _text("", 16, Vector2(30, 666))
	move_label.width = 370
	move_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_box(Rect2(1080, 636, 184, 68))
	fight_label = _text("FIGHT", 36, Vector2(1172, 670), HORIZONTAL_ALIGNMENT_CENTER)
	_add_option(Rect2(1080, 636, 184, 68), "fight", 0, fight_label)


# --- Building blocks ---
func _at(pixel, forward = 0.0):
	return Vector3(pixel.x * unit, -pixel.y * unit, forward)


func _quad(parent, size, color, texture = null):
	var mesh = QuadMesh.new()
	mesh.size = size
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.albedo_texture = texture
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if color.a < 1.0 or texture != null:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var node = MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


# A rectangle placed in screen pixels.
func _box(rect, color = Color.BLACK, forward = 0.0, texture = null):
	var node = _quad(screen, rect.size * unit, color, texture)
	node.position = _at(rect.get_center(), forward)
	return node


func _text(text, font_size, pixel, align = HORIZONTAL_ALIGNMENT_LEFT, color = Color.WHITE):
	var label = Label3D.new()
	label.text = text
	label.font = font
	label.font_size = font_size
	label.pixel_size = unit
	label.outline_size = 0
	label.modulate = color
	label.horizontal_alignment = align
	label.position = _at(pixel, 0.03)
	screen.add_child(label)
	return label


func _add_option(rect, kind, value, label):
	options.append({"rect": rect, "kind": kind, "value": value, "label": label})


func _build_portraits():
	for i in Characters.LIST.size():
		var data = Characters.LIST[i]
		var rect = Rect2(40 + i * 118, 82, 94, 94)
		# Put an image in res://portraits/<name>.png to replace the grey square.
		var path = "res://portraits/" + data["name"].to_lower() + ".png"
		if ResourceLoader.exists(path):
			_box(rect, Color.WHITE, 0.01, load(path))
		else:
			_box(rect, GREY, 0.01)
		var label = _text(data["name"], 24, Vector2(rect.get_center().x, 176), HORIZONTAL_ALIGNMENT_CENTER)
		_add_option(Rect2(rect.position, Vector2(94, 108)), "character", i, label)

	# White arrow over the selected fighter.
	var vertices = PackedVector3Array([_at(Vector2(-25, -6)), _at(Vector2(25, -6)), _at(Vector2(0, 7))])
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	arrow = MeshInstance3D.new()
	arrow.mesh = mesh
	arrow.material_override = mat
	screen.add_child(arrow)


# A separate little 3D world, drawn onto a texture.
func _viewport(size, camera_position, fov, transparent):
	var view = SubViewport.new()
	view.size = size
	view.own_world_3d = true
	view.transparent_bg = transparent
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(view)
	viewports.append(view)

	var env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.1, 0.07, 0.16)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.5, 0.7)
	var eye = Camera3D.new()
	eye.environment = env
	eye.fov = fov
	eye.position = camera_position
	view.add_child(eye)
	eye.make_current()

	var light = DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35, -25, 0)
	view.add_child(light)
	return view


func _fighter(view):
	var fighter = Fighter.new()
	view.add_child(fighter)
	fighter.marker.visible = false
	return fighter


func _build_showcase():
	var view = _viewport(Vector2i(520, 500), Vector3(0, 1.0, 5.2), 30.0, true)
	showcase = _fighter(view)
	showcase.set_physics_process(false)
	var node = _box(Rect2(585, 210, 520, 500), Color.WHITE, 0.01, view.get_texture())
	node.material_override.render_priority = -1


func _build_preview():
	var view = _viewport(Vector2i(370, 200), Vector3(1.6, 1.9, 9.0), 40.0, false)
	var floor_body = StaticBody3D.new()
	floor_body.position.y = -0.5
	var shape = CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(40, 1, 3)
	floor_body.add_child(shape)
	var mesh_node = MeshInstance3D.new()
	var mesh = BoxMesh.new()
	mesh.size = Vector3(40, 1, 3)
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.25, 0.2, 0.35)
	mesh.material = mat
	mesh_node.mesh = mesh
	floor_body.add_child(mesh_node)
	view.add_child(floor_body)

	actor = _fighter(view)
	dummy = _fighter(view)
	actor.opponent = dummy
	dummy.opponent = actor
	# The preview feeds them button presses, like the online server does.
	actor.remote = true
	dummy.remote = true
	_box(Rect2(28, 448, 370, 200), Color.WHITE, 0.01, view.get_texture())


# --- Opening and choosing ---
func open():
	if Net.is_server:
		return
	locked = false
	title.text = "CHOOSE A BRAWLER"
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	for view in viewports:
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_show_character(index)
	_place()


func close():
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED
	for view in viewports:
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED


func show_waiting():
	locked = true
	title.text = "WAITING FOR YOUR OPPONENT..."


func _confirm():
	if not locked:
		chosen.emit(index)


func _show_character(id):
	index = id
	var data = Characters.LIST[id]
	name_label.text = data["name"]
	role_label.text = "%s - %s" % [data["role"], data["info"]]
	stats_label.text = "Speed %s   Power %s   Weight %s   Jumps %d" % [
		_rating(data["speed"], 5.0, 9.0), _rating(data["power"], 0.8, 1.25),
		_rating(data["weight"], 0.75, 1.35), data["jumps"]]
	showcase.set_character(id)
	showcase.model.rotation.y = deg_to_rad(-65)
	actor.set_character(id)
	dummy.set_character((id + 1) % Characters.LIST.size())
	arrow.position = _at(Vector2(87 + id * 118, 70), 0.03)
	_show_tab(tab)


func _rating(value, low, high):
	return "%d/5" % (1 + int(round(clamp((value - low) / (high - low), 0.0, 1.0) * 4.0)))


func _show_tab(new_tab):
	tab = new_tab
	step = 0
	_restart_demo()
	_refresh_colors()


func _current_demo():
	return DEMOS[TABS[tab]][step]


func _current_move():
	var demo = _current_demo()
	if demo.has("move"):
		return demo["move"]
	return Characters.LIST[index]["specials"][demo["aim"]]


func _restart_demo():
	clock = 0.0
	var move = _current_move()
	var data = Characters.MOVES[move]
	var type = data["type"]

	var gap = 1.3
	if move == "heavy_up":
		gap = 0.5
	elif type == "shot" or type == "blink":
		gap = 4.0
	elif type == "dash":
		gap = 2.6

	for fighter in [actor, dummy]:
		var is_actor = fighter == actor
		var height = 3.5 if is_actor and type == "dive" else 0.0
		fighter.respawn(Vector3(0.0 if is_actor else gap, height, 0))
		fighter.facing = 1 if is_actor else -1
		fighter.invincible = 0.0
		fighter.model.visible = true
		fighter.net_held = {}
		fighter.held = {}

	var text = MOVE_TEXT[move]
	move_label.text = "%s  |  %s. %s" % [_current_demo()["keys"], text[0], text[1]]


func _physics_process(delta):
	if not visible:
		return
	clock += delta
	var move = _current_move()
	var type = Characters.MOVES[move]["type"]
	var start = 0.1 if type == "dive" else 0.5
	# Heavy attacks hold the button a while to show the charge.
	var hold = 0.6 if move.begins_with("heavy") else 0.1

	var pressed = {}
	if clock >= start and clock < start + hold:
		for action in _current_demo()["press"]:
			pressed[action] = true
	actor.net_held = pressed
	# For the counter, the dummy attacks so there is something to counter.
	dummy.net_held = {"light": true} if type == "counter" and clock >= 0.6 and clock < 0.7 else {}

	if clock >= CYCLE:
		step = (step + 1) % DEMOS[TABS[tab]].size()
		_restart_demo()


# --- Input ---
func _option_at(mouse) -> int:
	var inverse = screen.global_transform.affine_inverse()
	var start = inverse * camera.project_ray_origin(mouse)
	var ray = inverse.basis * camera.project_ray_normal(mouse)
	if is_zero_approx(ray.z):
		return -1
	var hit = start - ray * (start.z / ray.z)
	var pixel = Vector2(hit.x / unit, -hit.y / unit)
	for i in options.size():
		if options[i]["rect"].has_point(pixel):
			return i
	return -1


func _refresh_colors():
	for i in options.size():
		var option = options[i]
		var active = i == hovered
		if option["kind"] == "tab" and option["value"] == tab:
			active = true
		if option["kind"] == "character" and option["value"] == index:
			active = true
		option["label"].modulate = HOVER if active else Color.WHITE


func _unhandled_input(event):
	if not visible:
		return
	if event is InputEventMouseMotion:
		var over = _option_at(event.position)
		if over != -1 and over != hovered:
			UISounds.play(self, "hover")
		hovered = over
		_refresh_colors()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var i = _option_at(event.position)
		if i == -1:
			return
		UISounds.play(self, "click")
		var option = options[i]
		match option["kind"]:
			"character":
				if not locked:
					_show_character(option["value"])
			"tab":
				_show_tab(option["value"])
			"fight":
				_confirm()
	elif event is InputEventKey and event.pressed and not event.echo:
		var count = Characters.LIST.size()
		var key = event.physical_keycode
		if key in [KEY_J, KEY_K, KEY_L] or (not locked and key in [KEY_ENTER, KEY_KP_ENTER]):
			UISounds.play(self, "click")
		elif not locked and (key in [KEY_LEFT, KEY_RIGHT, KEY_A, KEY_D] or (key >= KEY_1 and key < KEY_1 + count)):
			UISounds.play(self, "hover")

		if key == KEY_J:
			_show_tab(0)
		elif key == KEY_K:
			_show_tab(1)
		elif key == KEY_L:
			_show_tab(2)
		elif locked:
			return
		elif key == KEY_LEFT or key == KEY_A:
			_show_character(posmod(index - 1, count))
		elif key == KEY_RIGHT or key == KEY_D:
			_show_character(posmod(index + 1, count))
		elif key >= KEY_1 and key < KEY_1 + count:
			_show_character(key - KEY_1)
		elif key == KEY_ENTER or key == KEY_KP_ENTER:
			_confirm()


# Stay in the same spot on screen, and turn with the mouse.
func _place():
	var view = get_viewport().get_visible_rect().size
	var shrink = 720.0 / view.y
	screen.scale = Vector3(shrink, shrink, 1.0)
	screen.position = Vector3(-view.x / 2.0 * unit * shrink, view.y / 2.0 * unit * shrink, -DEPTH)


func _process(delta):
	if not visible:
		return
	_place()
	var view = get_viewport().get_visible_rect().size
	var mouse = get_viewport().get_mouse_position() / view * 2.0 - Vector2.ONE
	mouse = mouse.clamp(-Vector2.ONE, Vector2.ONE)
	var target = Vector3(mouse.y, mouse.x, 0) * deg_to_rad(LOOK_DEGREES)
	holder.rotation = holder.rotation.lerp(target, min(delta * 5.0, 1.0))
	showcase._play_anim()
