extends Node
## Essais automatiques : `-- --sim` (logique, sans affichage) et `-- --shots <dossier>` (parties réelles, captures).
var main
var fails := 0
var done := 0
var pics := []
var drift := PackedFloat32Array()
var slow := 0
var frames := 0

func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("ECHEC  ", what)

func make(i: int, d: int) -> Node2D:
	var p: Node2D = load("res://scripts/play.gd").new()
	p.main = main
	p.simulated = true
	p.setup(i, d)
	return p

## HUD placé à la main, pp en direct, musique du menu coupée. Avec `--shots <dossier> <langue> hud`, prend aussi des images.
func hud(dir := false) -> void:
	Reseau.adresse = "http://127.0.0.1:9"
	Game.opt.hud = {"0": {}, "1": {}}
	Game.opt.menu_music = 1
	main.menu_at = 8
	var tr: int = Game.opt.track
	# le compteur monte jusqu'aux pp exacts de la partie, avec ou sans erreurs, des deux côtés
	for i in 3:
		for bad in 2:
			var p = make(i, 1 + bad)
			p.auto = true
			p.star = Game.star_of(i, 1 + bad)
			var low := false
			var before := 0.0
			var n := 0
			while p.t < p.song.duration:
				p.t += 1.0 / 60.0
				p.tick(1.0 / 60.0)
				n += 1
				if n % 60 == 0:
					if bad == 1 and p.total_hits > 20 and n % 600 == 0:
						p.counts[3] += 1
						p.total_hits += 1
					p.pp_part = p._part()
					var v: float = p.live_pp()
					low = low or (bad == 0 and v < before - 0.6)
					before = v
			p.pp_part = p._part()
			var r: Dictionary = p.result()
			var want := Game.pp_of(r)
			check(absf(p.live_pp() - want) < 0.01 and want > 1.0 and not low, "pp en direct %d/%d : %.2f au lieu de %.2f" % [i, bad, p.live_pp(), want])
			p.free()
	for k in 2:
		Game.opt.track = k
		main.apply_fx()
		main.arrange_hud()
		await launched()
		await wait(4.0)
		var p = main.screen
		var h = null
		for c in p.get_children():
			if c.has_method("other_track"):
				h = c
		check(p.arrange and h != null and p.auto and not p.dead, "démo du HUD")
		if dir:
			h.over = "combo"
			await wait(0.1)
			await snap("h_defaut_%d" % k)
		for id in Game.HUD:
			check(Rect2(0, 0, 1920, 1080).encloses(h.box(id)), id + " dans l'écran")
			check(h.at(h.box(id).get_center()) == id, id + " attrapable")
			h.drag(id, Vector2(5000, -900))
			check(Rect2(0, 0, 1920, 1080).encloses(h.box(id)), id + " retenu au bord")
			h.reset()
		h.drag("score", Vector2(957 - 200, 300))
		check(Game.hud_of("score")[0] == 760.0, "aimanté au milieu")
		h.drag("score", Vector2(75, 215))
		h.drag("precis", Vector2(76, 285))
		h.drag("pp", Vector2(1400, 540))
		for z in 12:
			h.size_by("pp", 0.05)
		check(absf(Game.hud_of("pp")[2] - 1.6) < 0.001, "taille %s" % [Game.hud_of("pp")])
		h.flip("titre")
		check(Game.hud_of("titre")[3] == 0, "masqué")
		Game.save()
		var sv = JSON.parse_string(FileAccess.get_file_as_string(Game.SAVE))
		check(sv.opt.auto == false, "la démo n'est pas retenue")
		var kept: Array = Game.hud_of("pp")
		Game.opt.hud = {"0": {}, "1": {}}
		Game._read_hud(sv.opt.hud)
		check(Game.hud_of("pp") == kept and Game.hud_of("titre")[3] == 0 and Game.hud_of("combo")[3] == 1, "place relue")
		if dir:
			h.over = "pp"
			await wait(0.1)
			await snap("h_perso_%d" % k)
	Game.opt.hud = {"0": {}, "1": {}}
	Game._read_hud({"0": {"score": ["x", 1, 2, 3], "rien": [1, 2, 3, 1], "pp": [99999, -5, 90, 1]}, "1": 4})
	check(not Game.opt.hud["0"].has("score") and Game.opt.hud["0"].size() == 1 and Game.hud_of("pp", 0)[2] == 2.0 and Game.opt.hud["1"].is_empty(), "réglages abîmés ignorés")
	Game.opt.hud = {"0": {}, "1": {}}
	for c in main.screen.get_children():
		if c.has_method("other_track"):
			c.done()
			break
	await launched()
	await wait(1.6)
	var m = main.screen
	check(m.has_method("quiet") and m.panel == 1 and m.row == 11 and not Game.opt.auto, "retour aux réglages")
	if dir:
		await snap("h_reglages")
	var vol := func(): return AudioServer.get_bus_volume_db(1)
	var loud: float = vol.call()
	tap(m, KEY_ESCAPE)
	check(m.panel == 8, "puis à l'accueil")
	tap(m, KEY_S)
	await wait(0.5)
	check(Game.opt.menu_music == 0 and vol.call() < -70.0 and main.music.playing, "menu muet %.0f dB" % vol.call())
	if dir:
		await snap("h_accueil")
	m._open(5)
	await wait(0.4)
	check(vol.call() > -40.0, "calibrage audible")
	m._open(0)
	await wait(0.4)
	check(vol.call() < -70.0, "morceaux muets")
	main.start_song(0, 1)
	await launched()
	await wait(0.5)
	check(absf(vol.call() - loud) < 0.1, "partie audible")
	main.screen.finished = true
	main.show_menu()
	await launched()
	await wait(0.5)
	check(vol.call() < -70.0, "de nouveau muet")
	tap(main.screen, KEY_S)
	await wait(0.5)
	check(absf(vol.call() - loud) < 0.1, "musique remise")
	Game.opt.track = tr
	print("HUD ", "OK" if fails == 0 else "%d ECHEC(S)" % fails)
	develop()
	get_tree().quit(fails)

## Statut Discord, face à un faux Discord (outils/faux_discord.mjs) : `--ui discord <canal> <journal>`.
func discord() -> void:
	var a := OS.get_cmdline_user_args()
	Game.opt.lang = 0
	Game.opt.discord = 1
	Reseau.adresse = "http://127.0.0.1:9"
	var d = main.discord
	if a[2] == "vrai":     # le Discord de ce PC, avec le vrai identifiant
		main.show_menu()
		Reseau.discord = JSON.parse_string(FileAccess.get_file_as_string("res://serveur.json")).discord
		await wait(6.0)
		print("menu : ", d.state)
		main.start_song(0, 1)
		await launched()
		await wait(12.0)
		print("partie : ", d.state)
		check(d.state == "affiché", "statut affiché")
		main.screen.finished = true
		print("DISCORD ", "OK" if fails == 0 else "ECHEC")
		get_tree().quit(fails)
		return
	d.pipes = [int(a[2])]
	d.gap = 300
	d.retry = 1500
	main.menu_at = 8
	main.show_menu()
	Reseau.discord = "123456789012345678"
	await launched()
	await wait(3.0)
	check(d.state in ["relié", "affiché"], "relié : %s" % d.state)
	var seen := func() -> Array:
		return Array(FileAccess.get_file_as_string(a[3]).split("\n", false)).map(func(l): return JSON.parse_string(l))
	var got: Array = seen.call()
	check(got.size() == 2 and got[0].client_id == Reseau.discord and got[1].args.activity.details == "Dans les menus" and int(got[1].args.pid) == OS.get_process_id(), "menu %s" % [got])
	main.start_song(0, 1)
	await launched()
	await wait(2.5)
	got = seen.call()
	var act: Dictionary = got[-1].args.activity
	check(act.details == "Heure dorée" and act.state.begins_with("Normal · ★ 1,4") and act.timestamps.end - act.timestamps.start == 88, "partie %s" % [act])
	var n := got.size()
	await wait(3.0)
	check(seen.call().size() == n, "rien d'envoyé quand rien ne change : %d puis %d" % [n, seen.call().size()])
	main.screen._pause()
	await wait(1.5)
	act = seen.call()[-1].args.activity
	check(act.state == "En pause" and not act.has("timestamps"), "pause")
	Game.opt.discord = 0
	await wait(1.2)
	check(d.state == "" and seen.call()[-1].has("ferme"), "statut coupé, canal fermé")
	Game.opt.discord = 1
	await wait(1.5)
	check(d.state in ["relié", "affiché"], "remis")
	d.pipes = [int(a[2]) + 1]     # canal absent : rien ne doit rester derrière
	Game.opt.discord = 0
	await wait(1.0)
	Game.opt.discord = 1
	await wait(2.0)
	check(d.state == "", "sans Discord")
	main.screen.finished = true
	print("DISCORD ", "OK" if fails == 0 else "%d ECHEC(S)" % fails)
	get_tree().quit(fails)

func _ready() -> void:
	if OS.get_cmdline_user_args().has("discord"):
		discord()
		return
	if OS.get_cmdline_user_args().has("hud"):
		hud(OS.get_cmdline_user_args().has("--shots"))
		return
	if OS.get_cmdline_user_args().has("accueil"):
		accueil()
		return
	if OS.get_cmdline_user_args().has("initiation"):
		initiation()
		return
	if OS.get_cmdline_user_args().has("jeu"):
		jeu25()
		return
	if OS.get_cmdline_user_args().has("quatorze"):
		quatorze()
		return
	if OS.get_cmdline_user_args().has("--ui"):
		ui()
		return
	if OS.get_cmdline_user_args().has("--sim"):
		for f in ["menu", "play", "results"]:
			check(load("res://scripts/%s.gd" % f).can_instantiate(), "script " + f)
		sim(int(OS.get_cmdline_user_args()[1]))
		check(done == 1, "essais interrompus")
		print("ESSAIS ", "OK" if fails == 0 else "%d ECHEC(S)" % fails)
		get_tree().quit(1 if fails else 0)
	else:
		shots()

## Attend que le son soit prêt et la partie affichée.
func launched() -> void:
	await get_tree().process_frame
	while main.busy:
		await get_tree().process_frame

func tap(m, k: int, u := 0) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.unicode = u
	e.pressed = true
	m._input(e)

func foot(m, action: Callable) -> void:
	for h in m.hot:
		if h.r.position.y == 986 and h.f == action and h.f.get_bound_arguments() == action.get_bound_arguments():
			h.f.call()
			return
	check(false, "bouton absent : %s" % action)

func has_foot(m, action: Callable) -> bool:
	return m.hot.any(func(h): return h.r.position.y == 986 and h.f == action and h.f.get_bound_arguments() == action.get_bound_arguments())

## Clique au centre de la première zone qui porte ce texte de ligne, comme une vraie souris.
func click_at(m, p: Vector2) -> void:
	for h in m.hot:
		if h.r.has_point(p):
			h.f.call()
			return
	check(false, "rien à cliquer en %s" % p)

## L'accueil et les nouveaux chemins : clavier, souris, retours au bon écran.
func accueil() -> void:
	Game.opt.lang = 0
	Reseau.adresse = "http://127.0.0.1:9"
	main.menu_at = 8
	main.show_menu()
	await wait(1.0)
	var m = main.screen
	check(m.panel == 8, "le jeu s'ouvre sur l'accueil")
	# chaque destination au clavier, puis retour sur la même ligne
	for q in [[0, 0], [2, 6], [3, 2], [4, 1]]:
		m.row = 0
		for k in q[0]:
			tap(m, KEY_DOWN)
		tap(m, KEY_ENTER)
		check(m.panel == q[1], "accueil vers %d" % q[1])
		tap(m, KEY_ESCAPE)
		check(m.panel == 8 and m.row == q[0], "retour de %d à l'accueil, ligne %d" % [q[1], m.row])
	# à la souris : la ligne 4 ouvre les réglages, le bouton du bas ramène
	await wait(0.2)
	click_at(m, Vector2(300, 320 + 4 * 104))
	check(m.panel == 1, "réglages à la souris")
	await wait(0.2)
	foot(m, m._open.bind(8))
	check(m.panel == 8, "bouton retour")
	# réglettes, choix et lignes
	m._open(1)
	await wait(0.2)
	var f0: Array = [Game.opt.speed, Game.opt.fx, Game.opt.track, Game.opt.full]
	click_at(m, Vector2(1424 + 60, m.row_y(0) - 10))
	check(Game.opt.speed == f0[0] + 1 and m.row == 0, "flèche de la vitesse")
	for i in m.PICK:
		if i == 9:
			continue
		var k0: int = Game.opt[m.PICK[i][0]]
		m.row = i
		tap(m, KEY_ENTER)
		check(Game.opt[m.PICK[i][0]] == 1 - k0, "choix %d" % i)
		tap(m, KEY_LEFT)
		check(Game.opt[m.PICK[i][0]] == k0, "choix %d rendu" % i)
	for i in m.SLIDE:
		var o: Array = m.SLIDE[i]
		var k0: int = Game.opt[o[0]]
		for k in 90:
			m.change(i, 1)
		check(Game.opt[o[0]] == o[2], "réglette %d au plus" % i)
		for k in 90:
			m.change(i, -1)
		check(Game.opt[o[0]] == o[1], "réglette %d au moins" % i)
		Game.opt[o[0]] = k0
	Game.opt.speed = f0[0]
	m.row = 2
	tap(m, KEY_ENTER)
	check(m.panel == 4, "touches")
	tap(m, KEY_ESCAPE)
	check(m.panel == 1 and m.row == 2, "retour aux réglages")
	tap(m, KEY_ESCAPE)
	check(m.panel == 8, "retour à l'accueil")
	# morceaux : familles, tri, hasard, recherche
	tap(m, KEY_F)
	check(m.panel == 0 and m.typing, "F cherche depuis l'accueil")
	tap(m, KEY_ESCAPE)
	m.set_lot(1)
	check(m.view.size() == 3 and m.view.has(m.sel), "famille du jeu")
	m.set_lot(2)
	var imp: int = m.view.size()
	m.set_lot(3)
	check(3 + imp + m.view.size() == Game.songs.size(), "les familles couvrent tout")
	tap(m, KEY_G)
	check(m.lot == 0 and m.view.size() == Game.songs.size(), "toutes les familles")
	var was: int = m.sel
	tap(m, KEY_R)
	check(m.sel != was, "hasard")
	m.choose(0)
	await wait(0.2)
	click_at(m, Vector2(130, 283))
	check(Game.opt.sort == 0, "tri à la souris")
	m._open(6)
	tap(m, KEY_RIGHT)
	check(m.row >= m.rows_of().size() - 2, "de l'autre côté de l'écran de création")
	tap(m, KEY_ESCAPE)
	check(m.panel == 0, "création vers morceaux")
	tap(m, KEY_ESCAPE)
	check(m.panel == 8, "morceaux vers accueil")
	# un premier Échap prévient seulement
	tap(m, KEY_ESCAPE)
	check(m.row == 5 and m.status != "" and m.real - m.quit_t < 1.0, "Échap demande confirmation")
	m.quit_t = -9.0
	# en ligne : chaque raccourci, puis retour à l'accueil
	for st in [{"tab": "classement"}, {"tab": "classement", "ajout": true}, {"tab": "maps", "choisir": true}]:
		main.screen.online(st)
		await wait(1.0)
		var o = main.screen
		check(o.has_method("load_tab") and o.tab in ["classement", "profil", "maps"], "en ligne")
		o.leave()
		await wait(1.0)
		check(main.screen.get("panel") == 8, "retour en ligne vers accueil")
	# C joue le morceau en écoute, et la partie ramène aux morceaux
	tap(main.screen, KEY_C)
	await launched()
	await wait(0.8)
	check(main.screen.get("song") != null and main.menu_at == 0, "partie depuis l'accueil")
	main.show_menu()
	await wait(1.0)
	check(main.screen.panel == 0, "après une partie : les morceaux")
	print("ACCUEIL ", "OK" if fails == 0 else "ECHEC")
	get_tree().quit(fails)

## Règles de la 2.5 : ÉCLAT, séries rapides, vitesses, étoiles de la Lune, reprise après une pause.
func jeu25() -> void:
	var p := make(0, 1)
	var n: Dictionary = p.segs[0][0][0]
	for q in [[0.019, 1, 320], [0.021, 0, 300], [-0.044, 0, 300]]:
		p.free()
		p = make(0, 1)
		n = p.segs[0][0][0]
		p.t = n.t + q[0]
		p.press(n.lane)
		check(p.counts[0] == 1 and p.eclats == q[1] and p.shine == (q[1] == 1) and p.score == int(q[2] * p._mult()), "éclat à %.3f : %d, %d" % [q[0], p.eclats, p.score])
	p.free()
	# série de quatre sur une voie, la première oubliée : les autres restent justes ; un joueur en retard garde son ordre
	for q in [[2, 0.0, 1, [3, 0, 0]], [1, 0.0, 1, [0, 3, 0]], [2, 0.05, 0, [0, 4, 0]]]:
		p = make(0, 1)
		p.regle = q[0]
		for s in p.segs:
			for k in 2:
				s[k].clear()
		for i in 4:
			p.segs[0][0].append({"t": 5.0 + i * 0.086, "lane": 1, "dur": 0.0, "state": 0, "side": 0})
		p.gates.clear()
		for i in range(q[2], 4):
			p.t = 5.0 + i * 0.086 + q[1]
			p._advance()
			p.press(1)
			p.release(1)
		p.t = 6.0
		p._advance()
		check(p.eclats == q[3][0] and p.counts[1] == q[3][1], "série %s : %d éclats, %s" % [q, p.eclats, p.counts])
		p.free()
	check(Game.approach_of(12) == 2.5 - 12 * 0.16 and absf(Game.approach_of(20) - 0.30) < 0.001 and range(1, 20).all(func(v): return Game.approach_of(v + 1) < Game.approach_of(v)), "vitesses")
	check(Game.moon_star(0, 2) > Game.star_of(0, 2) * 1.4 and absf(Game.star_path(0, 2, 1.0) - Game.moon_star(0, 2)) < 0.001 and Game.star_path(0, 2, 0.0) == Game.star_of(0, 2) and Game.star_path(0, 2, 0.5) > Game.star_of(0, 2), "étoiles de la Lune")
	# pause en vraie partie : la musique revient en arrière, rien n'est jugé deux fois
	Game.opt.mods = []
	Game.opt.rate = 100
	main.start_song(0, 1)
	await launched()
	p = main.screen
	p.nofail = true
	p._jump(20.0)
	p.started = true
	main.seek(20.0)
	await wait(1.0)
	var at: float = p.t
	p._pause()
	var c0: Array = p.counts.duplicate()
	var moon: float = p.clair
	await wait(0.6)
	p.pause_go()
	check(p.rewound() and absf(at - p.t - 1.5) < 0.05, "retour en arrière : %.2f" % (at - p.t))
	p._pause()
	p.resume()
	check(absf(at - p.t - 1.5) < 0.05, "deux pauses de suite ne reculent pas davantage : %.2f" % (at - p.t))
	while p.paused:
		await get_tree().process_frame
	await wait(0.4)
	check(p.rewound() and p.counts == c0 and p.clair == moon and main.music.playing and absf(main.song_pos() - p.t) < 0.25, "rien n'est jugé pendant la reprise : %s %s, musique %.2f, partie %.2f" % [c0, p.counts, main.song_pos(), p.t])
	key(Game.opt.binds[0])
	key(Game.opt.binds[0], false)
	await wait(0.1)
	var last: int = p.trace[-2] if p.trace.size() > 1 else -1
	check(last < 0 or last >= roundi(at * 10000.0) - 1, "touches de la reprise datées à la pause : %d" % last)
	await wait(2.0)
	check(not p.rewound() and p.counts != c0, "le jugement reprend : pause à %.2f, partie %.2f, %s puis %s, en pause %s" % [at, p.t, c0, p.counts, p.paused])
	print("JEU ", "OK" if fails == 0 else "ECHEC")
	get_tree().quit(fails)

## Initiation : jouée juste d'un bout à l'autre, puis sans rien toucher, puis passée. `--shots` prend des images.
func initiation() -> void:
	var pics: bool = OS.get_cmdline_user_args().has("--shots")
	Game.opt.tuto = 0
	if OS.get_cmdline_user_args().has("lecture"):
		Game.opt.track = 1
	main.start_tuto()
	await launched()
	var p = main.screen
	var tu = p.tuto
	var seen := {}
	var down := {}
	var limit := Time.get_ticks_msec() + 90000
	while main.screen == p and Time.get_ticks_msec() < limit:
		for n in tu.notes:
			if n.state == 0 and p.t >= n.t and n.side == p.side:
				p.press(n.lane)
				if n.dur > 0.0:
					down[n.lane] = n.t + n.dur
				else:
					p.release(n.lane)
		for l in down.keys():
			if p.t >= down[l]:
				p.release(l)
				down.erase(l)
		if tu.etape == 2 and not tu.gate.is_empty() and tu.gate.state == 0 and absf(p.t - tu.gate.t) < 0.03:
			p.press_gate()
		if tu.etape == 3 and p.gauge >= 100.0 and tu.notes[1].state == 2 and p.crowns == tu.crowns:
			p.fire_crown()
		if not seen.has(tu.etape):
			seen[tu.etape] = p.t
		if pics and p.t - seen[tu.etape] > 3.2 and seen[tu.etape] > -90.0:
			seen[tu.etape] = -100.0
			await snap("i_%d_%d" % [tu.etape, 1 if p.flat else 0])
		check(not tu.manque, "étape %d réussie du premier coup" % tu.etape)
		if tu.manque:
			break
		await get_tree().process_frame
	check(seen.size() == 5 and Game.opt.tuto == 1 and Game.scores.is_empty() and Game.prog.parties == 0, "initiation finie sans score ni partie : %s" % [seen])
	await wait(1.2)
	check(main.screen.has_method("home_go") and main.screen.panel == 0 and Game.held.is_empty(), "retour aux morceaux")
	if not pics:
		main.start_tuto()
		await launched()
		p = main.screen
		p._jump(1.0)
		p.tuto.begin(0)
		await wait(0.2)
		p.t = p.tuto.fin + 0.4
		p.tuto.follow()
		check(p.tuto.manque and p.tuto.suite == 0 and not p.dead, "sans rien toucher, l'étape recommence")
		key(KEY_ESCAPE)
		await wait(1.5)
		check(main.screen.has_method("home_go"), "Échap passe l'initiation")
	else:
		develop()
	print("INITIATION ", "OK" if fails == 0 else "ECHEC")
	get_tree().quit(fails)

## Vérifie chaque correction demandée, dans de vraies conditions de jeu.
func quatorze() -> void:
	main.show_menu()
	await wait(1.0)
	var m = main.screen
	# souris : aller et retour dans chaque panneau
	for q in [[3, 0], [1, 0], [2, 0]]:
		foot(m, m._open.bind(q[0]))
		await wait(0.15)
		check(m.panel == q[0], "panneau %d à la souris" % q[0])
		foot(m, m._open.bind(0))
		await wait(0.15)
		check(m.panel == 0, "retour à la souris")
	m._open(4)
	await wait(0.1)
	check(has_foot(m, m._open.bind(1)), "retour depuis les touches")
	m._open(0)
	# écoute directement à la bonne vitesse
	Game.opt.rate = 150
	Game.opt.pitch = 0
	for i in [1, 2, 0]:
		m.choose(i)
		var t0 := Time.get_ticks_msec()
		var wrong := false
		while main.pending or not main.music.playing:
			await get_tree().process_frame
		wrong = main.stretch * main.pitch != 1.5
		print("écoute de %s à 1,5× après %d ms, position %.2f (aperçu %.2f)" % [Game.songs[i].id, Time.get_ticks_msec() - t0, main.song_pos(), Game.songs[i].preview])
		check(not wrong and absf(main.song_pos() - Game.songs[i].preview) < 0.3, "écoute à la bonne vitesse")
	# annulation pendant la préparation
	await wait(0.2)
	Game.opt.rate = 135
	m.go()
	await wait(0.25)
	if main.loading:
		tap(m, KEY_ESCAPE)
		await wait(0.4)
		check(not main.busy and not m.leaving and main.screen == m, "annulation")
		print("annulation pendant la préparation : ok")
	else:
		check(false, "préparation trop rapide pour tester l'annulation")
	m.go()
	await launched()
	await wait(0.6)
	var p = main.screen
	check(p != m and absf(main.stretch - 1.35) < 0.001, "partie lancée après annulation")
	# vitesse des notes en jeu
	var ap: float = p.approach
	var sp0: int = Game.opt.speed
	key(KEY_F4)
	await wait(0.1)
	check(Game.opt.speed == sp0 + 1 and p.approach < ap, "F4")
	key(KEY_F3)
	await wait(0.1)
	check(Game.opt.speed == sp0, "F3")
	# recommencer : un appui bref ne fait rien, un appui long relance
	key(KEY_BACKSPACE)
	await wait(0.15)
	key(KEY_BACKSPACE, false)
	await wait(0.5)
	check(main.screen == p, "appui bref")
	key(KEY_BACKSPACE)
	await wait(0.5)
	key(KEY_BACKSPACE, false)
	await launched()
	await wait(0.6)
	check(main.screen != p and main.screen.has_method("press_gate"), "recommencé")
	# tenue reprise pendant le décompte
	Game.opt.rate = 100
	main.start_song(0, 1)
	await launched()
	await wait(0.4)
	p = main.screen
	p.nofail = true
	var ho = null
	for n in p.segs[0][0]:
		if ho == null and n.dur > 1.2 * p.spb:
			ho = n
	p._jump(ho.t - 1.2)
	p.started = true
	main.seek(p.t)
	while p.t < ho.t:
		await get_tree().process_frame
	key(Game.opt.binds[ho.lane])
	await wait(0.12)
	check(p.holding[ho.lane] != null, "tenue prise")
	p._pause()
	key(Game.opt.binds[ho.lane], false)
	await wait(0.6)
	p.pause_go()
	await wait(0.4)
	key(Game.opt.binds[ho.lane])
	# perte de la fenêtre et Échap pendant le décompte
	main.testing = false
	p.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	main.testing = true
	check(p.paused and p.resume_in == 0.0, "la perte de la fenêtre remet en pause")
	key(Game.opt.binds[ho.lane], false)
	await wait(0.6)
	p.pause_go()
	await wait(0.3)
	key(KEY_ESCAPE)
	await wait(0.1)
	check(p.paused and p.resume_in == 0.0, "Échap pendant le décompte")
	key(KEY_ESCAPE, false)
	await wait(0.5)
	p.pause_go()
	await wait(0.4)
	key(Game.opt.binds[ho.lane])
	while p.paused:
		await get_tree().process_frame
	var b0: int = p.holds_broken
	while p.t < ho.t + ho.dur + 0.05:
		await get_tree().process_frame
	check(p.holds_broken == b0 and p.holds_ok >= 1, "tenue reprise pendant le décompte")
	print("tenue reprise pendant « Prêt ? » : perdues %d, réussies %d" % [p.holds_broken - b0, p.holds_ok])
	key(Game.opt.binds[ho.lane], false)
	# touches frappées à la fin de la partie
	p._finish()
	while main.screen == p:
		await get_tree().process_frame
	var r = main.screen
	await wait(0.3)
	tap(r, KEY_ENTER)
	await wait(0.4)
	check(main.screen == r and not main.busy, "Entrée juste après la fin ne ferme pas le bilan")
	await wait(1.0)
	foot(r, r._leave)
	await wait(0.9)
	m = main.screen
	check(m.has_method("import_files"), "bilan quitté à la souris")
	# dernier morceau
	m.choose(2)
	m.set_diff(0)
	main.start_song(2, 0)
	await launched()
	var d = JSON.parse_string(FileAccess.get_file_as_string(Game.SAVE))
	check(d.last[0] == "totalite" and d.last[1] == 0, "dernier morceau enregistré : %s" % [d.last])
	Game.last_song = 0
	Game.last_diff = 1
	Game._ready()
	check(Game.last_song == 2 and Game.last_diff == 0, "dernier morceau relu")
	print("QUATORZE ", "OK" if fails == 0 else "%d ECHEC(S)" % fails)
	get_tree().quit(fails)

## Import par le menu, en arrière-plan, puis partie et suppression.
func ui() -> void:
	main.show_menu()
	await wait(1.0)
	var m = main.screen
	if FileAccess.file_exists("user://ancien"):
		check(Game.opt.binds.slice(0, 4) == [KEY_S, KEY_D, KEY_K, KEY_L], "anciennes touches reprises")
		check(Game.mod("NF") and not Game.mod("EZ"), "ancien sans échec repris")
		var old: Dictionary = Game.best(0, 1)
		check(old.score == 999999 and not old.has("v"), "ancien record lu")
		var rs := {"score": 500, "rank": "C", "acc": 70.0, "combo": 9, "mods": "HD"}
		check(Game.submit(0, 1, rs) and Game.best(0, 1).score == 500 and Game.best(0, 1).ancien.score == 999999, "nouveau barème, ancien gardé")
		rs.score = 800
		Game.submit(0, 1, rs)
		check(Game.best(0, 1).score == 800 and Game.best(0, 1).ancien.score == 999999, "ancien record toujours gardé")
		Game.opt.mods = []
	# langue : L dans le menu, ligne des réglages, enregistrement
	Game.opt.lang = 0
	check(Game.t("Réglages") == "Réglages" and Game.dot() == "," and Game.thousands(1234) == "1 234", "français")
	tap(m, KEY_L)
	check(Game.opt.lang == 1 and Game.t("Réglages") == "Settings" and Game.dot() == "." and Game.thousands(1234) == "1,234", "anglais")
	check(JSON.parse_string(FileAccess.get_file_as_string(Game.SAVE)).opt.lang == 1, "langue enregistrée")
	m._open(1)
	m.row = 13
	tap(m, KEY_RIGHT)
	check(Game.opt.lang == 0, "langue dans les réglages")
	m._open(0)
	for k in [KEY_M, KEY_DOWN, KEY_DOWN, KEY_DOWN, KEY_DOWN, KEY_ENTER]:
		tap(m, k)
	check(Game.opt.mods == ["HR"], "panneau mods : %s" % [Game.opt.mods])
	tap(m, KEY_LEFT)
	check(m.row == 0, "de la Lune au cadran")
	m.row = 1
	tap(m, KEY_ENTER)
	check(Game.opt.mods == ["EZ"], "EZ exclut HR : %s" % [Game.opt.mods])
	tap(m, KEY_ENTER)
	tap(m, KEY_RIGHT)
	for k in 10:
		tap(m, KEY_RIGHT)
	check(Game.opt.rate == 150 and Game.mods_text() == "DT" and absf(Game.mod_mult() - 1.25) < 0.001, "DT")
	await wait(0.2)
	Game.opt.rate = 100
	tap(m, KEY_M)
	check(m.panel == 0, "retour")
	tap(m, KEY_F)
	for c in "maree":
		tap(m, KEY_A, c.unicode_at(0))
	await wait(0.2)
	print("recherche « maree » : ", m.view)
	check(m.view == [1] and m.sel == 1, "recherche sans accent")
	tap(m, KEY_ESCAPE)
	check(m.view.size() == Game.songs.size() and not m.typing, "recherche effacée")
	for k in 5:
		tap(m, KEY_T)
		await wait(0.05)
	check(Game.opt.sort == 0, "tri")
	tap(m, KEY_TAB)
	m._open(4)
	m.waiting = 0
	tap(m, KEY_K)
	check(Game.opt.binds[0] == KEY_K and Game.opt.binds.count(KEY_K) == 1, "échange de touches : %s" % [Game.opt.binds])
	Game.opt.binds = [KEY_D, KEY_F, KEY_J, KEY_K, KEY_SPACE, KEY_ENTER]
	m._open(5)
	await wait(0.4)
	for k in 20:
		await wait(0.1)
		tap(m, KEY_J)
	check(m.panel == 1, "calibrage terminé : %s" % m.status)
	Game.opt.offset = 0
	m.taps = PackedFloat32Array([0.3, 0.3, 0.3, 0.3] + range(16).map(func(x): return 0.03 + 0.001 * (x - 7.5)))
	check(m.calib_result() == 30, "médiane du calibrage : %d" % m.calib_result())
	m._open(0)
	Game.practice = 2
	main.start_song(0, 1)
	await launched()
	await wait(2.0)
	check(main.screen.practice == 2 and main.screen.t > main.screen.song.sections[1].t - 2.5, "entraînement lancé à %.2f" % main.screen.t)
	Game.practice = 0
	check(Game.opt.pitch == Game.PITCH_LINKED, "pitch lié par défaut, anciens réglages compris")
	m = main.screen
	Game.opt.pitch = 0
	Game.opt.rate = 150
	main.start_song(0, 1)
	await launched()
	await wait(1.0)
	var pl = main.screen
	var a0: float = pl.t
	var u0 := Time.get_ticks_usec()
	await wait(4.0)
	var err: float = absf(pl.t - (main.song_pos() + (AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()) * 1.5))
	var sp: float = (pl.t - a0) / ((Time.get_ticks_usec() - u0) / 1000000.0)
	print("vitesse mesurée en DT : %.3f, musique %.2f" % [sp, main.music.pitch_scale])
	print("écart horloge/musique en DT : %.1f ms" % (err * 1000))
	check(err < 0.06 and absf(main.music.pitch_scale - 1.0) < 0.001 and absf(main.stretch - 1.5) < 0.001, "horloge DT, tonalité gardée")
	# pause à mi-partie, reprise, puis tonalité réglée à la main et tonalité liée
	pl._pause()
	await wait(0.6)
	var t_p: float = pl.t
	check(pl.paused and pl.get_children().any(func(c): return c.has_method("both") and c.visible and c.shut > 0.99), "volets fermés")
	pl.pause_go()
	while pl.paused:
		await get_tree().process_frame
	await wait(2.0)
	check(pl.t > t_p + 0.3, "reprise après pause : %.2f puis %.2f" % [t_p, pl.t])
	for q in [[75, 3, 0.6307, 1.1892], [125, 7, 1.0, 1.25]]:
		Game.opt.rate = q[0]
		Game.opt.pitch = q[1]
		main.start_song(0, 1)
		await launched()
		pl = main.screen
		check(absf(main.stretch - q[2]) < 0.001 and absf(main.pitch - q[3]) < 0.001, "%d %% %s : étirement %.3f, lecture %.3f" % [q[0], Game.pitch_text(), main.stretch, main.pitch])
		await wait(5.0)
		var e2: float = absf(pl.t - (main.song_pos() + (AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()) * pl.rate))
		print("%d %%, %s : écart horloge/musique %.1f ms" % [q[0], Game.pitch_text(), e2 * 1000])
		check(e2 < 0.06, "horloge")
	Game.opt.rate = 100
	main.show_menu()
	await wait(1.0)
	m = main.screen
	m._open(3)
	Game.opt.pitch = 7
	tap(m, KEY_P)
	check(Game.opt.pitch == 0, "P garde la hauteur")
	tap(m, KEY_ENTER)
	check(Game.opt.pitch == 7, "Entrée : pitch lié")
	Game.opt.rate = 75
	await wait(0.6)
	check(main.stretch == 1.0 and absf(main.pitch - 0.75) < 0.001 and main.job == null, "écoute ralentie sans découpage")
	Game.opt.rate = 100
	await wait(0.6)
	m._open(0)
	check(absf(main.music.pitch_scale - 1.0) < 0.001, "vitesse normale au menu")
	var n0: int = Game.songs.size()
	var worst := 0.0
	m.import_files(PackedStringArray([OS.get_cmdline_user_args()[1], "C:/absent.osz"]))
	check(Importer.busy, "import lancé")
	var t0 := Time.get_ticks_msec()
	while Importer.busy and Time.get_ticks_msec() - t0 < 30000:
		await get_tree().process_frame
		worst = maxf(worst, get_process_delta_time())
	print("import en %d ms, plus longue image %.0f ms, message : %s" % [Time.get_ticks_msec() - t0, worst * 1000, m.status])
	check(Game.songs.size() == n0 + 1 and Game.songs[m.sel].kind == "auto" and main.music.playing, "morceau ajouté, sélectionné, en écoute")
	main.start_song(m.sel, 1)
	await launched()
	await wait(1.5)
	check(main.screen != m and main.screen.song.kind == "auto", "partie lancée")
	main.show_menu()
	await wait(1.2)
	m = main.screen
	m.remove()
	m.remove()
	check(Game.songs.size() == n0, "suppression")
	print("INTERFACE ", "OK" if fails == 0 else "ECHEC")
	get_tree().quit(fails)

func sim_import(only: int) -> void:
	for d in Game.songs[only].order.size():
		for sd in (2 if not Game.songs[only].gates.is_empty() else 1):
			var p := make(only, d)
			p.auto = true
			p.auto_gates = sd == 1
			while not p.finished and p.t < 900.0:
				p.t += 1.0 / 240.0
				p.tick(1.0 / 240.0)
			var r: Dictionary = p.result()
			check(p.finished and r.full and r.acc > 99.99, "import parfait : %s %s" % [r.counts, r.holds])
			print("%s / %s : %d notes, combo %d" % [Game.songs[only].title, Game.diff_name(only, d), r.counts[0], r.combo])
			p.free()
	done = 1

func sim(only: int) -> void:
	if only >= Game.SONG_IDS.size():
		sim_import(only)
		return
	var part: String = OS.get_cmdline_user_args()[2] if OS.get_cmdline_user_args().size() > 2 else ""
	for i in [only] if part in ["", "cartes"] else []:
		for d in 3:
			for side in 2:
				var lab := "%s/%s côté %d" % [Game.songs[i].id, Game.DIFFS[d], side]
				# partitions : ordre, voies, pas de note sur une tenue, zone libre après bifurcation
				var busy := [-1.0, -1.0, -1.0, -1.0]
				var prev := -1.0
				for n in Game.songs[i].charts[Game.DIFFS[d]][["soleil", "lune"][side]]:
					check(n[0] >= prev and n[1] >= 0 and n[1] <= 3, lab + " ordre/voie")
					check(n[0] > busy[n[1]], lab + " chevauchement à %.2f" % n[0])
					busy[n[1]] = n[0] + n[2]
					prev = n[0]
					for g in Game.songs[i].gates:
						check(absf(n[0] - g) > 0.15, lab + " note sur bifurcation")
				# joueur parfait
				var p := make(i, d)
				p.auto = true
				p.auto_gates = side == 1
				while not p.finished and p.t < 200.0:
					p.t += 1.0 / 240.0
					p.tick(1.0 / 240.0)
				var r: Dictionary = p.result()
				check(p.finished and r.full and r.acc > 99.99 and r.counts[3] == 0, lab + " partie parfaite : " + str(r.counts))
				check((r.moon > 0.0) == (side == 1), lab + " côté Lune")
				print("%-32s score %8d  notes %4d  combo %4d  lune %3d %%  tenues %d" % [lab, r.score, r.counts[0], r.combo, r.moon, r.holds[0]])
				p.free()
			# joueur absent
			var q := make(i, d)
			while not q.finished and not q.dead and q.t < 200.0:
				q.t += 1.0 / 120.0
				q.tick(1.0 / 120.0)
			check(q.dead == (d > 0), "absent : %s %s" % [Game.songs[i].id, Game.DIFFS[d]])
			q.free()
	# un matraquage aveugle ne doit pas permettre de finir
	for hz in [6.0, 8.0, 10.0] if part in ["", "joueurs"] else []:
		for d in [1, 2]:
			var q := make(only, d)
			var nx := 0.0
			while not q.finished and not q.dead and q.t < 200.0:
				q.t += 1.0 / 240.0
				if q.t >= nx:
					nx = q.t + 1.0 / hz
					for l in 4:
						q.press(l)
						q.release(l)
				q.tick(1.0 / 240.0)
			print("matraquage %d Hz %s : mort à %d %%, %.1f %%" % [hz, Game.DIFFS[d], q.result().progress * 100, q.result().acc])
			check(q.dead, "matraquage %d Hz %s" % [hz, Game.DIFFS[d]])
			q.free()
	# un joueur correct mais imprécis (écart type 30 ms, 2 % d'oublis) doit survivre
	seed(5)
	for d in 3 if part in ["", "joueurs"] else 0:
		for sd in 2:
			var q := make(only, d)
			var todo := []
			var auto_side: int = sd
			if sd == 1:
				q.swap_start()
			for s in q.segs:
				for n in s[auto_side]:
					if randf() > 0.02:
						var a: float = n.t + randfn(0.0, 0.03)
						todo.append([a, n.lane, true])
						todo.append([maxf(a + 0.06, n.t + n.dur - absf(randfn(0.0, 0.05))) if n.dur > 0 else a + 0.05, n.lane, false])
			todo.sort_custom(func(a, b): return a[0] < b[0])
			var k := 0
			while not q.finished and not q.dead and q.t < 200.0:
				q.t += 1.0 / 240.0
				while k < todo.size() and todo[k][0] <= q.t:
					if todo[k][2]:
						q.press(todo[k][1])
					else:
						q.release(todo[k][1])
					k += 1
				if q.gauge >= 100.0:
					q.fire_crown()
				q.tick(1.0 / 240.0)
			var r: Dictionary = q.result()
			print("joueur moyen %s côté %d : %.1f %% %s vie %d, score %d" % [Game.DIFFS[d], sd, r.acc, r.rank, r.life, r.score])
			check(not q.dead and r.acc > 80.0, "joueur moyen %s %d" % [Game.DIFFS[d], sd])
			q.free()
	if part == "routes":
		routes(only)
	if part in ["cartes", "joueurs", "routes"]:
		done = 1
		return
	# modificateurs
	for m in [["HR"], ["EZ"], ["HD", "FL"], ["MR", "RD"]]:
		Game.opt.mods = m
		for rt in [75, 150]:
			Game.opt.rate = rt
			var q := make(only, 2)
			q.auto = true
			while not q.finished and q.t < 200.0:
				q.t += 1.0 / 240.0
				q.tick(1.0 / 240.0)
			check(q.result().full, "mods %s %d" % [m, rt])
			q.free()
	Game.opt.rate = 100
	Game.opt.mods = ["SD"]
	var sd1 := make(only, 0)
	while not sd1.dead and sd1.t < 60.0:
		sd1.t += 0.01
		sd1.tick(0.01)
	check(sd1.dead and sd1.counts[3] == 1, "mort subite")
	sd1.free()
	Game.opt.mods = []
	# entraînement : démarre à la section, sans perdre les notes avant elle
	Game.practice = 3
	var pr := make(only, 1)
	check(absf(pr.t - (pr.song.sections[2].t - 2.0)) < 0.01 and pr.nofail, "entraînement")
	pr.tick(0.01)
	check(pr.counts[3] == 0, "entraînement sans ratés fantômes")
	pr.free()
	Game.practice = 0
	# pause pendant une tenue : reprise à temps, ou tenue perdue
	for again in [true, false]:
		var ph := make(only, 0)
		var ho = null
		for n in ph.segs[0][0]:
			if ho == null and n.dur > 0.8:
				ho = n
		if ho == null:
			ph.free()
			continue
		ph._jump(ho.t - 0.9)
		ph.t = ho.t
		ph.press(ho.lane)
		check(ph.holding[ho.lane] != null, "tenue prise avant la pause")
		ph.pressed[ho.lane] = false
		ph.regrip = ph.t + 0.45
		ph.t += 0.3
		ph.tick(0.01)
		check(ph.holds_broken == 0, "délai de reprise")
		if again:
			ph.press(ho.lane)
		ph.t += 0.3
		ph.tick(0.01)
		check((ph.holds_broken == 0) == again, "tenue après pause : reprise %s" % again)
		print("pause pendant une tenue, reprise %s : perdues %d" % [again, ph.holds_broken])
		ph.free()
	# passer l'introduction
	var sk := make(only, 0)
	sk.first_note = 12.0
	sk.t = 1.0
	if sk.gates.is_empty() or sk.gates[0].t > 12.0:
		check(sk.can_skip(), "introduction passable")
		sk.skip_intro()
		check(absf(sk.t - 9.5) < 0.01 and not sk.can_skip(), "introduction passée")
	sk.free()
	# Lune : pleine, elle s'éteint, puis se recharge au Soleil
	var mo := make(only, 1)
	mo.swap_start()
	mo.t = 0.0
	mo.nofail = true
	var m0: float = mo.side_mult()
	for lim in [[41.0, 1.0], [80.0, 2.5]]:
		while mo.t < lim[0] * mo.spb:
			mo.t += 0.01
			mo.tick(0.01)
		check(absf(mo.moon_mult() - lim[1]) < 0.01, "Lune à %.0f temps : ×%.2f" % [lim[0], mo.moon_mult()])
		mo.side = 0
	check(absf(m0 - 2.5) < 0.01, "Lune pleine au départ")
	mo.free()
	# jugements selon l'écart
	for c in [[0.02, 0], [-0.07, 1], [0.12, 2]]:
		var p := make(0, 1)
		var n: Dictionary = p.segs[0][0][0]
		p.t = n.t + c[0]
		p.press(n.lane)
		check(p.counts[c[1]] == 1, "jugement à %.2f" % c[0])
		p.free()
	# tenue lâchée trop tôt
	var p := make(0, 1)
	for s in p.segs:
		for n in s[0]:
			if n.dur > 0.5 and p.holds_broken == 0:
				p.t = n.t
				p.press(n.lane)
				p.t += 0.15
				p.release(n.lane)
	check(p.holds_broken == 1 and p.combo == 0 and p.counts[3] >= 1, "tenue lâchée")
	p.free()
	done = 1

## Joueur parfait sur tous les trajets possibles : passer les portes doit rapporter plus que rester d'un côté.
func routes(i: int) -> void:
	var a := OS.get_cmdline_user_args()
	var d := 2
	var g: int = Game.songs[i].gates.size()
	var full := (1 << (g + 1)) - 1
	var masks := range(full + 1)
	if g > 5:     # échantillon régulier quand il y a trop de trajets
		masks = [0, 1, full - 1, full]
		for k in 28:
			masks.append((k * 9 + 5) % (full + 1))
	var res := []
	for m in masks:
		var p := make(i, d)
		p.auto = true
		p.auto_gates = false
		if m & 1:
			p.swap_start()
		while not p.finished and p.t < 200.0:
			p.t += 1.0 / 80.0
			p.tick(1.0 / 80.0)
			for k in g:
				if p.gates[k].state == 0 and p.t >= p.gates[k].t:
					if m & (2 << k):
						p.press_gate()
					else:
						p.gates[k].state = 2
		res.append([p.score, m])
		p.free()
	var by := {}
	for r in res:
		by[r[1]] = r[0]
	res.sort_custom(func(x, y): return x[0] > y[0])
	var route := func(m: int) -> String:
		var sd := m & 1
		var o: String = "SL"[sd]
		for k in g:
			if m & (2 << k):
				sd = 1 - sd
			o += "SL"[sd]
		return o
	print("%s : meilleurs %s" % [Game.songs[i].id, res.slice(0, 4).map(func(r): return "%s %d" % [route.call(r[1]), r[0]])])
	print("   tout Soleil %d, tout Lune %d, toutes les portes %d (départ Soleil) %d (départ Lune)" % [by[0], by[1], by[full - 1], by[full]])
	check(res[0][1] > 1 and by[1] < res[0][0] * 0.9 and maxi(by[full], by[full - 1]) > by[1], "les portes doivent payer")

func snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	pics.append([n, get_viewport().get_texture().get_image()])

## Le rendu est en lumière linéaire : conversion en sRGB, faite à la fin pour ne pas bloquer la partie.
func develop() -> void:
	for q in pics:
		var im: Image = q[1]
		im.resize(1200, 675, Image.INTERPOLATE_BILINEAR)
		im.convert(Image.FORMAT_RGBF)
		var f := im.get_data().to_float32_array()
		var o := PackedByteArray()
		o.resize(f.size())
		for i in f.size():
			var v := clampf(f[i], 0.0, 1.0)
			o[i] = int(255.0 * (v * 12.92 if v < 0.0031308 else 1.055 * pow(v, 1.0 / 2.4) - 0.055) + randf())  if v < 0.999 else 255
		Image.create_from_data(1200, 675, false, Image.FORMAT_RGB8, o).save_png(OS.get_cmdline_user_args()[1].path_join(q[0] + ".png"))

func key(k: int, down := true) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = down
	Input.parse_input_event(e)

func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

## Joue par de vrais événements clavier, sur la vraie horloge audio.
func bot(p, until: float) -> void:
	var down := {}
	while is_instance_valid(p) and p.t < until and not p.finished:
		for s in p.segs.size():
			for n in p.segs[s][p.seg_side[s]]:
				if n.t > p.t + 0.004:
					break
				if n.state == 0 and not down.has(n.lane):
					key(Game.opt.binds[n.lane])
					down[n.lane] = p.t + maxf(n.dur - 0.05, 0.05)
		for l in down.keys():
			if p.t >= down[l]:
				key(Game.opt.binds[l], false)
				down.erase(l)
		for g in p.gates:
			if g.state == 0 and p.t >= g.t and p.t < g.t + 0.1:
				key(KEY_SPACE)
				key(KEY_SPACE, false)
		if p.gauge >= 100.0:
			key(KEY_ENTER)
			key(KEY_ENTER, false)
		if p.started and main.music.playing:
			drift.append(1000.0 * absf(p.t - (main.song_pos() + (AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()) * p.rate)))
		frames += 1
		if get_process_delta_time() > 0.025:
			slow += 1
		await get_tree().process_frame

## Cartes importées : partie en démo automatique, à travers toutes les sections.
func shots_import(i: int) -> void:
	main.show_menu()
	await wait(1.5)
	var m = main.screen
	m.choose(i)
	await wait(1.4)
	await snap("%d_menu" % i)
	if i == 3:
		m.panel = 2
		await wait(0.4)
		await snap("importer")
		m.panel = 1
		await wait(0.3)
		await snap("reglages")
	Game.opt.auto = true
	main.start_song(i, 0)
	await launched()
	await wait(1.4)
	var p = main.screen
	for k in p.song.sections.size():
		if k > 5:
			break
		var at: float = p.song.sections[k].t
		for s in p.segs:
			for sd in 2:
				for n in s[sd]:
					if n.t < at - 1.0:
						n.state = 2
		p.t = at - 1.0
		p.started = true
		main.seek(p.t)
		await wait(1.12)
		await snap("%d_s%d_a" % [i, k])
		await wait(2.2)
		await snap("%d_s%d_b" % [i, k])
	print("carte %d : %s, jugements %s" % [i, p.song.title, p.counts])
	develop()
	get_tree().quit()

## Panneaux du menu, puis quelques modificateurs en jeu.
func panels() -> void:
	main.show_menu()
	await wait(1.5)
	var m = main.screen
	Game.scores["heure_doree/normal"] = {"score": 412300, "rank": "A", "acc": 93.4, "combo": 120}
	Game.opt.mods = ["HR", "HD"]
	Game.opt.rate = 150
	await wait(0.3)
	await snap("p_menu")
	Maj.next = "1.1"
	Maj.state = "prete"
	await wait(0.2)
	await snap("p_maj")
	Maj.state = ""
	for q in [[1, "reglages"], [2, "import"], [3, "mods"], [4, "touches"], [5, "calibrage"]]:
		m._open(q[0])
		if q[0] == 5:
			for k in 9:
				await wait(0.6)
				tap(m, KEY_J)
		await wait(0.4)
		await snap("p_" + q[1])
	m._open(0)
	tap(m, KEY_F)
	tap(m, KEY_M, "m".unicode_at(0))
	await wait(0.4)
	await snap("p_recherche")
	tap(m, KEY_ESCAPE)
	Game.opt.mods = ["EZ"]
	Game.opt.rate = 85
	m._open(3)
	m.row = 11
	await wait(0.7)
	await snap("p_mods_soleil")
	m._open(0)
	Game.opt.mods = []
	Game.opt.rate = 100
	Game.songs[2].title = "Un titre de morceau vraiment très long pour vérifier"
	m.choose(2)
	m.set_diff(2)
	await wait(1.0)
	await snap("p_total")
	# noms de difficulté très longs, comme dans les cartes importées
	var od: Array = Game.songs[2].order
	var names := ["[Somebody] Insane", "[Somebody Else] Extreme Collab Version 2", "[Another Mapper] Hard"]
	Game.songs[2].order = names
	for k in 3:
		Game.songs[2].stats[names[k]] = Game.songs[2].stats[od[k]]
		Game.songs[2].charts[names[k]] = Game.songs[2].charts[od[k]]
	m.set_diff(1)
	Game.opt.rate = 150
	await wait(0.6)
	await snap("p_noms")
	Game.songs[2].order = od
	for k in names:
		Game.songs[2].charts.erase(k)
	Game.opt.rate = 145
	Game.opt.pitch = 0
	m.go()
	await wait(0.9)
	await snap("p_preparation")
	main.cancel = true
	m.leaving = false
	Game.opt.pitch = 7
	await wait(0.4)
	Game.opt.rate = 100
	m.leaving = true
	await wait(0.4)
	await snap("p_depart")
	Game.opt.rate = 100
	Game.opt.auto = true
	for q in [["FL"], ["FI"], ["HD"]]:
		Game.opt.mods = q
		main.start_song(1, 2)
		await launched()
		await wait(1.2)
		var p = main.screen
		p._jump(40.0)
		p.started = true
		main.seek(40.0)
		await wait(2.5)
		await snap("p_" + q[0])
		if q[0] != "HD":
			continue
		p.retry = 0.25
		await get_tree().process_frame
		await snap("p_recommencer")
		p.retry = -1.0
		Game.opt.rate = 125
		p._pause()
		await wait(0.16)
		await snap("p_pause_volets")
		await wait(0.7)
		await snap("p_pause")
		p.pause_sel = 0
		p.pause_go()
		await wait(0.7)
		await snap("p_reprise")
		Game.opt.rate = 100
		var base := {"song": 0, "diff": 2, "guided": false, "score": 389250, "combo": 214, "counts": [301, 40, 9, 6], "dead": false, "mods": "DT HD", "mult": 1.38, "practice": false, "full": false, "moon": 62.0, "mean": 11.0, "auto": true, "holds": [38, 2], "life": 80, "progress": 1.0, "deltas": PackedFloat32Array(range(350).map(func(_x): return randfn(0.011, 0.024)))}
		for z in [["A", 93.4, 0, false], ["C", 72.1, 1, false], ["—", 61.0, 2, true]]:
			var r2 := base.duplicate()
			r2.rank = z[0]
			r2.acc = z[1]
			r2.song = z[2]
			r2.dead = z[3]
			r2.progress = 0.42 if z[3] else 1.0
			main.look(z[2])
			main.show_results(r2)
			await wait(2.4)
			await snap("p_bilan_" + ["A", "C", "mort"][z[2]])
	develop()
	get_tree().quit()

## Classement et pp pendant la partie, dans les deux pistes, puis le bilan de chaque rang.
func direct(lang: int) -> void:
	Game.opt.lang = lang
	Game.opt.rate = 100
	Game.opt.mods = []
	var noms := ["Astre", "UnPseudoTrèsTrèsLong", "Nova", "Kiwi", "Lune", "Orion", "Milo", "Vega"]
	for k in 2:
		Game.opt.track = 1 - k
		Game.opt.fx = k
		main.apply_fx()
		var items := []
		for i in noms.size():
			items.append({"joueur": "j%d" % i, "pseudo": noms[i], "score": int(130000.0 / pow(i + 1, 1.7))})
		main.board = {"key": Reseau.carte(0, 1), "t": Time.get_ticks_msec(), "items": items, "mine": 9000}
		main.start_song(0, 1)
		await launched()
		var p = main.screen
		check(p.rivals.size() == 9, "rivaux %d" % p.rivals.size())
		bot(p, 999.0)
		while p.t < 9.0:
			await get_tree().process_frame
		await snap("d_debut_%d" % k)
		while p.t < 24.0:
			await get_tree().process_frame
		await snap("d_milieu_%d" % k)
		p.finished = true
	var base := {"song": 0, "diff": 1, "guided": false, "score": 389250, "combo": 214, "counts": [301, 40, 9, 6], "dead": false, "mods": "", "modlist": [], "rate": 100, "trace": "", "rejeu": "", "crowns": 1, "transits": 0, "full": false, "moon": 62.0, "mean": 1.0, "mult": 1.0, "practice": false, "auto": false, "holds": [38, 2], "life": 80, "progress": 1.0, "deltas": PackedFloat32Array(range(350).map(func(_x): return randfn(0.001, 0.024)))}
	for q in [["S", 97.4], ["A", 93.4], ["B", 84.0], ["C", 72.1], ["D", 61.0]]:
		check(Game.rank_of(q[1]) == q[0], "seuil " + q[0])
		var r := base.duplicate()
		r.rank = q[0]
		r.acc = q[1]
		main.show_results(r)
		await wait(2.2)
		await snap("d_bilan_" + q[0])
	for i in 5:
		Game.scores["%s/%s" % [Game.songs[i % 3].id, Game.songs[i % 3].order[i % 3]]] = {"score": 412300, "rank": "SABCD"[i], "acc": 93.4, "combo": 120, "mods": "", "v": Game.BAREME}
	main.show_menu()
	await wait(1.6)
	await snap("d_morceaux")
	develop()
	get_tree().quit(fails)

## Tous les écrans du menu, avec la bibliothèque du profil en cours.
func menus() -> void:
	Game.opt.lang = int(OS.get_cmdline_user_args()[2])
	main.menu_at = 8
	Reseau.adresse = "http://127.0.0.1:9"
	main.show_menu()
	await wait(2.0)
	var m = main.screen
	await snap("m_accueil")
	Maj.next = "9.9"
	Maj.state = "prete"
	m.row = 5
	await wait(0.2)
	await snap("m_accueil_maj")
	m._open(0)
	await wait(0.6)
	await snap("m_morceaux_maj")
	Maj.state = ""
	m.choose(m.view[mini(6, m.view.size() - 1)])
	Game.scores["%s/%s" % [Game.songs[m.sel].id, Game.songs[m.sel].order[m.diff]]] = {"score": 412300, "rank": "A", "acc": 93.4, "combo": 120, "v": Game.BAREME}
	Game.opt.mods = ["HR", "HD"]
	Game.opt.rate = 150
	await wait(1.6)
	await snap("m_morceaux")
	Game.opt.mods = []
	Game.opt.rate = 100
	m._search()
	m.query = "a"
	m._filter()
	await wait(0.4)
	await snap("m_recherche")
	m.query = ""
	m._open(8)
	for q in [[1, "reglages"], [2, "import"], [6, "creer"], [3, "mods"], [4, "touches"]]:
		m._open(q[0])
		m.row = 1
		await wait(0.5)
		await snap("m_" + q[1])
	develop()
	get_tree().quit()

func shots() -> void:
	var a := OS.get_cmdline_user_args()
	var i := int(a[2])
	if a.size() > 3 and a[3] == "panneaux":
		await panels()
		return
	if a.size() > 3 and a[3] == "direct":
		await direct(int(a[2]))
		return
	if a.size() > 3 and a[3] == "menus":
		await menus()
		return
	if a.size() > 3 and a[3] == "lecture":
		Game.opt.track = 1
		Game.opt.fx = 0
		Game.opt.motion = 0
		main.apply_fx()
	if i >= 3:
		await shots_import(i)
		return
	var keep: Dictionary = Game.scores.duplicate(true)
	main.show_menu()
	await wait(1.6)
	await snap("%d_menu" % i)
	if i == 1:
		key(KEY_TAB)
		await wait(0.4)
		await snap("reglages")
		key(KEY_TAB)
	main.start_song(i, 2)
	await launched()
	await wait(1.6)
	var p = main.screen
	await snap("%d_depart" % i)
	var bar: float = p.spb * 4.0
	# saute l'introduction pour raccourcir l'essai
	p.t = 5.0 * bar
	p.started = true
	for n in p.segs[0][0]:
		if n.t < p.t + 0.3:
			n.state = 2
	main.seek(p.t)
	bot(p, 999.0)
	var t0 := Time.get_ticks_msec()
	var f0 := Engine.get_frames_drawn()
	for m in [[7.15, "bifurcation"], [12.3, "lune"], [15.2, "retour"], [18.55, "refrain"]]:
		while is_instance_valid(p) and not p.dead and p.t < m[0] * bar:
			await get_tree().process_frame
		if not is_instance_valid(p) or p.dead:
			print("ROBOT MORT avant ", m[1], " ", p.counts)
			break
		await snap("%d_%s" % [i, m[1]])
	print("images/s : ", snappedf((Engine.get_frames_drawn() - f0) * 1000.0 / (Time.get_ticks_msec() - t0), 0.1))
	var r: Dictionary = p.result()
	print("morceau %d  justesse %.2f  jugements %s  écart moyen %.1f ms  tenues %s" % [i, r.acc, r.counts, r.mean, r.holds])
	drift.sort()
	print("horloge/audio : médiane %.1f ms, 99e centile %.1f ms, max %.1f ms ; images lentes (>25 ms) %d / %d ; côté Lune %d %%" % [drift[drift.size() / 2], drift[int(drift.size() * 0.99)], drift[-1], slow, frames, r.moon])
	p.finished = true
	r.auto = true
	main.show_results(r)
	await wait(2.2)
	await snap("%d_bilan" % i)
	Game.scores = keep
	develop()
	get_tree().quit()
