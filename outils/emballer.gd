extends SceneTree
# Range dans un seul fichier ce que le jeu lit vraiment.
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var p := PCKPacker.new()
	p.pck_start(a[0])
	var n := 0
	var todo := ["res://"]
	while not todo.is_empty():
		var d: String = todo.pop_back()
		var da := DirAccess.open(d)
		da.include_hidden = true
		for s in da.get_directories():
			var q := d.path_join(s)
			if not s in [".git", "publication"] and not q in ["res://design", "res://outils", "res://serveur", "res://.godot/editor", "res://.godot/shader_cache"]:
				todo.append(q)
		for f in da.get_files():
			var q := d.path_join(f)
			if f.get_extension() in ["wav", "bat", "md5", "md"] or f in [".gdignore", ".gitignore"] or f == "filesystem_cache10":
				continue
			if p.add_file(q, ProjectSettings.globalize_path(q)) != OK:
				print("ERREUR ", q)
			n += 1
	p.flush()
	print("fichiers : ", n)
	quit()
