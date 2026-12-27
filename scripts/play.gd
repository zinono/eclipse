extends Node2D
## Partie : horloge audio, jugement, bifurcations Soleil/Lune, Couronne et rendu de la piste.
var hy := 380.0            # horizon et perspective, selon le type de piste
var persp := 2.5
var flat := false
var note_h := 0.027
const HIT := 905.0
const LW := 128.0
const W_ECLAT := 0.02        # le cœur du PARFAIT : même précision, un peu plus de points
const W_PARFAIT := 0.045
const W_SUPER := 0.09
const W_BIEN := 0.135
const W_TOT := 0.20          # frappe nettement trop tôt : la note visée est perdue
const W_LACHER := [0.07, 0.13, 0.20]
const NAMES := ["PARFAIT", "SUPER", "BIEN", "RATÉ"]
const CROWN_BEATS := 16.0
const RETRY := 0.4
const REPRISE := 1.5         # secondes rejouées après une pause, sans jugement
const DECOMPTE := 1.5

var main
var song: Dictionary
var song_i := 0
var diff := 1
var spb := 0.5
var approach := 1.5
var t := -3.0
var started := false
var simulated := false
var auto := false
var auto_gates := true
var paused := false
var resume_in := 0.0
var pause_sel := 0
var dead := false
var dead_t := 0.0
var finished := false
var win := 1.0
var beats: Array = []
var bi := -1                # indice du dernier temps passé
var heads: Array = []       # première note encore utile de chaque liste
var nofail := false
var rate := 1.0
var mod_mult := 1.0
var effaces := false
var fadein := false
var lamp := false
var sudden := false
var hurt := 1.0
var practice := 0            # 0 : morceau entier, sinon numéro de section à répéter
var loop_end := INF
var clair := 1.0             # clair de lune en réserve : s'use côté Lune, se recharge côté Soleil
var clair_t := 0.0
var retry := -1.0            # durée d'appui sur la touche « recommencer »
var sect_miss := 0
var charge := 1.0
var heal := 1.0
var first_note := 0.0
var regrip := -9.0
var errs: Array = []
var guided := false         # carte importée : le décor change seul, les notes restent celles de l'auteur
var tuto = null              # initiation en cours
var essai := {}              # essai depuis l'éditeur : son état, à rendre en sortant
var vside := 0
var trace := PackedInt32Array()   # touches de la partie : [dixièmes de ms, touche * 2 + enfoncée]
var rejeu := {}              # partie à revoir : {perm, touches, nom}
var rj := 0                  # prochaine touche à rejouer
var perm := [0, 1, 2, 3]
var easy := false
var tender := false          # erreurs un peu moins punies
var still := false           # piste presque droite
var scenes: Array = []
var pools: Array = [[0], [0]]     # mondes calmes, mondes forts de ce morceau
var drops: Array = []
var decor: Node2D
var roll := 0.0
var punch := 0.0
var gates: Array = []       # {t, state 0 à venir / 1 prise / 2 passée}
var segs: Array = []        # segs[segment][côté] = notes
var seg_side: Array = []
var side := 0
var pressed := [false, false, false, false]
var press_t := [-9.0, -9.0, -9.0, -9.0]
var holding := [null, null, null, null]
var score := 0
var shown_score := 0.0
var combo := 0
var max_combo := 0
var counts := [0, 0, 0, 0]
var eclats := 0
var shine := false           # le dernier PARFAIT était un ÉCLAT
var regle := 2               # règles de la partie : 1 pour revoir celles d’avant la 2.5
var back_to := -99.0         # après une pause, instant où le jugement reprend
var holds_ok := 0
var holds_broken := 0
var deltas := PackedFloat32Array()
var life := 100.0
var gauge := 0.0
var crown_until := -99.0
var moon_notes := 0
var total_hits := 0
var crowns := 0
var transits := 0
var lead := 1.0
var lead_to := 1.0
var last_beat := -99
var judge := 0
var judge_t := -9.0
var judge_early := 0
var combo_pop := 0.0
var msg := ""
var msg_t := -9.0
var section := -1
var bursts: Array = []
var sparks: Array = []
var shake := 0.0
var bend := 0.0
var fx: Node2D
var hud: Node2D            # textes, dessinés au-dessus des effets d'écran
var real := 0.0
var frame_us := 0

func setup(i: int, d: int) -> void:
	song_i = i
	diff = d
	Game.ensure(i)
	song = Game.songs[i].duplicate()     # les drops peuvent être recalés pendant la partie
	if tuto:     # ses notes arrivent étape par étape
		song.charts = {song.order[d]: {"soleil": [], "lune": []}}
		song.gates = []
	spb = 60.0 / song.bpm
	# sans bifurcation, un niveau perso se joue comme une carte importée
	guided = song.kind == "carte" or (song.kind == "perso" and song.gates.is_empty())
	easy = song.order[d] == "facile" and not guided
	tender = d < 2 if song.kind == "carte" else song.order[d] in ["facile", "normal"]
	still = easy or (song.kind == "carte" and d == 0)
	beats = song.beats
	win = 1.25 if easy else 1.0
	rate = Game.opt.rate / 100.0
	mod_mult = Game.mod_mult()
	win *= rate * (1.4 if Game.mod("EZ") else (0.7 if Game.mod("HR") else 1.0))
	hurt = 0.5 if Game.mod("EZ") else (1.4 if Game.mod("HR") else 1.0)
	effaces = Game.mod("HD")
	fadein = Game.mod("FI")
	lamp = Game.mod("FL")
	sudden = Game.mod("SD")
	practice = clampi(Game.practice, 0, song.sections.size())
	nofail = (Game.mod("NF") or practice > 0 or easy) and not sudden or tuto != null
	if Game.opt.track == 1:
		flat = true
		if not simulated:
			main.cx_to = 0.81     # l'astre se range à côté de la piste au lieu de se cacher derrière
			main.rayon_to = 0.6   # assez petit pour ne pas passer sous le score
	_plan_scenes()
	auto = Game.opt.auto
	approach = Game.approach_of(Game.opt.speed) * rate
	t = -4.0 * spb - 1.4 * rate
	Game.ensure(i)
	if Game.mod("RD"):
		perm.shuffle()
	if Game.mod("MR"):
		perm.reverse()
	if not rejeu.is_empty():
		perm = rejeu.perm
		regle = int(rejeu.get("v", 1))
		auto = false
	for g in song.gates:
		gates.append({"t": g, "state": 0})
	for s in gates.size() + 1:
		segs.append([[], []])
		heads.append([0, 0])
		seg_side.append(0)
	for k in 2:
		for n in song.charts[song.order[d]][["soleil", "lune"][k]]:
			segs[_seg(n[0])][k].append({"t": n[0], "lane": perm[int(n[1])], "dur": n[2], "state": 0, "side": k})
	var c0: Array = song.charts[song.order[d]].soleil
	var c1: Array = song.charts[song.order[d]].lune
	var total := maxf(1.0, (c0.size() + c1.size()) / (1.0 if c1.is_empty() else 2.0))
	charge = clampf(400.0 / total, 0.15, 2.6)
	heal = clampf(420.0 / total, 0.2, 1.0)
	first_note = c0[0][0] if not c0.is_empty() else 0.0
	if arrange:
		_jump(maxf(0.0, first_note - 1.0))
	if not essai.is_empty():
		nofail = true
		if essai.now > 1.0:
			_jump(essai.now - 1.5)
		if not guided and essai.side == 1:
			side = 1
			seg_side.fill(1)
			main.phase_to = 1.0
	if practice > 0:
		var q: Dictionary = song.sections[practice - 1]
		if practice < song.sections.size():
			loop_end = song.sections[practice].t
		_jump(q.t - 2.0 * rate)

## Place la partie à un instant donné ; ce qui précède est ignoré.
func _jump(at: float) -> void:
	t = minf(at, t) if at < 0.0 else at
	for s in segs:
		for sd in 2:
			for n in s[sd]:
				if n.t < at + 0.8 * rate and n.state == 0:
					n.state = 2
	for g in gates:
		if g.t < at + 0.5:
			g.state = 2

func can_skip() -> bool:
	if practice > 0 or auto or t < 0.0 or rewound() or t > first_note - 4.0 * rate:
		return false
	return gates.is_empty() or gates[0].t > first_note

func skip_intro() -> void:
	t = first_note - 2.5 * rate
	if not simulated:
		main.seek(t)
	_say("")

func offset() -> float:
	return Game.offset_of(song.id) / 1000.0

## Numéros gardés dans les niveaux enregistrés : 1, 3 et 4 étaient des mondes retirés, le jeu choisit alors à leur place.
const MONDES := {0: "Océan", 2: "Nébuleuse", 5: "Dunes", 6: "Abysses", 7: "Jardin"}
const VOYAGES := {"heure_doree": [[5, 0], [7, 2]], "maree_de_minuit": [[0, 7], [6, 2]], "totalite": [[5, 7], [2, 6]]}
## Chaque section reçoit un monde : calmes et forts ne puisent pas dans la même réserve, tirée du morceau.
func _plan_scenes() -> void:
	var h: int = absi(str(song.id).hash())
	var soft: Array = [[0, 5], [5, 7], [7, 0], [0, 7], [5, 0], [7, 5]][h % 6]
	var hard: Array = [[2, 6], [6, 2], [2, 7], [6, 7], [2, 0], [6, 5]][h / 7 % 6]
	if VOYAGES.has(song.id):
		soft = VOYAGES[song.id][0]
		hard = VOYAGES[song.id][1]
	pools = [soft, hard]
	var hi := 0
	var lo := 0
	var last := -1
	for q in song.sections:
		var k := int(q.get("monde", -1))
		if not MONDES.has(k):
			if q.intensity >= 0.85:
				k = hard[hi % hard.size()]
				hi += 1
			elif q.intensity < 0.45 or last < 0:
				k = soft[lo % soft.size()]
				lo += 1
			else:
				k = last     # une montée garde le monde où elle commence
		scenes.append(k)
		last = k
	# instants où la musique explose, préparés à l'écran juste avant
	for i in range(1, song.sections.size()):
		if song.sections[i].intensity >= 0.85 and song.sections[i - 1].intensity < 0.85:
			drops.append(song.sections[i].t)

## Une longue section voyage aussi : nouveau monde toutes les douze mesures, sauf si le niveau en impose un.
func _wander(b: int) -> void:
	if section < 0 or section >= song.sections.size() or MONDES.has(int(song.sections[section].get("monde", -1))):
		return
	var q: Dictionary = song.sections[section]
	var n := roundi((beats[b] - q.t) / spb) if b < beats.size() else 0
	var end: float = song.sections[section + 1].t if section + 1 < song.sections.size() else song.duration
	if n > 0 and n % 48 == 0 and end - t > spb * 16.0:
		var pool: Array = pools[1 if q.intensity >= 0.6 else 0]
		var k: int = pool[(n / 48 + section) % pool.size()]
		if k == main.scene_b:
			k = pool[(n / 48 + section + 1) % pool.size()]
		main.set_scene(k)

func _enter(i: int) -> void:
	var q: Dictionary = song.sections[i]
	var before: float = song.sections[i - 1].intensity if i > 0 else 0.0
	if q.name != "":
		_say(Game.t(q.name))
	if simulated:
		return
	main.intensity_to = q.intensity
	main.set_scene(scenes[i])
	if guided:
		vside = 1 if q.intensity >= 0.85 else 0
		main.phase_to = float(vside)
	if q.intensity >= 0.85:
		if before < 0.85:
			main.big_drop()
			decor.explode()
			roll = 0.11 * (1 if i % 2 == 0 else -1)
			for k in 0 if main.light() else 5:
				_firework(Vector2(randf_range(250, 1670), randf_range(120, 420)), 46)
		else:
			main.wave(Vector2(main.cx, 0.352), 1.0)
			main.zoom = 0.5 * main.force()

func _firework(at: Vector2, n: int) -> void:
	var c := main.ca.lerp(main.cb, randf()) as Color
	for i in n:
		sparks.append({"p": at, "v": Vector2.from_angle(TAU * i / n + randf() * 0.2) * randf_range(120, 620), "a": 0.0, "d": randf_range(0.7, 1.4), "c": c.lerp(Color.WHITE, randf() * 0.5)})

func _seg(x: float) -> int:
	var s := 0
	for g in gates:
		if x > g.t:
			s += 1
	return s

func _ready() -> void:
	if not simulated:
		decor = load("res://scripts/decor.gd").new()
		decor.play = self
		decor.main = main
		decor.show_behind_parent = true
		add_child(decor)
	fx = Node2D.new()
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	fx.material = m
	fx.draw.connect(_draw_fx)
	add_child(fx)
	if not simulated:
		main.music.pitch_scale = main.pitch
	hud = Node2D.new()
	hud.z_index = 110
	hud.draw.connect(_hud)
	add_child(hud)
	if not simulated:
		_load_board()
	if not simulated:
		var pa: Node2D = load("res://scripts/pause.gd").new()
		pa.play = self
		pa.main = main
		add_child(pa)
		if tuto:
			tuto.play = self
			tuto.main = main
			add_child(tuto)
		if arrange:
			var h: Node2D = load("res://scripts/hud_edit.gd").new()
			h.play = self
			h.main = main
			add_child(h)

# ------------------------------------------------ classement et points en direct
const BOARD_ROWS := 5
var rivals: Array = []       # [{nom, score}] à battre
var board_y := {}            # place affichée de chacun, pour les dépassements en douceur
var arrange := false         # démo sur laquelle on place le HUD
var shown_pp := 0.0
var pp_part := 0.0           # part de la carte déjà jouée
var pp_t := -9.0
var star := 0.0

## Une vraie partie, pas une démo, un essai, un entraînement ni une partie revue.
func ranked() -> bool:
	return not auto and practice == 0 and rejeu.is_empty() and essai.is_empty() and tuto == null

func _load_board() -> void:
	if tuto:
		return
	star = Game.star_of(song_i, diff)
	if arrange:
		for q in [["Astre", 60000], ["Nova", 31000], ["Kiwi", 14000], ["Milo", 5200], ["Vega", 1800]]:
			rivals.append({"nom": q[0], "score": q[1]})
		return
	if not ranked() or Game.hud_of("classement")[3] == 0:
		return
	_rivals([], 0)
	var key: String = Reseau.carte(song_i, diff)
	if main.board.get("key", "") == key and Time.get_ticks_msec() - main.board.t < 90000:
		_rivals(main.board.items, main.board.mine)
	elif Reseau.open():
		Reseau.after(self, Reseau.ask.bind("GET", "/v1/scores?carte=" + key.uri_encode()), func(r):
			if r.ok:
				var mine: int = int(r.d.mien.score) if r.d.get("mien") is Dictionary else 0
				main.board = {"key": key, "t": Time.get_ticks_msec(), "items": r.d.scores, "mine": mine}
				_rivals(r.d.scores, mine))

func _rivals(items: Array, mine: int) -> void:
	rivals = []
	for x in items:
		if str(x.joueur) != str(Reseau.joueur.get("id", "")):
			rivals.append({"nom": str(x.pseudo), "score": int(x.score)})
	var b := Game.best(song_i, diff)
	if not b.is_empty() and not Game.outdated(song_i, b, diff):
		mine = maxi(mine, int(b.score))
	if mine > 0:
		rivals.append({"nom": Game.t("Ton record"), "score": mine})
	rivals.sort_custom(func(a, c): return a.score > c.score)

## Part de la partie déjà jugée, sur le chemin suivi. Une tenue compte deux fois : au départ et au lâcher.
func _part() -> float:
	var left := 0
	var now := _seg(t)
	for s in range(now, segs.size()):
		var w := [0, 0]
		for k in 2:
			for n in segs[s][k]:
				if n.state == 0:
					w[k] += 2 if n.dur > 0.0 else 1
				elif n.state == 1:
					w[k] += 1
		left += w[side] if s == now else maxi(w[0], w[1])     # plus loin, le côté le plus fourni : changer de côté ne fait jamais baisser les pp
	return float(total_hits) / maxi(1, total_hits + left)

## pp gagnés jusqu'ici : ceux de la partie entière à cette précision, au prorata de ce qui est joué. Le total final est exact.
func live_pp() -> float:
	if total_hits == 0:
		return 0.0
	star = Game.star_path(song_i, diff, float(moon_notes) / total_hits)
	var ac: float = 100.0 * (counts[0] + counts[1] * 0.7 + counts[2] * 0.35) / total_hits
	return Game.pp(star, ac, counts[3] == 0 and max_combo == total_hits, Game.opt.mods, Game.opt.rate, float(eclats) / total_hits) * pp_part

var _base := Transform2D()
var _mid := 0.0              # milieu de l'élément en cours, à l'écran
## Prépare le dessin d'un élément du HUD à sa place. Faux s'il est masqué.
func _slot(id: String) -> bool:
	var q := Game.hud_of(id)
	if q[3] == 0:
		return false
	hud.draw_set_transform_matrix(_base * Transform2D(0.0, Vector2(q[2], q[2]), 0.0, Vector2(q[0], q[1])))
	_mid = q[0] + Game.HUD[id][1].x * q[2] / 2.0
	return true

## Côté où s'appuie le texte : vers le bord de l'écran le plus proche.
func _lean() -> int:
	return HORIZONTAL_ALIGNMENT_LEFT if _mid < 700.0 else HORIZONTAL_ALIGNMENT_RIGHT if _mid > 1220.0 else HORIZONTAL_ALIGNMENT_CENTER

func _edge(w: float) -> float:
	return [0.0, w / 2.0, w][_lean()]

func _draw_board(ink: Color) -> void:
	if rivals.is_empty() or not (ranked() or arrange) or not _slot("classement"):
		return
	var me := 0
	while me < rivals.size() and rivals[me].score > score:
		me += 1
	var n := rivals.size() + 1
	# le premier, puis ceux qui m'entourent
	var show := range(mini(n, BOARD_ROWS))
	if n > BOARD_ROWS and me > 2:
		var a := clampi(me - 2, 1, n - BOARD_ROWS + 1)
		show = [0] + range(a, a + BOARD_ROWS - 1)
	var seen_now := {}
	for k in show.size():
		var i: int = show[k]
		var mine: bool = i == me
		var x: Dictionary = {} if mine else rivals[i if i < me else i - 1]
		var id: String = "" if mine else x.nom
		var y: float = lerpf(board_y.get(id, float(k)), float(k), 0.16)
		seen_now[id] = y
		y = 29.0 + y * 44.0
		var c := ink if mine or i < me else _a(ink, 0.6)
		_pill(hud, Rect2(0, y - 29, 372, 40), _a(accent(), 0.34) if mine else Color(0.02, 0.02, 0.05, 0.64))
		var f: Font = Game.bold if mine else Game.light
		_text(hud, Game.bold, Vector2(44, y), str(i + 1), 24, Color("ffd166") if i == 0 else c, HORIZONTAL_ALIGNMENT_RIGHT)
		_text(hud, f, Vector2(60, y), Game.fit(f, Game.t("Toi") if mine else x.nom, 24, 170), 24, c, HORIZONTAL_ALIGNMENT_LEFT)
		_text(hud, f, Vector2(354, y), Game.thousands(roundi(shown_score) if mine else x.score), 24, c, HORIZONTAL_ALIGNMENT_RIGHT)
	board_y = seen_now

func crowned() -> bool:
	return t < crown_until

# ---------------------------------------------------------------- horloge
func _process(dt: float) -> void:
	frame_us = Time.get_ticks_usec()
	real += dt
	if retry >= 0.0 and not paused and not finished and not main.busy:
		retry += dt
		if retry >= RETRY:
			finished = true
			if essai.is_empty():
				again()
			else:
				main.test_level(essai)
			return
	if paused:
		if resume_in > 0.0:
			resume_in -= dt
			if resume_in <= 0.0:
				paused = false
				if not auto:
					for l in 4:     # touche gardée ou reprise pendant le décompte
						if holding[l] != null and Input.is_physical_key_pressed(Game.opt.binds[l]):
							pressed[l] = true
				regrip = maxf(t, back_to) + 0.45 * rate
				main.music.stream_paused = false
				if t < back_to:
					main.seek(t)
		queue_redraw()
		fx.queue_redraw()
		hud.queue_redraw()
		return
	if dead:
		dead_t += dt
		main.music.pitch_scale = maxf(0.25, 1.0 - dead_t * 0.6) * main.pitch
		main.music.volume_db = -dead_t * 16.0
		if dead_t > 1.9 and not finished:
			_finish()
	else:
		t += dt * rate
		var lat := AudioServer.get_output_latency()
		if not started and t >= (-lat - offset()) * rate:
			started = true
			main.seek(t)
		elif started and main.music.playing:
			var target: float = main.song_pos() + (AudioServer.get_time_since_last_mix() - lat - offset()) * rate
			var err := target - t
			if absf(err) > 0.06 * rate:
				t = target
			else:
				t += err * minf(1.0, dt * 6.0)
		tick(dt)
	_animate(dt)
	queue_redraw()
	fx.queue_redraw()
	hud.queue_redraw()

## Relance après une pause : la musique reprend un peu plus tôt, le temps de retrouver le rythme.
func resume() -> void:
	if resume_in > 0.0:
		return
	resume_in = DECOMPTE
	var from := maxf(t, back_to)
	if started and from > 0.2:
		back_to = from
		t = maxf(0.01, from - REPRISE * rate)
		while bi >= 0 and beats[bi] > t:
			bi -= 1

## Vrai pendant le passage rejoué après une pause : tout y est déjà jugé.
func rewound() -> bool:
	return t < back_to

func tick(dt: float) -> void:
	if not rewound():
		_moonlight()
	while bi + 1 < beats.size() and beats[bi + 1] <= t:
		bi += 1
	var b := bi if bi >= 0 else floori((t - (beats[0] if not beats.is_empty() else 0.0)) / spb)
	if b != last_beat:
		last_beat = b
		if b >= -4 and b < 0 and practice == 0 and t < 0.0:
			_sfx("tick")
			_say(str(-b))
		if not simulated and b > 0:
			_wander(b)
		if not simulated:
			main.pulse(1.0 if b % 2 == 0 else 0.7)
			punch = 1.0 if b % 4 == 0 else 0.6
			if main.intensity > 0.8 and b % 8 == 0:
				main.wave(Vector2(0.5, 0.352), 0.45)
	for i in range(song.sections.size() - 1, -1, -1):
		if t >= song.sections[i].t and not rewound():
			if section != i:
				section = i
				_enter(i)
			break
	if not simulated:
		var near := 0.0
		for x in drops:
			if t < x and t > x - 8.0 * spb:
				near = 1.0 - (x - t) / (8.0 * spb)
		main.montee_to = near * near
	if rewound():
		return
	if auto:
		_autoplay()
	if not rejeu.is_empty():
		_replay()
	_advance()
	if dead:
		return
	if crown_until > -90.0 and not crowned():
		crown_until = -99.0
		if not simulated:
			main.crown_to = 0.0
	lead = move_toward(lead, lead_to, dt * (14.0 if lead_to > lead else 9.0))
	if not simulated:
		main.set_stem(1, lead if side == 0 else 0.0)
		main.set_stem(2, lead if side == 1 else 0.0)
	if t > loop_end + 0.4 and not finished and not simulated:
		finished = true
		main.start_song(song_i, diff)
	elif t > song.duration and not finished:
		_finish()

## Réserve de clair de lune à cet instant.
func _moonlight() -> void:
	if t > 0.0 and not guided:
		var b := clampf(t - clair_t, 0.0, 0.5) / spb
		var had := clair
		clair = clampf(clair - b / 40.0 if side == 1 else clair + b / 32.0, 0.0, 1.0)
		if clair == 0.0 and had > 0.0:
			_say(Game.t("Lune éteinte, repasse au Soleil"))
	clair_t = t

## Juge tout ce qui est passé : bifurcations manquées, notes ratées, tenues finies.
func _advance() -> void:
	for g in gates:
		if g.state == 0 and t > g.t + W_BIEN * win:
			g.state = 2
			sect_miss = 0
	for s in segs.size():
		for sd in 2:
			var li: Array = segs[s][sd]
			var h: int = heads[s][sd]
			while h < li.size() and li[h].t + li[h].dur < t - 0.5 and (li[h].state >= 2 or sd != seg_side[s]):
				h += 1
			heads[s][sd] = h
	for s in segs.size():
		for n in _live(s):
			if n.t > t:
				break
			if n.state == 0 and t > n.t + W_BIEN * win:
				n.state = 3
				_judge(3, n, 0.0)
				if dead:
					return
	for l in 4:
		var n = holding[l]
		if n == null:
			continue
		if t >= n.t + n.dur:
			_end_hold(l, 0, true)
		elif not pressed[l] and t > regrip:
			_log(l, false)
			_end_hold(l, 3)     # tenue non reprise après une pause
		if dead:
			return

func _log(k: int, down: bool) -> void:
	if rejeu.is_empty() and not auto and trace.size() < 120000:
		trace.append(roundi(maxf(t, back_to) * 10000.0))
		trace.append(k * 2 + int(down))

## Refait les touches enregistrées, chacune à son instant exact.
func _replay() -> void:
	var now := t
	var a: PackedInt32Array = rejeu.touches
	while rj < a.size() and a[rj] / 10000.0 <= now and not dead:
		t = a[rj] / 10000.0
		_moonlight()
		_advance()
		if not dead:
			var skip := can_skip()
			_act(a[rj + 1] / 2, a[rj + 1] % 2 == 1)
			if skip and t > now:
				now = t     # l'intro a été passée
		rj += 2
	t = now
	_moonlight()

## Partie enregistrée, prête à envoyer : en-tête puis touches, compressées.
func replay_data() -> String:
	var h := {"v": 2, "perm": perm, "mods": Game.opt.mods.duplicate(), "vitesse": int(Game.opt.rate), "empreinte": Game.chart_print(song_i, diff)}
	var b := var_to_bytes([h, trace])
	var z := b.compress(FileAccess.COMPRESSION_DEFLATE)
	var o := PackedByteArray()
	o.resize(4)
	o.encode_u32(0, b.size())
	o.append_array(z)
	return Marshalls.raw_to_base64(o)

## Lit une partie reçue ; vide si elle est abîmée ou ne va pas avec cette carte.
static func read_replay(s: String) -> Dictionary:
	var o := Marshalls.base64_to_raw(s)
	if o.size() < 12 or o.decode_u32(0) > 2000000 or o.decode_u32(0) < 16:
		return {}
	var b := o.slice(4).decompress(o.decode_u32(0), FileAccess.COMPRESSION_DEFLATE)
	var v = bytes_to_var(b) if b.size() > 8 else null
	if not v is Array or v.size() != 2 or not v[0] is Dictionary or not v[1] is PackedInt32Array or v[1].size() % 2 != 0:
		return {}
	var h: Dictionary = v[0]
	var p = h.get("perm")
	if not p is Array or p.size() != 4 or not [0, 1, 2, 3].all(func(x): return x in p) or not h.get("mods") is Array or not h.get("vitesse") is int or not h.get("empreinte") is String:
		return {}
	if h.vitesse < 70 or h.vitesse > 150 or not h.mods.all(func(m): return m is String and Game.MODS.any(func(q): return q[0] == m) and m != "AT"):
		return {}
	for i in range(0, v[1].size(), 2):
		if v[1][i + 1] < 0 or v[1][i + 1] > 11 or v[1][i] < -200000 or v[1][i] > 72000000 or (i > 0 and v[1][i] < v[1][i - 2]):
			return {}
	return {"v": int(h.get("v", 1)) if h.get("v") is int else 1, "perm": p, "mods": h.mods, "vitesse": h.vitesse, "empreinte": h.empreinte, "touches": v[1]}

## Notes du côté actif, sans celles déjà passées.
func _live(s: int) -> Array:
	var li: Array = segs[s][seg_side[s]]
	var h: int = heads[s][seg_side[s]]
	return li.slice(h, h + 90) if li.size() > h else []

func _autoplay() -> void:
	for g in gates:
		if auto_gates and g.state == 0 and t >= g.t:
			press_gate()
	for s in segs.size():
		for n in _live(s):
			if n.t > t:
				break
			if n.state == 0:
				if holding[n.lane] != null:
					release(n.lane)
				press(n.lane)
				if n.dur <= 0.0:
					release(n.lane)
	for l in 4:
		if pressed[l] and holding[l] == null and t - press_t[l] > 0.07:
			release(l)
	if gauge >= 100.0:
		fire_crown()

# ---------------------------------------------------------------- actions
func press(l: int) -> void:
	pressed[l] = true
	press_t[l] = t
	if holding[l] != null:
		return
	var found = null
	var early = null
	for s in segs.size():
		for n in _live(s):
			if n.t > t + W_TOT * win:
				break
			if n.state == 0 and n.lane == l and n.t > t + W_BIEN * win and early == null:
				early = n
			# la première note à portée, sauf si la suivante est bien plus proche : une note oubliée ne décale pas toute une série
			if n.state == 0 and n.lane == l and absf(n.t - t) <= W_BIEN * win and (found == null or (regle >= 2 and absf(n.t - t) < absf(found.t - t) * 0.5)):
				found = n
	if found == null:
		if early != null and not rewound():
			early.state = 3
			_judge(3, early, t - early.t)
		return
	var d: float = t - found.t
	var a := absf(d) / win
	var j := 0 if a <= W_PARFAIT else (1 if a <= W_SUPER else 2)
	found.state = 2
	if found.dur > 0.0:
		found.state = 1
		holding[l] = found
	deltas.append(d / rate)
	errs.append([d / rate, real, j])
	if errs.size() > 24:
		errs.pop_front()
	_judge(j, found, d, false, a <= W_ECLAT)

func release(l: int) -> void:
	pressed[l] = false
	var n = holding[l]
	if n == null:
		return
	var e: float = (n.t + n.dur - t) / win
	_end_hold(l, 0 if e <= W_LACHER[0] else (1 if e <= W_LACHER[1] else (2 if e <= W_LACHER[2] else 3)), e <= W_ECLAT)

## Le lâcher est jugé comme une frappe ; tenir jusqu'au bout suffit pour un PARFAIT.
func _end_hold(l: int, j: int, bright := false) -> void:
	var n = holding[l]
	holding[l] = null
	n.state = 2 if j < 3 else 4
	if j < 3:
		holds_ok += 1
	else:
		holds_broken += 1
	_judge(j, n, 0.0, true, bright)

## La Lune multiplie tant qu'il reste du clair de lune ; le Soleil ne multiplie pas mais le recharge.
func side_mult() -> float:
	return moon_mult() if side == 1 else 1.0

func moon_mult() -> float:
	return 1.0 + 1.5 * clair

func _mult() -> float:
	return (1.0 + minf(combo, 100) / 100.0) * side_mult() * (2.0 if crowned() else 1.0) * mod_mult

func _judge(j: int, n: Dictionary, d: float, rel := false, bright := false) -> void:
	counts[j] += 1
	total_hits += 1
	judge = j
	shine = bright
	eclats += int(bright)
	judge_t = t
	judge_early = 0 if absf(d) < 0.025 or j == 3 else (1 if d < 0.0 else 2)
	if j == 3:
		combo = 0
		sect_miss += 1
		if side == 1:
			clair = maxf(0.0, clair - 0.12)
		lead_to = 0.0
		if not simulated:
			main.muffle_to = 0.0 if main.stems else 1.0
			main.glitch = 0.7 * main.force()
			main.aberr = maxf(main.aberr, 0.8 * main.force())
			main.heat_to = 0.0
		if not nofail:
			life -= (5.0 if tender else 6.0) * (1.4 if side == 1 else 1.0) * hurt * (0.6 if rel else 1.0)
		if sudden:
			life = 0.0
		shake = 1.0
		_sfx("miss")
		if life <= 0.0 and not dead:
			life = 0.0
			dead = true
			_sfx("echec")
			if not simulated:
				main.gris = 1.0
				main.glitch = 1.0 * main.force()
		return
	combo += 1
	max_combo = maxi(max_combo, combo)
	combo_pop = 1.0
	lead_to = 1.0
	if not simulated:
		main.muffle_to = 0.0
		main.heat_to = clampf(combo / 120.0, 0.0, 1.0)
	if n.side == 1:
		moon_notes += 1
	score += int([320 if bright and regle >= 2 else 300, 200, 100][j] * _mult())
	# le Soleil soigne et charge la Couronne ; la Lune rapporte mais soigne de moins en moins
	var care := 1.0 if guided else (1.5 if side == 0 else 0.1 + 0.9 * clair)
	life = minf(100.0, life + [1.3, 0.6, 0.0][j] * heal * care * (2.0 if crowned() else 1.0))
	if j == 2 and not nofail:
		life = maxf(1.0, life - 1.0 * hurt)
	if not crowned():
		_charge([1.0, 0.5, 0.1][j] * charge * (1.0 if guided else (1.35 if side == 0 else 0.8)))
	_burst(n.lane, [1.0, 0.7, 0.45][j])
	if combo % 50 == 0:
		_say("%d combo" % combo)
		if not simulated:
			main.wave(Vector2(0.5, 0.5), 0.9)
			for k in 3:
				_firework(Vector2(randf_range(300, 1620), randf_range(120, 400)), 34)

func _charge(v: float) -> void:
	if gauge < 100.0 and gauge + v >= 100.0:
		_sfx("pret")
		_say(Game.t("Couronne prête : ") + Game.key_label(5))
	gauge = minf(100.0, gauge + v)

func press_gate() -> void:
	for i in gates.size():
		var g = gates[i]
		if g.state == 0 and absf(g.t - t) <= W_BIEN * win:
			g.state = 1
			side = 1 - side
			for s in range(i + 1, seg_side.size()):
				seg_side[s] = side
			score += int(1000 * _mult())
			_charge(12.0)
			_sfx("lune" if side == 1 else "soleil")
			if sect_miss == 0 and combo >= 16:
				score += int(3000 * mod_mult)
				transits += 1
				_charge(10.0)
				_say(Game.t("Transit parfait +") + Game.thousands(int(3000 * mod_mult)))
			else:
				_say(Game.t("Côté Lune") if side == 1 else Game.t("Côté Soleil"))
			sect_miss = 0
			for l in 4:
				_burst(l, 1.3)
			if not simulated:
				main.phase_to = float(side)
				main.wave(Vector2(0.5, 0.84), 1.4)
				main.wave(Vector2(main.cx, 0.352), 1.0)
				main.zoom = 0.6 * main.force()
				main.aberr = 1.0 * main.force()
				roll = 0.09 * (1 if side == 1 else -1)
			return

## Pendant le décompte, ESPACE choisit le côté de départ.
func swap_start() -> void:
	side = 1 - side
	for s in seg_side.size():
		seg_side[s] = side
	_sfx("lune" if side == 1 else "soleil")
	_say(Game.t("Départ côté Lune") if side == 1 else Game.t("Départ côté Soleil"))
	if not simulated:
		main.phase_to = float(side)

func fire_crown() -> void:
	if gauge >= 100.0 and not crowned():
		gauge = 0.0
		crowns += 1
		crown_until = t + CROWN_BEATS * spb
		_sfx("couronne")
		_say(Game.t("COURONNE ×2"))
		for l in 4:
			_burst(l, 1.6)
		if not simulated:
			main.crown_to = 1.0
			main.pulse(1.6)
			main.big_drop()
			for k in 6:
				_firework(Vector2(200 + k * 304, randf_range(140, 380)), 40)

func result() -> Dictionary:
	var n: int = maxi(1, total_hits)
	var acc: float = 100.0 * (counts[0] + counts[1] * 0.7 + counts[2] * 0.35) / n
	var rk := Game.rank_of(acc)
	if dead:
		rk = "—"
	var m := 0.0
	for d in deltas:
		m += d
	return {"song": song_i, "diff": diff, "guided": guided, "score": score, "acc": acc, "rank": rk, "combo": max_combo, "counts": counts, "eclats": eclats, "dead": dead, "mods": Game.mods_text(), "mult": mod_mult, "practice": practice > 0,
		"full": counts[3] == 0 and holds_broken == 0 and not dead, "moon": 100.0 * moon_notes / n, "mean": 1000.0 * m / maxi(1, deltas.size()), "deltas": deltas,
		"auto": auto, "rejeu": rejeu.get("nom", ""), "trace": "" if auto or not rejeu.is_empty() or practice > 0 else replay_data(), "crowns": crowns, "transits": transits, "rate": int(Game.opt.rate), "modlist": Game.opt.mods.duplicate(), "holds": [holds_ok, holds_broken], "life": life, "progress": clampf(t / song.duration, 0, 1)}

func _finish() -> void:
	if tuto:
		tuto.end()
		return
	finished = true
	if not essai.is_empty():
		main.end_test(result(), essai)
	elif arrange:
		main.arrange_hud()
	elif not simulated:
		main.show_results(result())

func _input(e: InputEvent) -> void:
	if not (e is InputEventKey) or e.echo or finished or arrange:
		return
	var k: int = e.physical_keycode if e.physical_keycode != 0 else e.keycode
	if k == KEY_BACKSPACE and not Game.opt.binds.has(k):
		retry = 0.0 if e.pressed and not paused else -1.0
		return
	if not essai.is_empty() and k in [KEY_ESCAPE, KEY_F5]:
		if e.pressed and not main.busy:
			finished = true
			main.end_test(result(), essai)
		return
	if paused and resume_in > 0.0:
		var l: int = Game.opt.binds.find(k)
		if k == KEY_ESCAPE and e.pressed:
			t = maxf(t, back_to)
			_pause()
		elif l >= 0 and l < 4 and not auto:
			pressed[l] = e.pressed     # la tenue se reprend dès le décompte
		return
	if paused:
		if e.pressed:
			if k == KEY_UP or k == KEY_DOWN:
				pause_sel = posmod(pause_sel + (1 if k == KEY_DOWN else -1), 3)
				_sfx("move")
			elif k == KEY_ESCAPE:
				resume()
			elif k == KEY_ENTER or k == KEY_KP_ENTER or k == KEY_SPACE:
				pause_go()
		return
	if k == KEY_ESCAPE and e.pressed and tuto:
		tuto.end()
		return
	if k == KEY_ESCAPE and e.pressed and not dead:
		_pause()
		return
	if e.pressed and (k == KEY_F1 or k == KEY_F2):
		Game.shift_song_offset(song.id, -5 if k == KEY_F1 else 5)
		_say(Game.t("Décalage de ce morceau : %+d ms") % Game.song_offsets.get(song.id, 0))
		return
	if e.pressed and (k == KEY_F3 or k == KEY_F4):
		Game.opt.speed = clampi(Game.opt.speed + (-1 if k == KEY_F3 else 1), 1, Game.VITESSE_MAX)
		approach = Game.approach_of(Game.opt.speed) * rate
		Game.save()
		_say(Game.t("Vitesse des notes : %d") % Game.opt.speed + "   %d ms" % roundi(approach / rate * 1000.0))
		return
	if auto or dead or not rejeu.is_empty():
		return
	# la touche a été frappée pendant l’image écoulée : on la date en son milieu
	var mid := clampf((Time.get_ticks_usec() - frame_us) / 2000000.0, 0.0, 0.025)
	t += mid
	_key(k, e.pressed)
	t -= mid

func leave() -> void:
	if tuto:
		tuto.end()
	elif rejeu.is_empty():
		main.show_menu()
	else:
		main.show_online(main.online)

func again() -> void:
	if tuto:
		main.start_tuto()
	elif rejeu.is_empty():
		main.start_song(song_i, diff)
	else:
		main.start_replay(song_i, diff, rejeu)

func pause_go() -> void:
	if main.busy or resume_in > 0.0:
		return
	match pause_sel:
		0: resume()
		1: again()
		2: leave()

func _key(k: int, down: bool) -> void:
	if k == KEY_KP_ENTER:
		k = KEY_ENTER
	var l: int = Game.opt.binds.find(k)
	if rewound() and l >= 0 and l < 4 and (holding[l] != null or not down):
		pressed[l] = down     # la note tenue se reprend sans être jugée
		return
	if l >= 0:
		if l < 4 or down:
			_log(l, down)
		_act(l, down)

## Touche de voie (0 à 3), bifurcation (4) ou Couronne (5).
func _act(l: int, down: bool) -> void:
	if l < 4:
		if down:
			press(l)
		else:
			release(l)
	elif down and l == 4:
		if t < 0.0 and tuto:
			pass
		elif t < 0.0 and not guided and practice == 0:
			swap_start()
		elif can_skip():
			skip_intro()
		else:
			press_gate()
	elif down and l == 5:
		fire_crown()

func _pause() -> void:
	paused = true
	resume_in = 0.0
	retry = -1.0
	pause_sel = 0
	main.music.stream_paused = true
	if not auto:
		for l in 4:
			pressed[l] = false

func _notification(w: int) -> void:
	if w == NOTIFICATION_APPLICATION_FOCUS_OUT and main and not main.testing and not simulated and (not paused or resume_in > 0.0) and not dead and not finished and not auto and rejeu.is_empty() and essai.is_empty() and is_inside_tree():
		_pause()

func _sfx(n: String, vol := 1.0) -> void:
	if not simulated and vol >= 1.0:
		main.play_sfx(n)

func _say(s: String) -> void:
	msg = s
	msg_t = real

# ---------------------------------------------------------------- effets
func _burst(l: int, p: float) -> void:
	if simulated:
		return
	bursts.append({"l": l, "a": 0.0, "p": p, "c": note_color(l, cside())})
	if main.light():
		return
	var o := proj(l - 1.5, 0.0)
	for i in int((6 if flat else 11) * p):
		var a := randf_range(-PI * 0.92, -PI * 0.08)
		sparks.append({"p": o + Vector2(randf_range(-50, 50), 0), "v": Vector2.from_angle(a) * randf_range(180, 720) * p, "a": 0.0, "d": randf_range(0.25, 0.6), "c": note_color(l, cside())})
	if sparks.size() > 700:
		sparks = sparks.slice(sparks.size() - 700)

func _animate(dt: float) -> void:
	shown_score = lerpf(shown_score, score, 1.0 - exp(-dt * 14.0))
	combo_pop *= exp(-dt * 11.0)
	shake *= exp(-dt * 10.0)
	bend = lerpf(bend, sin(t * PI / (spb * 16.0)) * 230.0 * main.intensity * main.force() * (0.4 if still else 1.0), 1.0 - exp(-dt * 3.0))
	roll *= exp(-dt * 1.7)
	punch *= exp(-dt * 8.0)
	var mv: float = 0.0 if flat else main.force()
	if flat:
		bend = 0.0
	var sw: float = (sin(t * PI / (spb * 4.0)) * 0.016 * main.intensity + roll * cos(real * 5.0)) * mv
	var zo: float = 1.0 + (0.022 * punch * main.intensity + 0.05 * main.drop) * mv
	rotation = sw
	scale = Vector2.ONE * zo
	position = Vector2(960, 905) - (Vector2(960, 905) * zo).rotated(sw) + Vector2(sin(real * 90.0) * shake * 9.0, cos(real * 77.0) * shake * 5.0) * mv
	ripple = (10.0 + 26.0 * main.beat) * main.intensity * mv
	for b in bursts:
		b.a += dt * 3.2
	bursts = bursts.filter(func(b): return b.a < 1.0)
	for s in sparks:
		s.a += dt / s.d
		s.v = s.v * exp(-dt * 2.5) + Vector2(0, 900 * dt)
		s.p += s.v * dt
	sparks = sparks.filter(func(s): return s.a < 1.0)

# ---------------------------------------------------------------- géométrie
var ripple := 0.0
func proj(x: float, z: float) -> Vector2:
	if flat:
		return Vector2(960.0 + x * LW, HIT - maxf(z, -0.3) * TALL)
	var s := 1.0 / (1.0 + persp * maxf(z, -0.3))
	# chaque ligne est un arc : les anneaux semblent partir du soleil
	return Vector2(960.0 + x * LW * s + bend * z * absf(z), hy + (HIT - hy) * s + 30.0 * s * (1.0 - x * x * 0.25) + ripple * sin(z * 8.0 - real * 5.0) * z * s)

func z_of(s: float) -> float:
	return (1.0 / s - 1.0) / persp

func grid(ci: CanvasItem, x0: float, x1: float, z0: float, z1: float, c0: Color, c1: Color, nx := 5, nz := 1) -> void:
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for j in nz + 1:
		var v := float(j) / nz
		for i in nx + 1:
			pts.append(proj(lerpf(x0, x1, float(i) / nx), lerpf(z0, z1, v)))
			cols.append(c0.lerp(c1, v))
	for j in nz:
		for i in nx:
			var a := j * (nx + 1) + i
			idx.append_array([a, a + 1, a + nx + 1, a + 1, a + nx + 2, a + nx + 1])
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), idx, pts, cols)

## Couleur d'une voie. Sous Couronne, tout le côté actif se dore : notes, touches et éclats restent assortis.
func note_color(l: int, sd: int, ghost := false) -> Color:
	var outer := l == 0 or l == 3
	var c: Color = main.cb if sd == 1 else main.ca
	c = c.lerp(Color.WHITE, 0.84) if outer else c
	return c.lerp(Color("ffd166"), 0.55 * main.crown) if not ghost else c

func accent() -> Color:
	return (main.ca as Color).lerp(main.cb, main.phase).lerp(Color("ffd166"), main.crown)

func _a(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, a)

func _text(ci: CanvasItem, f: Font, pos: Vector2, s: String, size: int, c: Color, al := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var w := 1200.0
	var x := pos.x - (w / 2 if al == HORIZONTAL_ALIGNMENT_CENTER else (w if al == HORIZONTAL_ALIGNMENT_RIGHT else 0.0))
	if ci == hud:
		ci.draw_string_outline(f, Vector2(x, pos.y), s, al, w, size, 6 + size / 9, Color(0.02, 0.01, 0.04, 0.55 * c.a))
	ci.draw_string(f, Vector2(x, pos.y), s, al, w, size, c)

# ---------------------------------------------------------------- rendu
func _draw() -> void:
	if song.is_empty():
		return
	var ac := accent()
	if flat:
		_draw_flat(ac)
		if lamp:
			_draw_lamp()
		return
	var base := Color(0.012, 0.01, 0.022).lerp(ac, 0.05)
	grid(self, -2.0, 2.0, -0.13, 0.35, _a(base, 0.9), _a(base, 0.82), 8, 8)
	grid(self, -2.0, 2.0, 0.35, 1.25, _a(base, 0.82), _a(base, 0.0), 8, 12)
	for l in 4:
		var x := l - 2.0
		if pressed[l] or holding[l] != null:
			grid(self, x, x + 1, 0.0, 0.22, _a(note_color(l, cside()), 0.26), _a(note_color(l, cside()), 0.0), 3, 6)
	# anneaux de temps
	for b in range(maxi(bi, 0), beats.size()):
		var z: float = (beats[b] - t) / approach
		if z > 1.15:
			break
		if z > -0.12:
			var f := 1.0 - smoothstep(0.55, 1.15, z)
			grid(self, -2, 2, z, z + (0.008 if b % 4 == 0 else 0.004), _a(ac, (0.5 if b % 4 == 0 else 0.2) * f), _a(ac, 0.0), 8)
	for i in 3:
		grid(self, i - 1.0 - 0.008, i - 1.0 + 0.008, 0.0, 0.9, _a(Color.WHITE, 0.16), _a(Color.WHITE, 0.0), 1, 8)
	_rail(-2.12, life / 100.0, Color("ff4d5e") if life < 30 else Color("fff0d6").lerp(Color("e9fbff"), main.phase))
	_rail(2.12, (crown_until - t) / (CROWN_BEATS * spb) if crowned() else gauge / 100.0, Color(1.7, 1.15, 0.4) if gauge >= 100 or crowned() else Color("ffc145"))
	# récepteurs
	for l in 4:
		var x := l - 1.5
		var c := note_color(l, cside())
		var k := 1.0 if pressed[l] else 0.0
		grid(self, x - 0.45, x + 0.45, -0.026, 0.026, _a(c, 0.16 + 0.5 * k), _a(c, 0.10 + 0.4 * k))
		grid(self, x - 0.45, x + 0.45, 0.024, 0.031, _a(c, 0.95), _a(c, 0.95))
		grid(self, x - 0.45, x + 0.45, -0.031, -0.024, _a(c, 0.95), _a(c, 0.95))
		_text(self, Game.bold, proj(x, -0.062) + Vector2(0, 14), Game.key_label(l), 26, _a(c, 0.75))
	_draw_gates()
	_draw_notes()
	if lamp:
		_draw_lamp()

func _draw_lamp() -> void:
	# mod Lampe : seule la zone proche des récepteurs est éclairée
	var dk := Color(0.0, 0.0, 0.01, 0.97)
	var y0 := proj(0.0, LAMPE[1] * rate / approach).y
	var y1 := proj(0.0, LAMPE[0] * rate / approach).y
	draw_rect(Rect2(-300, -400, 2520, y0 + 400), dk)
	draw_polygon(PackedVector2Array([Vector2(-300, y0), Vector2(2220, y0), Vector2(2220, y1), Vector2(-300, y1)]), PackedColorArray([dk, dk, Color(0, 0, 0, 0), Color(0, 0, 0, 0)]))

func cside() -> int:
	return vside if guided else side

func _rail(x: float, v: float, c: Color) -> void:
	var s1 := 0.34
	grid(self, x - 0.05, x + 0.05, 0.0, z_of(s1), _a(Color.WHITE, 0.10), _a(Color.WHITE, 0.03), 1, 10)
	if v > 0.004:
		grid(self, x - 0.05, x + 0.05, 0.0, z_of(lerpf(1.0, s1, clampf(v, 0, 1))), _a(c, 1.0), _a(c, 0.75), 1, 12)

func _draw_gates() -> void:
	for g in gates:
		var z: float = (g.t - t) / approach
		if z < -0.12 or z > 1.1 or g.state == 1:
			continue
		var to_moon := side == 0
		var c := (main.cb as Color) if to_moon else (main.ca as Color)
		var f := (1.0 - smoothstep(0.8, 1.1, z)) * (1.0 if g.state == 0 else 0.3)
		grid(self, -2.0, 2.0, z - 0.028, z + 0.028, _a(c, 0.75 * f), _a(c, 0.35 * f), 12)
		grid(self, -2.0, 2.0, z + 0.028, z + 0.036, _a(c * 1.7, f), _a(c * 1.7, f), 12)
		var s := 1.0 / (1.0 + persp * maxf(z, -0.1))
		_text(self, Game.bold, proj(0, z) + Vector2(0, 9 * s), Game.key_label(4).to_upper(), int(34 * s) + 4, _a(Color(0.02, 0.03, 0.05), f))
		_text(self, Game.bold, proj(0, z + 0.05) + Vector2(0, -14 * s), Game.t("LUNE ×%s") % ("%.1f" % moon_mult()).replace(".0", "").replace(".", Game.dot()) if to_moon else Game.t("RETOUR AU SOLEIL"), int(30 * s) + 6, _a(c, f))

func _draw_notes() -> void:
	for s in range(segs.size() - 1, -1, -1):
		var other_visible: bool = s > 0 and gates[s - 1].state == 0
		for sd in 2:
			var ghost: bool = sd != seg_side[s]
			if ghost and not other_visible:
				continue
			var list: Array = segs[s][sd]
			var e: int = heads[s][sd]
			while e < list.size() and list[e].t < t + approach * 1.12:
				e += 1
			for i in range(e - 1, heads[s][sd] - 1, -1):
				_note(list[i], ghost)

# instants, en secondes avant la frappe, où les modificateurs cachent les notes : les mêmes à toute vitesse de défilement
const CACHE := [0.33, 0.60]      # disparaît de 0,60 à 0,33
const APPARITION := [0.50, 0.75] # apparaît de 0,75 à 0,50
const LAMPE := [0.36, 0.58]

## Visibilité d'une note à la profondeur z, selon les modificateurs.
func seen(z: float) -> float:
	var span := approach / rate
	var s := z * span
	var v := 1.0
	if effaces:
		# à très grande vitesse de défilement, la note garde un instant pour être lue
		var h := minf(CACHE[0], span * 0.42)
		v *= smoothstep(h, h + minf(CACHE[1] - CACHE[0], span * 0.3), s)
	if fadein:
		v *= 1.0 - smoothstep(APPARITION[0], APPARITION[1], s)
	if lamp:
		v *= 1.0 - smoothstep(LAMPE[0], LAMPE[1], s)
	return v

func _note(n: Dictionary, ghost: bool) -> void:
	if flat:
		_note_flat(n, ghost)
		return
	var z: float = (n.t - t) / approach
	var ze: float = (n.t + n.dur - t) / approach
	if z > 1.12 or ze < -0.16 or n.state == 2:
		return
	var c := note_color(n.lane, vside if guided else n.side, ghost)
	var x: float = n.lane - 1.5
	var dim := 0.16 if ghost else (0.25 if n.state >= 3 else 1.0)
	var al := (1.0 - smoothstep(0.75, 1.12, z)) * dim * seen(z)
	if n.dur > 0.0:
		var a := maxf(z, 0.0) if n.state == 1 else z
		var e := minf(ze, 1.12)
		if lamp or fadein:
			e = minf(e, (LAMPE[1] if lamp else APPARITION[1]) * rate / approach)
		if e > a:
			var k := 0.75 if n.state == 1 else 0.42
			var af := (1.0 - smoothstep(0.75, 1.12, e)) * dim * seen(e)
			var aa := (1.0 - smoothstep(0.75, 1.12, a)) * dim * seen(a)
			# une tenue a un corps plein, deux bords nets et un bout fermé : rien d'autre à l'écran n'y ressemble
			grid(self, x - 0.27, x + 0.27, a, e, _a(c, k * aa), _a(c, k * af), 2, 10)
			for sd in [-0.27, 0.235]:
				grid(self, x + sd, x + sd + 0.035, a, e, _a(c.lerp(Color.WHITE, 0.35), 0.95 * aa), _a(c.lerp(Color.WHITE, 0.35), 0.95 * af), 1, 10)
			grid(self, x - 0.27, x + 0.27, e - 0.016, e, _a(c.lerp(Color.WHITE, 0.35), af), _a(c.lerp(Color.WHITE, 0.35), af), 2)
	if n.state == 1 or z < -0.15:
		return
	var h := note_h
	grid(self, x - 0.44, x + 0.44, z - h - 0.012, z - h, _a(c.darkened(0.65), al), _a(c.darkened(0.55), al))
	grid(self, x - 0.44, x + 0.44, z - h, z + h, _a(c, al), _a(c.darkened(0.12), al))
	if not ghost:
		var hi := c.lerp(Color.WHITE, 0.6) * 1.25
		grid(self, x - 0.44, x + 0.44, z + h - 0.008, z + h, _a(hi, al), _a(hi, al))

## Traînée d'une note simple : une flamme qui s'effile en pointe, jamais un ruban.
func _flame(x: float, z0: float, z1: float, w: float, c: Color) -> void:
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for j in 9:
		var v := j / 8.0
		var half := w * pow(1.0 - v, 1.5)
		var a := c.a * pow(1.0 - v, 1.3)
		var z := lerpf(z0, z1, v)
		var sway := 0.05 * v * sin(real * 7.0 + x * 3.0 - v * 4.0)
		for q in [[-1.0, 0.0], [0.0, 1.0], [1.0, 0.0]]:
			pts.append(proj(x + sway + half * q[0], z))
			cols.append(_a(c, a * q[1]))
		if j > 0:
			var k := j * 3
			for i in 2:
				idx.append_array([k + i - 3, k + i - 2, k + i, k + i - 2, k + i + 1, k + i])
	RenderingServer.canvas_item_add_triangle_array(fx.get_canvas_item(), idx, pts, cols)

func _draw_fx() -> void:
	if flat:
		_draw_fx_flat()
		return
	# lueur et traînée des notes
	for s in segs.size():
		for n in _live(s):
			var z: float = (n.t - t) / approach
			if z > 0.95:
				break
			if n.state != 0 or z < -0.1 or effaces or fadein or lamp:
				continue
			var c := note_color(n.lane, cside())
			var x: float = n.lane - 1.5
			var f := 1.0 - smoothstep(0.6, 0.95, z)
			grid(fx, x - 0.62, x + 0.62, z - 0.065, z + 0.065, _a(c, (0.05 + 0.08 * main.beat) * f), _a(c, 0.03 * f), 2)
			if main.heat > 0.05 and n.dur <= 0.0 and not main.light():
				_flame(x, z + 0.02, z + 0.05 + 0.10 * main.heat, 0.30, _a(c, 0.55 * main.heat * f))
	for b in bursts:
		var k: float = 1.0 - b.a
		var x: float = b.l - 1.5
		var w: float = 0.45 + b.a * 0.35 * b.p
		grid(fx, x - w, x + w, -0.03 - b.a * 0.05, 0.03 + b.a * 0.05, _a(b.c * 1.5, k * k * 0.8 * b.p), _a(b.c * 1.5, k * k * 0.8 * b.p), 6)
		var o := proj(x, 0.0)
		var el := PackedVector2Array()
		for q in 25:
			el.append(o + Vector2(cos(TAU * q / 24.0) * (50.0 + 170.0 * b.a * b.p), sin(TAU * q / 24.0) * (16.0 + 62.0 * b.a * b.p)))
		fx.draw_polyline(el, _a(b.c * 1.5, k * k), 1.0 + 5.0 * k)
		_flame(x, 0.0, 0.20 * b.p, 0.42 * k, _a(b.c, k * 0.6))
	for l in 4:
		if holding[l] != null:
			var c := note_color(l, cside())
			var q := 0.55 + 0.3 * sin(real * 40.0)
			grid(fx, l - 1.98, l - 1.02, -0.05, 0.05, _a(c * 1.4, q), _a(c * 1.4, q))
			if randf() < 0.5:
				sparks.append({"p": proj(l - 1.5 + randf_range(-0.4, 0.4), 0), "v": Vector2(randf_range(-120, 120), randf_range(-500, -150)), "a": 0.0, "d": 0.4, "c": c})
	for s in sparks:
		var k: float = 1.0 - s.a
		fx.draw_line(s.p, s.p - s.v * 0.022, _a(s.c * 1.6, k), 1.0 + 3.0 * k)

# ---------------------------------------------------------------- piste de lecture
# Vue de face, tout droit : rien ne rétrécit, rien ne penche, et une note se reconnaît à sa seule forme.
const TALL := 900.0          # pixels parcourus pendant le temps d'approche
const EDGE := 704.0          # bord gauche de la piste
const HALF := 17.0           # demi-hauteur d'une note
var sb := StyleBoxFlat.new()

## Gélule aux bords lissés, avec bordure et halo au choix.
func _pill(ci: CanvasItem, r: Rect2, c: Color, edge := 0, ec := Color.TRANSPARENT, glow := 0) -> void:
	sb.set_corner_radius_all(int(minf(r.size.x, r.size.y) * 0.5))
	sb.bg_color = c
	sb.set_border_width_all(edge)
	sb.border_color = ec
	sb.shadow_size = glow
	sb.shadow_color = _a(ec if edge > 0 else c, 0.30 * maxf(ec.a, c.a)) if glow > 0 else Color.TRANSPARENT
	sb.draw(ci.get_canvas_item(), r)

func _shade(r: Rect2, c: Array) -> void:     # haut gauche, haut droite, bas droite, bas gauche
	draw_polygon(PackedVector2Array([r.position, r.position + Vector2(r.size.x, 0), r.end, r.position + Vector2(0, r.size.y)]), PackedColorArray(c))

func _lane(l: int) -> float:
	return EDGE + LW * (l + 0.5)

func _draw_flat(ac: Color) -> void:
	var base := Color(0.016, 0.014, 0.030).lerp(ac, 0.030)
	var w := LW * 4.0
	var hi := _a(base, 0.80)
	var lo := _a(base, 0.95)
	var no := _a(base, 0.0)
	_shade(Rect2(EDGE, -60, w, 1200), [hi, hi, lo, lo])
	_shade(Rect2(EDGE - 90, -60, 90, 1200), [no, _a(base, 0.45), _a(base, 0.60), no])
	_shade(Rect2(EDGE + w, -60, 90, 1200), [_a(base, 0.45), no, no, _a(base, 0.60)])
	# une mesure se devine, un temps se sent à peine
	for b in range(maxi(bi, 0), beats.size()):
		var z: float = (beats[b] - t) / approach
		if z > 1.1:
			break
		if z > -0.2:
			draw_rect(Rect2(EDGE, HIT - z * TALL - 1.0, w, 2.0), _a(ac.lerp(Color.WHITE, 0.3), 0.16 if b % 4 == 0 else 0.05))
	for i in range(1, 4):
		draw_rect(Rect2(EDGE + LW * i - 0.5, -60, 1, 1200), Color(1, 1, 1, 0.055))
	for l in 4:
		if pressed[l] or holding[l] != null:
			var c := note_color(l, cside())
			_shade(Rect2(EDGE + LW * l, HIT - 230.0, LW, 230.0), [_a(c, 0.0), _a(c, 0.0), _a(c, 0.15), _a(c, 0.15)])
	# vie à gauche, Couronne à droite
	var ink := Color("fff0d6").lerp(Color("e9fbff"), main.phase)
	_gauge(EDGE - 24.0, life / 100.0, Color("ff4d5e") if life < 30 else ink)
	_gauge(EDGE + w + 16.0, (crown_until - t) / (CROWN_BEATS * spb) if crowned() else gauge / 100.0, Color("ffd166") if gauge >= 100 or crowned() else Color("e0a63c"))
	for l in 4:
		var c := note_color(l, cside())
		var x := _lane(l)
		var on: bool = pressed[l]
		_pill(self, Rect2(x - 58, HIT - HALF - 2, 116, HALF * 2 + 4), _a(c, 0.42 if on else 0.07), 3, _a(c, 1.0 if on else 0.80))
		_text(self, Game.bold, Vector2(x, HIT + 64), Game.key_label(l), 26, _a(c, 0.95 if on else 0.55))
	_draw_gates_flat()
	_draw_notes()

func _gauge(x: float, v: float, c: Color) -> void:
	var h := 520.0
	_pill(self, Rect2(x, HIT - h, 8, h), Color(1, 1, 1, 0.09))
	v = clampf(v, 0.0, 1.0)
	if v > 0.004:
		_pill(self, Rect2(x, HIT - maxf(8.0, h * v), 8, maxf(8.0, h * v)), c)

func _draw_gates_flat() -> void:
	for g in gates:
		var z: float = (g.t - t) / approach
		if z < -0.12 or z > 1.1 or g.state == 1:
			continue
		var to_moon := side == 0
		var c := (main.cb as Color) if to_moon else (main.ca as Color)
		var f := (1.0 - smoothstep(0.95, 1.1, z)) * (1.0 if g.state == 0 else 0.3)
		var y := HIT - z * TALL
		_pill(self, Rect2(EDGE + 6, y - 20, LW * 4 - 12, 40), _a(c, 0.92 * f))
		_text(self, Game.bold, Vector2(960, y + 10), Game.key_label(4).to_upper(), 28, _a(Color(0.02, 0.03, 0.05), f))
		_text(self, Game.bold, Vector2(960, y - 34), Game.t("LUNE ×%s") % ("%.1f" % moon_mult()).replace(".0", "").replace(".", Game.dot()) if to_moon else Game.t("RETOUR AU SOLEIL"), 26, _a(c, f))

func _note_flat(n: Dictionary, ghost: bool) -> void:
	var z: float = (n.t - t) / approach
	var ze: float = (n.t + n.dur - t) / approach
	if z > 1.12 or ze < -0.2 or n.state == 2:
		return
	var c := note_color(n.lane, vside if guided else n.side, ghost)
	var x := _lane(n.lane)
	var dim := 0.14 if ghost else (0.25 if n.state >= 3 else 1.0)
	var al := (1.0 - smoothstep(1.0, 1.1, z)) * dim * seen(z)
	if n.dur > 0.0:
		var a := maxf(z, 0.0) if n.state == 1 else z
		var y0 := HIT - minf(ze, 1.2) * TALL
		var y1 := HIT - a * TALL
		var k := 0.62 if n.state == 1 else 0.30
		if effaces or fadein or lamp:     # le corps se cache par morceaux, comme les notes
			var e := minf(ze, 1.12)
			for i in 12:
				var za := lerpf(a, e, i / 12.0)
				var zb := lerpf(a, e, (i + 1) / 12.0)
				grid(self, n.lane - 1.5 - 0.24, n.lane - 1.5 + 0.24, za, zb, _a(c, (k + 0.2) * dim * seen(za)), _a(c, (k + 0.2) * dim * seen(zb)), 1)
		elif y1 - y0 > 1.0:
			_pill(self, Rect2(x - 31, y0, 62, y1 - y0), _a(c, k * dim), 4, _a(c, 0.95 * dim))
	if n.state == 1 or z < -0.2 or al < 0.01:
		return
	var y := HIT - z * TALL
	_pill(self, Rect2(x - 56, y - HALF, 112, HALF * 2), _a(c, al), 2, _a(c.darkened(0.55), al))
	if not ghost:
		_pill(self, Rect2(x - 42, y - HALF + 6, 84, 6), _a(c.lerp(Color.WHITE, 0.75), 0.75 * al))

## Une frappe : la gélule s'ouvre et s'efface. Rien ne part vers le haut, où arrivent les notes.
func _draw_fx_flat() -> void:
	for b in bursts:
		var k: float = 1.0 - b.a
		var x := _lane(b.l)
		var g: float = 15.0 * (1.0 - k * k) * b.p
		_pill(fx, Rect2(x - 58 - g, HIT - HALF - 2 - g * 0.6, 116 + 2 * g, HALF * 2 + 4 + g * 1.2), _a(b.c, 0.40 * k * k), 3, _a(b.c, k))
	for l in 4:
		if holding[l] != null:
			var c := note_color(l, cside())
			_pill(fx, Rect2(_lane(l) - 58, HIT - HALF - 2, 116, HALF * 2 + 4), _a(c, 0.45), 3, _a(c.lerp(Color.WHITE, 0.4), 0.95), 12 + int(5.0 * sin(real * 9.0)))
	for s in sparks:
		var k: float = 1.0 - s.a
		fx.draw_line(s.p, s.p - s.v * 0.012, _a(s.c, k * 0.8), 1.0 + 2.0 * k)

func _plate(c: Vector2, r: Vector2) -> void:
	var pts := PackedVector2Array([c])
	var cols := PackedColorArray([Color(0.01, 0.0, 0.02, 0.72)])
	var idx := PackedInt32Array()
	for i in 33:
		for k in 2:
			pts.append(c + Vector2(cos(TAU * i / 32.0), sin(TAU * i / 32.0)) * r * [0.55, 1.0][k])
			cols.append(Color(0.01, 0.0, 0.02, [0.62, 0.0][k]))
		if i > 0:
			var a := 1 + i * 2
			idx.append_array([0, a - 2, a, a - 2, a - 1, a, a - 1, a + 1, a])
	RenderingServer.canvas_item_add_triangle_array(hud.get_canvas_item(), idx, pts, cols)

## Réserve de clair de lune : un petit astre plein, qui décroît côté Lune et se remplit côté Soleil.
func _moon(ink: Color) -> void:
	var c := Vector2(65, 50)
	var r := 40.0
	var low := side == 1 and clair < 0.3
	var col: Color = Color("ff6a78") if low and fmod(real, 0.5) < 0.25 else (main.cb as Color).lerp(Color.WHITE, 0.35)
	hud.draw_circle(c, r + 5.0, Color(0.02, 0.02, 0.05, 0.62), true, -1.0, true)
	hud.draw_arc(c, r, 0.0, TAU, 48, _a(col, 0.45), 2.0, true)
	if clair > 0.01:
		var pts := PackedVector2Array()
		for i in 25:     # le bord éclairé, puis la limite de l'ombre
			var a := -PI / 2.0 + PI * i / 24.0
			pts.append(c + Vector2(cos(a), sin(a)) * r)
		for i in range(1, 24):
			var a := PI / 2.0 - PI * i / 24.0
			pts.append(c + Vector2(cos(a) * (1.0 - 2.0 * clair), sin(a)) * r)
		hud.draw_colored_polygon(pts, _a(col, 1.0 if side == 1 else 0.7))
	_text(hud, Game.bold, Vector2(c.x, 126), "×" + ("%.1f" % moon_mult()).replace(".", Game.dot()), 26, _a(ink, 1.0 if side == 1 else 0.7))

func _hud() -> void:
	_base = get_transform().affine_inverse()
	var ink := Color("fff4e6").lerp(Color("eafcff"), main.phase)
	if _slot("score"):
		_text(hud, Game.bold, Vector2(_edge(400), 56), Game.thousands(roundi(shown_score)), 68, ink, _lean())
	if _slot("precis"):
		var ac: float = 100.0 * (counts[0] + counts[1] * 0.7 + counts[2] * 0.35) / maxi(1, total_hits)
		var at_s: String = (Game.t("%.2f %%") % ac).replace(".", Game.dot()) if total_hits > 0 else Game.t("100 %")
		var rk := Game.rank_of(ac) if total_hits > 0 else "S"
		var wa := Game.light.get_string_size(at_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
		var wr := Game.bold.get_string_size(rk, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x + 16.0
		var x0: float = (230.0 - wa - wr) * [0.0, 0.5, 1.0][_lean()]
		_text(hud, Game.bold, Vector2(x0, 31), rk, 34, Game.rank_color(rk), HORIZONTAL_ALIGNMENT_LEFT)
		_text(hud, Game.light, Vector2(x0 + wr, 30), at_s, 30, _a(ink, 0.75), HORIZONTAL_ALIGNMENT_LEFT)
	if star > 0.0 and practice == 0 and essai.is_empty() and _slot("pp"):
		if real - pp_t > 0.2 or real < pp_t:
			pp_t = real
			pp_part = _part()
		shown_pp = lerpf(shown_pp, live_pp(), 0.12)
		var counted := Game.gives_pp(song_i, diff)
		_text(hud, Game.bold, Vector2(_edge(230), 42), "%d pp" % roundi(shown_pp), 46, ink, _lean())
		if not counted:
			_text(hud, Game.light, Vector2(_edge(230), 66), Game.t("hors classement"), 20, _a(ink, 0.7), _lean())
	_draw_board(ink)
	var mu := side_mult() * (2.0 if crowned() else 1.0)
	if (mu > 1.0 or arrange) and _slot("mult"):
		_text(hud, Game.bold, Vector2(_edge(160), 40), "×" + ("%.1f" % mu).replace(".0", "").replace(".", Game.dot()), 44, accent(), _lean())
	if _slot("titre"):
		var ln := _lean()
		_text(hud, Game.bold, Vector2(_edge(640), 40), Game.fit(Game.bold, song.title, 40, 640), 40, ink, ln)
		_text(hud, Game.light, Vector2(_edge(640), 78), Game.fit(Game.light, Game.diff_name(song_i, diff), 26, 560) + (Game.t("   Essai, Échap pour revenir") if not essai.is_empty() else "") + (Game.t("   Démo") if auto and not arrange else "") + (Game.t("   Partie de %s") % rejeu.nom if not rejeu.is_empty() else "") + (Game.t("   Entraînement") if practice > 0 else ""), 26, _a(ink, 0.7), ln)
		var mt := Game.mods_text()
		if mt != "":
			_text(hud, Game.bold, Vector2(_edge(640), 116), "%s   ×%s" % [mt, ("%.2f" % mod_mult).replace(".", Game.dot())], 26, accent(), ln)
	if not guided and _slot("lune"):
		_moon(ink)
	hud.draw_set_transform_matrix(_base)
	hud.draw_rect(Rect2(0, 0, 1920, 5), _a(Color.WHITE, 0.08))
	hud.draw_rect(Rect2(0, 0, 1920 * clampf(t / song.duration, 0, 1), 5), accent())
	_text(hud, Game.light, Vector2(EDGE - 12 if flat else 640.0, 970 if flat else 985), Game.t("Vie"), 24, _a(ink, 0.7), HORIZONTAL_ALIGNMENT_RIGHT)
	_text(hud, Game.bold if gauge >= 100 else Game.light, Vector2(EDGE + LW * 4 + 12 if flat else 1280.0, 970 if flat else 985), Game.key_label(5) + Game.t(" : Couronne !") if gauge >= 100 else Game.t("Couronne"), 24, Color("ffd166") if gauge >= 100 else _a(ink, 0.7), HORIZONTAL_ALIGNMENT_LEFT)
	# combo et jugement : hors du chemin des notes, sur un fond sombre
	var at := Vector2(160, 96)
	var seen := _slot("combo")
	var ja := (t - judge_t) / rate
	if paused:
		ja = 9.0
	if seen and not flat and not paused and (combo >= 5 or (ja < 0.45 and total_hits > 0)):
		_plate(at + Vector2(0, 6), Vector2(230, 105))
	if seen and combo >= 5 and not paused:
		_text(hud, Game.bold, at, str(combo), int(108 + 10 * combo_pop if flat else 84 + 14 * combo_pop + 20 * main.heat), _a(ink.lerp(accent(), 0.5 * main.heat), 0.95))
	if ja < 0.45 and total_hits > 0 and _slot("jugement"):
		var c: Color = [Color("ffd166"), accent().lerp(Color.WHITE, 0.3), ink, Color("ff6a78")][judge]
		if judge == 0 and not shine:
			c = c.lerp(ink, 0.45)
		var al := 1.0 - smoothstep(0.25, 0.45, ja)
		var nm := Game.t("ÉCLAT" if shine else NAMES[judge])
		var when: String = "" if shine or judge_early == 0 else Game.t("tôt") if judge_early == 1 else Game.t("tard")
		var wn := Game.bold.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x
		var ww := Game.light.get_string_size(when, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x + 14.0 if when != "" else 0.0
		var y := 38.0 - 8.0 * exp(-ja * 18.0)
		_text(hud, Game.bold, Vector2(160.0 - (wn + ww) / 2.0, y), nm, 36, _a(c, al), HORIZONTAL_ALIGNMENT_LEFT)
		if when != "":
			_text(hud, Game.light, Vector2(160.0 - (wn + ww) / 2.0 + wn + 14.0, y), when, 28, _a(ink, al), HORIZONTAL_ALIGNMENT_LEFT)
	# barre d'écart : tôt à gauche, tard à droite
	if _slot("ecart"):
		var ex := 256.0
		var ey := 13.0
		hud.draw_rect(Rect2(ex - 256, ey - 4, 512, 8), Color(0, 0, 0, 0.55))
		hud.draw_rect(Rect2(ex - 85, ey - 4, 171, 8), _a(accent(), 0.4))
		hud.draw_rect(Rect2(ex - 38, ey - 4, 76, 8), _a(Color("ffd166"), 0.55))
		hud.draw_rect(Rect2(ex - 1.5, ey - 12, 3, 24), _a(ink, 0.9))
		for q in errs:
			var f: float = 1.0 - (real - q[1]) / 4.0
			if f > 0.0:
				hud.draw_rect(Rect2(ex + clampf(q[0] / 0.135, -1.0, 1.0) * 256.0 - 2.0, ey - 9, 4, 18), _a([Color("ffd166"), accent(), Color("ff6a78")][q[2]], f * 0.9))
	hud.draw_set_transform_matrix(_base)
	if retry > 0.08 and not finished:
		_plate(Vector2(960, 640), Vector2(420, 110))
		_text(hud, Game.bold, Vector2(960, 650), Game.t("Recommencer"), 48, ink)
		hud.draw_rect(Rect2(810, 672, 300 * minf(1.0, retry / RETRY), 6), accent())
	elif can_skip():
		_text(hud, Game.bold, Vector2(960, 640), Game.key_label(4) + Game.t(" : passer l’intro"), 34, _a(ink, 0.85))
	var ma := real - msg_t
	if arrange and (ma > 1.0 or msg == ""):
		msg = Game.t("Message")
		ma = 0.6
	if ma < 1.5 and msg != "" and _slot("message"):
		var al := minf(ma * 9.0, 1.0) * (1.0 - smoothstep(1.0, 1.5, ma))
		var big := msg == "DROP" or msg.begins_with(Game.t("COURONNE"))
		var sz := int((120.0 if big else 64.0) * (1.0 + 0.9 * exp(-ma * 14.0)))
		var mp := Vector2(220, 70)
		if flat:     # jamais par-dessus les notes
			sz = 64 if big else 44
			mp = Vector2(220, 60)
			sz = mini(sz, int(sz * 430.0 / maxf(1.0, Game.bold.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x)))
		var off := 22.0 * exp(-ma * 7.0) + (3.0 if big else 0.0)
		_text(hud, Game.bold, mp - Vector2(off, 0), msg, sz, _a(main.ca, al * 0.6))
		_text(hud, Game.bold, mp + Vector2(off, 0), msg, sz, _a(main.cb, al * 0.6))
		_text(hud, Game.bold, mp, msg, sz, _a(ink, al))
		hud.draw_set_transform_matrix(_base)
	if t < 0.0 and practice == 0 and tuto == null:
		_text(hud, Game.light, Vector2(960, 600), Game.t("Joue avec   %s  %s  %s  %s") % [Game.key_label(0), Game.key_label(1), Game.key_label(2), Game.key_label(3)], 34, ink)
		_text(hud, Game.light, Vector2(960, 1026 if flat else 646), Game.t("Carte de %s") % song.mapper if guided and song.mapper != "" else ("" if guided else Game.key_label(4) + (Game.t(" : partir côté Lune") if side == 0 else Game.t(" : partir côté Soleil")) + Game.t(". La Lune multiplie puis s’éteint, le Soleil la recharge")), 28, _a(ink, 0.8))
	if life < 30 and not nofail:
		hud.draw_rect(Rect2(0, 0, 1920, 1080), Color(0.8, 0.02, 0.06, 0.10 + 0.05 * sin(real * 8.0)))
	if dead:
		hud.draw_rect(Rect2(0, 0, 1920, 1080), Color(0.02, 0.0, 0.02, minf(dead_t * 0.7, 0.85)))
		_text(hud, Game.bold, Vector2(960, 540), Game.t("EXTINCTION"), 110, _a(ink, minf(dead_t, 1.0)))
	if paused and resume_in > 0.0:
		_plate(Vector2(960, 545), Vector2(420, 190))
		_text(hud, Game.bold, Vector2(960, 580), str(ceili(resume_in / DECOMPTE * 3.0)), 120, ink)
		if holding.any(func(h): return h != null):
			_text(hud, Game.light, Vector2(960, 640), Game.t("Reprends ta note tenue"), 34, ink)
