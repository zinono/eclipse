extends Node2D
## Initiation : quatre gestes, un par un, sur une vraie piste. Une étape manquee recommence, on ne peut pas perdre.
const ETAPES := [
	["Frappe", "Appuie quand la note arrive sur sa touche"],
	["Tiens", "Une note longue : garde la touche enfoncée jusqu’au bout"],
	["Change de côté", "Sur la barre, appuie sur %s. La Lune multiplie tes points, mais sa réserve se vide. Le Soleil la recharge."],
	["Couronne", "Elle se remplit quand tu joues juste. Appuie sur %s : points doublés un moment !"]]
var play
var main
var etape := -1
var notes: Array = []        # notes de l'étape en cours
var gate := {}               # première bifurcation de l'étape
var crowns := 0
var fin := 0.0               # instant où l'étape se juge
var bravo := -9.0            # moment du dernier succès, pour l'afficher
var manque := false
var suite := -1              # étape à lancer après le mot de félicitations
var suite_t := 0.0

func _ready() -> void:
	top_level = true
	z_index = 115

func text(k: int) -> String:
	var s := Game.t(ETAPES[k][1])
	return s % Game.key_label(k + 2) if s.contains("%s") else s

func _note(b: float, l: int, d := 0.0) -> void:
	var n := {"t": b * play.spb, "lane": l, "dur": d * play.spb, "state": 0, "side": 1 if not gate.is_empty() else play.side}
	notes.append(n)
	play.segs[-1][n.side].append(n)

func _gate(b: float) -> Dictionary:
	var g := {"t": b * play.spb, "state": 0}
	play.gates.append(g)
	play.segs.append([[], []])
	play.heads.append([0, 0])
	play.seg_side.append(play.side)
	return g

func begin(k: int) -> void:
	etape = k
	suite = -1
	notes = []
	gate = {}
	crowns = play.crowns
	if play.t > play.song.duration - 28.0 * play.spb:     # la musique va finir : elle repart plus tôt
		play.gates = []
		play.segs = [[[], []]]
		play.heads = [[0, 0]]
		play.seg_side = [play.side]
		play.bi = -1
		play.t = 8.0 * play.spb
		play.clair_t = play.t
		if not play.simulated:
			main.seek(play.t)
	var b := ceilf((play.t / play.spb + 4.0) / 4.0) * 4.0
	match k:
		0:
			for i in 4:
				_note(b + i * 2, i)
			for i in 6:
				_note(b + 8 + i, [0, 2, 1, 3, 1, 2][i])
			fin = b + 14
		1:
			for i in 3:
				_note(b + i * 4, [1, 2, 0][i], 2.0)
			fin = b + 11
		2:
			if play.side == 1:     # étape recommencée depuis la Lune
				play.swap_start()
			gate = _gate(b)
			for i in 7:
				_note(b + 2 + i, [0, 3, 1, 2, 0, 3, 1][i])
			_gate(b + 11)
			fin = b + 12
		3:
			for i in 8:
				_note(b + i, [0, 1, 2, 3, 3, 2, 1, 0][i])
			fin = b + 8
	fin *= play.spb

func done() -> bool:
	match etape:
		2: return gate.state == 1
		3: return play.crowns > crowns
	return notes.filter(func(n): return n.state == 2).size() * 2 >= notes.size()

func _process(_dt: float) -> void:
	if not play.paused and not play.finished:
		follow()
	queue_redraw()

func follow() -> void:
	if etape < 0:
		if play.t > 0.0:
			begin(0)
		return
	play.gauge = 100.0 if etape == 3 and play.crowns == crowns else 0.0
	if suite < 0 and play.t > fin + 0.3:
		manque = not done()
		suite = etape if manque else etape + 1
		suite_t = play.t + (1.2 if suite < ETAPES.size() else 3.0)
		bravo = play.t
	elif suite >= 0 and play.t > suite_t:
		if suite < ETAPES.size():
			begin(suite)
		else:
			end()

## Fin, ou initiation passée : retour aux morceaux, sur la carte la plus facile.
func end() -> void:
	if main.busy:
		return
	play.finished = true
	Game.opt.tuto = 1
	main.menu_at = 0
	main.last_menu = 0
	Game.last_diff = 0
	main.show_menu()

func _draw() -> void:
	if etape < 0 or play.paused:
		return
	var flat: bool = play.flat
	var r := Rect2(70, 170, 590, 276) if flat else Rect2(480, 96, 960, 200)
	var ink := Color("fff4e6")
	var ok := suite >= 0 and not manque
	var b := StyleBoxFlat.new()
	b.bg_color = Color(0.02, 0.02, 0.05, 0.80)
	b.set_corner_radius_all(34)
	draw_style_box(b, r)
	var x := r.position.x + 40.0
	var w := r.size.x - 80.0
	var y := r.position.y + 62.0
	var all := suite == ETAPES.size()
	var title := Game.t("Tu sais tout !") if all else Game.t("Bien joué") if ok else Game.t("Encore une fois") if suite >= 0 else Game.t(ETAPES[etape][0])
	draw_string(Game.bold, Vector2(x, y), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 46, Color("ffd166") if ok else ink)
	for i in ETAPES.size():     # les étapes, comme de petites lunes
		var c := Vector2(r.end.x - 50.0 - (ETAPES.size() - 1 - i) * 34.0, y - 15.0)
		draw_circle(c, 10.0, Color("ffd166") if i < etape or (i == etape and ok) else Color(ink, 0.25), true, -1.0, true)
		if i == etape:
			draw_arc(c, 14.0, 0.0, TAU, 32, Color("ffd166"), 2.0, true)
	var s := Game.t("Commence par un morceau en Facile : impossible d’y perdre.") if all else text(etape)
	draw_multiline_string(Game.light, Vector2(x, y + 46.0), s, HORIZONTAL_ALIGNMENT_LEFT, w, 29, 4, ink)
	draw_string(Game.light, Vector2(x, r.end.y - 22.0), Game.t("Échap : passer l’initiation"), HORIZONTAL_ALIGNMENT_RIGHT, w, 22, Color(ink, 0.7))
