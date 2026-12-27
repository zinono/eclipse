extends Node2D
## Placement du HUD, par-dessus une démo : chaque élément se déplace à la souris, se redimensionne, se masque.
var play
var main
var font: Font
var over := ""               # élément sous la souris, ou choisi au clavier
var held := ""               # élément en cours de déplacement
var grip := Vector2.ZERO
var guides: Array = []       # repères d'alignement affichés
var bars: Array = []         # boutons du haut : [rectangle, action]
const SNAP := 9.0

func _ready() -> void:
	top_level = true
	z_index = 125
	font = Game.bold

func _process(_dt: float) -> void:
	queue_redraw()

func box(id: String) -> Rect2:
	var q := Game.hud_of(id)
	return Rect2(q[0], q[1], Game.HUD[id][1].x * q[2], Game.HUD[id][1].y * q[2])

func put(id: String, x: float, y: float, s: float, on: bool) -> void:
	s = clampf(snappedf(s, 0.05), 0.5, 2.0)
	var z: Vector2 = Game.HUD[id][1] * s
	Game.opt.hud[str(int(Game.opt.track))][id] = [roundf(clampf(x, 0.0, maxf(0.0, 1920.0 - z.x))), roundf(clampf(y, 0.0, maxf(0.0, 1080.0 - z.y))), s, 1 if on else 0]

## Déplace vers `to` ; s'aligne sur les bords, le milieu et les autres éléments quand ils sont tout près.
func drag(id: String, to: Vector2, snap := true) -> void:
	var q := Game.hud_of(id)
	var z: Vector2 = Game.HUD[id][1] * q[2]
	guides = []
	if snap:
		for ax in 2:
			var goals := [70.0, 960.0, 1850.0] if ax == 0 else [60.0, 540.0, 1020.0]
			for o in Game.HUD:
				if o != id and Game.hud_of(o)[3] == 1:
					var b := box(o)
					goals.append_array([b.position[ax], b.get_center()[ax], b.end[ax]])
			var best := SNAP
			var add := 0.0
			var line := -1.0
			for g in goals:
				for f in [0.0, 0.5, 1.0]:
					var d: float = g - (to[ax] + z[ax] * f)
					if absf(d) < best:
						best = absf(d)
						add = d
						line = g
			to[ax] += add
			if line >= 0.0:
				guides.append([ax, line])
	put(id, to.x, to.y, q[2], q[3] == 1)

func size_by(id: String, d: float) -> void:
	var q := Game.hud_of(id)
	var c := box(id).get_center()
	var s := clampf(snappedf(q[2] + d, 0.05), 0.5, 2.0)
	var z: Vector2 = Game.HUD[id][1] * s
	put(id, c.x - z.x / 2.0, c.y - z.y / 2.0, s, q[3] == 1)

func flip(id: String) -> void:
	var q := Game.hud_of(id)
	put(id, q[0], q[1], q[2], q[3] == 0)
	main.play_sfx("move")

func reset() -> void:
	Game.opt.hud[str(int(Game.opt.track))] = {}
	main.play_sfx("select")
	Game.save()

func other_track() -> void:
	if not main.busy:
		Game.opt.track = 1 - Game.opt.track
		main.apply_fx()
		Game.save()
		main.arrange_hud()

func done() -> void:
	if main.busy:
		return
	Game.save()
	play.finished = true
	main.panel_next = 1
	main.show_menu()

## Le plus petit élément sous ce point, pour pouvoir attraper ceux qui se chevauchent.
func at(p: Vector2) -> String:
	var r := ""
	for id in Game.HUD:
		if box(id).grow(6).has_point(p) and (r == "" or box(id).get_area() < box(r).get_area()):
			r = id
	return r

func _input(e: InputEvent) -> void:
	if main.busy:
		return
	var p := get_local_mouse_position()
	if e is InputEventMouseMotion:
		if held != "":
			drag(held, p - grip, not e.alt_pressed)
		else:
			over = at(p)
	elif e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT and not e.pressed:
			if held != "":
				Game.save()
			held = ""
			guides = []
		elif e.pressed:
			if e.button_index == MOUSE_BUTTON_LEFT:
				for b in bars:
					if b[0].has_point(p):
						b[1].call()
						return
			var id := at(p)
			if id == "":
				return
			over = id
			match e.button_index:
				MOUSE_BUTTON_LEFT:
					held = id
					grip = p - box(id).position
				MOUSE_BUTTON_RIGHT:
					flip(id)
					Game.save()
				MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
					if held == "":
						size_by(id, 0.05 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -0.05)
						Game.save()
	elif e is InputEventKey and e.pressed:
		var ids: Array = Game.HUD.keys()
		match e.keycode:
			KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER:
				if not e.echo:
					done()
			KEY_TAB:
				over = ids[posmod(ids.find(over) + (-1 if e.shift_pressed else 1), ids.size())]
			KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN:
				if over != "":
					var n := 1.0 if e.shift_pressed else 10.0
					var d: Vector2 = {KEY_LEFT: Vector2.LEFT, KEY_RIGHT: Vector2.RIGHT, KEY_UP: Vector2.UP, KEY_DOWN: Vector2.DOWN}[e.keycode]
					drag(over, box(over).position + d * n, false)
			KEY_KP_ADD, KEY_EQUAL, KEY_KP_SUBTRACT, KEY_MINUS:
				if over != "":
					size_by(over, 0.05 if e.keycode in [KEY_KP_ADD, KEY_EQUAL] else -0.05)
			KEY_H, KEY_DELETE:
				if over != "" and not e.echo:
					flip(over)
			KEY_R:
				if not e.echo:
					reset()
			KEY_P:
				if not e.echo:
					other_track()

func _pill(r: Rect2, c: Color, edge := Color.TRANSPARENT, w := 0, round := 12) -> void:
	var b := StyleBoxFlat.new()
	b.bg_color = c
	b.set_corner_radius_all(int(minf(round, r.size.y / 2.0)))
	b.corner_detail = 10
	b.border_color = edge
	b.set_border_width_all(w)
	draw_style_box(b, r)

func _draw() -> void:
	var mouse := get_local_mouse_position()
	var warm := Color("ffd166")
	for g in guides:
		draw_line(Vector2(g[1], 0) if g[0] == 0 else Vector2(0, g[1]), Vector2(g[1], 1080) if g[0] == 0 else Vector2(1920, g[1]), Color(warm, 0.7), 2.0)
	for id in Game.HUD:
		var q := Game.hud_of(id)
		var b := box(id)
		var on: bool = q[3] == 1
		var hi: bool = id == over or id == held
		_pill(b.grow(6), Color(1, 1, 1, 0.08) if hi else Color(0, 0, 0, 0.0 if on else 0.4), warm if hi else Color(1, 1, 1, 0.4 if on else 0.2), 3 if hi else 2)
		if hi or not on:
			var s: String = Game.t(Game.HUD[id][0]) + ("  %d %%" % roundi(q[2] * 100.0) if hi else "") + ("" if on else Game.t("  masqué"))
			var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 24.0
			var y := b.position.y - 46.0 if b.position.y > 150.0 else b.end.y + 12.0
			if y > 1040.0:
				y = b.position.y - 46.0
			var x := clampf(b.get_center().x - w / 2.0, 4.0, 1916.0 - w)
			_pill(Rect2(x, y, w, 34), Color(0.05, 0.03, 0.07, 0.9))
			draw_string(font, Vector2(x + 12, y + 25), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, warm if hi else Color(1, 1, 1, 0.75))
	bars = []
	var names := [[Game.t("Terminé"), done], [Game.t("R  Tout remettre"), reset], [Game.t("P  Piste : ") + Game.t("Lecture" if Game.opt.track == 1 else "Spectacle"), other_track]]
	var total := -14.0
	for n in names:
		total += font.get_string_size(n[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x + 50.0
	var x := 960.0 - total / 2.0
	_pill(Rect2(x - 20, 14, total + 40, 106), Color(0.05, 0.03, 0.07, 0.9), Color.TRANSPARENT, 0, 26)
	for i in 3:
		var w := font.get_string_size(names[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x + 36.0
		var r := Rect2(x, 24, w, 46)
		var h := r.has_point(mouse)
		_pill(r, warm if i == 0 else Color(1, 1, 1, 0.26 if h else 0.13), Color.WHITE if h and i == 0 else Color.TRANSPARENT, 2, 23)
		draw_string(font, Vector2(x + 18, 57), names[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color("140a12") if i == 0 else Color("fff4e6"))
		bars.append([r, names[i][1]])
		x += w + 14.0
	draw_string(Game.light, Vector2(960.0 - 500.0, 104), Game.t("Glisser : déplacer    Molette : taille    Clic droit : masquer"), HORIZONTAL_ALIGNMENT_CENTER, 1000, 22, Color("fff4e6", 0.9))
