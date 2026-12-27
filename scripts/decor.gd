extends Node2D
## Décor en relief : ce qui défile au bord de la piste, les arches franchies en mesure, l'air et le ciel.
## Suit la même perspective que la piste, et reste toujours hors du chemin des notes.
const LOIN := 1.7
var play
var main
var air: Array = []            # poussières, pétales, bulles : [x, y, profondeur, phase]
var ciel: Array = []           # comètes, oiseaux, bancs de poissons
var debris: Array = []         # éclats d'un drop
var next_sky := 3.0
var world := 0
var clock := 0.0

func _ready() -> void:
	for i in 70 if Game.opt.fx == 1 else 26:
		air.append([randf() * 1920.0, randf() * 1080.0, randf_range(0.25, 1.0), randf() * TAU])

func _process(dt: float) -> void:
	if play.paused:
		return
	clock += dt
	if world != main.scene_b:
		world = main.scene_b
		ciel.clear()
	var v: float = 0.35 + 1.4 * main.intensity + 2.0 * main.drop + 1.5 * main.montee
	var f: float = main.force()
	for q in air:
		var z: float = q[2]
		var s := sin(clock * 1.3 + q[3])
		match world:
			7: q[0] += (-60.0 - 40.0 * v + 50.0 * s) * z * dt; q[1] += (70.0 + 25.0 * s) * z * dt      # pétales
			6: q[0] += 26.0 * s * dt; q[1] -= (50.0 + 60.0 * v) * z * dt                                   # bulles
			5: q[0] += (180.0 + 260.0 * v) * z * dt; q[1] += 24.0 * s * dt                                 # sable
			4: q[0] -= 60.0 * z * dt; q[1] += (620.0 + 300.0 * v) * z * dt                                  # pluie
			0: q[0] += 30.0 * s * dt; q[1] -= (14.0 + 20.0 * v) * z * dt                                   # lucioles
			_:                                                                                                # vitesse : tout fuit l'astre
				var d := Vector2(q[0] - 960.0, q[1] - 380.0)
				d += d.normalized() * (90.0 + 420.0 * v * f) * z * dt
				q[0] = d.x + 960.0
				q[1] = d.y + 380.0
				if absf(d.x) > 1100.0 or absf(d.y) > 760.0:
					var o := Vector2.from_angle(randf() * TAU) * randf_range(200.0, 420.0)
					q[0] = 960.0 + o.x
					q[1] = 380.0 + o.y
		if main.montee > 0.05:     # aspirés par l'astre
			var to := Vector2(960.0 - q[0], 380.0 - q[1])
			q[0] += to.x * main.montee * 1.4 * z * f * dt
			q[1] += to.y * main.montee * 1.4 * z * f * dt
			if to.length() < 190.0:
				q[0] = randf() * 1920.0
				q[1] = randf() * 1080.0
		if world in [0, 4, 5, 6, 7]:
			q[0] = fposmod(q[0] + 60.0, 2040.0) - 60.0
			q[1] = fposmod(q[1] + 60.0, 1200.0) - 60.0
	next_sky -= dt
	if next_sky < 0.0 and ciel.size() < 5:
		next_sky = randf_range(1.6, 5.0) / (0.5 + main.intensity)
		_sky()
	for q in ciel:
		q.a += dt / q.d
		q.p += q.v * dt
	ciel = ciel.filter(func(q): return q.a < 1.0)
	for q in debris:
		q.a += dt / q.d
		q.v *= exp(-dt * 1.4)
		q.p += q.v * dt
		q.r += q.w * dt
	debris = debris.filter(func(q): return q.a < 1.0)
	queue_redraw()

func _sky() -> void:
	var l := randf() < 0.5
	match world:
		0, 5, 7: ciel.append({"k": "oiseaux", "p": Vector2(-120.0 if l else 2040.0, randf_range(90, 300)), "v": Vector2(150.0 if l else -150.0, randf_range(-14, 6)), "a": 0.0, "d": 15.0, "n": randi_range(4, 9), "s": randf_range(0.6, 1.2)})
		6: ciel.append({"k": "poissons", "p": Vector2(-200.0 if l else 2120.0, randf_range(120, 520)), "v": Vector2(120.0 if l else -120.0, randf_range(-10, 10)), "a": 0.0, "d": 19.0, "n": randi_range(7, 16), "s": randf_range(0.7, 1.4)})
		4: ciel.append({"k": "vaisseau", "p": Vector2(-120.0 if l else 2040.0, randf_range(110, 330)), "v": Vector2(230.0 if l else -230.0, 0), "a": 0.0, "d": 10.0, "n": 0, "s": randf_range(0.5, 1.1)})
		_: ciel.append({"k": "comete", "p": Vector2(randf_range(100, 1820), -40), "v": Vector2(randf_range(-420, 420), randf_range(300, 520)), "a": 0.0, "d": randf_range(1.2, 2.2), "n": 0, "s": randf_range(0.7, 1.5)})

## Au drop, le décor éclate depuis l'astre.
func explode() -> void:
	var n := 46 if Game.opt.fx == 1 else 16
	for i in n:
		var a := TAU * i / n + randf() * 0.2
		debris.append({"p": Vector2(960, 380) + Vector2.from_angle(a) * 190.0, "v": Vector2.from_angle(a) * randf_range(500, 1700) * main.force(), "a": 0.0, "d": randf_range(0.8, 1.9), "r": randf() * TAU, "w": randf_range(-7, 7), "s": randf_range(8, 34), "c": randf()})

# ---------------------------------------------------------------- géométrie
func _s(z: float) -> float:
	return 1.0 / (1.0 + play.persp * maxf(z, -0.32))

## Point du décor : x en largeurs de voie, y en pixels au-dessus du sol, z comme les notes.
func at(x: float, y: float, z: float) -> Vector2:
	var s := _s(z)
	return Vector2(960.0 + x * play.LW * s + play.bend * minf(z * absf(z), 1.3), play.hy + (play.HIT - play.hy) * s + 24.0 * s - y * s)

func _fog(z: float) -> float:
	return (1.0 - smoothstep(1.05, LOIN, z)) * smoothstep(-0.32, -0.12, z)

func _c(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, a)

func _poly(p: Array, c: Color) -> void:
	if c.a > 0.01:
		var idx := PackedInt32Array()
		for i in range(2, p.size()):
			idx.append_array([0, i - 1, i])
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), idx, PackedVector2Array(p), PackedColorArray([c]))

func _quad(x0: float, x1: float, y0: float, y1: float, z: float, c: Color) -> void:
	_poly([at(x0, y0, z), at(x1, y0, z), at(x1, y1, z), at(x0, y1, z)], c)

func _line(p: Array, c: Color, w: float) -> void:
	if c.a > 0.01:
		draw_polyline(PackedVector2Array(p), c, maxf(w, 1.0), true)

# ---------------------------------------------------------------- rendu
func _draw() -> void:
	if play.song.is_empty():
		return
	var g: Color = play.accent()
	var g2: Color = (main.cb as Color).lerp(main.ca, main.phase)
	for q in ciel:
		_draw_sky(q, g, g2)
	_draw_air(g, g2)
	if not play.flat:
		_draw_sides(g, g2)
	for q in debris:
		var k: float = 1.0 - q.a
		var u: Vector2 = Vector2.from_angle(q.r) * q.s * k
		var w := u.orthogonal() * 0.45
		_poly([q.p + u, q.p + w, q.p - u, q.p - w], _c(g.lerp(g2, q.c) * 1.4, k))

func _draw_air(g: Color, g2: Color) -> void:
	for q in air:
		var p := Vector2(q[0], q[1])
		var z: float = q[2]
		var a := 0.25 + 0.55 * z
		match world:
			7:
				var u := Vector2.from_angle(clock * 1.6 * z + q[3]) * 11.0 * z
				var w := u.orthogonal() * (0.25 + 0.35 * absf(sin(clock * 2.0 + q[3])))
				_poly([p + u, p + w, p - u, p - w], _c(Color(1.0, 0.72, 0.82).lerp(g, 0.25), a))
			6:
				draw_arc(p, 9.0 * z, 0, TAU, 12, _c(g2.lerp(Color.WHITE, 0.4), a * 0.6), 1.5, true)
			5:
				draw_line(p, p - Vector2(34.0 * z, 2.0), _c(g.lerp(Color.WHITE, 0.3), a * 0.45), 2.0 * z)
			4:
				draw_line(p, p + Vector2(4.0, -46.0 * z), _c(g2.lerp(Color.WHITE, 0.35), a * 0.32), 1.6)
			0:
				var b := 0.5 + 0.5 * sin(clock * 2.4 + q[3] * 5.0)
				draw_circle(p, 2.2 * z + 1.2 * b, _c(g.lerp(Color("ffe6a0"), 0.5) * 1.4, a * b))
			_:
				var d := (p - Vector2(960, 380)).normalized()
				draw_line(p, p - d * (8.0 + 60.0 * z * main.intensity * main.force()), _c(g.lerp(Color.WHITE, 0.5), a * 0.5), 1.6 * z + 0.4)

func _draw_sky(q: Dictionary, g: Color, g2: Color) -> void:
	var a := smoothstep(0.0, 0.08, q.a) * (1.0 - smoothstep(0.85, 1.0, q.a))
	var dir := signf(q.v.x) if q.v.x != 0.0 else 1.0
	match q.k:
		"oiseaux":
			for i in q.n:
				var p: Vector2 = q.p + Vector2(-dir * absf(i - q.n / 2.0) * 34.0 - dir * i * 3.0, (i - q.n / 2.0) * 21.0) * q.s
				var f: float = sin(clock * 9.0 + i * 0.9) * 9.0 * q.s
				_line([p + Vector2(-15 * q.s, -f), p, p + Vector2(15 * q.s, -f)], _c(Color(0.02, 0.01, 0.03).lerp(g, 0.18), a), 3.0 * q.s)
		"poissons":
			for i in q.n:
				var h := float((i * 7919) % 97) / 97.0
				var p: Vector2 = q.p + Vector2((h - 0.5) * 300.0, (float((i * 104729) % 89) / 89.0 - 0.5) * 130.0 + sin(clock * 2.0 + i) * 8.0) * q.s
				var l: float = (12.0 + 9.0 * h) * q.s
				var c := _c(g2.lerp(g, h).lerp(Color.WHITE, 0.2), a * 0.75)
				_poly([p + Vector2(l * dir, 0), p + Vector2(0, -l * 0.36), p + Vector2(-l * dir, 0), p + Vector2(0, l * 0.36)], c)
				var t := sin(clock * 12.0 + i) * 3.0
				_poly([p + Vector2(-l * 0.8 * dir, 0), p + Vector2(-l * 1.6 * dir, -l * 0.4 + t), p + Vector2(-l * 1.6 * dir, l * 0.4 + t)], c)
		"vaisseau":
			var p: Vector2 = q.p + Vector2(0, sin(clock * 1.7) * 5.0)
			var s: float = q.s
			_poly([p + Vector2(54 * dir, 2) * s, p + Vector2(12 * dir, -13) * s, p + Vector2(-46 * dir, -7) * s, p + Vector2(-46 * dir, 9) * s, p + Vector2(20 * dir, 12) * s], _c(Color(0.03, 0.02, 0.06).lerp(g2, 0.12), a))
			for k in 4:
				draw_circle(p + Vector2((-28 + k * 17) * dir, 1) * s, 3.0 * s, _c(g.lerp(Color.WHITE, 0.4) * 1.5, a * (0.5 + 0.5 * main.spec[4 + k * 5])))
			draw_line(p - Vector2(46 * dir, 0) * s, p - Vector2(190 * dir, 0) * s, _c(g2 * 1.4, a * 0.5), 3.0 * s)
		"comete":
			var u: Vector2 = q.v.normalized()
			for k in 9:
				draw_line(q.p - u * k * 22.0 * q.s, q.p - u * (k + 1) * 22.0 * q.s, _c(g.lerp(Color.WHITE, 0.6 - k * 0.05) * 1.3, a * (1.0 - k / 9.0)), (5.0 - k * 0.5) * q.s)
			draw_circle(q.p, 5.0 * q.s, _c(Color.WHITE * 1.4, a))

## Objets posés sur chaque temps, de part et d'autre, et arches toutes les quatre mesures.
func _draw_sides(g: Color, g2: Color) -> void:
	var bs: Array = play.beats
	var first: int = maxi(play.bi, 0)
	var todo := []
	var spb: float = play.spb
	var skip := 1 if spb > 0.33 else 2     # un objet par temps au plus : au-delà, on ne lit plus rien
	for b in range(maxi(0, first - 1), bs.size()):
		var z: float = (bs[b] - play.t) / play.approach
		if z > LOIN:
			break
		if z > -0.32:
			todo.append([b, z])
	for i in range(todo.size() - 1, -1, -1):
		var b: int = todo[i][0]
		var z: float = todo[i][1]
		var a := _fog(z)
		if a < 0.02:
			continue
		if b % 16 == 0 and b > 0:
			_arch(b, z, a * smoothstep(-0.24, -0.02, z), g, g2)     # s'efface avant de couvrir l'écran
		elif b % skip == 0:
			for sd in [-1.0, 1.0]:
				var h := float(hash(Vector2i(b, int(sd))) % 1000) / 1000.0
				_prop(b, sd, z, a, h, g, g2)

func _prop(b: int, sd: float, z: float, a: float, h: float, g: Color, g2: Color) -> void:
	var s := _s(z)
	var x := sd * (4.1 + 2.6 * h)
	var up: float = main.beat
	var dark := Color(0.012, 0.008, 0.024)
	var edge := g.lerp(g2, h)
	match world:
		0: # bouées lumineuses et voiliers
			var bob := sin(clock * 1.8 + h * 9.0) * 9.0
			if h > 0.62:
				_poly([at(x - 0.75, bob, z), at(x + 0.75, bob, z), at(x + 0.5, bob - 34, z), at(x - 0.5, bob - 34, z)], _c(dark.lerp(edge, 0.12), a))
				_poly([at(x + 0.05, bob + 18, z), at(x + 0.62, bob + 26, z), at(x + 0.05, bob + 250, z)], _c(edge.lerp(Color.WHITE, 0.25), a * 0.85))
				_poly([at(x - 0.05, bob + 18, z), at(x - 0.48, bob + 26, z), at(x - 0.05, bob + 200, z)], _c(edge.lerp(Color.WHITE, 0.5), a * 0.7))
			else:
				_quad(x - 0.2, x + 0.2, bob - 14, bob + 26, z, _c(dark.lerp(edge, 0.2), a))
				_line([at(x, bob + 26, z), at(x, bob + 92, z)], _c(edge, a), 5.0 * s)
				draw_circle(at(x, bob + 104, z), (13.0 + 9.0 * up) * s, _c(edge.lerp(Color.WHITE, 0.5) * 1.5, a))
				draw_circle(at(x, bob + 104, z), (40.0 + 30.0 * up) * s, _c(edge, a * 0.16))
		1: # balises du tunnel
			var y := 60.0 + 250.0 * h
			for k in 3:
				_quad(x + sd * k * 0.42 - 0.13, x + sd * k * 0.42 + 0.13, y - 90 + k * 26, y + 90 - k * 26, z, _c(edge * 1.25, a * (0.85 - 0.25 * k) * (0.5 + 0.5 * main.spec[(b * 3 + k * 7) % 28])))
		2: # astéroïdes, et une planète à anneau de temps en temps
			var y := 90.0 + 430.0 * h
			var c := at(x + sd * 0.8, y, z)
			var r := (46.0 + 70.0 * h) * s
			if b % 8 == 3 and sd > 0.0:
				draw_circle(c, r * 1.5, _c(edge.darkened(0.35), a), true, -1.0, true)
				draw_circle(c + Vector2(-r, -r) * 0.28, r * 1.02, _c(edge, a * 0.7), true, -1.0, true)
				var ring := []
				for k in 25:
					ring.append(c + Vector2(cos(TAU * k / 24.0) * r * 2.6, sin(TAU * k / 24.0) * r * 0.55).rotated(0.4))
				_line(ring, _c(g2.lerp(Color.WHITE, 0.5), a), 5.0 * s)
			else:
				var p := []
				for k in 7:
					p.append(c + Vector2.from_angle(TAU * k / 7.0 + clock * (h - 0.5) * 1.6) * r * (0.72 + 0.38 * float((b * 31 + k * 17) % 10) / 10.0))
				_poly(p, _c(dark.lerp(edge, 0.24), a))
				_line(p + [p[0]], _c(edge, a * 0.9), 2.5 * s)
		3: # éclats de cristal
			for k in 3:
				var xx := x + sd * (k - 1) * 0.5
				var t := (150.0 + 260.0 * float((b * 13 + k * 29) % 10) / 10.0) * (1.0 + 0.16 * up)
				var lean := sd * (0.15 + 0.12 * k)
				_poly([at(xx - 0.2, 0, z), at(xx + lean, t, z), at(xx, 0, z)], _c(edge.lerp(Color.WHITE, 0.35), a * 0.85))
				_poly([at(xx, 0, z), at(xx + lean, t, z), at(xx + 0.22, 0, z)], _c(edge.darkened(0.45), a * 0.9))
		4: # réverbères et enseignes
			if h > 0.5:
				_quad(x - 0.05, x + 0.05, 0, 190, z, _c(dark.lerp(edge, 0.25), a))
				var y0 := 190.0
				_quad(x - 0.62, x + 0.62, y0, y0 + 190, z, _c(dark.lerp(edge, 0.10), a))
				for k in 5:
					var v: float = main.spec[(b * 5 + k * 5) % 30]
					_quad(x - 0.52 + k * 0.22, x - 0.36 + k * 0.22, y0 + 16, y0 + 24 + 140 * v, z, _c(edge.lerp(g2, k / 5.0) * 1.3, a))
				_line([at(x - 0.62, y0, z), at(x + 0.62, y0, z), at(x + 0.62, y0 + 190, z), at(x - 0.62, y0 + 190, z), at(x - 0.62, y0, z)], _c(edge * 1.4, a), 3.5 * s)
			else:
				_quad(x - 0.04, x + 0.04, 0, 330, z, _c(dark.lerp(edge, 0.3), a))
				_line([at(x, 330, z), at(x - sd * 0.62, 344, z)], _c(dark.lerp(edge, 0.4), a), 6.0 * s)
				var l := at(x - sd * 0.62, 334, z)
				draw_circle(l, 13.0 * s, _c(edge.lerp(Color.WHITE, 0.6) * 1.6, a))
				_poly([l, at(x - sd * 1.05, 0, z), at(x - sd * 0.15, 0, z)], _c(edge, a * (0.10 + 0.12 * up)))
		5: # obélisques, pyramides et cactus
			if h > 0.68:
				_poly([at(x - 1.1, 0, z), at(x, 260, z), at(x + 0.15, 0, z)], _c(dark.lerp(g, 0.45), a))
				_poly([at(x + 0.15, 0, z), at(x, 260, z), at(x + 1.1, 0, z)], _c(dark.lerp(g, 0.14), a))
				draw_circle(at(x, 268, z), (7.0 + 9.0 * up) * s, _c(g2.lerp(Color.WHITE, 0.4) * 1.5, a))
			elif h > 0.34:
				_poly([at(x - 0.22, 0, z), at(x - 0.15, 290, z), at(x, 340, z), at(x + 0.15, 290, z), at(x + 0.22, 0, z)], _c(dark.lerp(g, 0.2), a))
				for k in 4:
					_quad(x - 0.09, x + 0.09, 50 + k * 58, 66 + k * 58, z, _c(g2 * 1.3, a * (0.35 + 0.65 * main.spec[(b + k * 6) % 28])))
			else:
				var w := 24.0 * s
				var c := _c(dark.lerp(g2, 0.16), a)
				_line([at(x, 0, z), at(x, 210, z)], c, w)
				_line([at(x, 80, z), at(x + 0.42, 84, z), at(x + 0.42, 160, z)], c, w * 0.75)
				_line([at(x, 110, z), at(x - 0.42, 114, z), at(x - 0.42, 180, z)], c, w * 0.75)
				draw_circle(at(x, 214, z), 12.0 * s, _c(g.lerp(Color.WHITE, 0.3), a))
		6: # méduses et coraux
			if h > 0.42:
				var y := 150.0 + 340.0 * h + sin(clock * 1.4 + h * 20.0) * 26.0
				var c := at(x, y, z)
				var pu := 1.0 + 0.16 * sin(clock * 3.2 + h * 11.0) + 0.14 * up
				var r := 62.0 * s
				var dome := []
				for k in 13:
					dome.append(c + Vector2(-cos(PI * k / 12.0) * r * pu, -sin(PI * k / 12.0) * r / pu))
				_poly(dome, _c(edge.lerp(Color.WHITE, 0.25), a * 0.55))
				_line(dome, _c(edge.lerp(Color.WHITE, 0.5) * 1.3, a), 3.0 * s)
				for k in 5:
					var t := []
					for m in 6:
						t.append(c + Vector2((k - 2) * r * 0.36 + sin(clock * 3.0 - m * 0.8 + k) * 9.0 * s, m * 27.0 * s))
					_line(t, _c(edge, a * 0.55), 2.5 * s)
			else:
				for k in 5:
					var an := (k - 2) * 0.33
					var p := at(x, 0, z)
					var q := p + Vector2(sin(an), -cos(an)) * (105.0 + 60.0 * h) * s
					_line([p, q], _c(dark.lerp(edge, 0.55), a), 12.0 * s)
					draw_circle(q, (13.0 + 6.0 * up) * s, _c(edge.lerp(Color.WHITE, 0.3) * 1.2, a))
		7: # cerisiers et lanternes de pierre
			if h > 0.45:
				var bark := _c(Color(0.05, 0.02, 0.05), a)
				var top := at(x - sd * 0.1, 250, z)
				_line([at(x, 0, z), at(x + sd * 0.12, 120, z), top], bark, 22.0 * s)
				_line([at(x + sd * 0.12, 130, z), at(x + sd * 0.7, 270, z)], bark, 13.0 * s)
				for k in 7:
					var an := TAU * k / 7.0 + h * 6.0
					var c := top + Vector2(cos(an) * 105.0, sin(an) * 52.0 - 26.0 + 4.0 * sin(clock * 1.2 + k)) * s
					draw_circle(c, (56.0 + 5.0 * up) * s, _c(Color(1.0, 0.62, 0.76).lerp(g, 0.35).darkened(0.12 * (k % 3)), a * 0.93))
			else:
				_quad(x - 0.15, x + 0.15, 0, 78, z, _c(dark.lerp(g, 0.16), a))
				_quad(x - 0.26, x + 0.26, 78, 142, z, _c(Color(1.0, 0.75, 0.4) * (1.0 + 0.5 * up), a))
				_quad(x - 0.04, x + 0.04, 78, 142, z, _c(dark, a))
				_poly([at(x - 0.46, 142, z), at(x + 0.46, 142, z), at(x, 196, z)], _c(dark.lerp(g, 0.2), a))
				draw_circle(at(x, 110, z), 74.0 * s, _c(Color(1.0, 0.7, 0.35), a * (0.10 + 0.10 * up)))

## Une arche à franchir : ses pieds restent hors de la piste, son sommet passe au-dessus.
func _arch(b: int, z: float, a: float, g: Color, g2: Color) -> void:
	var s := _s(z)
	var up: float = main.beat
	var c := g.lerp(g2, 0.35)
	var dark := Color(0.015, 0.008, 0.026).lerp(c, 0.14)
	var w := 3.35
	match world:
		7:
			for sd in [-1.0, 1.0]:
				_poly([at(sd * (w + 0.18), 0, z), at(sd * (w - 0.10), 0, z), at(sd * (w - 0.26), 600, z), at(sd * (w - 0.02), 600, z)], _c(Color(0.75, 0.12, 0.10).lerp(g, 0.25), a))
			_quad(-w - 0.35, w + 0.35, 478, 520, z, _c(Color(0.62, 0.09, 0.09).lerp(g, 0.2), a))
			for sd in [-1.0, 1.0]:
				_poly([at(0, 600, z), at(sd * (w + 0.75), 640, z), at(sd * (w + 0.9), 710, z), at(0, 660, z)], _c(Color(0.80, 0.14, 0.11).lerp(g, 0.25), a))
			for k in 5:
				var x := -2.4 + k * 1.2
				_line([at(x, 478, z), at(x, 440, z)], _c(dark, a), 3.0 * s)
				draw_circle(at(x, 414, z), 25.0 * s, _c(Color(1.0, 0.72, 0.35) * (1.0 + 0.5 * up), a))
		5:
			for sd in [-1.0, 1.0]:
				_poly([at(sd * (w + 0.75), 0, z), at(sd * (w - 0.05), 0, z), at(sd * (w + 0.05), 560, z), at(sd * (w + 0.6), 560, z)], _c(dark.lerp(g, 0.22), a))
				for k in 6:
					_quad(sd * (w + 0.32) - 0.12, sd * (w + 0.32) + 0.12, 70 + k * 78, 98 + k * 78, z, _c(g2 * 1.3, a * (0.3 + 0.7 * main.spec[(k * 4 + b) % 28])))
			_poly([at(-w - 0.95, 560, z), at(w + 0.95, 560, z), at(w + 0.7, 660, z), at(-w - 0.7, 660, z)], _c(dark.lerp(g, 0.3), a))
			draw_circle(at(0, 610, z), 42.0 * s, _c(g.lerp(Color.WHITE, 0.35) * (1.2 + 0.5 * up), a))
		4:
			for sd in [-1.0, 1.0]:
				_quad(sd * w - 0.12, sd * w + 0.12, 0, 540, z, _c(dark, a))
			_quad(-w - 0.12, w + 0.12, 470, 640, z, _c(dark, a))
			for k in 24:
				var v: float = main.spec[k]
				var x := -w + 0.15 + k * (2.0 * w - 0.3) / 24.0
				_quad(x, x + 0.18, 488, 494 + 128 * v, z, _c(g.lerp(g2, k / 23.0) * 1.35, a))
			_line([at(-w - 0.12, 0, z), at(-w - 0.12, 640, z), at(w + 0.12, 640, z), at(w + 0.12, 0, z)], _c(c * 1.5, a), 5.0 * s)
		6:
			var p := []
			for k in 17:
				var an := PI * k / 16.0
				p.append(at(-cos(an) * (w + 0.55), sin(an) * 660.0, z))
			_line(p, _c(dark.lerp(c, 0.3), a), 62.0 * s)
			for k in 17:
				draw_circle(p[k], (17.0 + 13.0 * main.spec[(k * 2 + b) % 30]) * s, _c(g.lerp(g2, float(k % 3) / 2.0).lerp(Color.WHITE, 0.25) * 1.2, a))
		0:
			var p := []
			for k in 21:
				var an := PI * k / 20.0
				p.append(at(-cos(an) * (w + 0.5), sin(an) * 640.0, z))
			_line(p, _c(c * 1.3, a * 0.9), 13.0 * s)
			for k in 21:
				if k % 2 == 0:
					draw_circle(p[k], (15.0 + 10.0 * up) * s, _c(Color("ffe6a0") * 1.4, a))
		_: # portail de lumière : hexagone, triangle ou cercle selon le monde
			var n: int = {1: 6, 2: 32, 3: 3}.get(world, 6)
			for r in [1.0, 0.9]:
				var p := []
				for k in n + 1:
					var an := TAU * k / n - PI / 2.0 + (clock * 0.25 if world == 2 else 0.0)
					p.append(at(cos(an) * (w + 1.5) * r, 300.0 + sin(-an) * (720.0 if n == 3 else 560.0) * r, z))
				_line(p, _c((g if r == 1.0 else g2) * (1.2 + 0.5 * up), a * (1.0 if r == 1.0 else 0.55)), (15.0 if r == 1.0 else 5.0) * s)
