class_name CrabbySounds
extends Node

# Shared one-shot effects and the looping theme.
# Effects keep playing while the tree is paused, so tada and clank still sound.

@onready var _players := {
	"dig": $DiggingSound,
	"smash": $SmashingSound,
	"splat": $SplatSound,
	"ooph": $OophSound,
	"clank": $ClankSound,
	"tada": $TadaSound,
}

func play(kind: String) -> void:
	var player := _players.get(kind) as AudioStreamPlayer
	if player != null:
		player.play()
