extends CharacterBody3D

signal knocked_out(fighter)

const Characters = preload("res://scripts/characters.gd")

# --- Movement tuning shared by everyone (per-character values are in characters.gd) ---
const ACCEL = 60.0
const AIR_ACCEL = 35.0
const GRAVITY = 32.0
const MAX_FALL = 18.0
const FLOAT_FALL = 3.0
const MODEL_TYPES = ["glb", "tscn", "gltf", "fbx", "blend", "obj"]
const MAX_CHARGE = 1.0      # seconds to fully charge a heavy attack
const CHARGE_BONUS = 0.7    # full charge = +70% damage and knockback
const PRESS_WINDOW = 0.08   # time to press K/L after W or S before it jumps or drops

var player_id = 1
var color = Color.RED
var is_cpu = false
var opponent: CharacterBody3D
var platforms: Array = []

var damage = 0.0
var stocks = 3
var facing = 1
var character = 0
var stats = Characters.LIST[0]
var jumps_left = 2
var triggered = false   # shot fired / teleport done for the current move
var used_rise = false
var used_dash = false
var charging = false
var charge = 0.0
var jump_buffer = 0.0
var down_time = 0.0
var shot: MeshInstance3D
var shot_dir = 1
var shot_time = 0.0
var charge_orb: MeshInstance3D
var hitstun = 0.0
var freeze = 0.0
var invincible = 0.0
var drop_time = 0.0
var move_name = ""
var move_time = 0.0
var has_hit = false

var keys = {}
var held = {}
var was_held = {}
var cpu_wait = 0.0

var remote = false      # true on the server: buttons come from a client
var inputs = []         # button changes waiting to be used
var net_held = {}

var model: Node3D
var anim_player: AnimationPlayer
var anim = "idle"
var played = ""
var hit_visual: MeshInstance3D
var marker: MeshInstance3D
var body_shape: CollisionShape3D


func _ready():
	collision_layer = 2
	collision_mask = 1

	body_shape = CollisionShape3D.new()
	body_shape.shape = BoxShape3D.new()
	add_child(body_shape)

	model = Node3D.new()
	add_child(model)

	hit_visual = _add_box(self, Vector3.ONE, Vector3.ZERO, Color(color, 0.45), true)
	hit_visual.visible = false

	charge_orb = _add_box(self, Vector3.ONE, Vector3(0, 2.2, 0), Color(0.75, 0.4, 1.0), true)
	charge_orb.visible = false

	# Small marker in the player's color, so you don't lose yourself.
	marker = _add_box(self, Vector3(0.2, 0.2, 0.2), Vector3.ZERO, color, true)
	marker.rotation_degrees.z = 45

	set_character(character)


func set_character(id):
	character = id
	stats = Characters.LIST[id]
	var w = stats["size"].x
	var h = stats["size"].y
	var body_color = stats["color"]
	var dark = Color(0.08, 0.08, 0.1)

	body_shape.shape.size = Vector3(w, h, 0.8)
	body_shape.position.y = h / 2.0
	marker.position = Vector3(0, h + 0.3, 0)
	charge_orb.position = Vector3(0, h + 0.75, 0)

	for child in model.get_children():
		child.queue_free()
	anim_player = null
	anim = "idle"
	played = ""
	if not _load_custom_model(h):
		_build_box_model(w, h, body_color, dark)


# The fallback model, used when there is no file in res://models/.
func _build_box_model(w, h, body_color, dark):
	_add_box(model, Vector3(w, h * 0.64, 0.6), Vector3(0, h * 0.32, 0), body_color)
	_add_box(model, Vector3(w * 0.75, h * 0.34, 0.55), Vector3(0, h * 0.82, 0), dark)
	_add_box(model, Vector3(0.1, 0.12, 0.3), Vector3(w * 0.39, h * 0.85, 0), color, true)
	_add_box(model, Vector3(0.12, 0.24, 0.24), Vector3(w * 0.52, h * 0.42, 0.2), body_color, true)

	match stats["name"]:
		"BRUTE":   # big shoulders
			_add_box(model, Vector3(0.45, 0.4, 0.9), Vector3(-0.2, h * 0.66, 0), dark)
			_add_box(model, Vector3(0.4, 0.4, 0.4), Vector3(w * 0.55, h * 0.35, 0.25), dark)
		"WISP":    # glowing fins
			_add_box(model, Vector3(0.5, 0.1, 0.1), Vector3(-w * 0.8, h * 0.6, 0), body_color, true)
			_add_box(model, Vector3(0.35, 0.1, 0.1), Vector3(-w * 0.75, h * 0.4, 0), body_color, true)
		"REAVER":  # horns and claw
			_add_box(model, Vector3(0.12, 0.35, 0.12), Vector3(0.15, h * 1.04, 0.2), body_color, true)
			_add_box(model, Vector3(0.12, 0.35, 0.12), Vector3(0.15, h * 1.04, -0.2), body_color, true)
			_add_box(model, Vector3(0.6, 0.08, 0.08), Vector3(w * 0.75, h * 0.35, 0.3), body_color, true)


# Looks for res://models/<name>.glb (or another type). Returns false if none works.
func _load_custom_model(height):
	var base = "res://models/" + stats["name"].to_lower() + "."
	for type in MODEL_TYPES:
		if not ResourceLoader.exists(base + type):
			continue
		var resource = load(base + type)
		var node: Node3D = null
		if resource is PackedScene:
			var instance = resource.instantiate()
			if instance is Node3D:
				node = instance
			else:
				instance.free()
		elif resource is Mesh:
			var mesh_node = MeshInstance3D.new()
			mesh_node.mesh = resource
			node = mesh_node
		if node == null:
			continue

		# Measure it, then fit it to the character's height with feet on the ground.
		var bounds = _model_bounds(node, Transform3D.IDENTITY)
		if bounds.is_empty():
			node.free()
			continue
		var box: AABB = bounds[0]
		for other in bounds:
			box = box.merge(other)
		if box.size.y <= 0.001:
			node.free()
			continue

		var holder = Node3D.new()
		holder.rotation_degrees.y = stats.get("model_turn", 90.0)
		holder.scale = Vector3.ONE * (height / box.size.y) * stats.get("model_scale", 1.0)
		var center = box.get_center()
		var shift = Node3D.new()
		shift.position = -Vector3(center.x, box.position.y, center.z)
		shift.add_child(node)
		holder.add_child(shift)
		model.add_child(holder)

		var players = node.find_children("*", "AnimationPlayer", true, false)
		if not players.is_empty():
			anim_player = players[0]
		return true
	return false


# The boxes around every mesh in the model, in the model's own space.
func _model_bounds(node, parent_transform):
	var here = parent_transform
	if node is Node3D:
		here = parent_transform * node.transform
	var found = []
	if node is MeshInstance3D and node.mesh != null:
		found.append(here * node.get_aabb())
	for child in node.get_children():
		found.append_array(_model_bounds(child, here))
	return found


func _current_anim():
	if hitstun > 0.0:
		return "hit"
	if move_name != "":
		return "charge" if charging else move_name
	if not is_on_floor():
		return "jump" if velocity.y > 0.0 else "fall"
	return "run" if abs(velocity.x) > 0.5 else "idle"


func _play_anim():
	if anim_player == null:
		return
	var loops = anim == "idle" or anim == "run"
	if anim == played and (anim_player.is_playing() or not loops):
		return
	played = anim
	var group = "special"
	if anim == "light" or anim.begins_with("heavy"):
		group = anim.get_slice("_", 0)
	elif anim in ["idle", "run", "jump", "fall", "hit", "charge"]:
		group = anim
	for option in [anim, group, "idle"]:
		if anim_player.has_animation(option):
			var playing = anim_player.current_animation == option
			if playing and option == "idle":
				return
			if playing:
				anim_player.stop()
			# Attacks are sped up or slowed down to last exactly as long as the move.
			var speed = 1.0
			if Characters.MOVES.has(anim):
				var move = Characters.MOVES[anim]
				var duration = (move["startup"] + move["active"] + move["recovery"]) / stats["tempo"]
				speed = anim_player.get_animation(option).length / duration
			anim_player.play(option, 0.08, speed)
			return


func _add_box(parent, size, pos, col, glow = false):
	var mesh_node = MeshInstance3D.new()
	var mesh = BoxMesh.new()
	mesh.size = size
	var mat = StandardMaterial3D.new()
	mat.albedo_color = col
	if col.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if glow:
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = 1.5
	mesh.material = mat
	mesh_node.mesh = mesh
	mesh_node.position = pos
	parent.add_child(mesh_node)
	return mesh_node


func respawn(pos):
	position = pos
	velocity = Vector3.ZERO
	damage = 0.0
	hitstun = 0.0
	freeze = 0.0
	move_name = ""
	jumps_left = stats["jumps"]
	used_rise = false
	used_dash = false
	triggered = false
	charging = false
	jump_buffer = 0.0
	down_time = 0.0
	drop_time = 0.0
	hit_visual.visible = false
	charge_orb.visible = false
	_remove_shot()
	invincible = 1.5


func _pressed(action):
	return held.get(action, false) and not was_held.get(action, false)


func _read_input(delta):
	was_held = held.duplicate()
	if is_cpu:
		_think(delta)
		return
	if remote:
		# Wait out hit pauses so no button press gets thrown away.
		if freeze <= 0.0 and not inputs.is_empty():
			net_held = inputs.pop_front()
		held = net_held.duplicate()
		return
	for action in keys:
		held[action] = Input.is_physical_key_pressed(keys[action])


# Very basic computer opponent, so you can test alone.
func _think(delta):
	cpu_wait -= delta
	if cpu_wait > 0.0:
		return
	cpu_wait = 0.12
	held = {}
	var to = opponent.position - position
	var off_stage = abs(position.x) > 8.0

	if off_stage:
		held["left"] = position.x > 0
		held["right"] = position.x < 0
		if velocity.y < 0:
			if jumps_left > 0:
				held["jump"] = not was_held.get("jump", false)
			elif not used_rise:
				held["up"] = true
				held["special"] = true
		return

	held["left"] = to.x < -1.2
	held["right"] = to.x > 1.2
	if to.y > 1.5 and randf() < 0.35:
		held["jump"] = true
	if to.y < -1.5 and is_on_floor():
		held["down"] = true
	if abs(to.x) < 1.6 and abs(to.y) < 1.2:
		if not is_zero_approx(to.x):
			facing = 1 if to.x > 0 else -1
		var roll = randf()
		if roll < 0.35:
			held["light"] = true
		elif roll < 0.5:
			held["heavy"] = true
			held["up"] = to.y > 0.8
		elif roll < 0.57:
			held["special"] = true
			held["down"] = true
		elif roll < 0.63 and _special_type("neutral") == "counter":
			held = {"special": true}
	elif abs(to.x) > 2.5 and abs(to.y) < 0.8 and randf() < 0.08:
		facing = 1 if to.x > 0 else -1
		if _special_type("neutral") == "shot":
			held = {"special": true}
		else:
			held["special"] = true


func _special_type(aim):
	return Characters.MOVES[stats["specials"][aim]]["type"]


func _physics_process(delta):
	_read_input(delta)

	if freeze > 0.0:
		freeze -= delta
		# Keep button presses made during the hit pause.
		held = was_held.duplicate()
		return

	invincible = max(invincible - delta, 0.0)
	drop_time = max(drop_time - delta, 0.0)
	model.visible = invincible <= 0.0 or int(invincible * 12) % 2 == 0

	if is_on_floor():
		jumps_left = stats["jumps"]
		used_rise = false
		used_dash = false

	velocity.y = max(velocity.y - GRAVITY * delta, -MAX_FALL)
	if stats.get("float", false) and held.get("jump", false) and hitstun <= 0.0:
		velocity.y = max(velocity.y, -FLOAT_FALL)

	if hitstun > 0.0:
		hitstun -= delta
		velocity.x = move_toward(velocity.x, 0.0, 8.0 * delta)
	else:
		_control(delta)

	_update_attack(delta)
	_update_shot(delta)
	_update_platforms()

	velocity.z = 0.0
	move_and_slide()
	position.z = 0.0

	model.rotation.y = 0.0 if facing == 1 else PI
	model.rotation.z = -0.25 * facing if hitstun > 0.0 else 0.0
	anim = _current_anim()
	_play_anim()

	if abs(position.x) > 16.0 or position.y < -8.0 or position.y > 15.0:
		knocked_out.emit(self)


func _control(delta):
	var dir = int(held.get("right", false)) - int(held.get("left", false))
	var attacking = move_name != ""

	# On the ground you stop while attacking. In the air you can still drift.
	if attacking and is_on_floor():
		dir = 0
	elif dir != 0 and not attacking:
		facing = dir

	var accel = ACCEL if is_on_floor() else AIR_ACCEL
	velocity.x = move_toward(velocity.x, dir * stats["speed"], accel * delta)

	if attacking:
		jump_buffer = 0.0
		return

	if _pressed("special"):
		_start_special()
		return
	if _pressed("heavy"):
		_start_heavy()
		return
	if _pressed("light"):
		jump_buffer = 0.0
		_start_move("light")
		return

	# Jump and drop wait a tiny moment, so W+K or S+K work from the ground.
	if _pressed("jump"):
		jump_buffer = PRESS_WINDOW
	elif jump_buffer > 0.0:
		jump_buffer -= delta
		if jump_buffer <= 0.0 and jumps_left > 0:
			velocity.y = stats["jump"]
			jumps_left -= 1

	down_time = down_time + delta if held.get("down", false) else 0.0
	if down_time > PRESS_WINDOW and is_on_floor():
		drop_time = 0.25


func _aim():
	if held.get("up", false):
		return "up"
	if held.get("down", false):
		return "down"
	if held.get("left", false) or held.get("right", false):
		return "side"
	return "neutral"


func _start_heavy():
	var aim = _aim()
	if aim == "neutral":
		aim = "side"
	_start_move("heavy_" + aim)
	charging = true


func _start_special():
	var aim = _aim()
	var new_move = stats["specials"][aim]
	var type = Characters.MOVES[new_move]["type"]
	if aim == "up":
		if used_rise:
			return
		used_rise = true
		if type == "rise":
			velocity.y = stats["jump"] * 1.2
	elif type == "dash" or type == "blink":
		if used_dash:
			return
		used_dash = not is_on_floor()
	elif type == "shot" and shot != null:
		return
	_start_move(new_move)


func _start_move(new_move):
	move_name = new_move
	move_time = 0.0
	has_hit = false
	triggered = false
	charging = false
	charge = 0.0
	jump_buffer = 0.0
	down_time = 0.0


func _power():
	return 1.0 + CHARGE_BONUS * charge / MAX_CHARGE


func _update_attack(delta):
	hit_visual.visible = false
	charge_orb.visible = false
	if move_name == "":
		return

	# Hold K to charge; release to swing.
	if charging:
		if held.get("heavy", false):
			charge = min(charge + delta, MAX_CHARGE)
			_show_orb(0.15 + 0.4 * charge / MAX_CHARGE, delta)
			return
		charging = false

	var move = Characters.MOVES[move_name]
	var type = move["type"]
	move_time += delta * stats["tempo"]
	var active_end = move["startup"] + move["active"]

	if move_time >= move["startup"] and move_time <= active_end:
		match type:
			"shot":
				if not triggered:
					triggered = true
					_fire_shot(move_name)
			"counter":
				_show_orb(0.6, delta)
			_:
				if type == "dash":
					velocity.x = facing * move["speed"]
					velocity.y = 0.0
				elif type == "dive":
					velocity.x = 0.0
					velocity.y = -22.0
					# Landing ends the slam early.
					if is_on_floor() and move_time > move["startup"] + 0.04:
						move_time = active_end
				elif type == "blink":
					velocity = Vector3.ZERO
					if not triggered:
						triggered = true
						_teleport(move)
				_check_melee(move)

	if move_time >= active_end + move["recovery"]:
		move_name = ""


func _show_orb(orb_size, delta):
	charge_orb.visible = true
	charge_orb.scale = Vector3.ONE * orb_size
	charge_orb.rotation.z += delta * 12.0


func _teleport(move):
	var side = facing
	if move["jump_by"].y > 0.0:
		# Sky Blink: straight up unless you hold left or right.
		side = int(held.get("right", false)) - int(held.get("left", false))
	# Stops at walls and floors instead of going through them.
	move_and_collide(Vector3(move["jump_by"].x * side, move["jump_by"].y, 0))


func _check_melee(move):
	var reach = stats["reach"] * (1.0 + 0.25 * charge / MAX_CHARGE)
	var offset = Vector2(move["offset"].x * facing * stats["reach"], move["offset"].y)
	var size = move["size"] * reach
	hit_visual.visible = true
	hit_visual.position = Vector3(offset.x, offset.y, 0)
	hit_visual.scale = Vector3(size.x, size.y, 0.5)
	if has_hit:
		return
	var area = Rect2(Vector2(position.x, position.y) + offset - size / 2.0, size)
	if area.intersects(opponent.hurt_rect()) and opponent.invincible <= 0.0:
		has_hit = true
		var push = facing
		if move.get("away", false):
			push = 1 if opponent.position.x >= position.x else -1
		_land_hit(move, push, _power())
		freeze = 0.06


func _land_hit(move, push, multiplier):
	var dealt = opponent.take_hit(move, push, multiplier * stats["power"])
	damage = max(damage - dealt * stats.get("lifesteal", 0.0), 0.0)


func hurt_rect():
	var size = stats["size"]
	return Rect2(position.x - size.x / 2.0, position.y, size.x, size.y)


func _fire_shot(shot_name):
	shot = _add_box(get_parent(), Vector3(0.5, 0.5, 0.5),
		position + Vector3(0.7 * facing, 0.9, 0), stats["color"], true)
	shot.set_meta("move", shot_name)
	shot_dir = facing
	shot_time = Characters.MOVES[shot_name]["life"]


func _update_shot(delta):
	if shot == null:
		return
	var move = Characters.MOVES[shot.get_meta("move")]
	shot.position.x += shot_dir * move["speed"] * delta
	shot.rotation.z -= shot_dir * 10.0 * delta
	shot_time -= delta
	var area = Rect2(shot.position.x - 0.25, shot.position.y - 0.25, 0.5, 0.5)
	if area.intersects(opponent.hurt_rect()) and opponent.invincible <= 0.0:
		_land_hit(move, shot_dir, 1.0)
		_remove_shot()
	elif shot_time <= 0.0:
		_remove_shot()


func _remove_shot():
	if shot != null:
		shot.queue_free()
		shot = null


# Returns how much damage was really taken.
func take_hit(move, from_facing, multiplier):
	if _is_countering():
		move_name = ""
		charge_orb.visible = false
		invincible = 0.4
		if position.distance_to(opponent.position) < 4.0:
			facing = 1 if opponent.position.x >= position.x else -1
			_land_hit(Characters.MOVES["counter"], facing, 1.0)
		return 0.0

	var dealt = move["damage"] * multiplier
	damage += dealt
	freeze = 0.06
	var strength = (move["base_kb"] + damage * move["growth"]) * multiplier / stats["weight"]

	# Armor: no flinch, unless the hit is huge.
	if _is_armored() and strength < 20.0:
		return dealt

	var dir = Vector2(move["dir"].x * from_facing, move["dir"].y).normalized()
	velocity = Vector3(dir.x * strength, dir.y * strength, 0)
	hitstun = 0.08 + strength * 0.018
	if move.get("pull", false):
		velocity = Vector3(-from_facing * 14.0, 7.0, 0)
		hitstun = 0.3
	move_name = ""
	charging = false
	jump_buffer = 0.0
	used_rise = false
	used_dash = false
	hit_visual.visible = false
	charge_orb.visible = false
	return dealt


func _is_countering():
	if move_name != "counter":
		return false
	var move = Characters.MOVES["counter"]
	return move_time >= move["startup"] and move_time <= move["startup"] + move["active"]


func _is_armored():
	if move_name == "":
		return false
	if Characters.MOVES[move_name].get("armor", false):
		return true
	return stats.get("armor", false) and move_name.begins_with("heavy")


# Floating platforms: jump up through them, land on top, press down to drop.
func _update_platforms():
	for platform in platforms:
		var top = platform.get_meta("top")
		if position.y >= top - 0.08 and drop_time <= 0.0:
			remove_collision_exception_with(platform)
		else:
			add_collision_exception_with(platform)


# --- Online: the server sends this, clients show it ---
func get_state():
	return [position, facing, damage, stocks, visible, model.visible, model.rotation.z,
		hit_visual.visible, hit_visual.position, hit_visual.scale,
		charge_orb.visible, charge_orb.scale, charge_orb.rotation.z,
		shot.position if shot != null else null, anim]


func set_state(s):
	position = s[0]
	facing = s[1]
	damage = s[2]
	stocks = s[3]
	visible = s[4]
	model.visible = s[5]
	model.rotation = Vector3(0, 0.0 if facing == 1 else PI, s[6])
	hit_visual.visible = s[7]
	hit_visual.position = s[8]
	hit_visual.scale = s[9]
	charge_orb.visible = s[10]
	charge_orb.scale = s[11]
	charge_orb.rotation.z = s[12]
	anim = s[14]
	_play_anim()
	if s[13] == null:
		_remove_shot()
	else:
		if shot == null:
			shot = _add_box(get_parent(), Vector3(0.5, 0.5, 0.5), s[13], stats["color"], true)
		shot.position = s[13]
