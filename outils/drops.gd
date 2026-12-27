extends Node
# Compare les anciennes sections aux nouvelles : -- --drops <identifiant ou vide>
var main
func _ready() -> void:
	var A = load("res://scripts/analyse.gd")
	var only: String = OS.get_cmdline_user_args()[1]
	for s in Game.songs:
		if s.id != only:
			continue
		var an = A.new()
		var st: AudioStream = main.mixed(s.id) if s.kind == "original" else Game.stream_of(s)
		var bt: Array = s.beats
		if s.kind == "original":
			an.length = 0.0
		an.run(st)
		if s.kind == "original":
			an.length = s.duration
		var t0 := Time.get_ticks_msec()
		var r: Array = an.sections(bt)
		print("== ", s.title, "  ", Time.get_ticks_msec() - t0, " ms")
		var f := func(l: Array) -> String: return "  ".join(l.map(func(q): return "%.1f%s%s" % [q.t, {"DROP": "D", "Montée": "m", "Calme": "c"}.get(q.name, "·"), "%.2f" % q.intensity]))
		print(" avant ", f.call(s.sections))
		print(" après ", f.call(r))
		for l in [s.sections, r]:
			print("   drops, écart au vrai saut : ", ", ".join(l.filter(func(q): return q.name == "DROP" or (s.kind == "original" and q.intensity >= 1.0)).map(func(q): var j = an.jump_near(q.t); return "%.1f:%+.2f(%.1f)" % [q.t, j[0], j[1]])))
	get_tree().quit()
