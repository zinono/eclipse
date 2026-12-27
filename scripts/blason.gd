extends RefCounted
## Emblèmes des joueurs, dessinés : un disque aux deux couleurs du joueur et un signe.
const NOMS := ["Soleil", "Croissant", "Éclipse", "Étoile", "Planète", "Comète", "Cristal", "Vague", "Torii", "Fleur", "Éclair", "Œil"]
const COULEURS := ["ff7a3d", "ff4a3d", "ff5c9a", "e05cff", "b79bff", "7a7dff", "4db8ff", "5fe6d2", "6be38a", "c6e35f", "ffc857", "fff1df"]

static func col(s) -> Color:
	return Color.html(s) if s is String and Color.html_is_valid(s) else Color("ffc857")

static func draw(n: CanvasItem, p: Vector2, r: float, i: int, c1: Color, c2: Color) -> void:
	var dark := Color("120a18")
	n.draw_circle(p, r, dark, true, -1.0, true)
	n.draw_arc(p, r * 0.95, PI / 2, PI * 1.5, 32, c1, r * 0.1, true)
	n.draw_arc(p, r * 0.95, -PI / 2, PI / 2, 32, c2, r * 0.1, true)
	var q := r * 0.56
	match i:
		0:
			n.draw_circle(p, q * 0.55, c1, true, -1.0, true)
			for k in 8:
				var u := Vector2.from_angle(TAU * k / 8)
				n.draw_line(p + u * q * 0.75, p + u * q * 1.1, c2, q * 0.16, true)
		1:
			n.draw_circle(p, q, c2, true, -1.0, true)
			n.draw_circle(p + Vector2(q * 0.42, -q * 0.18), q * 0.84, dark, true, -1.0, true)
			n.draw_circle(p + Vector2(q * 0.5, -q * 0.2), q * 0.17, c1, true, -1.0, true)
		2:
			n.draw_circle(p, q, c1, true, -1.0, true)
			n.draw_circle(p + Vector2(q * 0.14, 0), q * 0.84, dark, true, -1.0, true)
			n.draw_circle(p + Vector2(q * 0.86, -q * 0.3), q * 0.14, c2, true, -1.0, true)
		3:
			var a := PackedVector2Array()
			for k in 8:
				a.append(p + Vector2.from_angle(TAU * k / 8 - PI / 2) * q * (1.15 if k % 2 == 0 else 0.34))
			n.draw_colored_polygon(a, c1)
			n.draw_circle(p, q * 0.2, c2, true, -1.0, true)
		4:
			n.draw_circle(p, q * 0.62, c1, true, -1.0, true)
			var a := PackedVector2Array()
			for k in 25:
				a.append(p + Vector2(cos(TAU * k / 24) * q * 1.15, sin(TAU * k / 24) * q * 0.32).rotated(-0.4))
			n.draw_polyline(a, c2, q * 0.13, true)
		5:
			n.draw_colored_polygon(PackedVector2Array([p + Vector2(q * 0.75, -q * 0.15), p + Vector2(q * 0.15, -q * 0.75), p + Vector2(-q, q)]), c2)
			n.draw_circle(p + Vector2(q * 0.45, -q * 0.45), q * 0.43, c1, true, -1.0, true)
		6:
			n.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -q * 1.1), p + Vector2(-q * 0.7, -q * 0.2), p + Vector2(0, q * 1.1)]), c1)
			n.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -q * 1.1), p + Vector2(q * 0.7, -q * 0.2), p + Vector2(0, q * 1.1)]), c2)
		7:
			for j in 3:
				var a := PackedVector2Array()
				for k in 17:
					a.append(p + Vector2(lerpf(-q, q, k / 16.0), (j - 1) * q * 0.55 + sin(k / 16.0 * TAU) * q * 0.2))
				n.draw_polyline(a, c1.lerp(c2, j / 2.0), q * 0.17, true)
		8:
			for s in [-1.0, 1.0]:
				n.draw_line(p + Vector2(s * q * 0.55, -q * 0.7), p + Vector2(s * q * 0.65, q), c1, q * 0.17, true)
			n.draw_line(p + Vector2(-q, -q * 0.72), p + Vector2(q, -q * 0.72), c2, q * 0.22, true)
			n.draw_line(p + Vector2(-q * 0.62, -q * 0.22), p + Vector2(q * 0.62, -q * 0.22), c1, q * 0.13, true)
		9:
			for k in 5:
				n.draw_circle(p + Vector2.from_angle(TAU * k / 5 - PI / 2) * q * 0.62, q * 0.4, c1, true, -1.0, true)
			n.draw_circle(p, q * 0.3, c2, true, -1.0, true)
		10:
			n.draw_colored_polygon(PackedVector2Array([p + Vector2(q * 0.3, -q * 1.1), p + Vector2(-q * 0.6, q * 0.15), p + Vector2(0, q * 0.1)]), c1)
			n.draw_colored_polygon(PackedVector2Array([p + Vector2(-q * 0.3, q * 1.1), p + Vector2(q * 0.6, -q * 0.15), p + Vector2(0, -q * 0.1)]), c2)
		_:
			var a := PackedVector2Array()
			for k in 13:
				a.append(p + Vector2(lerpf(-q * 1.1, q * 1.1, k / 12.0), -sin(PI * k / 12.0) * q * 0.7))
			for k in range(11, 0, -1):
				a.append(p + Vector2(lerpf(-q * 1.1, q * 1.1, k / 12.0), sin(PI * k / 12.0) * q * 0.7))
			n.draw_colored_polygon(a, c1)
			n.draw_circle(p, q * 0.42, dark, true, -1.0, true)
			n.draw_circle(p, q * 0.2, c2, true, -1.0, true)
