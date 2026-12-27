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

func _ready() -> void:
	z_index = 110
	build()
	pos = Vector2(960, 310)
	rad = 180.0
	kk = -0.95
	var real_play: bool = not r.auto and not r.practice and r.rejeu == ""
	if not r.dead and real_play:
		record = Game.submit(r.song, r.diff, r)
	if real_play:
		prog = PRO.add(r)
	if not r.dead and real_play:
		if Reseau.connected() and not Game.opt.mods.has("AT"):
			net = Game.t("envoi")
			Reseau.after(self, Reseau.submit.bind(r), func(q):
				if q.ok:
					net = str(int(q.d.place))
					net_won = Game.t("+%d pp au total") % int(q.d.gain) if int(q.d.get("gain", 0)) > 0 else ""
				else:
					net = Game.t("en attente") if q.get("garde", false) else Reseau.text(q.e))
	if not r.dead:
		main.play_sfx("fin")

func can_apply() -> bool:
	return not applied and not r.auto and r.rejeu == "" and r.deltas.size() > 30 and absf(r.mean) >= 8.0

func _process(dt: float) -> void:
	a = minf(1.0, a + dt * 0.8)
	panel_t += dt
	if a >= 1.0:
		wave = minf(1.0, wave + dt * 0.9)
	elif a > 0.0:
		wave = 0.0
	kk = lerpf(-0.95, phase_of(), 1.0 - pow(1.0 - a, 3.0))
	paint()

func _input(e: InputEvent) -> void:
	# les dernières touches frappées en jeu ne doivent pas fermer le bilan
	if main.busy or panel_t < 1.0 or click(e) or not (e is InputEventKey and e.pressed and not e.echo):
		return
	match e.keycode:
		KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE:
			_leave()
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
	var k := 1.0 - pow(1.0 - a, 4.0)
	var s: Dictionary = Game.songs[r.song]
	_side(false)
	tx(Game.bold, 90, 150, Game.fit(Game.bold, s.title, 64, 560), 64, INK)
	tx(mid, 90, 200, Game.fit(mid, Game.diff_name(r.song, r.diff), 30, 560), 30, soft())
	if r.mods != "":
		tx(Game.bold, 90, 250, "%s   ×%s" % [r.mods, ("%.2f" % r.mult).replace(".", Game.dot())], 30, INK)
	for i in 4:
		pair(90, 560, 350 + i * 66, [Game.t("Parfait"), Game.t("Super"), Game.t("Bien"), Game.t("Raté")][i], str(int(r.counts[i] * k)), false, 44)
	_side(true)
	tx(Game.bold, 1830, 150, (Game.t("%.2f %%") % (r.acc * k)).replace(".", Game.dot()), 84, CHALK, HORIZONTAL_ALIGNMENT_RIGHT)
	tx(Game.light, 1830, 200, Game.t("de précision"), 30, fade(CHALK, 0.8), HORIZONTAL_ALIGNMENT_RIGHT)
	pair(1340, 1830, 350, Game.t("Meilleur combo"), str(r.combo), true, 44)
	pair(1340, 1830, 416, Game.t("Tenues"), Game.t("%d sur %d") % [r.holds[0], r.holds[0] + r.holds[1]], true, 44)
	if r.guided:
		pair(1340, 1830, 482, Game.t("Carte de"), Game.fit(Game.bold, s.mapper if s.mapper != "" else Game.t("inconnu"), 44, 330), true, 44)
	else:
		pair(1340, 1830, 482, Game.t("Côté Lune"), Game.t("%d %%") % roundi(r.moon), true, 44)
	if net != "":
		pair(1340, 1830, 548, Game.t("Place en ligne"), Game.fit(Game.bold, net, 44, 300) if net.is_valid_int() else "", true, 44)
		if not net.is_valid_int():
			tx(Game.light, 1340, 590, Game.fit(Game.light, net, 26, 490), 26, fade(CHALK, 0.85))
		tx(Game.bold, 1830, 590, net_won, 28, GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	if not r.dead and not r.practice and not r.auto and r.rejeu == "":
		var y := 548.0 if net == "" else 652.0
		if Game.star_of(r.song, r.diff) > 0.0:
			var n: int = r.counts[0] + r.counts[1] + r.counts[2] + r.counts[3]
			var v := Game.pp(Game.star_of(r.song, r.diff), snappedf(r.acc, 0.01), r.counts[3] == 0 and r.combo == n, r.modlist, r.rate)
			pair(1340, 1830, y, Game.t("Cette partie"), "%d pp" % roundi(v * k), true, 44)
			if not Game.gives_pp(r.song, r.diff):
				tx(Game.light, 1830, y + 34, Game.t("carte importée, hors classement"), 24, fade(CHALK, 0.75), HORIZONTAL_ALIGNMENT_RIGHT)
	_side(false)
	if not prog.is_empty():
		var l: Array = PRO.level(Game.prog.xp)
		tx(Game.bold, 90, 632, Game.t("Niveau %d") % l[0], 32, INK)
		tx(mid, 560, 632, Game.t("+%d expérience") % int(prog.gain * k), 26, INK, HORIZONTAL_ALIGNMENT_RIGHT)
		draw_rect(Rect2(90, 648, 470, 10), fade(INK, 0.25))
		draw_rect(Rect2(90, 648, 470.0 * l[1] / l[2] * k, 10), INK)
		var y := 704.0
		for id in prog.neufs.slice(0, 4):
			draw_circle(Vector2(102, y - 10), 9, INK)
			tx(Game.bold, 124, y, Game.t("Succès : %s") % Game.t(PRO.info(id)[1]), 28, INK)
			y += 40
	draw_set_transform(Vector2.ZERO)
	# le rang est gravé sur l'astre
	if not r.dead:
		var e := smoothstep(0.45, 0.8, a)
		draw_string(Game.bold, Vector2(660, 392 - 24 * (1.0 - e)), r.rank, HORIZONTAL_ALIGNMENT_CENTER, 600, 230, fade(Game.rank_color(r.rank) if phase_of() > 0.0 else Game.rank_color(r.rank).darkened(0.42), e))
	both(Game.bold, Vector2(960, 752), Game.thousands(int(r.score * k)), 150)
	var tag := Game.t("Démo, score non enregistré") if r.auto else Game.t("Partie de %s") % r.rejeu if r.rejeu != "" else (Game.t("Entraînement, score non enregistré") if r.practice else (Game.t("Éteint à %d %%") % int(r.progress * 100) if r.dead else (Game.t("Nouveau record") if record else "")))
	if r.full:
		tag += Game.t(", sans faute") if tag != "" else Game.t("Sans faute")
	both(Game.bold, Vector2(960, 806), tag, 34)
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
	_foot(([[Game.t("R rejouer"), _again]] if r.rejeu == "" else []) + ([[Game.t("C corriger le décalage"), _fix]] if can_apply() else []), [[Game.t("L classement"), _board], [Game.t("Entrée continuer") if r.rejeu != "" else Game.t("Entrée menu"), _leave]])
