extends Node
# Les morceaux importés avant la 2.0 : drops recalés en arrière-plan, notes intactes. -- --recaler
var main
func _ready() -> void:
	var before := {}
	for s in Game.songs:
		if s.kind != "original":
			before[s.id] = [s.sections.size(), FileAccess.get_md5("user://morceaux/%s/notes.json" % s.id), s.gates.duplicate(), s.stats.duplicate(true), int(s.get("decoupe", 1)), s.title]
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 80000:
		Importer.retime()
		if Importer.redo == null:
			break
		await get_tree().process_frame
	Game.load_library()
	var bad := 0
	for s in Game.songs:
		if before.has(s.id):
			var b: Array = before[s.id]
			var ok: bool = FileAccess.get_md5("user://morceaux/%s/notes.json" % s.id) == b[1] and s.gates == b[2] and s.stats == b[3] and s.sections.size() > 0 and (int(s.get("decoupe", 1)) == 2 or s.kind == "perso")
			bad += 0 if ok else 1
			print("%s %s : %d puis %d sections" % ["ok   " if ok else "ECHEC", b[5], b[0], s.sections.size()])
	print("RECALER %s en %.1f s" % ["OK" if bad == 0 else "ECHEC", (Time.get_ticks_msec() - t0) / 1000.0])
	get_tree().quit()
