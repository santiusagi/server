extends CanvasLayer
# Team intro: "USAGI" drops from the top, "STUDIOS" rises from the bottom,
# they snap together in the center. Any key or click skips it.

static var played = false   # only once each time the game is opened

var root: Control
var group: Control
var top: Label
var bottom: Label
var flash: ColorRect
var click: AudioStreamPlayer
var tween: Tween
var finishing = false


func _ready():
	played = true
	layer = 10
	var view = get_viewport().get_visible_rect().size
	var center = view / 2.0

	root = Control.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var background = ColorRect.new()
	background.color = Color.BLACK
	root.add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	group = Control.new()
	root.add_child(group)
	top = _word("USAGI", 130)
	bottom = _word("STUDIOS", 80)
	# Where they end up, and where they start (off screen).
	var top_end = center + Vector2(-top.size.x / 2.0, -top.size.y + 20)
	var bottom_end = center + Vector2(-bottom.size.x / 2.0, -5)
	top.position = Vector2(top_end.x, -top.size.y)
	bottom.position = Vector2(bottom_end.x, view.y)

	flash = ColorRect.new()
	flash.color = Color(1, 1, 1, 0)
	root.add_child(flash)
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	click = AudioStreamPlayer.new()
	click.stream = _snap_sound()
	add_child(click)

	# Times are in seconds.
	tween = create_tween()
	tween.tween_interval(0.4)
	# Glide close to each other...
	tween.tween_property(top, "position", top_end + Vector2(0, -45), 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(bottom, "position", bottom_end + Vector2(0, 45), 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_interval(0.25)
	# ...then snap.
	tween.tween_property(top, "position", top_end, 0.08).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(bottom, "position", bottom_end, 0.08).set_ease(Tween.EASE_IN)
	tween.tween_callback(_snap)
	# Small bounce from the impact.
	tween.tween_property(group, "position:y", 16.0, 0.06)
	tween.tween_property(group, "position:y", 0.0, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(1.1)
	tween.tween_callback(_finish)


func _word(text, font_size):
	var font = SystemFont.new()
	font.font_names = PackedStringArray(["Arial Black", "Montserrat", "Arial", "sans-serif"])
	font.font_weight = 900
	var label = Label.new()
	label.text = text
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	group.add_child(label)
	label.size = label.get_minimum_size()
	return label


func _snap():
	click.play()
	flash.color.a = 0.7
	create_tween().tween_property(flash, "color:a", 0.0, 0.25)


# A short click made with code, so no sound file is needed.
func _snap_sound():
	var rate = 22050
	var data = PackedByteArray()
	data.resize(int(rate * 0.12) * 2)
	for i in int(rate * 0.12):
		var t = float(i) / rate
		var sample = (randf_range(-1.0, 1.0) * exp(-t * 180.0) + sin(TAU * 1400.0 * t) * exp(-t * 45.0)) * 0.5
		data.encode_s16(i * 2, int(clamp(sample, -1.0, 1.0) * 32000))
	var sound = AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = rate
	sound.data = data
	return sound


# Fade into the main menu.
func _finish():
	if finishing:
		return
	finishing = true
	tween.kill()
	var fade = create_tween()
	fade.tween_property(root, "modulate:a", 0.0, 0.4)
	fade.tween_callback(queue_free)


func _input(event):
	# Keep the menu underneath from being clicked during the intro.
	get_viewport().set_input_as_handled()
	if (event is InputEventKey or event is InputEventMouseButton) and event.pressed:
		_finish()
