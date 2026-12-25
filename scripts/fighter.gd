extends CharacterBody3D

signal knocked_out(fighter)

# --- Movement tuning ---
const SPEED = 7.0
const ACCEL = 60.0
const AIR_ACCEL = 35.0
const GRAVITY = 32.0
const MAX_FALL = 18.0
const JUMP_FORCE = 13.5
const MAX_JUMPS = 2
const MAX_CHARGE = 1.0      # seconds to fully charge a heavy attack
const CHARGE_BONUS = 0.7    # full charge = +70% damage and knockback
const PRESS_WINDOW = 0.08   # time to press K/L after W or S before it jumps or drops

# --- Attacks. Add or tune moves here. ---
# startup/active/recovery are in seconds. offset.x is "in front of the fighter".
# "away": knocks the opponent away from you on either side.
const MOVES = {
	"light": {"startup": 0.06, "active": 0.08, "recovery": 0.14, "damage": 5.0,
		"base_kb": 5.0, "growth": 0.07, "dir": Vector2(1.0, 0.4),
		"offset": Vector2(0.9, 0.9), "size": Vector2(1.1, 0.7)},

	"heavy_side": {"startup": 0.14, "active": 0.10, "recovery": 0.28, "damage": 14.0,
		"base_kb": 8.0, "growth": 0.14, "dir": Vector2(1.0, 0.6),
		"offset": Vector2(1.1, 0.9), "size": Vector2(1.4, 1.0)},
	"heavy_up": {"startup": 0.12, "active": 0.12, "recovery": 0.28, "damage": 13.0,
		"base_kb": 8.0, "growth": 0.13, "dir": Vector2(0.15, 1.0),
		"offset": Vector2(0.1, 2.0), "size": Vector2(1.5, 1.2)},
	"heavy_down": {"startup": 0.12, "active": 0.10, "recovery": 0.32, "damage": 12.0,
		"base_kb": 7.0, "growth": 0.13, "dir": Vector2(1.0, 0.3), "away": true,
		"offset": Vector2(0.0, 0.3), "size": Vector2(2.8, 0.7)},

	"special_neutral": {"startup": 0.18, "active": 0.02, "recovery": 0.30, "damage": 7.0,
		"base_kb": 4.0, "growth": 0.06, "dir": Vector2(1.0, 0.3),
		"offset": Vector2(0.7, 0.9), "size": Vector2(0.5, 0.5)},
	"special_side": {"startup": 0.10, "active": 0.20, "recovery": 0.25, "damage": 10.0,
		"base_kb": 7.0, "growth": 0.10, "dir": Vector2(1.0, 0.5),
		"offset": Vector2(0.5, 0.8), "size": Vector2(1.2, 1.0)},
	"special_up": {"startup": 0.03, "active": 0.28, "recovery": 0.15, "damage": 9.0,
		"base_kb": 9.0, "growth": 0.10, "dir": Vector2(0.2, 1.0),
		"offset": Vector2(0.2, 1.5), "size": Vector2(1.3, 1.4)},
	"special_down": {"startup": 0.22, "active": 0.12, "recovery": 0.35, "damage": 12.0,
		"base_kb": 9.0, "growth": 0.11, "dir": Vector2(1.0, 0.8), "away": true,
		"offset": Vector2(0.0, 0.8), "size": Vector2(3.0, 2.4)},
}

var player_id = 1
var color = Color.RED
var is_cpu = false
var opponent: CharacterBody3D
var platforms: Array = []

var damage = 0.0
var stocks = 3
var facing = 1
var jumps_left = MAX_JUMPS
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
var hit_visual: MeshInstance3D


func _ready():
	collision_layer = 2
	collision_mask = 1

	var shape = CollisionShape3D.new()
	var box = BoxShape3D.new()
	box.size = Vector3(0.8, 1.6, 0.8)
	shape.shape = box
	shape.position.y = 0.8
	add_child(shape)

	model = Node3D.new()
	add_child(model)
	_add_box(model, Vector3(0.8, 1.0, 0.6), Vector3(0, 0.5, 0), color)
	_add_box(model, Vector3(0.6, 0.55, 0.55), Vector3(0, 1.3, 0), Color(0.08, 0.08, 0.1))
	_add_box(model, Vector3(0.1, 0.12, 0.3), Vector3(0.31, 1.35, 0), color, true)
	_add_box(model, Vector3(0.12, 0.24, 0.24), Vector3(0.42, 0.65, 0.2), Color(0.6, 0.2, 1.0), true)

	hit_visual = _add_box(self, Vector3.ONE, Vector3.ZERO, Color(color, 0.45), true)
	hit_visual.visible = false

	charge_orb = _add_box(self, Vector3.ONE, Vector3(0, 2.2, 0), Color(0.75, 0.4, 1.0), true)
	charge_orb.visible = false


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
	jumps_left = MAX_JUMPS
	used_rise = false
	used_dash = false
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
	elif abs(to.x) > 4.0 and abs(to.y) < 0.8 and randf() < 0.08:
		facing = 1 if to.x > 0 else -1
		held = {"special": true}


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
		jumps_left = MAX_JUMPS
		used_rise = false
		used_dash = false

	velocity.y = max(velocity.y - GRAVITY * delta, -MAX_FALL)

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
	velocity.x = move_toward(velocity.x, dir * SPEED, accel * delta)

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
			velocity.y = JUMP_FORCE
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
	if aim == "up":
		if used_rise:
			return
		used_rise = true
		velocity.y = JUMP_FORCE * 1.2
	elif aim == "side":
		if used_dash:
			return
		used_dash = not is_on_floor()
	elif aim == "neutral" and shot != null:
		return
	_start_move("special_" + aim)


func _start_move(new_move):
	move_name = new_move
	move_time = 0.0
	has_hit = false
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
			charge_orb.visible = true
			charge_orb.scale = Vector3.ONE * (0.15 + 0.4 * charge / MAX_CHARGE)
			charge_orb.rotation.z += delta * (4.0 + 16.0 * charge)
			return
		charging = false

	var move = MOVES[move_name]
	move_time += delta
	var active_end = move["startup"] + move["active"]

	if move_time >= move["startup"] and move_time <= active_end:
		if move_name == "special_neutral":
			if not has_hit:
				has_hit = true
				_fire_shot()
		else:
			if move_name == "special_side":
				velocity.x = facing * 16.0
				velocity.y = 0.0
			var offset = Vector2(move["offset"].x * facing, move["offset"].y)
			var size = move["size"] * (1.0 + 0.25 * charge / MAX_CHARGE)
			hit_visual.visible = true
			hit_visual.position = Vector3(offset.x, offset.y, 0)
			hit_visual.scale = Vector3(size.x, size.y, 0.5)
			if not has_hit:
				var area = Rect2(Vector2(position.x, position.y) + offset - size / 2.0, size)
				if area.intersects(_opponent_rect()) and opponent.invincible <= 0.0:
					has_hit = true
					var push = facing
					if move.get("away", false):
						push = 1 if opponent.position.x >= position.x else -1
					opponent.take_hit(move, push, _power())
					freeze = 0.06

	if move_time >= active_end + move["recovery"]:
		move_name = ""


func _opponent_rect():
	return Rect2(opponent.position.x - 0.4, opponent.position.y, 0.8, 1.6)


func _fire_shot():
	shot = _add_box(get_parent(), Vector3(0.5, 0.5, 0.5),
		position + Vector3(0.7 * facing, 0.9, 0), color, true)
	shot_dir = facing
	shot_time = 1.2


func _update_shot(delta):
	if shot == null:
		return
	shot.position.x += shot_dir * 13.0 * delta
	shot.rotation.z -= shot_dir * 10.0 * delta
	shot_time -= delta
	var area = Rect2(shot.position.x - 0.25, shot.position.y - 0.25, 0.5, 0.5)
	if area.intersects(_opponent_rect()) and opponent.invincible <= 0.0:
		opponent.take_hit(MOVES["special_neutral"], shot_dir, 1.0)
		_remove_shot()
	elif shot_time <= 0.0:
		_remove_shot()


func _remove_shot():
	if shot != null:
		shot.queue_free()
		shot = null


func take_hit(move, from_facing, multiplier):
	damage += move["damage"] * multiplier
	var strength = (move["base_kb"] + damage * move["growth"]) * multiplier
	var dir = Vector2(move["dir"].x * from_facing, move["dir"].y).normalized()
	velocity = Vector3(dir.x * strength, dir.y * strength, 0)
	hitstun = 0.08 + strength * 0.018
	freeze = 0.06
	move_name = ""
	charging = false
	jump_buffer = 0.0
	used_rise = false
	used_dash = false
	hit_visual.visible = false
	charge_orb.visible = false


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
		shot.position if shot != null else null]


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
	if s[13] == null:
		_remove_shot()
	else:
		if shot == null:
			shot = _add_box(get_parent(), Vector3(0.5, 0.5, 0.5), s[13], color, true)
		shot.position = s[13]
