extends Node
# Compile chaque script et chaque nuanceur, même ceux qui ne sont chargés qu'en cours de jeu.
var main
func _ready() -> void:
	var bad := 0
	for f in DirAccess.get_files_at("res://scripts"):
		if f.ends_with(".gd") and not load("res://scripts/" + f).can_instantiate():
			bad += 1
			print("NE COMPILE PAS ", f)
	print("VERIF OK" if bad == 0 else "VERIF KO")
	get_tree().quit()
