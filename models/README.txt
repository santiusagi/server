Put your character models here, named like the character, in lowercase:

  vex.glb   brute.glb   wisp.glb   reaver.glb

Also accepted: .tscn, .gltf, .fbx, .blend (needs Blender set up in Godot), .obj
A character without a file here uses the built-in box model.

The model is resized to the character's height and placed on its feet.
If it looks wrong, change these in scripts/characters.gd for that character:
  "model_turn"  : degrees to rotate (default 90, for models facing +Z)
  "model_scale" : size multiplier (default 1.0)

Animations are optional. Names the game looks for (lowercase):
  idle, run, jump, fall, hit, charge, light, heavy, special
You can also name one after a single move, such as heavy_up or core_shot.
Set idle and run to loop in Godot's import settings.

Attack animations are stretched to the length of the move, so any length works.
Put the moment of impact about a quarter to a third of the way through.
Animate in place: the game moves the character itself.
