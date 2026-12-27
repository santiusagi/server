extends RefCounted
# Menu sounds: hover and click. The files can be in the project folder or in sounds/.

const FILES = {
	"hover": ["res://hover.wav", "res://sounds/hover.wav"],
	"click": ["res://click.mp3", "res://sounds/click.mp3"],
}


static func play(node, sound):
	for path in FILES[sound]:
		if ResourceLoader.exists(path):
			var player = AudioStreamPlayer.new()
			player.stream = load(path)
			player.finished.connect(player.queue_free)
			# Added to the root so a click keeps playing when the scene changes.
			node.get_tree().root.add_child(player)
			player.play()
			return
