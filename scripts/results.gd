extends "res://scripts/eclipse.gd"
## Bilan de la partie, avec répartition des frappes et correction du décalage.
var r: Dictionary
var record := false
var applied := false
var a := 0.0
const PRO := preload("res://scripts/progres.gd")
var prog := {}                # expérience et succès gagnés
var net := ""                 # état de l'envoi du score
var net_won := ""
var rival := {}               # joueur juste devant : {id, pseudo, score, rejeu}
var before := 0               # record précédent, 0 s'il n'y en avait pas
var beat := 0                 # étapes déjà fêtées : 1 rang, 2 record
var photo := false            # image à copier : sans boutons
var said := ""
var said_t := -9.0

func _ready() -> void:
	z_index = 110
	build()
	pos = Vector2(960, 310)
	rad = 180.0
	kk = -0.95
	var real_play: bool = not r.auto and not r.practice and r.rejeu == ""
	if not r.dead and real_play:
		var b := Game.best(r.song, r.diff)
		if not b.is_empty() and not Game.outdated(r.song, b, r.diff):
			before = int(b.score)
		record = Game.submit(r.song, r.diff, r)
	if real_play:
		prog = PRO.add(r)
	if not r.dead and real_play:
		if Reseau.connected() and not Game.opt.mods.has("AT"):
			net = Game.t("envoi")
			Reseau.after(self, Reseau.submit.bind(r), func(q):
				if q.ok:
					rival = q.d.rival if q.d.get("rival") is Dictionary else {}
					net = str(int(q.d.place))
					net_won = Game.t("+%d pp au total") % int(q.d.gain) if int(q.d.get("gain", 0)) > 0 else ""
				else:
					net = Game.t("en attente") if q.get("garde", false) else Reseau.text(q.e))
		elif Reseau.open() and not Game.opt.mods.has("AT") and Game.gives_pp(r.song, r.diff):
			Reseau.submit(r)
			net = Game.t("Score gardé : crée un compte pour l’envoyer")
	if r.dead:
		a = 0.5

func can_apply() -> bool:
	return not applied and not r.auto and r.rejeu == "" and r.deltas.size() > 30 and absf(r.mean) >= 8.0

func _process(dt: float) -> void:
	a = minf(1.0, a + dt * 0.4)
	panel_t += dt
	# le score monte, puis le rang se grave sur l'astre, puis le record tombe
	if not r.dead and beat < 1 and a > 0.45:
		beat = 1
		wave = 0.0
		main.play_sfx("fin")
	elif beat == 1 and a > 0.74:
		beat = 2
		if record and before > 0:
			wave = 0.0
			main.play_sfx("pret")
	wave = minf(1.0, wave + dt * 0.9)
	kk = lerpf(-0.95, phase_of(), smoothstep(0.0, 0.62, a))
	paint()

func _input(e: InputEvent) -> void:
	# les dernières touches frappées en jeu ne doivent pas fermer le bilan
	if main.busy or panel_t < 1.0 or click(e) or not (e is InputEventKey and e.pressed and not e.echo):
		return
	if a < 0.8 and e.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]:     # une première fois : tout s'affiche
		a = 0.8
		return
	match e.keycode:
		KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE:
			_leave()
		KEY_I:
			_copy()
		KEY_V:
			_watch()
		KEY_R:
			_again()
		KEY_C:
			_fix()
		KEY_L:
			_board()

func _leave() -> void:
	main.play_sfx("move")
	if r.rejeu != "":
		main.show_online(main.online)
	else:
		main.show_menu()

func _again() -> void:
	if r.rejeu == "":
		main.play_sfx("select")
		main.start_song(r.song, r.diff)

func _board() -> void:
	main.play_sfx("select")
	main.show_online({"tab": "scores", "song": r.song, "diff": r.diff})

## Regarde la partie du joueur juste devant.
func _watch() -> void:
	if int(rival.get("rejeu", 0)) == 1:
		main.play_sfx("select")
		main.show_online({"tab": "scores", "song": r.song, "diff": r.diff, "voir": rival.id})

## Copie l'écran, sans les boutons, prêt à coller dans Discord.
func _copy() -> void:
	if photo or a < 1.0:
		return
	photo = true
	for i in 2:
		await RenderingServer.frame_post_draw
	var im: Image = get_viewport().get_texture().get_image()
	photo = false
	_tell(Game.t("Copie de l’image"))
	var ok := []
	var id := WorkerThreadPool.add_task(func(): ok.append(_shoot(im)))
	while not WorkerThreadPool.is_task_completed(id):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(id)
	main.play_sfx("tick")
	_tell(Game.t("Image copiée : colle-la avec Ctrl V") if ok[0] else Game.t("Image enregistrée dans le dossier du jeu, mais pas copiée"))

func _tell(s: String) -> void:
	said = s
	said_t = panel_t

## Le rendu est en lumière linéaire : conversion en couleurs d'écran, puis presse-papiers de Windows.
static func _shoot(im: Image) -> bool:
	im.resize(1280, 720, Image.INTERPOLATE_BILINEAR)
	im.convert(Image.FORMAT_RGBF)
	var f := im.get_data().to_float32_array()
	var o := PackedByteArray()
	o.resize(f.size())
	for i in f.size():
		var v := clampf(f[i], 0.0, 1.0)
		o[i] = mini(255, int(255.0 * (v * 12.92 if v < 0.0031308 else 1.055 * pow(v, 1.0 / 2.4) - 0.055) + randf()))
	var p := ProjectSettings.globalize_path("user://resultat.png")
	if Image.create_from_data(1280, 720, false, Image.FORMAT_RGB8, o).save_png(p) != OK or OS.get_name() != "Windows":
		return false
	return OS.execute("powershell.exe", ["-NoProfile", "-STA", "-WindowStyle", "Hidden", "-Command", "Add-Type -AssemblyName System.Windows.Forms,System.Drawing; $i=[Drawing.Image]::FromFile('%s'); [Windows.Forms.Clipboard]::SetImage($i); $i.Dispose()" % p.replace("'", "''")]) == 0

func _fix() -> void:
	if can_apply():
		if r.guided:
			Game.shift_song_offset(Game.songs[r.song].id, roundi(r.mean))
		else:
			Game.opt.offset = clampi(Game.opt.offset + roundi(r.mean), -200, 200)
		applied = true
		Game.save()
		main.play_sfx("move")

## Meilleure est la partie, plus l'éclipse est complète. Une partie perdue la laisse où elle s'est arrêtée.
func phase_of() -> float:
	if r.dead:
		return lerpf(-0.95, 0.5, r.progress)
	if r.full:
		return 1.0
	return {"S": 0.92, "A": 0.76, "B": 0.6, "C": -0.62}.get(r.rank, -0.85)

func _draw() -> void:
	duals.clear()
	hot.clear()
	var k := 1.0 - pow(1.0 - minf(1.0, a / 0.45), 3.0)
	var late := smoothstep(0.62, 0.8, a) if not r.dead else 1.0     # ce qui vient après le rang
	var s: Dictionary = Game.songs[r.song]
	_side(false)
	tx(Game.bold, 90, 150, Game.fit(Game.bold, s.title, 64, 560), 64, INK)
	tx(mid, 90, 200, Game.fit(mid, Game.diff_name(r.song, r.diff), 30, 560), 30, soft())
	if r.mods != "":
		tx(Game.bold, 90, 250, "%s   ×%s" % [r.mods, ("%.2f" % r.mult).replace(".", Game.dot())], 30, INK)
	var br := int(r.get("eclats", 0))
	var ns := [br, r.counts[0] - br, r.counts[1], r.counts[2], r.counts[3]]
	for i in 5:
		pair(90, 560, 334 + i * 54, [Game.t("Éclat"), Game.t("Parfait"), Game.t("Super"), Game.t("Bien"), Game.t("Raté")][i], str(int(ns[i] * k)), false, 40)
	_side(true)
	tx(Game.bold, 1830, 150, (Game.t("%.2f %%") % (r.acc * k)).replace(".", Game.dot()), 84, CHALK, HORIZONTAL_ALIGNMENT_RIGHT)
	tx(Game.light, 1830, 200, Game.t("de précision"), 30, fade(CHALK, 0.8), HORIZONTAL_ALIGNMENT_RIGHT)
	pair(1340, 1830, 334, Game.t("Meilleur combo"), str(int(r.combo * k)), true, 40)
	pair(1340, 1830, 388, Game.t("Tenues"), Game.t("%d sur %d") % [r.holds[0], r.holds[0] + r.holds[1]], true, 40)
	if r.guided:
		pair(1340, 1830, 442, Game.t("Carte de"), Game.fit(Game.bold, s.mapper if s.mapper != "" else Game.t("inconnu"), 40, 330), true, 40)
	else:
		pair(1340, 1830, 442, Game.t("Côté Lune"), Game.t("%d %%") % roundi(r.moon), true, 40)
	var y2 := 496.0
	if not r.dead and not r.practice and not r.auto and r.rejeu == "" and Game.star_of(r.song, r.diff) > 0.0:
		pair(1340, 1830, y2, Game.t("Cette partie"), "%d pp" % roundi(Game.pp_of(r) * k), true, 40)
		if not Game.gives_pp(r.song, r.diff):
			tx(Game.light, 1830, y2 + 32, Game.t("carte importée, hors classement"), 24, fade(CHALK, 0.75), HORIZONTAL_ALIGNMENT_RIGHT)
	if net != "":
		y2 = 590.0
		draw_rect(Rect2(1340, y2 - 56, 490, 2), fade(CHALK, 0.2 * late))
		if net.is_valid_int():
			tx(Game.light, 1340, y2, Game.t("Place en ligne"), 36, fade(CHALK, 0.8 * late))
			tx(Game.bold, 1830, y2, net, 48, fade(GOLD if net == "1" else CHALK, late), HORIZONTAL_ALIGNMENT_RIGHT)
			tx(Game.bold, 1830, y2 + 38, net_won, 26, fade(GOLD, late), HORIZONTAL_ALIGNMENT_RIGHT)
		else:
			para(Game.light, 1340, y2, net, 26, fade(CHALK, 0.85 * late), 490, 2)
		if not rival.is_empty():
			var gap := int(rival.score) - maxi(int(r.score), before)
			tx(Game.light, 1340, y2 + 82, Game.t("Juste devant toi"), 24, fade(CHALK, 0.8 * late))
			tx(Game.bold, 1340, y2 + 118, Game.fit(Game.bold, rival.pseudo, 34, 300), 34, fade(CHALK, late))
			tx(Game.bold, 1830, y2 + 118, "+" + Game.thousands(maxi(1, gap)), 32, fade(CHALK, late), HORIZONTAL_ALIGNMENT_RIGHT)
			if int(rival.get("rejeu", 0)) == 1 and not photo and late > 0.9:
				chip(1340, y2 + 168, "V  " + Game.t("Voir sa partie"), false, _watch, true, 25)
	_side(false)
	if not prog.is_empty():
		var l: Array = PRO.level(Game.prog.xp)
		tx(Game.bold, 90, 652, Game.t("Niveau %d") % l[0], 32, INK)
		tx(mid, 560, 652, Game.t("+%d expérience") % int(prog.gain * k), 26, INK, HORIZONTAL_ALIGNMENT_RIGHT)
		draw_rect(Rect2(90, 668, 470, 10), fade(INK, 0.25))
		draw_rect(Rect2(90, 668, 470.0 * l[1] / l[2] * k, 10), INK)
		var y := 724.0
		for id in prog.neufs.slice(0, 4):
			draw_circle(Vector2(102, y - 10), 9, INK)
			tx(Game.bold, 124, y, Game.t("Succès : %s") % Game.t(PRO.info(id)[1]), 28, INK)
			y += 40
	draw_set_transform(Vector2.ZERO)
	# le rang est gravé sur l'astre
	if not r.dead:
		var e := smoothstep(0.42, 0.56, a)
		var z := int(230 + 170 * (1.0 - e))
		draw_string(Game.bold, Vector2(560, 310 + z * 0.357), r.rank, HORIZONTAL_ALIGNMENT_CENTER, 800, z, fade(Game.rank_color(r.rank) if phase_of() > 0.0 else Game.rank_color(r.rank).darkened(0.42), e))
	both(Game.bold, Vector2(960, 752), Game.thousands(int(r.score * k)), 150)
	var tag := Game.t("Démo, score non enregistré") if r.auto else Game.t("Partie de %s") % r.rejeu if r.rejeu != "" else (Game.t("Entraînement, score non enregistré") if r.practice else (Game.t("Éteint à %d %%") % int(r.progress * 100) if r.dead else _record()))
	if r.full:
		tag += Game.t(", sans faute") if tag != "" else Game.t("Sans faute")
	both(Game.bold, Vector2(960, 812), tag if late > 0.02 else "", 34 if not record or before == 0 else 38, 30.0 * (1.0 - late))
	# écarts : la frontière est la frappe parfaite, tôt côté jour, tard côté nuit
	var h := []
	h.resize(41)
	h.fill(0)
	for d in r.deltas:
		h[clampi(roundi(d / 0.135 * 20.0) + 20, 0, 40)] += 1
	var mx: int = maxi(1, h.max())
	for i in 41:
		var x := 960.0 + (i - 20) * 20.0
		var v: float = 3.0 + 84.0 * h[i] / mx * k
		if i == 20:
			draw_rect(Rect2(x - 8, 930 - v, 8, v), INK)
			draw_rect(Rect2(x, 930 - v, 8, v), ray())
		else:
			draw_rect(Rect2(x - 8, 930 - v, 16, v), INK if i < 20 else ray())
	tx(Game.bold, 530, 932, Game.t("tôt"), 28, INK, HORIZONTAL_ALIGNMENT_RIGHT)
	tx(Game.bold, 1390, 932, Game.t("tard"), 28, CHALK)
	var m := Game.t("Écart moyen %+d ms") % roundi(r.mean)
	if applied:
		m = Game.t("Décalage %s : %+d ms") % [Game.t("de ce morceau") if r.guided else Game.t("général"), Game.song_offsets.get(Game.songs[r.song].id, 0) if r.guided else Game.opt.offset]
	both(Game.light, Vector2(960, 978), m, 28)
	if photo:
		_side(false)
		tx(Game.bold, 90, 1030, "ÉCLIPSE", 40, INK)
		_side(true)
		tx(Game.bold, 1830, 1030, Reseau.joueur.get("pseudo", Game.opt.auteur), 40, CHALK, HORIZONTAL_ALIGNMENT_RIGHT)
		return
	if panel_t - said_t < 4.0:
		both(Game.bold, Vector2(960, 1032), said, 26)
	_foot(([[Game.t("R rejouer"), _again]] if r.rejeu == "" else []) + ([[Game.t("C corriger le décalage"), _fix]] if can_apply() else []), [[Game.t("I copier l’image"), _copy], [Game.t("L classement"), _board], [Game.t("Entrée continuer") if r.rejeu != "" else Game.t("Entrée menu"), _leave]])

## Ce que vaut ce score face au précédent.
func _record() -> String:
	if record:
		return Game.t("Nouveau record : +%s") % Game.thousands(int(r.score) - before) if before > 0 else Game.t("Premier record")
	if before == int(r.score):
		return Game.t("Record égalé")
	return Game.t("À %s de ton record") % Game.thousands(before - int(r.score)) if before > 0 else ""
