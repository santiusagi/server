extends Node3D

const Fighter = preload("res://scripts/fighter.gd")
const SPAWNS = [Vector3(-4, 1, 0), Vector3(4, 1, 0)]

var fighters = []
var platforms = []
var camera: Camera3D
var huds = []
var message: Label
var game_over = false
var waiting = false     # online: not enough players yet
var controls = {}
var sent_mask = 0


func _ready():
	_build_world()
	_build_stage()
	_build_fighters()
	_build_hud()
	if Net.is_server or Net.online:
		_setup_online()


func _build_world():
	var env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.04, 0.02, 0.07)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.4, 0.6)
	env.glow_enabled = true
	var world = WorldEnvironment.new()
	world.environment = env
	add_child(world)

	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -30, 0)
	sun.shadow_enabled = true
	add_child(sun)

	camera = Camera3D.new()
	camera.fov = 45
	camera.position = Vector3(0, 4, 18)
	camera.rotation_degrees.x = -7
	add_child(camera)
	camera.make_current()

	# The "black core" in the background.
	var core = MeshInstance3D.new()
	var sphere = SphereMesh.new()
	sphere.radius = 4.0
	sphere.height = 8.0
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color.BLACK
	mat.rim_enabled = true
	mat.emission_enabled = true
	mat.emission = Color(0.12, 0.0, 0.22)
	sphere.material = mat
	core.mesh = sphere
	core.position = Vector3(0, 3, -16)
	add_child(core)


func _build_block(pos, size, col):
	var body = StaticBody3D.new()
	body.position = pos
	var shape = CollisionShape3D.new()
	var box = BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)

	var mesh_node = MeshInstance3D.new()
	var mesh = BoxMesh.new()
	mesh.size = size
	var mat = StandardMaterial3D.new()
	mat.albedo_color = col
	mesh.material = mat
	mesh_node.mesh = mesh
	body.add_child(mesh_node)
	add_child(body)
	return body


func _build_stage():
	# Main floor: its top is at height 0.
	_build_block(Vector3(0, -0.75, 0), Vector3(16, 1.5, 3), Color(0.18, 0.16, 0.24))
	# Floating platforms: x position and top height.
	for data in [Vector2(-4.5, 2.4), Vector2(4.5, 2.4), Vector2(0, 4.6)]:
		var platform = _build_block(Vector3(data.x, data.y - 0.15, 0), Vector3(3.5, 0.3, 2), Color(0.35, 0.22, 0.55))
		platform.set_meta("top", data.y)
		platforms.append(platform)


func _build_fighters():
	var colors = [Color(0.95, 0.2, 0.25), Color(0.15, 0.65, 1.0)]
	controls = {"left": KEY_A, "right": KEY_D, "up": KEY_W, "jump": KEY_W, "down": KEY_S,
		"light": KEY_J, "heavy": KEY_K, "special": KEY_L}
	for i in 2:
		var fighter = Fighter.new()
		fighter.player_id = i + 1
		fighter.color = colors[i]
		fighter.platforms = platforms
		fighter.knocked_out.connect(_on_knocked_out)
		add_child(fighter)
		fighters.append(fighter)
	fighters[0].opponent = fighters[1]
	fighters[1].opponent = fighters[0]
	fighters[0].keys = controls
	fighters[1].is_cpu = true
	_reset_match()


func _make_label(layer, font_size, col, align):
	var label = Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", col)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 8)
	label.horizontal_alignment = align
	layer.add_child(label)
	return label


func _build_hud():
	var layer = CanvasLayer.new()
	add_child(layer)

	var left = _make_label(layer, 32, fighters[0].color, HORIZONTAL_ALIGNMENT_LEFT)
	left.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 30)
	left.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var right = _make_label(layer, 32, fighters[1].color, HORIZONTAL_ALIGNMENT_RIGHT)
	right.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 30)
	right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	right.grow_vertical = Control.GROW_DIRECTION_BEGIN
	huds = [left, right]

	message = _make_label(layer, 28, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	message.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE, 20)


func _reset_match():
	game_over = false
	for i in 2:
		fighters[i].stocks = 3
		fighters[i].facing = 1 if i == 0 else -1
		fighters[i].respawn(SPAWNS[i])
		fighters[i].set_physics_process(true)


func _on_knocked_out(fighter):
	if game_over:
		return
	fighter.stocks -= 1
	if fighter.stocks <= 0:
		game_over = true
		fighter.visible = false
		for f in fighters:
			f.set_physics_process(false)
	else:
		fighter.respawn(Vector3(0, 7, 0))


func _unhandled_key_input(event):
	if not event.pressed or event.echo:
		return
	if event.physical_keycode == KEY_ESCAPE:
		Net.leave()
		get_tree().change_scene_to_file("res://menu.tscn")
	elif event.physical_keycode == KEY_R:
		if Net.online:
			if game_over:
				Net.request_restart.rpc_id(1)
			return
		for f in fighters:
			f.visible = true
		_reset_match()


func _process(delta):
	for i in 2:
		var f = fighters[i]
		var who = "CPU" if f.is_cpu else "YOU"
		if Net.online or Net.is_server:
			who = "YOU" if i == Net.slot else "OPPONENT"
		huds[i].text = "%s\n%d%%\nLives: %d" % [who, int(f.damage), f.stocks]

	if waiting:
		message.text = "Waiting for an opponent...\nEsc: menu"
	elif game_over and Net.online:
		var won = fighters[Net.slot].stocks > 0
		message.text = ("YOU WIN" if won else "YOU LOSE") + "\nPress R to play again"
	elif game_over:
		message.text = ("YOU WIN" if fighters[0].stocks > 0 else "CPU WINS") + "\nPress R to play again"
	else:
		message.text = "BLACKCORE\nJ: light   K: heavy (hold to charge)   L: special   R: restart   Esc: menu"

	# Camera follows both fighters and zooms out when they separate.
	var a = fighters[0].position
	var b = fighters[1].position
	var middle = (a + b) / 2.0
	var distance = clamp(12.0 + max(abs(a.x - b.x) * 0.7, abs(a.y - b.y) * 1.3), 15.0, 28.0)
	var target = Vector3(clamp(middle.x, -6.0, 6.0), clamp(middle.y, 0.0, 6.0) + 2.0 + distance * 0.12, distance)
	camera.position = camera.position.lerp(target, min(delta * 4.0, 1.0))


# --- Online ---
func _setup_online():
	Net.game = self
	fighters[1].is_cpu = false
	for f in fighters:
		f.remote = Net.is_server
		f.set_physics_process(false)
	waiting = true


func _exit_tree():
	if Net.game == self:
		Net.game = null


# Server: a player joined, left or asked for a rematch.
func restart_online():
	for f in fighters:
		f.visible = true
		f.inputs.clear()
		f.net_held = {}
		f.held = {}
	_reset_match()
	waiting = not Net.is_full()
	if waiting:
		for f in fighters:
			f.set_physics_process(false)


func receive_input(index, mask):
	if waiting or game_over or fighters[index].inputs.size() > 30:
		return
	var held = {}
	for bit in Net.ACTIONS.size():
		held[Net.ACTIONS[bit]] = (mask & (1 << bit)) != 0
	fighters[index].inputs.append(held)


func apply_snapshot(data):
	waiting = data[0]
	game_over = data[1]
	fighters[0].set_state(data[2])
	fighters[1].set_state(data[3])


func _physics_process(_delta):
	if Net.is_server:
		var data = [waiting, game_over, fighters[0].get_state(), fighters[1].get_state()]
		for id in Net.players:
			if id != 0 and id in multiplayer.get_peers():
				Net.snapshot.rpc_id(id, data)
	elif Net.online and Net.slot != -1:
		var mask = 0
		for bit in Net.ACTIONS.size():
			if Input.is_physical_key_pressed(controls[Net.ACTIONS[bit]]):
				mask |= 1 << bit
		# Only send changes. While waiting, forget them so held keys resend.
		if waiting or game_over:
			sent_mask = 0
		elif mask != sent_mask:
			sent_mask = mask
			Net.send_input.rpc_id(1, mask)
