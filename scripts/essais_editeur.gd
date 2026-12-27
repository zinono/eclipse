extends Node
## Essais de l'éditeur : `-- --editeur donnees|partage|ecran|parcours|derive|longue|bout1|bout2|captures`.
const NIVEAU := preload("res://scripts/niveau.gd")
var main
var fails := 0
var args := OS.get_cmdline_user_args()

func check(ok: bool, w: String) -> void:
	if not ok:
		fails += 1
		print("ECHEC  ", w)

func _ready() -> void:
	seed(int(args[2]) if args.size() > 2 and args[2].is_valid_int() else 7)
	await call(args[1])
	print(args[1].to_upper(), " OK" if fails == 0 else " %d ECHEC(S)" % fails)
	get_tree().quit(1 if fails else 0)

func state(n) -> String:
	var c: Dictionary = n.e.duplicate(true)
	c.erase("n")
	return JSON.stringify(c, "", true, true) + n.cur

func fresh(i := 0, empty := false):
	var id := NIVEAU.copie(i, empty)
	var n = NIVEAU.new()
	check(id != "" and n.open(id), "copie et ouverture")
	return n

func wipe(id: String) -> void:
	var d := NIVEAU.path_of(id)
	for sub in ["versions", ""]:
		if not DirAccess.dir_exists_absolute(d.path_join(sub)):
			continue
		for f in DirAccess.get_files_at(d.path_join(sub)):
			DirAccess.remove_absolute(d.path_join(sub).path_join(f))
		DirAccess.remove_absolute(d.path_join(sub))

func some(n, k := 12) -> Dictionary:
	var o := {}
	for i in k:
		var sd := randi() % 2
		var a: Array = n.notes(sd)
		if not a.is_empty():
			o[NIVEAU.key(sd, a.pick_random())] = true
	return o

func donnees() -> void:
	# grille : aller et retour exacts, y compris avec des changements de tempo
	var n = fresh(2)
	check(n.base == "totalite" and n.e.timing == [[0.0, 60.0 / 174.0]], "tempo d'origine %s" % [n.e.timing])
	n.set_timing([[0.12, 0.5], [20.3, 0.4], [41.07, 0.61]])
	for div in [1, 2, 3, 4, 6, 8, 12, 16]:
		var worst := 0.0
		for k in 400:
			var t: float = n.snap(randf() * n.length, div)
			worst = maxf(worst, absf(n.snap(t, div) - t))
			check(t >= 0.0 and t <= n.length, "calage dans le morceau")
		check(worst < 0.0002, "calage stable 1/%d : %f" % [div, worst])
	n.step_back()
	var gen: Array = NIVEAU.timing_of([0.1, 0.6, 1.1, 1.6, 2.0, 2.4, 2.8, 3.2], 120.0)
	check(gen.size() == 2 and absf(gen[0][1] - 0.5) < 0.001 and absf(gen[1][1] - 0.4) < 0.001 and absf(gen[1][0] - 1.6) < 0.001, "tempo retrouvé %s" % [gen])
	# les temps recalculés sont ceux du morceau
	for i in Game.songs.size():
		if Game.songs[i].kind == "perso":
			continue
		var c: Dictionary = NIVEAU.propre({"order": ["a"], "charts": {"a": {}}, "beats": Game.songs[i].beats, "bpm": Game.songs[i].bpm})
		var q = NIVEAU.made(c, Game.songs[i].beats[-1] + 0.2)
		var bad := 0
		for b in Game.songs[i].beats:
			var x: int = q.beats.bsearch(b - 0.004)
			bad += 0 if x < q.beats.size() and absf(q.beats[x] - b) < 0.004 else 1
		check(bad == 0, "%s : %d temps perdus sur %d" % [Game.songs[i].title, bad, Game.songs[i].beats.size()])
	# suites d'actions au hasard, puis tout annuler et tout refaire
	var steps := 0
	for tour in 6:
		var first := state(n)
		var u0: int = n.undo.size()
		var sel := {}
		for k in 45:
			var t: float = n.snap(randf() * n.length, 4)
			match randi() % 19:
				0, 1, 2: n.add(randi() % 2, randi() % 4, t, [0.0, 0.5, 1.2].pick_random())
				3: n.erase(some(n))
				4: sel = n.move(some(n), [0.25, -0.5, 1.0].pick_random(), randi_range(-1, 1), 0)
				5: sel = n.move(some(n), 0.0, 0, [1, -1].pick_random())
				6: sel = n.mirror(some(n))
				7:
					n.copy(some(n))
					sel = n.paste(t)
				8: n.toggle_gate(t)
				9: n.set_section(n.add_section(t), "name", "S%d" % k)
				10: n.drop_section(n.section_at(t))
				11: n.set_tempo(0, n.e.timing[0][0] + 0.01, n.e.timing[0][1] * 1.01, randi() % 2 == 0)
				12: n.add_diff("Essai", n.cur if randi() % 2 else "")
				13: n.rename_diff("Autre")
				14: n.drop_diff()
				15: n.add_tempo(t)
				16: n.drop_tempo(n.e.timing.size() - 1)
				17: n.record([[0, [t, 1, 0.3]], [0, [t + 0.2, 2, 0.0]]], [t + 1.0])
				18: n.fill(1, n.notes(0))
			for sd in 2:
				var a: Array = n.notes(sd)
				for i in range(1, a.size()):
					if a[i][0] < a[i - 1][0]:
						check(false, "notes dans le désordre")
						break
		steps += n.undo.size() - u0
		var last := state(n)
		var c := 0
		while n.undo.size() > u0:
			n.step_back()
			c += 1
		check(state(n) == first, "annulation complète, tour %d" % tour)
		for i in c:
			n.step_forward()
		check(state(n) == last, "rétablissement complet, tour %d" % tour)
		while n.undo.size() > u0:
			n.step_back()
	print("%d actions annulées et refaites" % steps)
	check(not n.dirty(), "retour à l'état enregistré")
	# règles de pose
	var m = fresh(0, true)
	check(m.add(0, 1, 2.0, 1.0) and not m.add(0, 1, 2.5) and m.add(0, 1, 4.0) and m.add(0, 2, 2.5), "une seule note par voie")
	m.resize(0, m.at(0, 1, 2.0), 9.0)
	check(absf(m.at(0, 1, 2.0)[2] - 1.95) < 0.001, "tenue arrêtée avant la suivante")
	m.add(0, 0, 6.0, 1.0)
	m.toggle_gate(6.5)
	var w: Array = m.problems()
	check(w.size() == 2 and not w[0].bad and not w[1].bad, "vérificateur : %s" % [w])
	m._put(0, m.notes(0) + [[2.2, 1, 0.0]])
	check(m.problems().any(func(x): return x.bad and x.text == "Note dans une tenue"), "note dans une tenue vue")
	# le tempo déplace ce qui est posé
	var k0: float = m.u_of(4.0)
	m.set_tempo(0, 0.0, 0.5, true)
	check(m.notes(0).any(func(x): return x[1] == 1 and absf(m.u_of(x[0]) - k0) < 0.01), "les notes suivent le tempo")
	# enregistrement, brouillon, versions
	m.step_back()
	m.erase({[0, 1, 2.2]: true})
	m.e.title = "Titre « été » 東方"
	check(m.dirty() and m.save() and not m.dirty(), "enregistrement")
	var r = NIVEAU.new()
	check(r.open(m.id), "réouverture")
	r.cur = m.cur
	check(state(r) == state(m), "identique après réouverture")
	r.add(0, 3, 10.0)
	r.draft()
	var z = NIVEAU.new()
	z.open(m.id)
	check(z.dirty() and z.at(0, 3, 10.0) != null, "brouillon repris")
	z.step_back()
	check(z.at(0, 3, 10.0) == null and not z.dirty(), "annuler rend la version enregistrée")
	for i in 14:
		z.save()
	check(DirAccess.get_files_at(NIVEAU.path_of(z.id).path_join("versions")).size() == 10, "dix versions gardées")
	check(not FileAccess.file_exists(NIVEAU.path_of(z.id).path_join("brouillon.json")), "brouillon effacé")
	# records liés aux notes
	Game.load_library()
	var i := Game.index_of(m.id)
	check(i >= 0 and Game.songs[i].order == ["normal"], "niveau dans la bibliothèque")
	var rs := {"score": 900, "rank": "A", "acc": 90.0, "combo": 3, "mods": ""}
	check(Game.submit(i, 0, rs) and not Game.outdated(i, Game.best(i, 0), 0), "record enregistré")
	z.add(0, 0, 12.0)
	z.save()
	Game.load_library()
	check(Game.outdated(i, Game.best(i, 0), 0), "carte modifiée : record mis à part")
	rs.score = 10
	check(Game.submit(i, 0, rs) and Game.best(i, 0).ancien.score == 900, "nouveau record, ancien gardé")
	Game.scores.erase(m.id + "/normal")
	Game.save()
	# rapidité avec un très gros niveau
	var a := []
	for q in 9000:
		a.append([snappedf(q * 0.0095, 0.0001), q % 4, 0.0])
	m.fill(0, a)
	var t0 := Time.get_ticks_usec()
	for q in 20:
		m.add(0, q % 4, 86.0 + q * 0.1)
	print("pose dans 9000 notes : %.1f ms, vérification : %s" % [(Time.get_ticks_usec() - t0) / 20000.0, _ms(func(): m.problems())])
	wipe(n.id)
	wipe(m.id)
	Game.load_library()

func _ms(f: Callable) -> String:
	var t := Time.get_ticks_usec()
	f.call()
	return "%.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0)

func partage() -> void:
	var out := ProjectSettings.globalize_path("user://essai.eclipse")
	var n = fresh(1)
	check(NIVEAU.pack(n.id, out), "fichier créé")
	var r := NIVEAU.unpack(out)
	check(not r.is_empty() and state(r.niveau).length() > 1000 and r.niveau.base == "maree_de_minuit", "relu")
	var before := state(n)
	r = Importer.import_path(out)
	check(r.ids.is_empty() and r.errors.size() == 1, "même version refusée : %s" % [r])
	var id: String = n.id
	wipe(id)
	r = Importer.import_path(out)
	check(r.ids == [id], "reçu : %s" % [r])
	var m = NIVEAU.new()
	m.open(id)
	m.cur = n.cur
	check(state(m) == before, "contenu identique")
	# version plus récente
	var d = NIVEAU.read(NIVEAU.path_of(id).path_join("song.json"))
	d.rev += 100
	d.title = "Plus récent"
	NIVEAU.write(NIVEAU.path_of(id).path_join("song.json"), d)
	NIVEAU.pack(id, out)
	d.rev -= 100
	d.title = "Ancien"
	NIVEAU.write(NIVEAU.path_of(id).path_join("song.json"), d)
	r = Importer.import_path(out)
	check(r.ids.is_empty() and r.errors.is_empty() and Importer.waiting.size() == 1, "attend une confirmation")
	check(NIVEAU.read(NIVEAU.path_of(id).path_join("song.json")).title == "Ancien", "rien remplacé avant l'accord")
	check(Importer.accept() == [id] and NIVEAU.read(NIVEAU.path_of(id).path_join("song.json")).title == "Plus récent", "remplacé après l'accord")
	check(DirAccess.get_files_at(NIVEAU.path_of(id).path_join("versions")).size() == 1, "l'ancien est gardé")
	# fichiers douteux
	var good := FileAccess.get_file_as_bytes(out)
	var bad := 0
	for cut in [0, 10, 200, good.size() / 2, good.size() - 5]:
		bad += int(_try(good.slice(0, cut)))
	for k in 60:
		var b := good.duplicate()
		for q in 6:
			b[randi() % b.size()] = randi() % 256
		var x := _try(b)
		if x:     # un octet sans effet peut laisser le niveau intact ; il doit alors rester valable
			check(not NIVEAU.unpack(out).is_empty(), "abîmé mais accepté")
	check(bad == 0, "tronqués refusés")
	FileAccess.open(out, FileAccess.WRITE).store_buffer(good)
	var base: Dictionary = JSON.parse_string(_json(out))
	for q in [["id", "../../evil"], ["id", "ABCDEF123456"], ["id", 5], ["base", "../x"], ["base", ""], ["format", 2], ["charts", []], ["charts", {}], ["order", ["x"]], ["order", "x"], ["gates", ["a"]], ["gates", [1e400]], ["timing", [[0, 0]]], ["timing", [[0, -1]]], ["timing", [[0]]], ["sections", [3]], ["sections", [{"t": "a", "intensity": 1}]]]:
		var c := base.duplicate(true)
		c[q[0]] = q[1]
		check(not _try(_zip({"niveau.json": JSON.stringify(c).to_utf8_buffer()})), "refus attendu : %s = %s" % q)
	for nt in [[1.0, 4, 0.0], [1.0, 1.5, 0.0], [-1.0, 1, 0.0], ["a", 1, 0], [1.0, 1], null, [1.0, 1, -3.0], [6000.0, 1, 0.0]]:
		var c := base.duplicate(true)
		c.charts[c.order[0]].soleil.append(nt)
		check(not _try(_zip({"niveau.json": JSON.stringify(c).to_utf8_buffer()})), "note refusée : %s" % [nt])
	var js := JSON.stringify(base).to_utf8_buffer()
	check(_try(_zip({"niveau.json": js})), "témoin accepté")
	check(not _try(_zip({"niveau.json": js, "../evil.gd": js})), "chemin étranger refusé")
	check(not _try(_zip({"niveau.json": js, "audio.mp3": js})), "musique en trop refusée")
	check(not _try(_zip({"niveau.json": js, "a": js, "b": js})), "fichiers en trop refusés")
	var c2 := base.duplicate(true)
	c2.erase("base")
	check(not _try(_zip({"niveau.json": JSON.stringify(c2).to_utf8_buffer(), "audio.mp3": js})), "fausse musique refusée")
	var zero := PackedByteArray()
	zero.resize(31000000)
	var bomb := _zip({"niveau.json": zero})
	var t0 := Time.get_ticks_msec()
	check(bomb.size() < 100000 and not _try(bomb), "archive piégée refusée")
	print("archive piégée : %d Ko, refusée en %d ms" % [bomb.size() / 1024, Time.get_ticks_msec() - t0])
	check(not FileAccess.file_exists("user://evil.gd") and not FileAccess.file_exists("user://morceaux/evil.gd"), "rien d'écrit ailleurs")
	# avec une vraie musique
	if args.size() > 2 and FileAccess.file_exists(args[2]):
		for md in ["vide", "auto"]:
			Importer.mode = md
			r = Importer.import_path(args[2])
			Importer.mode = ""
			check(r.ids.size() == 1, "niveau depuis une musique : %s" % [r])
			var a = NIVEAU.new()
			a.open(r.ids[0])
			check(a.audio.begins_with("audio.") and a.notes(0).is_empty() == (md == "vide"), "contenu " + md)
			a.add(0, 0, 0.4)
			a.save()
			check(NIVEAU.pack(a.id, out), "partage avec musique")
			wipe(a.id)
			var y := Importer.import_path(out)
			check(y.ids == [a.id] and FileAccess.get_md5(NIVEAU.path_of(a.id).path_join(a.audio)) == FileAccess.get_md5(args[2]), "musique intacte à l'arrivée")
			print("%s : %.2f BPM, %d notes, %d Ko" % [md, 60.0 / a.e.timing[0][1], a.notes(0).size(), FileAccess.get_file_as_bytes(out).size() / 1024])
			wipe(a.id)
	wipe(id)
	DirAccess.remove_absolute(out)
	Game.load_library()

func _json(p: String) -> String:
	var z := ZIPReader.new()
	z.open(p)
	return z.read_file("niveau.json").get_string_from_utf8()

func _zip(f: Dictionary) -> PackedByteArray:
	var p := "user://z.tmp"
	var z := ZIPPacker.new()
	z.open(p)
	for k in f:
		z.start_file(k)
		z.write_file(f[k])
		z.close_file()
	z.close()
	var b := FileAccess.get_file_as_bytes(p)
	DirAccess.remove_absolute(p)
	return b

func _try(b: PackedByteArray) -> bool:
	var p := ProjectSettings.globalize_path("user://essai.eclipse")
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_buffer(b)
	f.close()
	return not NIVEAU.unpack(p).is_empty()

# ---------------------------------------------------------------- écran
func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

func ready_screen() -> void:
	await get_tree().process_frame
	while main.busy:
		await get_tree().process_frame

func key(m, k: int, mods := "", down := true, u := 0) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	e.unicode = u
	e.ctrl_pressed = mods.contains("c")
	e.shift_pressed = mods.contains("s")
	e.alt_pressed = mods.contains("a")
	m._input(e)

func mouse(m, p: Vector2, b := 0, down := true, mods := "") -> void:
	var e: InputEventMouse
	if b == 0:
		e = InputEventMouseMotion.new()
	else:
		e = InputEventMouseButton.new()
		e.button_index = b
		e.pressed = down
	e.position = p
	e.ctrl_pressed = mods.contains("c")
	e.shift_pressed = mods.contains("s")
	m._input(e)

func drag(m, a: Vector2, b: Vector2, mods := "", bt := 1) -> void:
	mouse(m, a)
	mouse(m, a, bt, true, mods)
	for i in 5:
		mouse(m, a.lerp(b, (i + 1) / 5.0), 0, true, mods)
	mouse(m, b, bt, false, mods)

func at(m, sd: int, l: int, t: float) -> Vector2:
	return Vector2(m.X0[sd] + (l + 0.5) * m.LANE, m.y_of(t) - 12.0)

## Ouvre l'éditeur sur une carte vide, par le menu et au clavier.
func opened(song := 0) -> Node2D:
	Game.opt.aide = 1
	main.show_menu()
	await ready_screen()
	await wait(0.3)
	main.screen.choose(song)
	key(main.screen, KEY_E)
	check(main.screen.panel == 6, "panneau de création")
	key(main.screen, KEY_DOWN)
	key(main.screen, KEY_ENTER)
	await wait(0.1)
	await ready_screen()
	await wait(0.2)
	check(main.screen.has_method("spot"), "éditeur ouvert")
	return main.screen

func ecran() -> void:
	var m = await opened()
	var n = m.n
	var spb: float = 60.0 / 112.0
	check(n.notes(0).is_empty() and n.base == "heure_doree", "carte vide")
	m.now = 4.0 * spb
	# pose, tenue, refus, effacement
	var c := at(m, 0, 1, 5.0 * spb)
	drag(m, c, c)
	check(n.notes(0) == [[snappedf(5.0 * spb, 0.0001), 1, 0.0]], "pose %s" % [n.notes(0)])
	drag(m, at(m, 0, 2, 4.0 * spb), at(m, 0, 2, 5.0 * spb) + Vector2(0, 12))
	check(n.notes(0).size() == 2 and absf(n.notes(0)[0][2] - spb) < 0.001, "tenue %s" % [n.notes(0)])
	var top := Vector2(m.X0[0] + 2.5 * m.LANE, m.y_of(5.0 * spb))
	drag(m, top, top - Vector2(0, spb * 0.5 * m.zoom))
	check(absf(n.notes(0)[0][2] - 1.5 * spb) < 0.001, "tenue rallongée %s" % [n.notes(0)])
	# déplacement vers la Lune
	drag(m, c, at(m, 1, 3, 5.5 * spb))
	check(n.notes(1) == [[n.snap(5.5 * spb, 4), 3, 0.0]] and n.notes(0).size() == 1, "déplacée côté Lune %s" % [n.notes(1)])
	key(m, KEY_Z, "c")
	check(n.notes(1).is_empty() and n.notes(0).size() == 2, "Ctrl Z")
	key(m, KEY_Y, "c")
	check(n.notes(1).size() == 1, "Ctrl Y")
	key(m, KEY_Z, "c")
	# sélection, copie, miroir, flèches
	drag(m, Vector2(415, m.y_of(6.5 * spb)), Vector2(845, m.y_of(3.8 * spb)), "s")
	check(m.sel.size() == 2, "sélection au cadre : %d" % m.sel.size())
	key(m, KEY_C, "c")
	m.now = 12.0 * spb
	key(m, KEY_V, "c")
	check(n.notes(0).size() == 4 and absf(n.notes(0)[2][0] - 12.0 * spb) < 0.001, "collage")
	key(m, KEY_M, "c")
	check(n.at(0, 1, 12.0 * spb) != null and n.at(0, 2, 13.0 * spb) != null, "miroir %s" % [n.notes(0)])
	key(m, KEY_RIGHT)
	check(n.at(0, 2, 12.0 * spb) != null, "décalage d'une voie")
	key(m, KEY_RIGHT, "s")
	check(n.notes(1).size() == 2 and m.side == 1, "passage côté Lune au clavier")
	key(m, KEY_UP, "a")
	check(n.at(1, 2, 12.25 * spb) != null, "avance d'un cran")
	key(m, KEY_DELETE)
	check(n.notes(1).is_empty(), "suppression")
	m.now = 4.0 * spb
	drag(m, at(m, 0, 1, 5.0 * spb), at(m, 0, 2, 4.0 * spb), "", 2)
	check(n.notes(0).is_empty(), "gomme au clic droit %s" % [n.notes(0)])
	# molette et grille
	m.st.div = 4
	mouse(m, c, MOUSE_BUTTON_WHEEL_UP)
	check(absf(m.now - 4.25 * spb) < 0.001, "molette")
	var z0: float = m.zoom
	mouse(m, c, MOUSE_BUTTON_WHEEL_UP, true, "c")
	check(m.zoom > z0, "zoom")
	key(m, KEY_RIGHT)
	check(m.st.div == 6, "grille")
	key(m, KEY_LEFT)
	# bifurcation : pose, déplacement, retrait
	m.now = 8.0 * spb
	key(m, KEY_B)
	check(n.e.gates.size() == 1, "bifurcation")
	drag(m, Vector2(395, m.y_of(8.0 * spb)), Vector2(395, m.y_of(9.0 * spb)))
	check(absf(n.e.gates[0] - 9.0 * spb) < 0.001, "bifurcation déplacée")
	drag(m, Vector2(395, m.y_of(9.0 * spb)), Vector2(395, m.y_of(9.0 * spb)), "", 2)
	check(n.e.gates.is_empty(), "bifurcation retirée")
	# sections : ambiance, nom, retrait
	var n0: int = n.e.sections.size()
	m.now = 10.0 * spb
	key(m, KEY_N)
	check(m.panel == "section" and n.e.sections.size() == n0 + 1, "section")
	key(m, KEY_RIGHT)
	check(n.e.sections[m.sk].intensity == 1.0, "ambiance")
	key(m, KEY_DOWN)
	key(m, KEY_RIGHT)
	check(n.e.sections[m.sk].get("monde", -1) == 0, "décor choisi")
	key(m, KEY_LEFT)
	check(not n.e.sections[m.sk].has("monde"), "décor laissé au jeu")
	key(m, KEY_DOWN)
	key(m, KEY_ENTER)
	for x in "Été":
		key(m, KEY_A, "", true, x.unicode_at(0))
	key(m, KEY_ENTER)
	check(n.e.sections[m.sk].name == "Été", "nom de section")
	key(m, KEY_ESCAPE)
	# tempo : valeur tapée, notes qui suivent, taper le rythme
	n.add(0, 0, n.snap(16.0 * spb, 1))
	key(m, KEY_T)
	key(m, KEY_ENTER)
	for i in 6:
		key(m, KEY_BACKSPACE)
	for x in "120,5":
		key(m, KEY_A, "", true, x.unicode_at(0))
	key(m, KEY_ENTER)
	check(absf(60.0 / n.e.timing[0][1] - 120.5) < 0.001 and absf(n.u_of(n.notes(0)[0][0]) - 16.0) < 0.01, "tempo tapé")
	key(m, KEY_Z, "c")
	key(m, KEY_ESCAPE)
	var p := PackedFloat64Array()
	for i in 16:
		if i != 6:
			p.append(3.21 + i * 60.0 / 128.0 + randfn(0.0, 0.012))
	var f: Array = m.tap_fit(p)
	check(absf(60.0 / f[1] - 128.0) < 0.01 and absf(f[0] - 3.21) < 0.02, "rythme tapé : %s" % [f])
	# difficultés
	key(m, KEY_D)
	key(m, KEY_DOWN)
	key(m, KEY_DOWN)
	key(m, KEY_ENTER)
	check(n.e.order.size() == 2 and n.notes(0).size() == 1, "copie de difficulté %s" % [n.e.order])
	key(m, KEY_ESCAPE)
	key(m, KEY_TAB)
	check(n.cur == "normal", "difficulté suivante")
	# couleurs, auteur
	key(m, KEY_I)
	for i in 5:
		key(m, KEY_DOWN)
	var c0: String = n.e.colors[0]
	key(m, KEY_RIGHT)
	check(n.e.colors[0] != c0, "couleur")
	key(m, KEY_ESCAPE)
	# analyse, puis génération
	var t0 := Time.get_ticks_msec()
	while m.an == null and Time.get_ticks_msec() - t0 < 20000:
		await get_tree().process_frame
	check(m.an != null and m.an.frames > 1000, "analyse")
	for sd in 2:
		key(m, KEY_L)
		m.row = 3 - sd
		key(m, KEY_ENTER)
		t0 = Time.get_ticks_msec()
		while m.job and Time.get_ticks_msec() - t0 < 20000:
			await get_tree().process_frame
		check(n.notes(sd).size() > 60, "génération : %d" % n.notes(sd).size())
	m._check()
	check(not m.issues.any(func(q): return q.bad), "carte générée valable : %s" % [m.issues.slice(0, 3)])
	# erreur vue et partage refusé
	n._put(0, n.notes(0) + [[n.notes(0)[4][0], n.notes(0)[4][1], 0.0]])
	n.change += 1
	key(m, KEY_K)
	check(m.issues.any(func(q): return q.bad), "erreur vue")
	key(m, KEY_ENTER)
	check(m.status == Game.t("Corrige d’abord les erreurs en rouge"), "partage bloqué")
	key(m, KEY_DOWN)
	key(m, KEY_ENTER)
	check(m.panel == "" and m.sel.size() == 1, "saut à l'erreur")
	key(m, KEY_DELETE)
	# quitter
	m.sel = {}
	key(m, KEY_ESCAPE)
	check(m.panel == "quitter", "demande avant de quitter")
	key(m, KEY_ENTER)
	await wait(0.1)
	await ready_screen()
	check(main.screen.has_method("section_name") and Game.songs[main.screen.sel].id == n.id, "retour au menu sur le niveau")
	key(main.screen, KEY_E)
	await wait(0.1)
	await ready_screen()
	check(main.screen.has_method("spot") and main.screen.n.id == n.id and not main.screen.n.dirty(), "réouvert directement")
	key(main.screen, KEY_ESCAPE)
	await wait(0.1)
	await ready_screen()
	# niveau reçu plus récent : la question est posée dans le menu
	var out := ProjectSettings.globalize_path("user://recu.eclipse")
	var d = NIVEAU.read(NIVEAU.path_of(n.id).path_join("song.json"))
	d.rev += 50
	d.title = "Reçu"
	NIVEAU.write(NIVEAU.path_of(n.id).path_join("song.json"), d)
	NIVEAU.pack(n.id, out)
	d.rev -= 50
	d.title = "Le mien"
	NIVEAU.write(NIVEAU.path_of(n.id).path_join("song.json"), d)
	for go in 2:
		main.screen.import_files(PackedStringArray([out]))
		while Importer.busy:
			await get_tree().process_frame
		await wait(0.1)
		check(main.screen.panel == 7, "question posée")
		key(main.screen, KEY_ESCAPE if go == 0 else KEY_ENTER)
		var now = NIVEAU.read(NIVEAU.path_of(n.id).path_join("song.json"))
		check(now.title == ["Le mien", "Reçu"][go], "réponse %d respectée" % go)
	check(main.screen.panel == 0 and Game.songs[main.screen.sel].title == "Reçu", "niveau reçu sélectionné")
	DirAccess.remove_absolute(out)
	main.preview_id = -1
	main.screen.set_process(false)
	wipe(n.id)

## Horloge, enregistrement en direct et essai, sur la vraie sortie audio.
## Mêmes outils sur la bibliothèque du profil : triolets trouvés, bifurcations, Lune, recalage. Un morceau sur `args[2]`, à partir de `args[3]`.
func reelles() -> void:
	var A = load("res://scripts/analyse.gd")
	for i in range(int(args[3]), Game.songs.size(), int(args[2])):
		var s: Dictionary = Game.songs[i]
		if s.kind != "carte" or s.duration > 330.0:
			continue
		Game.ensure(i)
		var t0 := Time.get_ticks_msec()
		var st: AudioStream = Game.stream_of(s)
		var a = A.new()
		a.run(st)
		var n = NIVEAU.new()
		n.id = s.id
		n.length = st.get_length()
		n.e = NIVEAU.propre(s)
		n.e.n = 0
		n.cur = n.e.order[0]
		n.grid()
		a.bpm = 60.0 / n.e.timing[0][1]
		a.phase = n.beats[0]
		a.confidence = 1.0 if n.e.timing.size() == 1 else 0.0
		var tr: Array = a.triplets(a.novelty(), a._around(a.novelty())) if a.confidence > 0.0 else []
		var t3 := 0
		var t4 := 0
		for q in n.e.charts[n.e.order[-1]].soleil:
			var u: float = fposmod(n.u_of(q[0]), 1.0)
			u = minf(u, 1.0 - u)
			t3 += 1 if absf(u - 1.0 / 3.0) < 0.02 else 0
			t4 += 1 if absf(u - 0.25) < 0.02 or absf(u - 0.5) < 0.02 else 0
		var g: Array = n.crossroads()
		var on: Array = a.onsets()
		var moons := {}
		for k in n.e.order:
			moons[k] = a.moon_of(n.e.charts[k].soleil, on, n.e.sections, g)
		n.moonrise(g, moons)
		var k: String = n.e.order[-1]
		var bad: Array = n.problems().filter(func(q): return q.bad and q.side == 1)
		var was: Array = NIVEAU.made(NIVEAU.propre(s), n.length).problems().filter(func(q): return q.bad)
		var b = A.new()
		var w := AudioStreamWAV.new()
		var pb := st.instantiate_playback()
		pb.start(0.043)
		var d := PackedByteArray()
		while d.size() < 60 * int(AudioServer.get_mix_rate()) * 2:
			var bf: PackedVector2Array = pb.mix_audio(1.0, 16384)
			if bf.is_empty():
				break
			var q := PackedByteArray()
			q.resize(bf.size() * 2)
			for x in bf.size():
				q.encode_s16(x * 2, int(clampf((bf[x].x + bf[x].y) * 0.5, -1.0, 1.0) * 32000.0))
			d.append_array(q)
		w.format = AudioStreamWAV.FORMAT_16_BITS
		w.mix_rate = int(AudioServer.get_mix_rate())
		w.data = d
		b.run(w)
		var gap: Array = a.gap_with(b)
		print("%s : %d BPM, triolets %d/%d (carte : %d tiers, %d quarts), %d bifurcations, %s ★ %.1f → Lune %.1f (%d → %d notes), recalage %.1f ms %.2f, %d ms" % [s.title.left(24), n.main_bpm(), tr.count(true), tr.size(), t3, t4, g.size(), k.left(14), Game.difficulty(n.e.charts[k].soleil).star, Game.difficulty(n.e.charts[k].lune).star, n.e.charts[k].soleil.size(), n.e.charts[k].lune.size(), gap[0] * 1000.0, gap[1], Time.get_ticks_msec() - t0])
		check(bad.size() <= was.size(), "Lune valable : %s" % [bad.slice(0, 3)])
		check(g.size() > 0 and absf(gap[0] + 0.043) < 0.004, "bifurcations et recalage")

## Outils de création : tempo à l'écoute, Lune d'une carte importée, musique remplacée, triolets, auteur gardé.
func creation() -> void:
	# triolets : 32 temps en quarts, 32 en tiers, puis de nouveau des quarts
	var A = load("res://scripts/analyse.gd")
	var pcm := PackedByteArray()
	pcm.resize(48000 * 2 * 50)
	var put := func(t: float, amp: float):
		var i0 := int(t * 48000.0)
		for i in 1800:
			pcm.encode_s16((i0 + i) * 2, int(clampf((randf() * 2.0 - 1.0) * amp * exp(-i / 350.0), -1.0, 1.0) * 30000.0))
	for b in 96:
		for k in (3 if b >= 32 and b < 64 else 4):
			put.call(0.3 + (b + k / (3.0 if b >= 32 and b < 64 else 4.0)) * 0.5, 0.9 if k == 0 else 0.6)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 48000
	w.data = pcm
	var a = A.new()
	a.run(w)
	a.bpm = 120.0
	a.phase = 0.3
	a.confidence = 1.0
	var on: Array = a.onsets()
	var tri := on.filter(func(o): return o[0] > 16.35 and o[0] < 32.2)
	var off := tri.filter(func(o): return absf(fposmod((o[0] - 0.3) * 6.0 + 0.5, 1.0) - 0.5) > 0.05).size()
	var quart := on.filter(func(o): return (o[0] < 16.2 or o[0] > 32.4) and absf(fposmod((o[0] - 0.3) * 8.0 + 0.5, 1.0) - 0.5) > 0.05).size()
	check(tri.size() > 80 and off == 0 and quart == 0, "triolets : %d attaques, %d hors tiers, %d hors quarts" % [tri.size(), off, quart])
	for q in [[120.0, 0.12], [174.0, 0.0828], [230.0, 0.1252]]:
		a.bpm = q[0]
		check(absf(a.dense(3, 0)[0] - q[1]) < 0.001, "Expert à %d : %.4f" % [q[0], a.dense(3, 0)[0]])
	# musique importée : quatre difficultés, de plus en plus denses
	Importer.mode = "auto"
	var r: Dictionary = Importer.import_path(args[2])
	Importer.mode = ""
	check(r.ids.size() == 1, "import %s" % [r])
	Game.load_library()
	var i := Game.index_of(r.ids[0])
	var c: Array = Game.songs[i].order.map(func(k): return Game.songs[i].charts[k].soleil.size())
	check(c.size() == 4 and c[0] < c[1] and c[1] < c[2] and c[2] <= c[3], "densités %s %s" % [Game.songs[i].order, c])
	# auteur gardé d'une copie à l'autre
	Game.songs[i].recu = "Zed"
	Game.opt.auteur = "Moi"
	var id2: String = NIVEAU.copie(i, false)
	Game.load_library()
	check(Game.songs[Game.index_of(id2)].dapres == "Zed" and Game.songs[Game.index_of(id2)].mapper == "Moi", "auteur cité")
	var id3: String = NIVEAU.copie(Game.index_of(id2), false)
	Game.load_library()
	check(Game.songs[Game.index_of(id3)].dapres == "Zed", "auteur cité après deux copies")
	check(NIVEAU.pack(id3, "user://c.eclipse") and NIVEAU.unpack("user://c.eclipse").niveau.e.dapres == "Zed", "auteur dans le fichier partagé")
	# version ÉCLIPSE : la carte n'a qu'un côté
	var n = NIVEAU.new()
	n.open(id3)
	for k in n.e.charts:
		n.e.charts[k] = {"soleil": n.e.charts[k].soleil, "lune": []}
	n.e.gates = []
	n.save()
	Game.load_library()
	main.edit_level(id3, {"eclipse": true})
	await wait(0.1)
	await ready_screen()
	var m = main.screen
	var t0 := Time.get_ticks_msec()
	while (m.n.e.gates.is_empty() or m.job) and Time.get_ticks_msec() - t0 < 30000:
		await get_tree().process_frame
	n = m.n
	for k in n.e.order:
		var s: int = n.e.charts[k].soleil.size()
		var l: int = n.e.charts[k].lune.size()
		var close := 9.0
		for x in range(1, l):
			var g: float = n.e.charts[k].lune[x][0] - n.e.charts[k].lune[x - 1][0]
			close = minf(close, g if g > 0.004 else 9.0)
		check(l >= s and l <= s * 1.23 and close > 0.069, "Lune %s : %d pour %d, écart %.3f" % [k, l, s, close])
	m._check()
	check(n.e.gates.size() > 0 and not m.issues.any(func(q): return q.bad), "bifurcations %s, erreurs %s" % [n.e.gates, m.issues.filter(func(q): return q.bad).slice(0, 3)])
	check(n.e.gates.all(func(g): return not n.e.charts.values().any(func(x): return x.soleil.any(func(q): return q[2] > 0.0 and q[0] <= g and q[0] + q[2] > g + 0.02))), "aucune tenue coupée")
	key(m, KEY_Z, "c")
	check(n.e.gates.is_empty() and n.notes(1).is_empty(), "un seul Ctrl Z")
	key(m, KEY_Y, "c")
	# tempo à l'écoute
	var spb: float = n.e.timing[0][1]
	var first: float = n.notes(0)[0][0]
	key(m, KEY_T)
	key(m, KEY_DOWN)
	key(m, KEY_RIGHT)
	check(absf(n.e.timing[0][1] - spb / 2.0) < 0.0001 and n.notes(0)[0][0] == first, "tempo doublé, notes en place")
	key(m, KEY_LEFT)
	key(m, KEY_DOWN)
	var s0: float = n.e.timing[0][0]
	key(m, KEY_RIGHT)
	check(n.e.timing[0][0] > s0 and n.e.timing[0][0] - s0 < 0.0016, "départ au millième : %.4f" % (n.e.timing[0][0] - s0))
	s0 = n.e.timing[0][0]
	key(m, KEY_LEFT, "s")
	check(absf(n.e.timing[0][0] - s0 + 0.01) < 0.0002, "départ, Maj : %.4f" % (n.e.timing[0][0] - s0))
	m.now = 8.0
	key(m, KEY_SPACE)
	check(m.playing and m.panel == "tempo" and m.loop.size() == 2 and m.loop[0] <= 8.0 and absf(m.loop[1] - m.loop[0] - 8.0 * spb) < 0.01, "boucle %s" % [m.loop])
	m.now = m.loop[1] + 0.01
	await wait(0.1)
	check(m.playing and m.now < m.loop[0] + 0.5, "la boucle repart : %.2f" % m.now)
	key(m, KEY_M)
	check(not m.tic and not m.st.metro, "clic coupé ici seulement")
	key(m, KEY_ESCAPE)
	check(not m.playing and m.panel == "", "fermer arrête l'écoute")
	while n.dirty() and n.step_back():
		pass
	# musique remplacée : la même, avec 250 ms de silence devant
	var str2: AudioStream = m.st.stream
	var pb := str2.instantiate_playback()
	pb.start(0.0)
	var rate := int(AudioServer.get_mix_rate())
	var d2 := PackedByteArray()
	d2.resize(rate / 4 * 2)
	while d2.size() < str2.get_length() * rate * 2.0 - 8.0:
		var bf: PackedVector2Array = pb.mix_audio(1.0, 16384)
		if bf.is_empty():
			break
		var q := PackedByteArray()
		q.resize(bf.size() * 2)
		for x in bf.size():
			q.encode_s16(x * 2, int(clampf((bf[x].x + bf[x].y) * 0.5, -1.0, 1.0) * 32000.0))
		d2.append_array(q)
	pb.stop()
	var wv := AudioStreamWAV.new()
	wv.format = AudioStreamWAV.FORMAT_16_BITS
	wv.mix_rate = rate
	wv.data = d2
	wv.save_to_wav("user://autre.wav")
	first = n.notes(0)[0][0]
	var u0: float = n.u_of(first)
	m.change_music(ProjectSettings.globalize_path("user://autre.wav"))
	t0 = Time.get_ticks_msec()
	while m.job and Time.get_ticks_msec() - t0 < 60000:
		await get_tree().process_frame
	await get_tree().process_frame
	var moved: float = n.notes(0)[0][0] - first
	check(absf(moved - 0.25) < 0.004, "musique recalée de %.4f, %s" % [moved, m.status])
	check(absf(n.u_of(n.notes(0)[0][0]) - u0) < 0.02 or absf(fposmod(n.u_of(n.notes(0)[0][0]) - u0, 1.0)) < 0.02, "grille recalée aussi")
	check(n.audio.ends_with(".wav") and not n.dirty(), "enregistré avec la nouvelle musique")
	check(NIVEAU.pack(id3, "user://c.eclipse") and not NIVEAU.unpack("user://c.eclipse").is_empty(), "le fichier partagé reste lisible")
	var n4 = NIVEAU.new()
	check(n4.open(id3) and absf(n4.length - n.length) < 0.01, "rouvert avec la nouvelle musique")
	m.change_music("res://project.godot")
	while m.job:
		await get_tree().process_frame
	await get_tree().process_frame
	check(m.status == Game.t("Ce fichier audio est illisible"), "faux fichier refusé : " + m.status)
	if args.size() > 3:
		m._open("tempo")
		m.now = 9.0
		await wait(0.6)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(args[3].path_join("tempo.png"))
		m._open("fiche")
		await wait(0.6)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(args[3].path_join("fiche.png"))
		m._eclipse()
		while m.job:
			await get_tree().process_frame
		await get_tree().process_frame
		m.now = n.e.gates[0] - 1.0
		await wait(0.6)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(args[3].path_join("lune.png"))

func parcours() -> void:
	var m = await opened(1)
	var n = m.n
	var spb: float = 60.0 / 128.0
	for sp in 3:
		m.now = 20.0
		key(m, KEY_SPACE)
		await wait(0.8)
		var worst := 0.0
		var v: float = m.SPEEDS[m.st.speed]
		var a: float = m.now
		var t0 := Time.get_ticks_usec()
		for i in 60:
			await get_tree().process_frame
			worst = maxf(worst, absf(main.song_pos() + (AudioServer.get_time_since_last_mix() - m._lat()) * v - m.now))
		var got: float = (m.now - a) / ((Time.get_ticks_usec() - t0) / 1000000.0)
		check(m.playing and worst < 0.045 and absf(got / v - 1.0) < 0.05, "écoute à %d %% : écart %.1f ms, vitesse %.3f" % [v * 100, worst * 1000, got])
		print("écoute à %d %% : écart max %.1f ms, vitesse mesurée %.3f" % [v * 100, worst * 1000, got])
		key(m, KEY_SPACE)
		key(m, KEY_V)
	# enregistrement : notes attendues, jouées avec un peu d'imprécision
	for sp in [0, 2]:
		m.st.speed = sp
		m._speed(0)
		m.st.div = 4
		m.now = 8.0 * spb
		m.side = 0
		key(m, KEY_R)
		var want := [[8, 0, 0], [9, 1, 0], [9.5, 2, 0], [10, 3, 1.5], [10.5, 0, 0], [12, 1, 0], [12.25, 2, 0], [14, 0, 1]]
		var ev := []
		for q in want:
			var j := randf_range(-0.02, 0.02)
			ev.append([q[0] * spb + j, q[1], true])
			ev.append([(q[0] + q[2]) * spb + j if q[2] > 0 else q[0] * spb + j + 0.06, q[1], false])
		ev.append([13.0 * spb, 4, true])
		ev.append([13.0 * spb + 0.05, 4, false])
		ev.sort_custom(func(a, b): return a[0] < b[0])
		for q in ev:
			while m.now < q[0]:
				await get_tree().process_frame
			key(m, Game.opt.binds[q[1]], "", q[2])
		await wait(0.1)
		key(m, KEY_ESCAPE)
		var ok := 0
		for q in want:
			var f = n.at(1 if q[0] >= 13 else 0, q[1], q[0] * spb)
			if f != null and absf(f[0] - q[0] * spb) < 0.001 and absf(f[2] - q[2] * spb) < 0.001:
				ok += 1
		check(ok == want.size() and n.notes(0).size() + n.notes(1).size() == want.size() and n.e.gates.size() == 1, "enregistrement à %d %% : %d sur %d, %s %s" % [m.SPEEDS[sp] * 100, ok, want.size(), n.notes(0), n.notes(1)])
		key(m, KEY_Z, "c")
		check(n.notes(0).is_empty() and n.notes(1).is_empty() and n.e.gates.is_empty(), "un seul Ctrl Z")
	m.st.speed = 0
	m._speed(0)
	# essai depuis la position, puis retour exact
	for b in range(8, 40):
		n.add(0, b % 4, n.snap(b * spb, 1))
	Game.opt.rate = 150
	Game.opt.mods = ["HR"]
	m.now = n.snap(20.0 * spb, 1)
	key(m, KEY_F5)
	await wait(0.1)
	await ready_screen()
	var p = main.screen
	check(p.has_method("proj") and not p.essai.is_empty() and p.rate == 1.0 and p.nofail, "essai lancé")
	Game.save()
	var sv = JSON.parse_string(FileAccess.get_file_as_string(Game.SAVE))
	check(int(sv.opt.rate) == 150 and sv.opt.mods == ["HR"], "réglages du joueur protégés pendant l'essai")
	var down := {}
	while p.t < 27.0 * spb:
		await get_tree().process_frame
		for s in p.segs.size():
			for q in p.segs[s][0]:
				if q.t <= p.t and q.state == 0 and not down.has(q.lane):
					key(p, Game.opt.binds[q.lane])
					down[q.lane] = p.t + 0.06
		for l in down.keys():
			if p.t > down[l]:
				key(p, Game.opt.binds[l], "", false)
				down.erase(l)
	print("essai : %s, écart moyen %.1f ms" % [p.counts, p.result().mean])
	check(p.counts[0] >= 6 and p.counts[3] == 0, "notes jouées à l'essai %s" % [p.counts])
	key(p, KEY_ESCAPE)
	await wait(0.1)
	await ready_screen()
	m = main.screen
	check(m.has_method("spot") and absf(m.now - n.snap(20.0 * spb, 1)) < 0.001 and m.n == n and n.undo.size() > 20, "retour à la même place, annulation gardée")
	check(Game.opt.rate == 150 and Game.opt.mods == ["HR"] and Game.held.is_empty(), "réglages rendus")
	check(m.status.begins_with(Game.t("Essai : %s de précision, %d ratés").left(6)), "bilan de l'essai : " + m.status)
	check(Game.scores.keys().filter(func(k): return k.begins_with(n.id)).is_empty(), "aucun score enregistré")
	Game.opt.rate = 100
	Game.opt.mods = []
	# fluidité avec plusieurs milliers de notes à l'écran et autour
	var big := []
	for i in 6000:
		big.append([snappedf(i * 0.015, 0.0001), i % 4, 0.0])
	n.fill(0, big)
	n.fill(1, big)
	m.zoom = 200.0
	m.now = 30.0
	key(m, KEY_SPACE)
	await wait(0.6)
	var c0 := Engine.get_frames_drawn()
	var t1 := Time.get_ticks_msec()
	await wait(2.5)
	print("images/s, 12000 notes : %.1f" % ((Engine.get_frames_drawn() - c0) * 1000.0 / (Time.get_ticks_msec() - t1)))
	key(m, KEY_SPACE)
	wipe(n.id)

## Captures de tous les écrans de l'éditeur : `captures <dossier> <0 français, 1 anglais>`.
func captures() -> void:
	Game.opt.lang = int(args[3])
	var pics := load("res://scripts/essais.gd").new() as Node
	pics.main = main
	var shot := func(nm: String) -> void:
		await RenderingServer.frame_post_draw
		pics.pics.append([nm, get_viewport().get_texture().get_image()])
	main.show_menu()
	await ready_screen()
	await wait(1.0)
	await shot.call("e_menu")
	main.screen._open(2)
	await wait(0.5)
	await shot.call("e_import")
	main.screen._open(6)
	await wait(0.6)
	await shot.call("e_creer")
	Game.opt.aide = 0
	main.screen._copy(false)
	await wait(0.1)
	await ready_screen()
	await wait(0.8)
	var m = main.screen
	var n = m.n
	await shot.call("e_aide")
	key(m, KEY_ESCAPE)
	while m.an == null:
		await get_tree().process_frame
	m.now = n.e.gates[0] - 0.55
	var a: Array = n.notes(0)
	for q in a.slice(n.from(a, m.now + 0.2), n.from(a, m.now + 0.2) + 5):
		m.sel[n.key(0, q)] = true
	await wait(0.8)
	await shot.call("e_editeur")
	n._put(0, n.notes(0) + [[n.notes(0)[4][0], n.notes(0)[4][1], 0.0]])
	n.change += 1
	m._check()
	m.sel = {}
	m.zoom = 260.0
	m.now = 1.0
	await wait(0.6)
	await shot.call("e_debut")
	for p in ["fiche", "tempo", "diffs", "section", "outils", "verif", "quitter"]:
		m._open(p)
		await wait(0.5)
		await shot.call("e_" + p)
	m._open("")
	m.now = 6.0
	key(m, KEY_R)
	await wait(2.6)
	key(m, KEY_F)
	await wait(0.4)
	await shot.call("e_direct")
	key(m, KEY_ESCAPE)
	key(m, KEY_F5)
	await wait(0.1)
	await ready_screen()
	await wait(2.0)
	await shot.call("e_essai")
	key(main.screen, KEY_ESCAPE)
	await wait(0.1)
	await ready_screen()
	await wait(0.5)
	args[1] = args[2]
	for q in pics.pics:
		var im: Image = q[1]
		im.resize(1200, 675, Image.INTERPOLATE_BILINEAR)
		im.convert(Image.FORMAT_RGBF)
		var f := im.get_data().to_float32_array()
		var o := PackedByteArray()
		o.resize(f.size())
		for i in f.size():
			var v := clampf(f[i], 0.0, 1.0)
			o[i] = int(255.0 * (v * 12.92 if v < 0.0031308 else 1.055 * pow(v, 1.0 / 2.4) - 0.055))
		Image.create_from_data(1200, 675, false, Image.FORMAT_RGB8, o).save_png(args[2].path_join(q[0] + ".png"))
	pics.free()
	main.screen.set_process(false)
	wipe(n.id)

## Bout en bout, premier joueur : une musique devient un niveau partagé. `bout1 <musique> <fichier .eclipse>`
func bout1() -> void:
	Game.opt.aide = 1
	main.show_menu()
	await ready_screen()
	await wait(0.3)
	var m = main.screen
	key(m, KEY_N)
	check(m.panel == 6, "écran de création")
	m.row = m.rows_of().size() - 2
	m.import_files(PackedStringArray([args[2]]))
	while not main.screen.has_method("spot"):
		await get_tree().process_frame
	await ready_screen()
	m = main.screen
	var n = m.n
	while m.an == null:
		await get_tree().process_frame
	check(n.notes(0).size() > 50, "notes automatiques")
	m.now = 20.0
	key(m, KEY_B)
	key(m, KEY_L)
	m.row = 1
	key(m, KEY_ENTER)
	while m.job:
		await get_tree().process_frame
	n.set_field("title", "Bout en bout")
	m._check()
	if m.issues.any(func(q): return q.bad):
		print("à corriger : ", m.issues.slice(0, 4))
	for q in m.issues:
		if q.bad and q.lane >= 0:
			n.erase({[q.side, q.lane, q.t]: true})
	m._check()
	check(not m.issues.any(func(q): return q.bad), "plus d'erreur")
	key(m, KEY_S, "c")
	m._shared(args[3])
	check(FileAccess.file_exists(args[3]) and not n.dirty(), "fichier partagé")
	print("envoyé : %d + %d notes, %d bifurcation(s)" % [n.notes(0).size(), n.notes(1).size(), n.e.gates.size()])

## Second joueur, autre profil : il glisse le fichier et tout se joue parfaitement. `bout2 <fichier .eclipse>`
func bout2() -> void:
	main.show_menu()
	await ready_screen()
	await wait(0.3)
	main.screen.import_files(PackedStringArray([args[2]]))
	while Importer.busy:
		await get_tree().process_frame
	await wait(0.3)
	var i: int = main.screen.sel
	check(Game.songs.size() == Game.SONG_IDS.size() + 1 and Game.songs[i].title == "Bout en bout", "niveau reçu et choisi")
	for d in Game.songs[i].order.size():
		for sd in 2:
			var p: Node2D = load("res://scripts/play.gd").new()
			p.main = main
			p.simulated = true
			p.setup(i, d)
			p.auto = true
			p.auto_gates = sd == 1
			while not p.finished and p.t < 900.0:
				p.t += 1.0 / 240.0
				p.tick(1.0 / 240.0)
			var r: Dictionary = p.result()
			check(p.finished and r.full and r.acc > 99.99, "partie parfaite : %s %s" % [r.counts, r.holds])
			print("%s, côté %d : %d notes, %.2f %%, lune %d %%" % [Game.diff_name(i, d), sd, r.counts[0], r.acc, r.moon])
			p.free()

## Dix minutes de musique : ouverture, départ pendant l'analyse, écoute et pose.
func longue() -> void:
	Game.opt.aide = 1
	var a: AudioStreamWAV = load("res://scripts/etirer.gd").new().run([load("res://audio/totalite_base.wav")], 1.0)[0]
	var bytes := PackedByteArray()
	while bytes.size() < 600 * a.mix_rate * (4 if a.stereo else 2):
		bytes.append_array(a.data)
	a.data = bytes
	print("t0 %d" % Time.get_ticks_msec())
	var w := ProjectSettings.globalize_path("user://dix.wav")
	a.save_to_wav(w)
	bytes.clear()
	Importer.mode = "vide"
	var r := Importer.import_path(w)
	Importer.mode = ""
	check(r.ids.size() == 1, "import %s" % [r])
	print("importé %d ms" % Time.get_ticks_msec())
	Game.load_library()
	main.show_menu()
	await ready_screen()
	var bin := NIVEAU.path_of(r.ids[0]).path_join("analyse.bin")
	var kept := FileAccess.get_file_as_bytes(bin)
	DirAccess.remove_absolute(bin)
	main.edit_level(r.ids[0])
	await wait(0.05)
	await ready_screen()
	await wait(0.6)
	var m = main.screen
	var n = m.n
	check(m.job != null, "analyse en cours")
	print("ouvert %d ms" % Time.get_ticks_msec())
	var big := []
	for i in 6000:
		big.append([snappedf(0.5 + i * 0.098, 0.0001), i % 4, 0.0])
	n.fill(0, big)
	n.fill(1, big)
	var t0 := Time.get_ticks_usec()
	m._exit_tree()     # ce que fait un départ immédiat
	print("départ pendant l'analyse : %.0f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	m.job = null
	check(not FileAccess.file_exists(bin), "analyse interrompue non gardée")
	FileAccess.open(bin, FileAccess.WRITE).store_buffer(kept)
	main.show_editor({"n": n, "now": 300.0, "back": true})
	await wait(0.05)
	await ready_screen()
	m = main.screen
	t0 = Time.get_ticks_msec()
	while m.an == null:
		await get_tree().process_frame
	print("analyse retrouvée en %d ms, tempo %.2f" % [Time.get_ticks_msec() - t0, 60.0 / n.e.timing[0][1]])
	key(m, KEY_SPACE)
	await wait(0.6)
	var c0 := Engine.get_frames_drawn()
	t0 = Time.get_ticks_msec()
	await wait(2.0)
	print("écoute : %.0f images/s, %d notes" % [(Engine.get_frames_drawn() - c0) * 1000.0 / (Time.get_ticks_msec() - t0), n.notes(0).size() * 2])
	key(m, KEY_SPACE)
	var worst := 0.0
	for i in 12:
		t0 = Time.get_ticks_usec()
		n.add(i % 2, (i + 1) % 4, n.snap(310.0 + i * 0.5, 16))
		m._measure()
		worst = maxf(worst, (Time.get_ticks_usec() - t0) / 1000.0)
		await get_tree().process_frame
	t0 = Time.get_ticks_usec()
	m._check()
	var ck := (Time.get_ticks_usec() - t0) / 1000.0
	t0 = Time.get_ticks_usec()
	check(n.save(), "enregistré")
	print("pose : %.1f ms au pire, vérification : %.1f ms, enregistrement : %.0f ms" % [worst, ck, (Time.get_ticks_usec() - t0) / 1000.0])
	wipe(n.id)
	DirAccess.remove_absolute(w)

## Dérive de la ligne de lecture sur dix secondes, à chaque vitesse.
func derive() -> void:
	var m = await opened(1)
	for sp in 3:
		var v: float = m.SPEEDS[m.st.speed]
		m.now = 10.0
		key(m, KEY_SPACE)
		await wait(1.0)
		var a: float = m.now
		var t0 := Time.get_ticks_usec()
		var half := [0.0, 0.0]
		var cnt := [0, 0]
		while Time.get_ticks_usec() - t0 < 10000000:
			await get_tree().process_frame
			var h := int(Time.get_ticks_usec() - t0 > 5000000)
			# mesuré avant l'avance de cette image : on la compte
			half[h] += main.song_pos() + (AudioServer.get_time_since_last_mix() - m._lat()) * v - m.now - get_process_delta_time() * v
			cnt[h] += 1
		var got: float = (m.now - a) / ((Time.get_ticks_usec() - t0) / 1000000.0) / v
		print("%d %% : vitesse %.4f, écart moyen %.1f puis %.1f ms" % [v * 100, got, half[0] / cnt[0] * 1000.0, half[1] / cnt[1] * 1000.0])
		check(absf(got - 1.0) < 0.004 and absf(half[1] / cnt[1]) < 0.008, "dérive")
		key(m, KEY_SPACE)
		key(m, KEY_V)
	wipe(m.n.id)

## Laisse un niveau et une sauvegarde de cette version, pour l'essayer avec une ancienne.
func trace() -> void:
	Game.opt.auteur = "Moi"
	Game.opt.aide = 1
	Game.save()
	var n = fresh(0)
	check(n.save(), "laissé")
	var r := Importer.import_path(args[2])
	check(not r.ids.is_empty(), "carte importée")
