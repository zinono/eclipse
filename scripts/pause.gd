extends "res://scripts/eclipse.gd"
## Pause : deux volets, jour et nuit, se referment sur la partie. L'éclipse montre où en est le morceau.
const CHOICES := ["Reprendre", "Recommencer", "Quitter"]
var play
var o := 0.0

func _ready() -> void:
	top_level = true
	z_index = 120
	build()
	pos = Vector2(960, 320)
	rad = 180.0
	visible = false

func _process(dt: float) -> void:
	var want: bool = play.paused and play.resume_in <= 0.0
	o = move_toward(o, 1.0 if want else 0.0, dt * (3.6 if want else 3.0))
	shut = 1.0 - pow(1.0 - o, 3.0)
	visible = o > 0.0
	if visible:
		panel_t += dt
		var p := clampf(play.t / play.song.duration, 0.0, 1.0)
		kk = lerpf(-0.95, 0.95, p) * smoothstep(0.5, 1.0, o) + -0.95 * (1.0 - smoothstep(0.5, 1.0, o))
		paint()
	else:
		panel_t = 0.0

func _input(e: InputEvent) -> void:
	if o < 1.0 or not play.paused or click(e):
		return
	if e is InputEventMouseMotion or (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT):
		for i in 3:
			if Rect2(600, 640 + i * 92, 720, 88).has_point(get_global_mouse_position()):
				play.pause_sel = i
				if e is InputEventMouseButton:
					play.pause_go()
				return

func _clock(x: float) -> String:
	return "%d:%02d" % [int(x) / 60, int(x) % 60]

func _draw() -> void:
	duals.clear()
	hot.clear()
	var s: Dictionary = play.song
	_side(false)
	tx(Game.bold, 90, 150, "Pause", 84, INK)
	tx(Game.bold, 90, 284, Game.fit(Game.bold, s.title, 43, 520), 43, INK)
	tx(mid, 90, 332, Game.fit(mid, Game.diff_name(play.song_i, play.diff), 30, 520), 30, soft())
	if Game.mods_text() != "":
		tx(Game.bold, 90, 392, "%s   ×%s" % [Game.mods_text(), ("%.2f" % play.mod_mult).replace(".", Game.dot())], 32, INK)
	if Game.opt.rate != 100:
		tx(mid, 90, 436, Game.pitch_text(), 26, soft())
	_side(true)
	var r: Dictionary = play.result()
	for q in [[284, "Score", Game.thousands(play.score)], [346, Game.t("Précision"), (Game.t("%.2f %%") % r.acc).replace(".", Game.dot()) if play.total_hits > 0 else Game.t("100 %")], [408, "Combo", str(play.combo)], [470, Game.t("Meilleur combo"), str(play.max_combo)], [532, Game.t("Vie"), Game.t("%d %%") % play.life]]:
		pair(1340, 1830, q[0], q[1], q[2], true, 38)
	for i in 3:
		var on: bool = i == play.pause_sel
		both(Game.bold if on else Game.light, Vector2(960, 712 + i * 92), Game.t(CHOICES[i]), 76 if on else 48)
	both(Game.light, Vector2(960, 972), Game.t("%s sur %s") % [_clock(maxf(0.0, play.t)), _clock(s.duration)], 28)
	_foot([[Game.t("F3 F4 vitesse des notes en jeu"), Callable()], [Game.t("Retour arrière maintenu : recommencer"), Callable()]], [[Game.t("Entrée valider"), play.pause_go], [Game.t("Échap reprendre"), func(): play.resume_in = 1.2]])
