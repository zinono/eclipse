extends Node
# Écrit pour le serveur la fiche des morceaux d'origine : étoiles, notes et empreinte de chaque carte.
var main
func _ready() -> void:
	var N = load("res://scripts/niveau.gd")
	var o := {}
	for id in Game.SONG_IDS:
		var s = JSON.parse_string(FileAccess.get_file_as_string("res://charts/%s.json" % id))
		for d in ["facile", "normal", "difficile"]:
			var c: Dictionary = s.charts[d]
			var st: Dictionary = Game.difficulty(c.soleil)
			var most := 0
			for k in ["soleil", "lune"]:
				for n in c[k]:
					most += 2 if n[2] > 0 else 1
			o[id + "/" + d] = {"etoiles": snappedf(st.star, 0.01), "notes": mini(c.soleil.size(), c.lune.size()), "max": most, "portes": s.gates.size(), "empreinte": N.empreinte(c, s.gates)}
	var f := FileAccess.open("res://serveur/src/originaux.js", FileAccess.WRITE)
	f.store_string("// Écrit par outils/originaux.gd, à refaire quand un morceau d'origine change.\nexport const ORIGINAUX = " + JSON.stringify(o, "  ") + ";\n")
	f.close()
	get_tree().quit()
