extends Node2D
## Décor en relief : ce qui défile au bord de la piste, les arches franchies en mesure, l'air et le ciel.
## Suit la même perspective que la piste, et reste toujours hors du chemin des notes.
## Tout y est organique : des courbes, des lueurs, du vivant. Pas d'angle vif ni de machine.
const LOIN := 1.7
var play
var main
var air: Array = []            # poussières, pétales, bulles : [x, y, profondeur, phase]
var ciel: Array = []           # comètes, oiseaux, bancs de poissons
var debris: Array = []         # éclats d'un drop
var next_sky := 3.0
var world := 0
var clock := 0.0
var doux := PackedFloat32Array()     # spectre adouci, pour des courbes sans pointes

func _ready() -> void:
	for i in 70 if Game.opt.fx == 1 else 22:
		air.append([randf() * 1920.0, randf() * 1080.0, randf_range(0.25, 1.0), randf() * TAU])

func _process(dt: float) -> void:
	if play.paused:
		return
	clock += dt
	if doux.is_empty():
		doux.resize(32)
	for i in 32:
		var m := 0.0
		for k in range(-4, 5):
			m += main.spec[clampi(i + k, 0, 31)] * (5 - absi(k))
		doux[i] = lerpf(doux[i], m / 25.0, 1.0 - exp(-dt * 9.0))
	if world != main.scene_b:
		world = main.scene_b
		ciel.clear()
	var v: float = 0.35 + 1.4 * main.intensity + 2.0 * main.drop + 1.5 * main.montee
	var f: float = main.force()
	if main.light():
		v = 0.25
		f = 0.2
	for q in air:
		var z: float = q[2]
		var s := sin(clock * 1.3 + q[3])
		match world:
			7: q[0] += (-60.0 - 40.0 * v + 50.0 * s) * z * dt; q[1] += (70.0 + 25.0 * s) * z * dt      # pétales
			6: q[0] += 26.0 * s * dt; q[1] -= (50.0 + 60.0 * v) * z * dt                                   # bulles
			5: q[0] += (180.0 + 260.0 * v) * z * dt; q[1] += 24.0 * s * dt                                 # sable
			0: q[0] += 30.0 * s * dt; q[1] -= (14.0 + 20.0 * v) * z * dt                                   # lucioles
			_:                                                                                                # vitesse : tout fuit l'astre
				var o0: Vector2 = main.star()
				var d := Vector2(q[0], q[1]) - o0
				d += d.normalized() * (90.0 + 420.0 * v * f) * z * dt
				q[0] = d.x + o0.x
				q[1] = d.y + o0.y
				if absf(q[0] - 960.0) > 1100.0 or absf(d.y) > 760.0:
					var o := Vector2.from_angle(randf() * TAU) * randf_range(200.0, 420.0)
					q[0] = o0.x + o.x
					q[1] = o0.y + o.y
		if main.montee > 0.05 and not main.light():     # aspirés par l'astre
			var to: Vector2 = main.star() - Vector2(q[0], q[1])
			q[0] += to.x * main.montee * 1.4 * z * f * dt
			q[1] += to.y * main.montee * 1.4 * z * f * dt
			if to.length() < 190.0:
				q[0] = randf() * 1920.0
				q[1] = randf() * 1080.0
		if world in [0, 5, 6, 7]:
			q[0] = fposmod(q[0] + 60.0, 2040.0) - 60.0
			q[1] = fposmod(q[1] + 60.0, 1200.0) - 60.0
	next_sky -= dt
	if next_sky < 0.0 and ciel.size() < 5 and not main.light():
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
		_: ciel.append({"k": "comete", "p": Vector2(randf_range(100, 1820), -40), "v": Vector2(randf_range(-420, 420), randf_range(300, 520)), "a": 0.0, "d": randf_range(1.2, 2.2), "n": 0, "s": randf_range(0.7, 1.5)})

## Au drop, le décor éclate depuis l'astre.
func explode() -> void:
	if main.light():
		return
	var n := 46
	for i in n:
		var a := TAU * i / n + randf() * 0.2
		debris.append({"p": main.star() + Vector2.from_angle(a) * 190.0, "v": Vector2.from_angle(a) * randf_range(500, 1700) * main.force(), "a": 0.0, "d": randf_range(0.8, 1.9), "r": randf() * TAU, "w": randf_range(-7, 7), "s": randf_range(8, 34), "c": randf()})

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

## Feuille ou pétale : pointu aux deux bouts, bombé au milieu.
func _leaf(p: Vector2, dir: Vector2, length: float, wide: float, c: Color) -> void:
	var o := []
	var n := dir.orthogonal()
	for k in 7:
		o.append(p + dir * length * k / 6.0 + n * sin(PI * k / 6.0) * wide)
	for k in range(5, 0, -1):
		o.append(p + dir * length * k / 6.0 - n * sin(PI * k / 6.0) * wide)
	_poly(o, c)

func _oval(p: Vector2, rx: float, ry: float, c: Color) -> void:
	var o := []
	for k in 18:
		o.append(p + Vector2(cos(TAU * k / 18.0) * rx, sin(TAU * k / 18.0) * ry))
	_poly(o, c)

## Lueur douce : un coeur clair dans un halo.
func _orb(p: Vector2, r: float, c: Color, a: float) -> void:
	draw_circle(p, r * 3.0, _c(c, a * 0.10), true, -1.0, true)
	draw_circle(p, r * 1.8, _c(c, a * 0.16), true, -1.0, true)
	draw_circle(p, r, _c(c.lerp(Color.WHITE, 0.45) * 1.4, a), true, -1.0, true)

# ---------------------------------------------------------------- rendu
func _draw() -> void:
	if play.song.is_empty():
		return
	var g: Color = play.accent()
	var g2: Color = (main.cb as Color).lerp(main.ca, main.phase)
	for q in ciel:
		_draw_sky(q, g, g2)
	_draw_air(g, g2)
	if not play.flat and not main.light():
		_draw_banks(g, g2)
		_draw_sides(g, g2)
	for q in debris:
		var k: float = 1.0 - q.a
		var c := g.lerp(g2, q.c)
		draw_circle(q.p, q.s * 0.75 * k, _c(c, k * 0.18), true, -1.0, true)
		draw_circle(q.p, q.s * 0.28 * k, _c(c.lerp(Color.WHITE, 0.35) * 1.4, k), true, -1.0, true)

func _draw_air(g: Color, g2: Color) -> void:
	for q in air:
		var p := Vector2(q[0], q[1])
		var z: float = q[2]
		var a := 0.25 + 0.55 * z
		if play.flat and absf(p.x - 960.0) < 300.0:
			continue
		if main.light():     # quelques lueurs lentes, rien de plus
			draw_circle(p, 1.4 + 1.8 * z, _c(g.lerp(Color.WHITE, 0.4), a * (0.22 + 0.16 * sin(clock * 0.9 + q[3] * 5.0))), true, -1.0, true)
			continue
		match world:
			7:
				var u := Vector2.from_angle(clock * 1.6 * z + q[3])
				_leaf(p - u * 11.0 * z, u, 22.0 * z, (3.0 + 5.0 * absf(sin(clock * 2.0 + q[3]))) * z, _c(Color(1.0, 0.72, 0.82).lerp(g, 0.25), a))
			6:
				draw_arc(p, 9.0 * z, 0, TAU, 12, _c(g2.lerp(Color.WHITE, 0.4), a * 0.6), 1.5, true)
			5:
				draw_line(p, p - Vector2(34.0 * z, 2.0), _c(g.lerp(Color.WHITE, 0.3), a * 0.45), 2.0 * z)
			0:
				var b := 0.5 + 0.5 * sin(clock * 2.4 + q[3] * 5.0)
				draw_circle(p, 2.2 * z + 1.2 * b, _c(g.lerp(Color("ffe6a0"), 0.5) * 1.4, a * b))
			_:
				var d: Vector2 = (p - main.star()).normalized()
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
				_leaf(p - Vector2(l * dir, 0), Vector2(dir, 0), l * 2.0, l * 0.38, c)
				var t := sin(clock * 12.0 + i) * 3.0
				_poly([p + Vector2(-l * 0.8 * dir, 0), p + Vector2(-l * 1.6 * dir, -l * 0.4 + t), p + Vector2(-l * 1.6 * dir, l * 0.4 + t)], c)
		"comete":
			var u: Vector2 = q.v.normalized()
			for k in 9:
				draw_line(q.p - u * k * 22.0 * q.s, q.p - u * (k + 1) * 22.0 * q.s, _c(g.lerp(Color.WHITE, 0.6 - k * 0.05) * 1.3, a * (1.0 - k / 9.0)), (5.0 - k * 0.5) * q.s)
			draw_circle(q.p, 5.0 * q.s, _c(Color.WHITE * 1.4, a))

## Rives de lumière : un voile continu le long de la piste, qui respire avec la musique.
func _draw_banks(g: Color, g2: Color) -> void:
	if main.intensity < 0.2 or doux.is_empty():
		return
	var n := 48
	for sd in [-1.0, 1.0]:
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		var idx := PackedInt32Array()
		var top := PackedVector2Array()
		var edge := PackedColorArray()
		for i in n + 1:
			var z := 1.15 * pow(float(i) / n, 1.35)
			var u := 3.0 + 18.0 * (0.5 + 0.5 * sin(z * 3.4 - clock * 0.6 + sd * 0.6))
			var v := lerpf(doux[int(u)], doux[int(u) + 1], smoothstep(0.0, 1.0, fposmod(u, 1.0)))
			var wave := 0.5 + 0.5 * sin(z * 9.0 - clock * 1.7 + sd)
			var h: float = (16.0 + 34.0 * wave + 190.0 * v * v) * main.intensity
			var fade := (1.0 - smoothstep(0.55, 1.12, z)) * smoothstep(0.0, 0.10, z)
			var c := g.lerp(g2, 0.5 + 0.5 * sin(z * 4.0 + clock * 0.5))
			var a := at(sd * 2.42, 0.0, z)
			var b := at(sd * (2.42 + 0.16 * wave), h, z)
			pts.append(a)
			pts.append(b)
			cols.append(_c(c, 0.42 * fade))
			cols.append(_c(c, 0.03 * fade))
			top.append(b)
			edge.append(_c(c.lerp(Color.WHITE, 0.4) * 1.2, 0.75 * fade))
			if i > 0:
				var k := i * 2
				idx.append_array([k - 2, k - 1, k, k - 1, k + 1, k])
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), idx, pts, cols)
		draw_polyline_colors(top, edge, 2.5, true)

## Êtres vivants et lueurs posés sur chaque temps, de part et d'autre, et arches toutes les quatre mesures.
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
		0: # nénuphars et lueurs flottantes
			var bob := sin(clock * 1.8 + h * 9.0) * 7.0
			var p := at(x, bob, z)
			if h > 0.5:
				for k in 3:
					_oval(p + Vector2((k - 1) * 74.0, absf(k - 1.0) * 13.0 - 6.0) * s, 48.0 * s, 13.0 * s, _c(dark.lerp(g2, 0.30 + 0.06 * k), a))
				for k in 7:
					var an := -PI * (0.12 + 0.76 * k / 6.0)
					_leaf(p, Vector2.from_angle(an), (50.0 + 9.0 * up + 10.0 * sin(PI * k / 6.0)) * s, 10.0 * s, _c(edge.lerp(Color.WHITE, 0.25 + 0.1 * (k % 2)), a * 0.85))
				_orb(p - Vector2(0, 14.0 * s), 7.0 * s, Color("ffe6a0"), a)
			else:
				_oval(p + Vector2(0, 16.0 * s), 50.0 * s, 9.0 * s, _c(edge, a * 0.20))
				_orb(p - Vector2(0, (40.0 + 50.0 * h) * s), (13.0 + 8.0 * up) * s, edge, a)
		2: # petites planètes et lueurs
			var y := 90.0 + 430.0 * h
			var c := at(x + sd * 0.8, y, z)
			var r := (30.0 + 52.0 * h) * s
			if b % 4 == 3:
				draw_circle(c, r * 1.5, _c(edge.darkened(0.45), a), true, -1.0, true)
				draw_circle(c + Vector2(-r, -r) * 0.22, r * 1.16, _c(edge.darkened(0.18), a * 0.8), true, -1.0, true)
				draw_circle(c + Vector2(-r, -r) * 0.42, r * 0.74, _c(edge, a * 0.7), true, -1.0, true)
				if h > 0.4:
					var ring := []
					for k in 33:
						ring.append(c + Vector2(cos(TAU * k / 32.0) * r * 2.6, sin(TAU * k / 32.0) * r * 0.55).rotated(0.4))
					_line(ring, _c(g2.lerp(Color.WHITE, 0.5), a * 0.8), 3.5 * s)
			else:
				_orb(c, (9.0 + 12.0 * h + 6.0 * up) * s, edge, a * 0.9)
		5: # herbes hautes et cactus en fleur
			if h > 0.4:
				for k in 7:
					var lean := (k - 3) * 0.13 + 0.10 * sin(clock * 1.5 + h * 9.0 + k * 0.5)
					var tall := 120.0 + 90.0 * float((b * 13 + k * 29) % 10) / 10.0
					var p := []
					for m in 7:
						var u := m / 6.0
						p.append(at(x + (k - 3) * 0.05 + lean * u * u * 2.2, tall * u, z))
					_line(p, _c(dark.lerp(edge, 0.55), a), 4.5 * s)
					if k % 2 == 0:
						_orb(p[6], (4.0 + 3.0 * up) * s, g.lerp(Color("ffe6a0"), 0.4), a * 0.9)
			else:
				var w := 24.0 * s
				var c := _c(dark.lerp(g2, 0.22), a)
				_line([at(x, 0, z), at(x, 210, z)], c, w)
				draw_circle(at(x, 210, z), w * 0.5, c, true, -1.0, true)
				for q in [[0.42, 80.0, 165.0], [-0.42, 110.0, 185.0]]:
					var p := []
					for m in 9:     # bras arrondis
						var u := PI * 0.5 * m / 8.0
						p.append(at(x + q[0] * sin(u), q[1] + 34.0 * (1.0 - cos(u)), z))
					p.append(at(x + q[0], q[2], z))
					_line(p, c, w * 0.75)
					draw_circle(p[-1], w * 0.375, c, true, -1.0, true)
				_orb(at(x, 218, z), (8.0 + 4.0 * up) * s, g, a)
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
		7: # cerisiers et lanternes de papier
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
				var p := []
				for m in 8:
					var u := m / 7.0
					p.append(at(x - sd * 0.55 * u * u, 230.0 * sin(u * PI * 0.55), z))
				_line(p, _c(dark.lerp(g2, 0.25), a), 5.0 * s)
				var l: Vector2 = p[7] + Vector2(4.0 * sin(clock * 1.4 + h * 8.0), 44.0) * s
				_line([p[7], l], _c(dark.lerp(g, 0.3), a), 2.0 * s)
				draw_circle(l, 74.0 * s, _c(Color(1.0, 0.7, 0.35), a * (0.10 + 0.08 * up)), true, -1.0, true)
				_oval(l, 25.0 * s, 31.0 * s, _c(Color(1.0, 0.75, 0.4) * (1.0 + 0.4 * up), a))
				_oval(l, 12.0 * s, 30.0 * s, _c(Color(1.0, 0.9, 0.65) * 1.1, a * 0.6))

## Une arche à franchir : ses pieds restent hors de la piste, son sommet passe au-dessus.
func _arch(b: int, z: float, a: float, g: Color, g2: Color) -> void:
	var s := _s(z)
	var up: float = main.beat
	var c := g.lerp(g2, 0.35)
	var dark := Color(0.015, 0.008, 0.026).lerp(c, 0.14)
	var w := 3.35
	var p := []
	for k in 25:
		var an := PI * k / 24.0
		p.append(at(-cos(an) * (w + 0.5), sin(an) * 650.0, z))
	match world:
		7: # branches fleuries
			_line(p, _c(Color(0.05, 0.02, 0.05).lerp(g, 0.10), a), 24.0 * s)
			for k in 25:
				var r := (30.0 + 16.0 * float((k * 7 + b) % 5) / 4.0 + 5.0 * up) * s
				var o := Vector2(sin(k * 2.3), cos(k * 1.7)) * 16.0 * s
				draw_circle(p[k] + o, r, _c(Color(1.0, 0.62, 0.76).lerp(g, 0.35).darkened(0.12 * (k % 3)), a * 0.9), true, -1.0, true)
		5: # arche de roche, usée par le vent
			_line(p, _c(dark.lerp(g, 0.16), a), 74.0 * s)
			_line(p, _c(dark.lerp(g, 0.34), a), 34.0 * s)
			for k in range(2, 24, 4):
				_orb(p[k] + Vector2(0, 46.0 * s), (6.0 + 5.0 * up) * s, g.lerp(Color("ffe6a0"), 0.4), a)
		6: # corail
			_line(p, _c(dark.lerp(c, 0.3), a), 62.0 * s)
			for k in 25:
				draw_circle(p[k], (12.0 + 12.0 * main.spec[(k * 2 + b) % 30]) * s, _c(g.lerp(g2, float(k % 3) / 2.0).lerp(Color.WHITE, 0.25) * 1.2, a), true, -1.0, true)
		2: # anneau de lumière
			for r in [1.0, 0.92]:
				var o := []
				for k in 49:
					var an := TAU * k / 48.0
					o.append(at(cos(an) * (w + 1.5) * r, 300.0 + sin(an) * 560.0 * r, z))
				_line(o, _c((g if r == 1.0 else g2) * (1.1 + 0.4 * up), a * (0.8 if r == 1.0 else 0.45)), (10.0 if r == 1.0 else 4.0) * s)
		_: # guirlande de lucioles
			_line(p, _c(c, a * 0.7), 6.0 * s)
			for k in range(0, 25, 2):
				_orb(p[k], (9.0 + 6.0 * up) * s, Color("ffe6a0").lerp(g, 0.25), a)
