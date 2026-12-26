extends Node
## `-- --import <dossier de travail>` : tempo, calage, formats de cartes.
var main
var fails := 0
func check(ok: bool, w: String) -> void:
	print("  ok     " if ok else "  ECHEC  ", w)
	if not ok:
		fails += 1
func near(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if absf(a[i] - b[i]) > 0.001:
			return false
	return true
func _ready() -> void:
	var dir: String = OS.get_cmdline_user_args()[1]
	var A = load("res://scripts/analyse.gd")
	var part: String = OS.get_cmdline_user_args()[2] if OS.get_cmdline_user_args().size() > 2 else ""
	for id in Game.SONG_IDS if part == "" else ([] if part == "formats" else [part]):
		var s: Dictionary = Game.songs[Game.index_of(id)]
		var t0 := Time.get_ticks_msec()
		var an = A.new()
		an.run(AudioStreamWAV.load_from_file(ProjectSettings.globalize_path("res://audio/%s_base.wav" % id)))
		var t1 := Time.get_ticks_msec()
		var r: Dictionary = an.auto_song()
		var spb: float = 60.0 / s.bpm
		var off := fposmod(an.phase + spb / 2.0, spb) - spb / 2.0
		print("%s : %.2f BPM (vrai %d), calage %+.1f ms, mesure %.2f, confiance %.2f, %d+%d ms" % [id, an.bpm, s.bpm, off * 1000, fposmod(an.phase + 0.05, spb * 4) / spb, an.confidence, t1 - t0, Time.get_ticks_msec() - t1])
		check(absf(an.bpm - s.bpm) < 0.05, "tempo")
		check(absf(off) < 0.015, "calage")
		check(fposmod(an.phase + 0.05, spb * 4) < 0.1, "premier temps")
		print("  sections ", r.sections.map(func(q): return "%.0f:%.1f" % [q.t / spb / 4, q.intensity]), " bifurcations ", r.gates.size())
		for d in r.order:
			for k in ["soleil", "lune"]:
				var c: Array = r.charts[d][k]
				var holds := c.filter(func(n): return n[2] > 0).size()
				var bad := 0
				var end := [-1.0, -1.0, -1.0, -1.0]
				for n in c:
					if n[0] <= end[n[1]]:
						bad += 1
					end[n[1]] = n[0] + n[2]
				var adj := 0
				var jack := 0
				var row := []
				var prow := []
				var rt := -9.0
				var pt := -9.0
				for n in c:
					if n[0] > rt:
						prow = row
						pt = rt
						row = []
						rt = n[0]
					row.append(n[1])
					jack += 1 if n[1] in prow and rt - pt < 0.25 else 0
				for q in range(1, c.size()):
					var dl: int = absi(int(c[q][1]) - int(c[q - 1][1]))
					adj += 1 if dl == 1 or dl == 3 else 0
				print("    voisines %d %%, répétitions rapides %d" % [100 * adj / c.size(), jack])
				# part des notes prises dans un escalier : 4 notes ou plus, même sens, une voie à la fois
				var line := []
				for n in c:
					if line.is_empty() or n[0] > line[-1][0]:
						line.append(n)
				var stairs := 0
				var run := 1
				var dir0 := 0
				for q in range(1, line.size() + 1):
					var st := 0 if q == line.size() else posmod(int(line[q][1]) - int(line[q - 1][1]), 4)
					if st != 0 and st != 2 and st == dir0:
						run += 1
					else:
						stairs += run if run >= 4 else 0
						run = 2
						dir0 = st if st != 2 else 0
				print("    escaliers %d %%" % (100 * stairs / line.size()))
				check(100 * stairs / line.size() < 25 and jack == 0, "motifs variés")
				print("  %-10s %-6s %4d notes, %.1f/s, %d tenues" % [d, k, c.size(), c.size() / an.length, holds])
				check(bad == 0 and c.size() > 30, d + " " + k)
	if part in Game.SONG_IDS:
		print("IMPORT ", part, " OK" if fails == 0 else " ECHEC")
		get_tree().quit(fails)
		return
	var want: Array = JSON.parse_string(FileAccess.get_file_as_string(dir + "/attendu.json"))
	for f in ["t.osz", "t.qp", "t.zip"]:
		var r: Dictionary = Importer.import_path(dir + "/" + f)
		Game.load_library()
		check(r.ids.size() == 1 and r.errors.is_empty(), f + " importé " + str(r.errors))
		if r.ids.size() == 1:
			var s: Dictionary = Game.songs[Game.index_of(r.ids[0])]
			Game.ensure(Game.index_of(r.ids[0]))
			var c: Array = s.charts[s.order[0]].soleil
			var worst := 0.0
			var lanes := true
			for i in mini(c.size(), want.size()):
				worst = maxf(worst, maxf(absf(c[i][0] - want[i][0]), absf(c[i][2] - want[i][2])))
				lanes = lanes and int(c[i][1]) == int(want[i][1])
			check(c.size() == want.size() and lanes and worst < 0.003, "%s : %d/%d notes identiques, écart max %.1f ms, %s, %s BPM, couleurs %s" % [f, c.size(), want.size(), worst * 1000, s.order, s.bpm, s.colors])
			check(Game.stream_of(s) != null, "audio relu")
	# plusieurs vitesses du même titre dans une archive
	var rr: Dictionary = Importer.import_path(dir + "/vitesses.osz")
	Game.load_library()
	var names: Array = rr.ids.map(func(x): return Game.songs[Game.index_of(x)].title)
	check(rr.ids.size() == 3 and names[0] != names[1] and names[1] != names[2] and names[0] != names[2], "trois vitesses distinctes : " + str(names))
	# arrêts, retards et sauts StepMania
	var sm: Array = Importer.parse_sm(FileAccess.get_file_as_string(dir + "/temps.ssc"))
	var got: Array = sm[0].notes.map(func(n): return snappedf(n[0], 0.001))
	check(near(got, [0.0, 2.0, 2.8, 3.3, 4.5]), "ligne de temps StepMania : %s" % [got])
	check(near(sm[0].beats.slice(0, 9), [0.0, 0.5, 1.0, 1.5, 2.0, 2.8, 3.3, 3.8, 4.5]), "temps visuels : %s" % [sm[0].beats.slice(0, 9)])
	Importer.bad_tempo = 0
	check(Importer.parse_sm("#BPMS:0=-120;#NOTES:dance-single:a:b:1:0:1000\n0000;").is_empty() and Importer.bad_tempo == 1, "tempo négatif refusé")
	for f in ["t7.osz", "faux.osz", "faux.mp3", "note.txt"]:
		var r: Dictionary = Importer.import_path(dir + "/" + f)
		check(r.ids.is_empty() and r.errors.size() == 1, "refus propre : " + str(r.errors))
	if FileAccess.file_exists(dir + "/Test Artist - Auto.mp3"):
		var r: Dictionary = Importer.import_path(dir + "/Test Artist - Auto.mp3")
		Game.load_library()
		check(r.ids.size() == 1, "mp3 " + str(r.errors))
		if r.ids.size() == 1:
			var s: Dictionary = Game.songs[Game.index_of(r.ids[0])]
			check(absf(s.bpm - 128) < 0.1 and s.artist == "Test Artist", "mp3 : %s / %s, %.2f BPM, calage %.3f s" % [s.artist, s.title, s.bpm, s.beats[0]])
	print("IMPORT ", "OK" if fails == 0 else "%d ECHEC(S)" % fails)
	get_tree().quit(fails)
