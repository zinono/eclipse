extends Node2D
## Base des écrans jour/nuit : ciel coupé en deux, astre sur la frontière, encre à gauche, craie à droite.
const INK := Color("1a0b12")
const CHALK := Color("fff1df")
const GOLD := Color("ffc857")
var main
var sky: ColorRect
var sm: ShaderMaterial
var mid: Font                        # graisse des textes secondaires sur fond clair
var halves: Array = []               # deux moitiés découpées pour les textes à cheval sur la frontière
var duals: Array = []
var hot: Array = []                  # zones cliquables, refaites à chaque dessin
var pos := Vector2(960, 400)
var rad := 220.0
var kk := 0.0
var panel_t := 0.0
var wave := 1.0
var shut := 1.0                      # 0 volets ouverts, 1 fermés

func build() -> void:
	mid = Game._font(600)
	sky = ColorRect.new()
	sky.size = Vector2(1920, 1080)
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sky.show_behind_parent = true
	sm = ShaderMaterial.new()
	sm.shader = load("res://shaders/menu.gdshader")
	sky.material = sm
	add_child(sky)
	for i in 2:
		var c := Control.new()
		c.position = Vector2(960 * i, 0)
		c.size = Vector2(960, 1080)
		c.clip_contents = true
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(c)
		var n := Node2D.new()
		n.draw.connect(_draw_half.bind(n, i))
		c.add_child(n)
		halves.append(n)

## Envoie l'état de l'astre au ciel et redemande un dessin.
func paint(ray_len := 88.0) -> void:
	for q in [["spec", main.spec], ["astre", pos], ["rayon", rad], ["k", kk], ["ray_len", ray_len * minf(1.0, rad / 220.0)], ["beat", clampf(maxf(main.beat, main.kick * 0.9), 0.0, 1.2) * main.force()], ["clock", main.clock], ["wave", ease(wave, 0.5)], ["ouvert", shut],
		["jour", day()], ["nuit", Color("0b0d1a").lerp(main.cb, 0.05)], ["rai", ray()], ["encre", INK], ["craie", CHALK]]:
		sm.set_shader_parameter(q[0], q[1])
	for i in 2:
		halves[i].get_parent().position.x = 960.0 * i + (960.0 if i == 1 else -960.0) * (1.0 - shut)
		halves[i].queue_redraw()
	queue_redraw()

func _lum(c: Color, least: float) -> Color:
	for i in 12:
		if c.srgb_to_linear().get_luminance() >= least:
			break
		c = c.lerp(Color.WHITE, 0.12)
	return c

func day() -> Color:
	return _lum(main.ca, 0.30)

func ray() -> Color:
	return _lum(main.cb, 0.42)

## Encre adoucie, opaque pour rester lisible sur toutes les couleurs.
func soft(k := 0.2) -> Color:
	return INK.lerp(day(), k)

func fade(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, c.a * a)

func tx(f: Font, x: float, y: float, s: String, size: int, c: Color, al := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(f, Vector2(x - (900.0 if al == HORIZONTAL_ALIGNMENT_RIGHT else 0.0), y), s, al, 900.0 if al == HORIZONTAL_ALIGNMENT_RIGHT else -1.0, size, c)

## Texte centré sur la frontière : encre sur la moitié jour, craie sur la moitié nuit.
func both(f: Font, at: Vector2, s: String, size: int, slide := 0.0) -> void:
	duals.append([f, at, s, size, slide])

func _draw_half(n: Node2D, side: int) -> void:
	for q in duals:
		var up: float = q[4] * (1.0 if side == 0 else -1.0)
		n.draw_string(mid if side == 0 and q[0] == Game.light else q[0], Vector2(q[1].x - 960.0 - 960.0 * side, q[1].y + up), q[2], HORIZONTAL_ALIGNMENT_CENTER, 1920, q[3], fade([INK, CHALK][side], 1.0 - absf(up) / 160.0))

func _side(right: bool) -> void:
	var e := exp(-panel_t * 11.0) * 70.0 + 960.0 * (1.0 - shut)
	draw_set_transform(Vector2(e if right else -e, 0))

## Bas de l'écran : chaque [texte, action] est aussi un bouton ; une action vide n'est qu'une indication.
func _foot(l: Array, r: Array) -> void:
	_side(false)
	var x := 90.0
	for q in l:
		x += _button(q, x, false) + 40.0
	_side(true)
	x = 1830.0
	for k in range(r.size() - 1, -1, -1):
		x -= _button(r[k], x, true) + 40.0

func _button(q: Array, x: float, night: bool) -> float:
	var f: Font = Game.light if night else mid
	var c := CHALK if night else INK
	var w := f.get_string_size(q[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	var x0 := x - w if night else x
	tx(f, x0, 1026, q[0], 26, c)
	if q[1].is_valid():
		var r := Rect2(x0 - 18, 986, w + 36, 62)
		hot.append({"r": r, "f": q[1]})
		if r.has_point(get_local_mouse_position()):
			draw_rect(Rect2(x0, 1035, w, 3), c)
	return w

## Déclenche la zone cliquée, s'il y en a une.
func click(e: InputEvent) -> bool:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		for h in hot:
			if h.r.has_point(get_local_mouse_position()):
				h.f.call()
				return true
	return false

## Ligne d'un tableau : intitulé à gauche, valeur à droite.
func pair(x0: float, x1: float, y: float, l: String, v: String, night: bool, size := 34) -> void:
	tx(Game.light if night else mid, x0, y, l, size - 4, fade(CHALK, 0.8) if night else soft())
	tx(Game.bold, x1, y, v, size, CHALK if night else INK, HORIZONTAL_ALIGNMENT_RIGHT)
