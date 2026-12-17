extends Node3D
## Anything the player can use with E: intel documents, explosive charges,
## NPCs (subclassed by npc behaviour). Found by the player through the
## "interactable" group.

signal interacted(player: Node)

var prompt := "Gunakan"
var hold_time := 0.0
var radius := 2.3
var enabled := true
var one_shot := false
var marker_offset := Vector3(0, 1.2, 0)


func _ready() -> void:
	add_to_group("interactable")


func can_interact(_player: Node) -> bool:
	return enabled and visible


func get_prompt() -> String:
	return prompt


func interact(player: Node) -> void:
	if not can_interact(player):
		return
	interacted.emit(player)
	if one_shot:
		enabled = false
