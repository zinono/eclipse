extends "res://scripts/eclipse.gd"
## Éditeur de niveaux : Soleil côté jour, Lune côté nuit, le temps monte le long de la frontière.
const PY := 800.0            # ligne de lecture
const TOP := 150.0
const BOT := 950.0
const LANE := 110.0
const X0 := [410.0, 1070.0]  # bord gauche des voies de chaque côté
const HEAD := 24.0           # hauteur d'une note
const DIVS := [1, 2, 3, 4, 6, 8, 12, 16]
const SPEEDS := [1.0, 0.75, 0.5]
const PLAY := preload("res://scripts/play.gd")
const RED := Color("e0102e")
const MOODS := [[0.3, "Calme"], [0.62, "Montée"], [1.0, "DROP"]]
var n                        # le niveau (niveau.gd)
var st := {}                 # position, réglages et sélection : gardés pendant un essai
var now := 0.0
var zoom := 420.0
var playing := false
var started := false         # la musique a démarré ; faux pendant le décompte
var sel := {}
var side := 0                # dernier côté touché : c'est lui qu'on écoute et qu'on enregistre
var drag := {}
var mouse := Vector2(-1, -1)
var rec := {}
var panel := ""
var row := 0
var edit := {}               # texte en cours de saisie : {buf, done}
var sk := 0                  # section ouverte
var taps := PackedFloat64Array()
var tapping := false
var follow := true
var status := ""
var status_t := -99.0
var real := 0.0
var last_u := 0.0
var last_raw := 0.0
var an                       # analyse du son, une fois prête
var hearing                  # analyse en cours, à interrompre si on s'en va
var peak := 1.0
var job: Thread
var job_done: Callable
var seen := -1               # dernier état mesuré
var seen_t := 0.0
var star := 0.0
var longest := [0.0, 0.0]
var warn := {}
var issues: Array = []
var stale := false
var draft_t := 0.0
var frame_us := 0
var leaving := false
var loop: Array = []         # passage écouté en boucle pendant le réglage du tempo
var tic := true              # clic du tempo pendant ce réglage

func _ready() -> void:
	z_index = 110
	build()
	n = st.n
	now = st.get("now", 0.0)
	zoom = st.get("zoom", 420.0)
	side = st.get("side", 0)
	sel = st.get("sel", {})
	an = st.get("an")
	for k in ["div", "speed", "hits", "metro"]:
		if not st.has(k):
			st[k] = {"div": 4, "speed": 0, "hits": true, "metro": false}[k]
	pos = Vector2(960, PY)
	rad = 24.0
	_sound()
	if an == null:
		var a = load("res://scripts/analyse.gd").new()
		var keep: String = n.path_of(n.id).path_join("analyse.bin")
		if a.recall(keep):
			_heard(a)
		else:
			_listen(a, keep)
	else:
		_heard(an)
	if st.has("eclipse"):
		_say(Game.t("Création de la Lune et des bifurcations"))
	elif not st.has("back") and _heavy() > 20.0:
		_say(Game.t("Musique lourde (%s Mo) : pour publier, 20 Mo au plus. Remplace-la par un mp3 dans la Fiche (I)") % num(_heavy(), 0))
	elif st.has("say"):
		_say(st.say)
		st.erase("say")
	elif n.dirty() and not st.has("back"):
		_say(Game.t("Brouillon repris. Ctrl Z rend la version enregistrée"))
	if Game.opt.aide == 0:
		Game.opt.aide = 1
		Game.save()
		_open("aide")

func _listen(a, keep: String) -> void:
	var s: AudioStream = main.mixed(n.base) if n.base != "" else st.stream
	hearing = a
	_work(func():
		a.run(s)
		if not a.quit:
			a.keep(keep), func(): _heard(a))

func _heard(a) -> void:
	an = a
	st.an = a
	if st.has("eclipse"):
		st.erase("eclipse")
		_eclipse.call_deferred()
	var o := Array(a.energy)
	o.sort()
	peak = maxf(0.0001, o[int(o.size() * 0.97)]) if not o.is_empty() else 1.0

func _sound() -> void:
	if n.base == "" and not st.has("stream"):
		st.stream = Game.stream_of({"id": n.id, "audio": n.audio})     # lu une fois, gardé pendant les essais
	main._use(Game.index_of(n.id), [st.stream] if st.has("stream") else [], [1.0, SPEEDS[st.speed]], 0.0)
	_colors()

func _colors() -> void:
	main.ca_to = Color(n.e.colors[0])
	main.cb_to = Color(n.e.colors[1])

## Un calcul long à la fois, hors du fil principal.
func _work(f: Callable, done: Callable) -> bool:
	if job:
		_say(Game.t("Analyse de la musique en cours"))
		return false
	job_done = done
	job = Thread.new()
	job.start(f)
	return true

func _exit_tree() -> void:
	if job:
		if hearing:
			hearing.quit = true
		job.wait_to_finish()

func _notification(w: int) -> void:
	if w == NOTIFICATION_WM_CLOSE_REQUEST and n and not leaving:
		n.draft()

## Poids de la musique, en Mo.
func _heavy() -> float:
	var f := FileAccess.open(n.path_of(n.id).path_join(n.audio), FileAccess.READ) if n.base == "" else null
	return f.get_length() / 1048576.0 if f else 0.0

func _say(s: String) -> void:
	status = s
	status_t = real

# ---------------------------------------------------------------- horloge
func _lat() -> float:
	return AudioServer.get_output_latency() + Game.offset_of(n.id) / 1000.0

func play(from: float) -> void:
	now = from
	playing = true
	started = false
	last_raw = from
	last_u = floorf(n.u_of(from) - 0.001)
	if from >= 0.0:
		started = true
		main.seek(from)

func stop() -> void:
	playing = false
	main.music.stop()
	now = clampf(now, 0.0, n.length)

func jump(t: float) -> void:
	t = clampf(t, 0.0, n.length - 0.05)
	if playing and rec.is_empty():
		play(t)
	elif rec.is_empty():
		now = t

func _process(dt: float) -> void:
	frame_us = Time.get_ticks_usec()
	real += dt
	panel_t += dt
	if job and not job.is_alive():
		job.wait_to_finish()
		job = null
		job_done.call()
	if playing and panel == "tempo" and not loop.is_empty() and now >= loop[1]:
		play(loop[0])
	if playing:
		var v: float = SPEEDS[st.speed]
		now += dt * v
		if not started:
			if now >= -_lat() * v:
				started = true
				main.seek(0.0)
		elif main.music.playing:
			var err: float = main.song_pos() + (AudioServer.get_time_since_last_mix() - _lat()) * v - now
			now += err if absf(err) > 0.06 else err * minf(1.0, dt * 8.0)
		elif now > 0.3:
			if not rec.is_empty():
				_rec_stop()
			stop()
		if playing:
			_ring(now + _lat() * v)
	main.set_stem(1, 1.0 if side == 0 else 0.0)
	main.set_stem(2, 1.0 if side == 1 else 0.0)
	_measure()
	if n.dirty() and not playing and drag.is_empty():
		draft_t += dt
		if draft_t > 15.0:
			draft_t = 0.0
			n.draft()
	var p := Vector2(960, PY)
	if not panel in ["", "tempo"]:
		p = Vector2(960, row_y(row - _first()) - 13) if panel != "aide" else Vector2(960, 130)
	pos = pos.lerp(p, 1.0 - exp(-dt * 13.0))
	kk = lerpf(kk, (0.95 if side == 1 else -0.95) if panel == "" else (-0.95 if panel == "tempo" else 0.0), 1.0 - exp(-dt * 7.0))
	paint(60.0)

## Son des notes et du tempo, joués avec l'avance qu'il faut pour tomber sur la musique.
func _ring(raw: float) -> void:
	if st.hits and rec.is_empty():
		var a: Array = n.notes(side)
		var i: int = n.from(a, last_raw)
		var hit := false
		while i < a.size() and a[i][0] < raw:
			hit = true
			i += 1
		if hit:
			main.play_sfx("hit_0")
	last_raw = raw
	var u := floorf(n.u_of(raw))
	if u != last_u:
		last_u = u
		main.pulse(1.0)
		if (tic if panel == "tempo" else st.metro) or (not rec.is_empty() and raw < rec.from - 0.05):
			main.sfx["tick"].pitch_scale = 1.35 if u >= 0 and u < n.bars.size() and n.bars[int(u)] else 1.0
			main.play_sfx("tick")

## Étoiles, plus longue tenue et vérification, refaites seulement après un changement.
func _measure() -> void:
	if seen != n.change:
		seen = n.change
		seen_t = real
		stale = true
		star = Game.difficulty(n.notes(0)).star
		for sd in 2:
			longest[sd] = 0.0
			for q in n.notes(sd):
				longest[sd] = maxf(longest[sd], q[2])
	if stale and real - seen_t > 0.35 and drag.is_empty() and not playing:
		_check()

func _check() -> void:
	stale = false
	issues = n.problems()
	warn = {}
	for q in issues:
		if q.diff == n.cur and q.lane >= 0:
			warn[[q.side, q.lane, q.t]] = q.bad

# ---------------------------------------------------------------- repères
func y_of(t: float) -> float:
	return PY - (t - now) * zoom

func t_at(y: float) -> float:
	return now + (PY - y) / zoom

## [côté, voie] sous ce point, ou [].
func spot(p: Vector2) -> Array:
	if p.y < TOP or p.y > BOT:
		return []
	for sd in 2:
		if p.x >= X0[sd] and p.x < X0[sd] + LANE * 4.0:
			return [sd, int((p.x - X0[sd]) / LANE)]
	return []

func note_at(p: Vector2):
	var q := spot(p)
	if q.is_empty():
		return null
	_measure()
	var t := t_at(p.y)
	var a: Array = n.notes(q[0])
	var best = null
	for i in range(n.from(a, t - longest[q[0]] - HEAD / zoom - 0.01), a.size()):
		if a[i][0] > t + 4.0 / zoom:
			break
		if a[i][1] == q[1] and t <= a[i][0] + maxf(a[i][2] + (7.0 / zoom if a[i][2] > 0.0 else 0.0), HEAD / zoom):
			best = a[i]
	return best

func gate_at(p: Vector2) -> float:
	if (p.x > 380 and p.x < 410) or (p.x > 870 and p.x < 1050) or (p.x > 1510 and p.x < 1540):
		for g in n.e.gates:
			if absf(y_of(g) - p.y) < 13.0 and p.y > TOP and p.y < BOT:
				return g
	return -1.0

func cell(p: Vector2) -> float:
	return n.snap(t_at(p.y + HEAD / 2.0), st.div)

# ---------------------------------------------------------------- souris
func _press(p: Vector2, e: InputEventMouseButton) -> void:
	var g := gate_at(p)
	if g >= 0.0:
		drag = {"k": "gate", "g": g, "to": g}
		return
	if p.x > 860 and p.x < 1060 and p.y > TOP and p.y < BOT:
		drag = {"k": "scrub", "p": p, "now": now, "far": false}
		if playing:
			stop()
		return
	var q := spot(p)
	if q.is_empty():
		return
	side = q[0]
	if e.shift_pressed:
		drag = {"k": "box", "t": t_at(p.y), "p": p, "had": sel.duplicate() if e.ctrl_pressed else {}}
		return
	var f = note_at(p)
	if f == null:
		sel = {}
		drag = {"k": "new", "side": q[0], "lane": q[1], "t": cell(p), "dur": 0.0, "y": p.y}
		return
	var key: Array = n.key(q[0], f)
	if f[2] > 0.0 and absf(y_of(f[0] + f[2]) - p.y) < 11.0 and p.y < y_of(f[0]) - HEAD:
		drag = {"k": "size", "side": q[0], "f": f, "dur": f[2]}
		sel = {key: true}
		return
	if e.ctrl_pressed:
		if sel.has(key):
			sel.erase(key)
		else:
			sel[key] = true
		return
	drag = {"k": "move", "key": key, "t": t_at(p.y), "at": q, "du": 0.0, "dl": 0, "ds": 0, "solo": sel.has(key), "p": p}
	if not sel.has(key):
		sel = {key: true}

func _drag(p: Vector2) -> void:
	match drag.k:
		"new":
			var d: float = n.snap(t_at(p.y), st.div) - drag.t
			drag.dur = n.room(drag.side, drag.lane, drag.t, d) if d > 0.01 and drag.y - p.y > 12.0 else 0.0
		"size":
			drag.dur = n.room(drag.side, drag.f[1], drag.f[0], maxf(0.0, n.snap(t_at(p.y), st.div) - drag.f[0]))
		"move":
			if p.distance_to(drag.p) < 7.0 and drag.du == 0.0:
				return
			var t0: float = drag.key[2]
			drag.du = n.u_of(n.snap(t0 + t_at(p.y) - drag.t, st.div)) - n.u_of(t0) if absf(p.y - drag.p.y) > 7.0 else 0.0
			var q := spot(Vector2(clampf(p.x, X0[0], X0[1] + LANE * 4.0 - 1.0), clampf(p.y, TOP, BOT)))
			if not q.is_empty():
				drag.dl = q[1] - drag.at[1]
				drag.ds = q[0] - drag.at[0]
		"box":
			var a := minf(drag.t, t_at(p.y))
			var b := maxf(drag.t, t_at(p.y))
			var x0 := minf(drag.p.x, p.x)
			var x1 := maxf(drag.p.x, p.x)
			sel = drag.had.duplicate()
			for sd in 2:
				var li: Array = n.notes(sd)
				for i in range(n.from(li, a), li.size()):
					if li[i][0] > b:
						break
					var x: float = X0[sd] + li[i][1] * LANE
					if x + LANE > x0 and x < x1:
						sel[n.key(sd, li[i])] = true
		"scrub":
			if absf(p.y - drag.p.y) > 5.0:
				drag.far = true
			if drag.far:
				now = clampf(drag.now + (p.y - drag.p.y) / zoom, 0.0, n.length - 0.05)
		"gate":
			drag.to = n.snap(t_at(p.y), st.div)
		"erase":
			var f = note_at(p)
			if f != null:
				drag.sel[n.key(spot(p)[0], f)] = true

func _release(p: Vector2) -> void:
	var d := drag
	drag = {}
	match d.k:
		"new":
			if n.add(d.side, d.lane, d.t, d.dur):
				sel = {[d.side, d.lane, d.t]: true} if d.dur > 0.0 else {}
				if not playing:
					main.play_sfx("hit_0")
		"size":
			n.resize(d.side, d.f, d.dur)
		"move":
			if d.du != 0.0 or d.dl != 0 or d.ds != 0:
				sel = n.move(sel, d.du, d.dl, d.ds)
				side = clampi(d.at[0] + d.ds, 0, 1)
			elif d.solo:
				sel = {d.key: true}
		"scrub":
			if not d.far:
				now = clampf(n.snap(t_at(p.y), st.div), 0.0, n.length - 0.05)
		"gate":
			n.move_gate(d.g, d.to)
		"erase":
			n.erase(d.sel)
			sel = {}

func _erase(p: Vector2) -> void:
	var g := gate_at(p)
	if g >= 0.0:
		n.toggle_gate(g)
		return
	drag = {"k": "erase", "sel": {}}
	_drag(p)

func wheel(d: int, e: InputEventMouse) -> void:
	if e.ctrl_pressed:
		zoom = clampf(zoom * pow(1.15, d), 80.0, 1800.0)
	elif panel in ["", "tempo"]:
		loop = []
		if playing:
			jump(n.t_of(n.u_of(now) + d * 2.0))
		else:
			var u: float = roundf(n.u_of(now) * st.div) / st.div + float(d) / st.div
			jump(n.t_of(u))

# ---------------------------------------------------------------- enregistrement en direct
func _rec_start() -> void:
	if playing:
		stop()
	var from: float = n.snap(now, 1)
	rec = {"from": from, "put": [], "gates": [], "down": {}, "side": side}
	sel = {}
	play(from - 4.0 * n.spbs[clampi(int(n.u_of(from)), 0, n.spbs.size() - 1)])
	_say(Game.t("Joue avec tes touches. Espace pose une bifurcation, Échap termine").replace(Game.t("Espace"), Game.key_label(4)))

func _rec_key(k: int, down: bool, t: float) -> void:
	if k == KEY_KP_ENTER:
		k = KEY_ENTER
	var l: int = Game.opt.binds.find(k)
	if l >= 0 and l < 4:
		if down and not rec.down.has(l) and t >= rec.from - 0.5 / st.div * 0.5:
			rec.down[l] = [n.snap(t, st.div), t, side]
			main.play_sfx("hit_0")
		elif not down and rec.down.has(l):
			var q: Array = rec.down[l]
			rec.down.erase(l)
			var d := 0.0
			if t - q[1] > 0.22:
				d = maxf(0.0, n.snap(t, st.div) - q[0])
			rec.put.append([q[2], [q[0], l, d]])
	elif l == 4 and down and t >= rec.from:
		var g: float = n.snap(t, st.div)
		if not rec.gates.any(func(x): return absf(x - g) < 0.3):
			rec.gates.append(g)
			side = 1 - side
			main.play_sfx("lune" if side == 1 else "soleil")

func _rec_stop() -> void:
	for l in rec.down.keys():
		_rec_key(Game.opt.binds[l], false, now)
	var r := rec
	rec = {}
	stop()
	now = r.from
	side = r.side
	sel = n.record(r.put, r.gates)
	_say(Game.t("%d notes enregistrées, Ctrl Z pour refaire") % sel.size() if not sel.is_empty() else Game.t("Rien d’enregistré"))

# ---------------------------------------------------------------- clavier
func _input(e: InputEvent) -> void:
	if main.busy or leaving:
		return
	if e is InputEventMouse:
		mouse = make_input_local(e).position
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			if panel in ["", "tempo"]:
				wheel(1, e)
			else:
				_step(-1)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			if panel in ["", "tempo"]:
				wheel(-1, e)
			else:
				_step(1)
		elif not rec.is_empty():
			return
		elif e.pressed and edit.is_empty() and drag.is_empty():
			if e.button_index == MOUSE_BUTTON_LEFT:
				if not _hot(mouse, 1) and panel == "":
					_press(mouse, e)
			elif e.button_index == MOUSE_BUTTON_RIGHT:
				if not _hot(mouse, -1) and panel == "":
					_erase(mouse)
		elif not e.pressed and not drag.is_empty() and e.button_index == (MOUSE_BUTTON_RIGHT if drag.k == "erase" else MOUSE_BUTTON_LEFT):
			_drag(mouse)
			_release(mouse)
	elif e is InputEventMouseMotion:
		if not drag.is_empty():
			_drag(mouse)
		elif panel != "" and edit.is_empty() and not tapping:
			for h in hot:
				if h.has("row") and h.r.has_point(mouse):
					row = h.row
	if not e is InputEventKey:
		return
	if not rec.is_empty():
		if e.echo:
			return
		if e.pressed and e.keycode in [KEY_ESCAPE, KEY_R] and not Game.opt.binds.has(e.keycode):
			_rec_stop()
			return
		var k: int = e.physical_keycode if e.physical_keycode != 0 else e.keycode
		var late := clampf((Time.get_ticks_usec() - frame_us) / 2000000.0, 0.0, 0.025)
		_rec_key(k, e.pressed, now + late * SPEEDS[st.speed])
		return
	if not e.pressed:
		return
	if not edit.is_empty():
		_type(e)
	elif tapping:
		if not e.echo:
			_tap(e)
	elif panel != "":
		_panel_key(e)
	elif e.ctrl_pressed:
		_ctrl(e)
	else:
		_key(e)

## Zone cliquée ; le clic droit recule la valeur quand c'est possible.
func _hot(p: Vector2, d: int) -> bool:
	for h in hot:
		if h.r.has_point(p):
			if d < 0 and h.has("back"):
				h.back.call()
			elif d > 0:
				h.f.call()
			return d > 0 or h.has("back")
	return false

func _ctrl(e: InputEventKey) -> void:
	match e.keycode:
		KEY_S:
			if not e.echo:
				save()
		KEY_Z:
			_undo(not e.shift_pressed)
		KEY_Y:
			_undo(false)
		KEY_A:
			sel = {}
			for q in n.notes(side):
				sel[n.key(side, q)] = true
		KEY_C, KEY_X:
			var c: int = n.copy(sel)
			if c > 0:
				_say(Game.t("%d notes copiées") % c)
			if e.keycode == KEY_X:
				n.erase(sel)
				sel = {}
		KEY_V:
			if not n.clip.is_empty():
				sel = n.paste(n.snap(now, st.div))
		KEY_M:
			sel = n.mirror(sel)

func _undo(back: bool) -> void:
	if not drag.is_empty():
		return
	if n.step_back() if back else n.step_forward():
		sel = {}
		_colors()
	else:
		_say(Game.t("Rien à annuler") if back else Game.t("Rien à refaire"))

func _key(e: InputEventKey) -> void:
	if e.echo and not e.keycode in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_PAGEUP, KEY_PAGEDOWN]:
		return
	if not drag.is_empty():
		return
	match e.keycode:
		KEY_SPACE:
			if playing:
				stop()
			else:
				play(now if now < n.length - 0.2 else 0.0)
		KEY_R: _rec_start()
		KEY_F5: test()
		KEY_UP, KEY_DOWN:
			var d := 1 if e.keycode == KEY_UP else -1
			if not sel.is_empty() and e.alt_pressed:
				sel = n.move(sel, float(d) / st.div, 0, 0)
			else:
				var w := InputEventMouseButton.new()
				wheel(d, w)
		KEY_LEFT, KEY_RIGHT:
			var d := 1 if e.keycode == KEY_RIGHT else -1
			if sel.is_empty():
				_div(d)
			elif e.shift_pressed:
				sel = n.move(sel, 0.0, 0, d)
				side = clampi(side + d, 0, 1)
			else:
				sel = n.move(sel, 0.0, d, 0)
		KEY_PAGEUP: jump(n.t_of(roundf(n.u_of(now)) + 4.0))
		KEY_PAGEDOWN: jump(n.t_of(roundf(n.u_of(now)) - 4.0))
		KEY_HOME: jump(0.0)
		KEY_END: jump(n.last_note())
		KEY_DELETE, KEY_BACKSPACE:
			n.erase(sel)
			sel = {}
		KEY_B:
			var t: float = n.snap(now, st.div)
			_say(Game.t("Bifurcation posée") if n.toggle_gate(t) else Game.t("Bifurcation enlevée"))
		KEY_N:
			sk = n.add_section(n.snap(now, st.div))
			_open("section")
		KEY_V: _speed(1)
		KEY_C: st.hits = not st.hits
		KEY_M: st.metro = not st.metro
		KEY_TAB: _next_diff(-1 if e.shift_pressed else 1)
		KEY_I: _open("fiche")
		KEY_T: _open("tempo")
		KEY_L: _open("outils")
		KEY_D: _open("diffs")
		KEY_K:
			_check()
			_open("verif")
		KEY_H, KEY_F1: _open("aide")
		KEY_F11: _full()
		KEY_ESCAPE:
			if playing:
				stop()
			elif not sel.is_empty():
				sel = {}
			else:
				quit()

func _full() -> void:
	var w := get_window()
	w.mode = Window.MODE_WINDOWED if w.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN

func _div(d: int) -> void:
	st.div = DIVS[posmod(DIVS.find(st.div) + d, DIVS.size())]

func _speed(d: int) -> void:
	st.speed = posmod(st.speed + d, SPEEDS.size())
	main.pitch = SPEEDS[st.speed]
	main.music.pitch_scale = main.pitch

func _next_diff(d: int) -> void:
	n.cur = n.e.order[posmod(n.e.order.find(n.cur) + d, n.e.order.size())]
	n.change += 1
	sel = {}

func save() -> void:
	if n.save():
		load("res://scripts/progres.gd").grant("createur")
		Game.save()
		_say(Game.t("Niveau enregistré"))
		main.play_sfx("select")
	else:
		_say(Game.t("Enregistrement impossible : le disque est plein ou protégé"))

func keep_view() -> void:
	st.merge({"now": now, "zoom": zoom, "side": side, "sel": sel, "back": true}, true)

func test() -> void:
	if n.notes(0).is_empty() and n.notes(1).is_empty():
		_say(Game.t("Pose d’abord quelques notes"))
		return
	if playing:
		stop()
	n.draft()
	keep_view()
	main.play_sfx("select")
	main.test_level(st)

func quit() -> void:
	if n.dirty():
		_open("quitter")
	else:
		_leave()

func _leave() -> void:
	leaving = true
	main.music.stop()
	main.play_sfx("move")
	Game.load_library()
	Game.last_song = maxi(0, Game.index_of(n.id))
	Game.last_diff = clampi(Game.songs[Game.last_song].order.find(n.cur), 0, 99)
	main.show_menu()

# ---------------------------------------------------------------- panneaux
func _open(p: String) -> void:
	if playing:
		stop()
	panel = p
	panel_t = 0.0
	row = 0
	edit = {}
	loop = []
	hot.clear()
	if p == "diffs":
		row = n.e.order.find(n.cur)
	main.play_sfx("move")

func row_y(i: int) -> float:
	return 290.0 + i * 70.0

func _first() -> int:
	return clampi(row - 4, 0, maxi(0, rows().size() - 9))

## Lignes du panneau : l intitulé, v valeur, ch modifier (-1 ou 1), go valider, txt texte de départ à saisir puis `done`.
func rows() -> Array:
	var o := []
	match panel:
		"fiche":
			for q in [["Titre", "title"], ["Artiste", "artist"], ["Auteur du niveau", "mapper"]]:
				o.append({"l": Game.t(q[0]), "v": n.e[q[1]] if n.e[q[1]] != "" else "—", "txt": n.e[q[1]], "done": _named.bind(q[1])})
			o.append({"l": Game.t("Extrait du menu"), "v": Game.t("à partir de %s") % clock(n.e.preview), "go": func(): n.set_field("preview", snappedf(now, 0.01)), "hint": "Entrée : prendre la position actuelle"})
			o.append({"l": Game.t("Musique"), "v": Game.t("Remplacer") if n.base != "" else Game.t("Remplacer (%s, %s Mo)") % [n.audio.get_extension(), num(_heavy(), 1)], "go": _music, "hint": "Un autre fichier de la même musique : les notes sont gardées et recalées"})
			if n.e.dapres != "":
				o.append({"l": Game.t("D’après la carte de"), "v": n.e.dapres})
			for k in 2:
				o.append({"l": Game.t(["Couleur du Soleil", "Couleur de la Lune"][k]), "v": "■■■", "col": Color(n.e.colors[k]), "ch": _hue.bind(k)})
		"tempo":
			var k: int = n.tempo_at(now)
			var tm: Array = n.e.timing[k]
			o.append({"l": Game.t("Tempo"), "v": Game.t("%s BPM") % num(60.0 / tm[1]), "ch": func(d): _bpm(k, 60.0 / tm[1] + d), "txt": num(60.0 / tm[1]), "done": func(s): _bpm(k, s.replace(",", ".").to_float()), "hint": "Flèches : ±1. Entrée : taper la valeur exacte"})
			o.append({"l": Game.t("Moitié ou double"), "v": "", "two": true, "ch": func(d): _half(k, d), "hint": "Les notes restent en place, seule la grille change"})
			o.append({"l": Game.t("Premier temps"), "v": Game.t("%d ms") % roundi(tm[0] * 1000.0), "ch": func(d): _start(k, tm[0] + d * 0.001), "txt": str(roundi(tm[0] * 1000.0)), "done": func(s): _start(k, s.to_float() / 1000.0), "hint": "Flèches : ±1 ms, avec Maj ±10. Le clic doit tomber pile sur la musique"})
			o.append({"l": Game.t("Taper le rythme"), "v": Game.t("Lancer"), "go": _tap_start, "hint": "Tape une touche sur chaque temps, au moins 8 fois"})
			o.append({"l": Game.t("Détecter le tempo"), "v": Game.t("Lancer"), "go": _detect, "hint": "Remplace tous les changements de tempo"})
			o.append({"l": Game.t("Quand le tempo change"), "v": Game.t("les notes suivent") if follow else Game.t("les notes restent"), "ch": func(_d): follow = not follow})
			o.append({"l": Game.t("Nouveau tempo ici"), "v": clock(n.snap(now, 1)), "go": func(): _say(Game.t("Changement de tempo ajouté") if n.add_tempo(n.snap(now, 1)) else Game.t("Il y a déjà un tempo à cet endroit"))})
			if n.e.timing.size() > 1:
				o.append({"l": Game.t("Retirer ce tempo"), "v": Game.t("%d sur %d") % [k + 1, n.e.timing.size()], "go": func(): n.drop_tempo(k)})
		"diffs":
			for c in n.e.order:
				o.append({"l": label(c), "v": "★ %s, %d notes" % [num(Game.difficulty(n.e.charts[c].soleil).star, 1), n.e.charts[c].soleil.size()], "go": func():
					n.cur = c
					n.change += 1
					sel = {}
					_open(""), "bold": c == n.cur})
			o.append({"l": Game.t("Nouvelle, vide"), "v": Game.t("Ajouter"), "go": func(): n.add_diff("4K"); row = n.e.order.size() - 1})
			o.append({"l": Game.t("Copie de %s") % label(n.cur), "v": Game.t("Ajouter"), "go": func(): n.add_diff(label(n.cur), n.cur); row = n.e.order.size() - 1})
			o.append({"l": Game.t("Renommer %s") % label(n.cur), "v": Game.t("Modifier"), "txt": label(n.cur), "done": func(s): n.rename_diff(s), "hint": "Facile, Normal et Difficile reprennent les règles du jeu"})
			o.append({"l": Game.t("Supprimer %s") % label(n.cur), "v": Game.t("Supprimer"), "go": func(): _say(Game.t("Supprimée. Ctrl Z pour la reprendre") if n.drop_diff() else Game.t("Il faut garder au moins une difficulté"))})
		"section":
			var q: Dictionary = n.e.sections[sk]
			var m := 0
			for i in 3:
				if absf(MOODS[i][0] - q.intensity) < absf(MOODS[m][0] - q.intensity):
					m = i
			o.append({"l": Game.t("Ambiance"), "v": Game.t(MOODS[m][1]), "ch": func(d): n.set_section(sk, "intensity", MOODS[posmod(m + d, 3)][0]), "hint": "Change le décor et la force des effets"})
			var mo := int(q.get("monde", -1))
			o.append({"l": Game.t("Décor"), "v": Game.t(PLAY.MONDES[mo]) if PLAY.MONDES.has(mo) else Game.t("Choisi par le jeu"), "ch": func(d):
				var k: Array = [-1] + PLAY.MONDES.keys()
				n.set_section(sk, "monde", k[posmod(maxi(0, k.find(mo)) + d, k.size())]), "hint": "Le monde traversé pendant cette partie"})
			o.append({"l": Game.t("Nom affiché en jeu"), "v": Game.t(q.name) if q.name != "" else "—", "txt": Game.t(q.name), "done": func(s): n.set_section(sk, "name", s.left(40))})
			o.append({"l": Game.t("Début"), "v": clock(q.t), "ch": func(d): n.set_section(sk, "t", n.shift(q.t, float(d) / st.div))})
			o.append({"l": Game.t("Section"), "v": Game.t("%d sur %d") % [sk + 1, n.e.sections.size()], "ch": func(d):
				sk = posmod(sk + d, n.e.sections.size())
				now = n.e.sections[sk].t})
			if sk > 0:
				o.append({"l": Game.t("Retirer cette section"), "v": Game.t("Supprimer"), "go": func(): n.drop_section(sk); _open("")})
		"outils":
			o.append({"l": Game.t("Version ÉCLIPSE"), "v": Game.t("Lancer"), "go": _eclipse, "hint": "Pose les bifurcations et la Lune de toutes les difficultés, à partir de leurs notes"})
			o.append({"l": Game.t("Copier le Soleil sur la Lune"), "v": Game.t("Lancer"), "go": func(): _fill(1, n.notes(0))})
			o.append({"l": Game.t("Générer la Lune"), "v": Game.t("Lancer"), "go": _make.bind(1), "hint": "Écrit les notes d’après la musique, à la place de celles du côté"})
			o.append({"l": Game.t("Générer le Soleil"), "v": Game.t("Lancer"), "go": _make.bind(0), "hint": "Écrit les notes d’après la musique, à la place de celles du côté"})
			o.append({"l": Game.t("Placer les drops et les sections"), "v": Game.t("Lancer"), "go": _find_sections, "hint": "Cherche dans la musique les vrais changements, à la place des sections actuelles"})
			o.append({"l": Game.t("Vider la Lune"), "v": Game.t("Lancer"), "go": func(): _fill(1, [])})
			o.append({"l": Game.t("Vider le Soleil"), "v": Game.t("Lancer"), "go": func(): _fill(0, [])})
		"verif":
			o.append({"l": Game.t("Partager ce niveau"), "v": Game.t("Créer un fichier .eclipse"), "go": share})
			for q in issues.slice(0, 200):
				o.append({"l": "%s, %s" % [label(q.diff), clock(q.t)], "v": Game.t(q.text), "col": Color("ff6a78") if q.bad else GOLD, "go": _goto.bind(q)})
		"quitter":
			o.append({"l": Game.t("Enregistrer et quitter"), "v": "", "go": func():
				if n.save():
					_leave()
				else:
					_say(Game.t("Enregistrement impossible : le disque est plein ou protégé"))})
			o.append({"l": Game.t("Quitter sans enregistrer"), "v": "", "go": func(): n.drop_draft(); _leave()})
			o.append({"l": Game.t("Rester"), "v": "", "go": func(): _open("")})
	return o

const TITLES := {"fiche": "Fiche", "tempo": "Tempo", "diffs": "Difficultés", "section": "Section", "outils": "Outils", "verif": "Vérifier", "quitter": "Quitter ?", "aide": "Aide"}
const HELP := [
	["Clic", "poser une note, glisser vers le haut pour une tenue"], ["Clic droit", "enlever une note, une bifurcation"], ["Maj glisser", "sélectionner, puis déplacer à la souris"],
	["Molette", "avancer et reculer"], ["Ctrl molette", "zoomer"], ["Espace", "écouter, V pour ralentir"], ["R", "enregistrer en jouant avec tes touches"], ["F5", "tester à partir d’ici"],
	["Gauche Droite", "précision de la grille"], ["Ctrl C V M", "copier, coller, miroir"], ["Ctrl Z Y", "annuler, refaire"], ["B", "bifurcation"], ["N", "nouvelle section : ambiance du décor"],
	["D L T I", "difficultés, outils, tempo, fiche"], ["K", "vérifier et partager"], ["Ctrl S", "enregistrer"]]

func label(c: String) -> String:
	return Game.t(Game.DIFF_NAMES[Game.DIFFS.find(c)]) if c in Game.DIFFS else c

func num(v: float, d := 2) -> String:
	var s := "%.*f" % [d, v]
	if d > 1:
		s = s.rstrip("0").trim_suffix(".")
	return s.replace(".", Game.dot())

func clock(t: float) -> String:
	return "%d:%02d%s%02d" % [int(t) / 60, int(t) % 60, Game.dot(), int(t * 100.0) % 100]

func _step(d: int) -> void:
	if edit.is_empty() and not tapping and panel != "aide":
		row = posmod(row + d, maxi(1, rows().size()))

func _panel_key(e: InputEventKey) -> void:
	if e.keycode == KEY_ESCAPE or panel == "aide":
		if not e.echo:
			_open("")
		return
	if e.ctrl_pressed and e.keycode in [KEY_Z, KEY_Y, KEY_S]:
		_ctrl(e)
		sk = mini(sk, n.e.sections.size() - 1)
		row = clampi(row, 0, maxi(0, rows().size() - 1))
		return
	match e.keycode:
		KEY_UP, KEY_DOWN:
			_step(1 if e.keycode == KEY_DOWN else -1)
			main.play_sfx("move")
		KEY_LEFT, KEY_RIGHT: _alter(row, (1 if e.keycode == KEY_RIGHT else -1) * (10 if e.shift_pressed and panel == "tempo" and row == 2 else 1))
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if e.echo:
				pass
			elif e.keycode == KEY_SPACE and panel == "tempo":
				_loop()
			else:
				_do(row)
		KEY_M:
			if panel == "tempo":
				tic = not tic
			else:
				st.metro = not st.metro
		KEY_F11: _full()

func _alter(i: int, d: int) -> void:
	var r := rows()
	if i < r.size() and r[i].has("ch"):
		r[i].ch.call(d)
		_colors()
		main.play_sfx("move")

func _do(i: int) -> void:
	var r := rows()
	if i >= r.size():
		return
	if r[i].has("txt"):
		edit = {"buf": r[i].txt, "done": r[i].done}
	elif r[i].has("go"):
		r[i].go.call()
		row = clampi(row, 0, maxi(0, rows().size() - 1))
		main.play_sfx("select")
	elif r[i].has("ch"):
		_alter(i, 1)

func _type(e: InputEventKey) -> void:
	match e.keycode:
		KEY_ESCAPE: edit = {}
		KEY_ENTER, KEY_KP_ENTER:
			var d := edit
			edit = {}
			d.done.call(d.buf.strip_edges())
			row = clampi(row, 0, maxi(0, rows().size() - 1))
			main.play_sfx("select")
		KEY_BACKSPACE: edit.buf = "" if e.ctrl_pressed else edit.buf.left(-1)
		_:
			if e.keycode == KEY_V and e.ctrl_pressed:
				edit.buf = (edit.buf + DisplayServer.clipboard_get().replace("\n", " ").replace("\r", "")).left(100)
			elif e.unicode >= 32 and not e.ctrl_pressed and edit.buf.length() < 100:
				edit.buf += char(e.unicode)

func _named(s: String, field: String) -> void:
	if field == "title" and s == "":
		return
	n.set_field(field, s)
	if field == "mapper":
		Game.opt.auteur = s     # repris pour les prochains niveaux
		Game.save()

func _hue(d: int, k: int) -> void:
	var c := Color(n.e.colors[k])
	var a: Array = n.e.colors.duplicate()
	a[k] = Color.from_hsv(fposmod(c.h + d / 24.0, 1.0), clampf(c.s, 0.55, 0.8), maxf(c.v, 0.9)).to_html(false)
	n.set_field("colors", a)

func _goto(q: Dictionary) -> void:
	_open("")
	n.cur = q.diff
	n.change += 1
	side = q.side
	now = clampf(q.t, 0.0, n.length)
	sel = {[q.side, q.lane, q.t]: true} if q.lane >= 0 else {}

func _fill(sd: int, a: Array) -> void:
	n.fill(sd, a)
	side = sd
	_open("")
	_say(Game.t("Fait. Ctrl Z pour annuler"))

## Écrit un côté d'après la musique, avec une densité qui suit la difficulté.
func _make(sd: int) -> void:
	if an == null:
		_say(Game.t("Analyse de la musique en cours"))
		return
	var lv: int = 3 if n.cur.to_lower().begins_with("expert") else Game.DIFFS.find(n.cur)
	if lv < 0:
		lv = 1 if star < 0.1 else (0 if star < 1.2 else (1 if star < 2.4 else 2))
	_tune()
	var one: bool = n.e.timing.size() == 1
	var p: Array = an.dense(lv, sd)
	var secs: Array = n.e.sections
	var gates: Array = n.e.gates
	var out := []
	if _work(func(): out.append_array(an.chart(an.onsets(), secs, gates, p[0], p[1], p[2], p[3])), func():
			var a := []
			for q in Importer.clean(out.map(func(x): return x if one else [n.snap(x[0], 4), x[1], x[2]])):
				if q[0] < n.length - 0.1:
					a.append([q[0], int(q[1]), q[2]])
			_fill(sd, a)):
		_say(Game.t("Création des notes"))

## L'analyse suit le tempo du niveau.
func _tune() -> void:
	an.bpm = 60.0 / n.e.timing[0][1]
	an.phase = n.beats[0]
	an.confidence = 1.0 if n.e.timing.size() == 1 else 0.0

## Donne à une carte à un seul côté ses bifurcations et sa Lune.
func _eclipse() -> void:
	if an == null:
		_say(Game.t("Analyse de la musique en cours"))
		return
	_tune()
	var g := []
	var moons := {}
	var charts: Dictionary = n.e.charts.duplicate()
	var secs: Array = n.e.sections
	if _work(func():
			g.append_array(n.crossroads())
			var on: Array = an.onsets()
			for k in charts:
				moons[k] = an.moon_of(charts[k].soleil, on, secs, g), func():
			n.moonrise(g, moons)
			_open("")
			_say(Game.t("Lune et %d bifurcations créées. F5 pour essayer, Ctrl Z pour revenir") % g.size())):
		_say(Game.t("Création de la Lune et des bifurcations"))

# ---------------------------------------------------------------- musique
func _music() -> void:
	DisplayServer.file_dialog_show(Game.t("Choisir une musique"), OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS), "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILE,
		PackedStringArray([Game.t("*.mp3,*.ogg,*.wav,*.flac;Musiques")]),
		func(ok: bool, paths: PackedStringArray, _f: int): if ok and not paths.is_empty(): change_music(paths[0]))

## Lit l'autre fichier, retrouve son avance sur l'ancien, et recale tout.
func change_music(p: String) -> void:
	if an == null:
		_say(Game.t("Analyse de la musique en cours"))
		return
	var o := {}
	var was = an
	if _work(func():
			var by := FileAccess.get_file_as_bytes(p)
			var ext := p.get_extension().to_lower()
			var fl = load("res://scripts/flac.gd")
			if fl.start_of(by) >= 0:
				by = fl.new().to_wav(by)
				ext = "wav"
			o.st = Importer.decode(ext, by)
			if o.st == null or o.st.get_length() < 5.0:
				return
			o.an = load("res://scripts/analyse.gd").new()
			o.an.run(o.st)
			o.gap = was.gap_with(o.an)
			o.by = by
			o.ext = ext, func():
			if not o.has("gap"):
				_say(Game.t("Ce fichier audio est illisible"))
				return
			var same: bool = o.gap[1] > 0.5
			var d: float = o.gap[0] if same else 0.0
			if n.last_note() + d > o.st.get_length():
				_say(Game.t("Musique trop courte : la dernière note est à %s") % clock(n.last_note()))
				return
			main.music.stop()
			if not n.change_music(o.by, o.ext, o.st.get_length(), d):
				_say(Game.t("Enregistrement impossible : le disque est plein ou protégé"))
				return
			st.stream = o.st
			o.an.keep(n.path_of(n.id).path_join("analyse.bin"))
			_heard(o.an)
			Game.load_library()
			_sound()
			sel = {}
			now = minf(now, n.length)
			_say((Game.t("Musique remplacée, notes recalées de %+d ms") % roundi(d * 1000.0)) if same else Game.t("Musique remplacée. Elle ne ressemble pas à l’ancienne : vérifie le tempo"))):
		_say(Game.t("Lecture de la nouvelle musique"))

# ---------------------------------------------------------------- tempo
## Écoute deux mesures en boucle, avec le clic.
func _loop() -> void:
	if playing:
		stop()
		return
	var i := clampi(int(n.u_of(maxf(now, 0.0))), 0, n.beats.size() - 1)
	while i > 0 and not n.bars[i]:
		i -= 1
	loop = [n.beats[i], n.beats[i + 8] if i + 8 < n.beats.size() else n.length - 0.3]
	if loop[1] - loop[0] > 0.5:
		play(loop[0])

func _half(k: int, d: int) -> void:
	var b: float = 60.0 / n.e.timing[k][1] * (2.0 if d > 0 else 0.5)
	if b < 20.0 or b > 600.0 or not n.set_tempo(k, n.e.timing[k][0], 60.0 / b, false):
		_say(Game.t("Tempo entre 20 et 600 BPM"))

func _bpm(k: int, b: float) -> void:
	if b < 20.0 or b > 600.0 or not n.set_tempo(k, n.e.timing[k][0], 60.0 / b, follow):
		_say(Game.t("Tempo entre 20 et 600 BPM"))

func _start(k: int, t: float) -> void:
	if not n.set_tempo(k, snappedf(t, 0.001), n.e.timing[k][1], follow):
		_say(Game.t("Impossible de placer le tempo ici"))

func _detect() -> void:
	if an == null:
		_say(Game.t("Analyse de la musique en cours"))
		return
	if _work(func(): an.find_tempo(), func():
			n.set_timing([[an.phase, 60.0 / an.bpm]])
			_say(Game.t("Tempo détecté : %s BPM") % num(an.bpm))):
		_say(Game.t("Recherche du tempo"))

func _find_sections() -> void:
	if an == null:
		_say(Game.t("Analyse de la musique en cours"))
		return
	var a: Array = an.sections(n.beats)
	n.set_field("sections", a)
	_say(Game.t("%d sections placées. Ctrl Z pour revenir") % a.size())

func _tap_start() -> void:
	tapping = true
	loop = []
	taps.clear()
	play(now)

func _tap(e: InputEventKey) -> void:
	if e.keycode in [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER]:
		tapping = false
		var t0 := now
		stop()
		var r := tap_fit(taps)
		if e.keycode != KEY_ESCAPE and not r.is_empty():
			var k: int = n.tempo_at(t0)
			var old: float = n.e.timing[k][0]
			var start: float = r[0] + roundf((old - r[0]) / r[1]) * r[1]
			if n.set_tempo(k, snappedf(maxf(start, 0.0) if k > 0 else start, 0.001), r[1], follow):
				_say(Game.t("Tempo réglé : %s BPM") % num(60.0 / r[1]))
		return
	taps.append(now)
	main.pulse(1.0)

## Droite la plus proche des frappes : [départ, durée d'un temps].
static func tap_fit(p: PackedFloat64Array) -> Array:
	if p.size() < 8:
		return []
	var d := []
	for i in range(1, p.size()):
		d.append(p[i] - p[i - 1])
	d.sort()
	var m: float = d[d.size() / 2]
	if m < 0.1:
		return []
	var sx := 0.0
	var sy := 0.0
	var sxx := 0.0
	var sxy := 0.0
	var x := 0.0
	for i in p.size():
		if i > 0:
			x += maxf(1.0, roundf((p[i] - p[i - 1]) / m))
		sx += x
		sy += p[i]
		sxx += x * x
		sxy += x * p[i]
	var c := p.size()
	var b := (c * sxy - sx * sy) / (c * sxx - sx * sx)
	var a := (sy - b * sx) / c
	var bpm := 60.0 / b
	if absf(bpm - roundf(bpm)) < 0.35:     # presque tous les morceaux ont un tempo entier
		b = 60.0 / roundf(bpm)
		a = (sy - b * sx) / c
	return [a, b]

# ---------------------------------------------------------------- partage
func share() -> void:
	_check()
	if issues.any(func(q): return q.bad):
		_say(Game.t("Corrige d’abord les erreurs en rouge"))
		return
	if n.dirty() and not n.save():
		_say(Game.t("Enregistrement impossible : le disque est plein ou protégé"))
		return
	var nm: String = n.e.title.validate_filename().strip_edges()
	DisplayServer.file_dialog_show(Game.t("Partager ce niveau"), OS.get_system_dir(OS.SYSTEM_DIR_DESKTOP), (nm if nm != "" else "niveau") + ".eclipse", false, DisplayServer.FILE_DIALOG_MODE_SAVE_FILE,
		PackedStringArray([Game.t("*.eclipse;Niveau ÉCLIPSE")]),
		func(ok: bool, paths: PackedStringArray, _f: int): if ok and not paths.is_empty(): _shared(paths[0]))

func _shared(p: String) -> void:
	if p.get_extension().to_lower() != "eclipse":
		p += ".eclipse"
	_say(Game.t("Fichier créé : %s. Ton pote le glisse dans son jeu") % p.get_file() if n.pack(n.id, p) else Game.t("Impossible d’écrire ce fichier"))

func import_files(_f: PackedStringArray) -> void:
	_say(Game.t("Reviens au menu pour importer"))

# ---------------------------------------------------------------- dessin
func _draw() -> void:
	hot.clear()
	duals.clear()
	draw_set_transform(Vector2.ZERO)
	if panel in ["", "tempo"]:
		_draw_board()
		if panel == "tempo":
			_draw_tempo()
	elif panel == "aide":
		_draw_help()
	else:
		_draw_panel()
	draw_set_transform(Vector2.ZERO)
	if real - status_t < 6.0 and status != "":
		both(Game.bold, Vector2(960, 986), Game.fit(Game.bold, status, 26, 1500), 26)

func _cut(x: float, y0: float, y1: float, w: float, c: Color) -> void:
	y0 = maxf(y0, TOP)
	y1 = minf(y1, BOT)
	if y1 > y0:
		draw_rect(Rect2(x, y0, w, y1 - y0), c)

func _note(sd: int, f: Array, a := 1.0) -> void:
	var y := y_of(f[0])
	var x: float = X0[sd] + f[1] * LANE + 6.0
	var outer: bool = f[1] == 0 or f[1] == 3
	var c := (CHALK if outer else ray()) if sd == 1 else (INK.lerp(day(), 0.38) if outer else INK)
	var key: Array = n.key(sd, f)
	if warn.has(key):
		c = RED if warn[key] else GOLD.lerp(INK, 0.3)
	if f[2] > 0.0:
		_cut(x + 16.0, y_of(f[0] + f[2]), y - HEAD, LANE - 44.0, fade(c, 0.45 * a))
		_cut(x + 16.0, y_of(f[0] + f[2]), y_of(f[0] + f[2]) + 7.0, LANE - 44.0, fade(c, a))
	_cut(x, y - HEAD, y, LANE - 12.0, fade(c, a))
	if sel.has(key) and y > TOP and y - HEAD < BOT:
		var top := maxf(TOP, minf(y - HEAD, y_of(f[0] + f[2])))
		draw_rect(Rect2(x - 3.0, top - 3.0, LANE - 6.0, minf(y, BOT) - top + 6.0), GOLD if sd == 1 else CHALK, false, 4.0)

func _draw_board() -> void:
	var a := t_at(BOT)
	var b := t_at(TOP)
	var solo := panel == "tempo"     # la nuit laisse sa place aux réglages
	for sd in 1 if solo else 2:
		var ink := CHALK if sd == 1 else INK
		draw_rect(Rect2(X0[sd], TOP, LANE * 4.0, BOT - TOP), fade(Color("05060d") if sd == 1 else INK, 0.35 if sd == 1 else 0.10))
		for l in 5:
			draw_rect(Rect2(X0[sd] + l * LANE - 1.0, TOP, 2.0, BOT - TOP), fade(ink, 0.35 if l in [0, 4] else 0.16))
	# grille
	var i0: int = clampi(int(floorf(n.u_of(maxf(a, 0.0)))), 0, n.beats.size() - 1)
	var div: int = st.div
	while div > 1 and n.spbs[i0] * zoom / div < 11.0:
		div = maxi(1, div / 2)
	for i in range(i0, n.beats.size()):
		if n.beats[i] > b:
			break
		for k in div:
			var t: float = n.t_of(i + float(k) / div)
			if k > 0 and i + 1 < n.beats.size() and t >= n.beats[i + 1] - 0.001:
				break
			var y := y_of(t)
			if y < TOP or y > BOT or t > n.length:
				continue
			var al := (0.6 if n.bars[i] else 0.32) if k == 0 else 0.13
			var h := 3.0 if k == 0 and n.bars[i] else 1.5
			draw_rect(Rect2(X0[0], y - h / 2.0, LANE * 4.0, h), fade(INK, al))
			if not solo:
				draw_rect(Rect2(X0[1], y - h / 2.0, LANE * 4.0, h), fade(CHALK, al * 0.7))
	# forme d'onde, le long de la frontière
	if an != null:
		var step := maxi(1, int(2.0 / (an.dt * zoom)))
		var f0 := maxi(0, int(a / an.dt) / step * step)
		var h: float = an.dt * step * zoom
		for i in range(f0, mini(an.frames, int(b / an.dt) + 1), step):
			var y := y_of(an.time_of(i))
			if y < TOP or y > BOT:
				continue
			var w := 78.0 * minf(1.0, sqrt(an.energy[i] / peak))
			draw_rect(Rect2(960.0 - w, y - h, w, h + 0.5), fade(INK, 0.5))
			draw_rect(Rect2(960.0, y - h, w, h + 0.5), fade(CHALK, 0.42))
	else:
		both(Game.light, Vector2(960, 480), Game.t("Analyse…"), 24)
	# début et fin du morceau
	for t in [0.0, n.length]:
		var y := y_of(t)
		if y > TOP and y < BOT:
			draw_rect(Rect2(380, y - 2, 580, 4), INK)
			draw_rect(Rect2(960, y - 2, 80 if solo else 580, 4), CHALK)
	# notes
	var hide: Dictionary = drag.sel if drag.get("k") == "erase" else (sel if drag.get("k") == "move" and (drag.du != 0.0 or drag.dl != 0 or drag.ds != 0) else {})
	for sd in 1 if solo else 2:
		var li: Array = n.notes(sd)
		for i in range(n.from(li, a - longest[sd] - 0.01), li.size()):
			if li[i][0] > b:
				break
			if drag.get("k") == "size" and drag.side == sd and li[i] == drag.f:
				_note(sd, [li[i][0], li[i][1], drag.dur])
			else:
				_note(sd, li[i], 0.25 if hide.has(n.key(sd, li[i])) else 1.0)
	if drag.get("k") == "move" and not hide.is_empty():
		for q in n.picked(sel):
			var l: int = clampi(q[1][1] + drag.dl, 0, 3)
			_note(clampi(q[0] + drag.ds, 0, 1), [n.shift(q[1][0], drag.du), l, q[1][2]], 0.8)
	elif drag.get("k") == "new":
		_note(drag.side, [drag.t, drag.lane, drag.dur], 0.75)
	elif drag.get("k") == "box":
		draw_rect(Rect2(Vector2(drag.p.x, y_of(drag.t)), Vector2.ZERO).expand(mouse), fade(GOLD, 0.25))
	elif not solo and drag.is_empty() and rec.is_empty() and note_at(mouse) == null:
		var q := spot(mouse)
		if not q.is_empty() and gate_at(mouse) < 0.0:
			_note(q[0], [cell(mouse), q[1], 0.0], 0.28)
	for q in rec.get("put", []):
		_note(q[0], q[1], 0.9)
	for l in rec.get("down", {}):
		var q: Array = rec.down[l]
		_note(q[2], [q[0], l, maxf(0.0, now - q[0]) if now - q[1] > 0.22 else 0.0], 0.9)
	# bifurcations
	for g in [] if solo else n.e.gates + rec.get("gates", []):
		var y := y_of(drag.to if drag.get("k") == "gate" and drag.g == g else g)
		if y > TOP and y < BOT:
			draw_rect(Rect2(395, y - 3, 565, 6), INK)
			draw_rect(Rect2(960, y - 3, 565, 6), GOLD)
			draw_circle(Vector2(395, y), 11, INK)
			draw_circle(Vector2(1525, y), 11, GOLD)
			both(Game.bold, Vector2(960, y - 9), Game.t("Bifurcation"), 20)
	# sections, au bord de la nuit
	for k in 0 if solo else n.e.sections.size():
		var q: Dictionary = n.e.sections[k]
		var y := y_of(q.t)
		if y > TOP + 10 and y < BOT:
			var c := [ray(), GOLD, Color("ff6a78")][0 if q.intensity < 0.45 else (1 if q.intensity < 0.85 else 2)] as Color
			draw_rect(Rect2(1540, y - 1.5, 300, 3), fade(c, 0.8))
			tx(Game.bold, 1560, y - 10, Game.fit(Game.bold, Game.t(q.name) if q.name != "" else Game.t(["Calme", "Montée", "DROP"][0 if q.intensity < 0.45 else (1 if q.intensity < 0.85 else 2)]), 24, 270), 24, c)
			hot.append({"r": Rect2(1540, y - 38, 300, 44), "f": func(): sk = k; _open("section"), "back": func(): n.drop_section(k)})
	for k in 0 if solo else n.e.timing.size():
		var y := y_of(n.e.timing[k][0])
		if n.e.timing.size() > 1 and y > TOP + 10 and y < BOT:
			tx(Game.bold, 1560, y + 26, Game.t("%s BPM") % num(60.0 / n.e.timing[k][1]), 20, fade(CHALK, 0.8))
	# ligne de lecture
	draw_rect(Rect2(380, PY - 2, 550, 4), RED if not rec.is_empty() else INK)
	if not solo:
		draw_rect(Rect2(990, PY - 2, 550, 4), Color("ff6a78") if not rec.is_empty() else CHALK)
	_draw_infos()

func _draw_infos() -> void:
	tx(Game.bold, 90, 92, Game.fit(Game.bold, n.e.title, 48, 720), 48, INK)
	tx(mid, 90, 128, Game.t("pas encore enregistré") if n.dirty() else Game.t("enregistré"), 22, soft())
	if not rec.is_empty():
		var left: float = rec.from - now
		both(Game.bold, Vector2(960, 92), str(ceili(left / n.spbs[0])) if left > 0.05 else Game.t("● Enregistrement"), 44)
	else:
		both(Game.bold, Vector2(960, 92), clock(maxf(now, 0.0)), 44)
	if panel == "tempo":
		return
	both(Game.light, Vector2(960, 126), Game.t("Soleil") + "      " + Game.t("Lune"), 22)
	var bad := issues.filter(func(q): return q.bad).size()
	tx(Game.bold, 1830, 92, Game.t("%d à corriger") % bad if bad > 0 else (Game.t("%d à vérifier") % issues.size() if not issues.is_empty() else ""), 30, Color("ff6a78") if bad > 0 else GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	if not issues.is_empty():
		hot.append({"r": Rect2(1540, 50, 300, 60), "f": _open.bind("verif")})
	var y := 210.0
	for q in [
		["Difficulté", Game.fit(Game.bold, label(n.cur), 28, 150), _open.bind("diffs"), Callable()],
		["Étoiles", "★ " + num(star, 1), Callable(), Callable()],
		["Notes", "%d + %d" % [n.notes(0).size(), n.notes(1).size()], Callable(), Callable()],
		["Grille", "1/%d" % st.div, _div.bind(1), _div.bind(-1)],
		["Vitesse", Game.t("%d %%") % roundi(SPEEDS[st.speed] * 100.0), _speed.bind(1), _speed.bind(-1)],
		["Tempo", num(60.0 / n.e.timing[n.tempo_at(now)][1]), _open.bind("tempo"), Callable()],
		["Son des notes", Game.t("oui") if st.hits else Game.t("non"), func(): st.hits = not st.hits, Callable()],
		["Clic du tempo", Game.t("oui") if st.metro else Game.t("non"), func(): st.metro = not st.metro, Callable()],
		["Outils", "L", _open.bind("outils"), Callable()],
		["Fiche", "I", _open.bind("fiche"), Callable()]]:
		pair(90, 365, y, Game.t(q[0]), q[1], false, 28)
		if q[2].is_valid():
			var r := Rect2(80, y - 34, 295, 48)
			var h := {"r": r, "f": q[2]}
			if q[3].is_valid():
				h.back = q[3]
			hot.append(h)
			if r.has_point(mouse):
				draw_rect(Rect2(90, y + 8, 275, 2), INK)
		y += 52.0
	if not sel.is_empty():
		tx(Game.bold, 90, y + 20, Game.t("%d sélectionnées") % sel.size(), 26, INK)
	if n.e.gates.is_empty():
		tx(Game.light, 1560, 210, Game.t("La Lune se joue après"), 22, fade(CHALK, 0.75))
		tx(Game.light, 1560, 238, Game.t("une bifurcation (B)"), 22, fade(CHALK, 0.75))
	if rec.is_empty():
		_foot([[Game.t("Espace écouter") if not playing else Game.t("Espace arrêter"), func(): stop() if playing else play(now)], [Game.t("R enregistrer"), _rec_start], [Game.t("F5 tester"), test], [Game.t("Ctrl S sauver"), save]],
			[[Game.t("K vérifier et partager"), func(): _check(); _open("verif")], [Game.t("H aide"), _open.bind("aide")], [Game.t("Échap menu"), quit]])
	else:
		_foot([[Game.t("Échap terminer"), _rec_stop]], [])

## Tempo : la grille et la musique restent visibles, les réglages prennent la place de la Lune.
func _draw_tempo() -> void:
	tx(Game.bold, 1090, 160, Game.t("Tempo"), 64, CHALK)
	var r := rows()
	for i in r.size():
		var q: Dictionary = r[i]
		var on := i == row
		var y := 246.0 + i * 62.0
		var full := Rect2(1070, y - 40, 780, 58)
		if on:
			pill(full, ray())
		var c := INK if on else CHALK
		tx(Game.bold if on else Game.light, 1096, y, Game.fit(Game.bold, q.l, 30, 420), 30, c)
		var v: String = q.v
		if on and not edit.is_empty():
			v = edit.buf + ("|" if fmod(real, 1.0) < 0.5 else "")
		elif on and tapping:
			var z := tap_fit(taps)
			v = Game.t("%d frappes") % taps.size() if z.is_empty() else Game.t("%s BPM, Entrée pour garder") % num(60.0 / z[1])
		if q.has("two"):
			for k in 2:
				var b := Rect2(1650 + k * 92, y - 32, 80, 42)
				pill(b, fade(c, 0.28 if b.has_point(mouse) else 0.14))
				tx(Game.bold, b.position.x + 20, y, ["÷2", "×2"][k], 28, c)
				hot.append({"r": b, "f": func(): row = i; _alter(i, -1 if k == 0 else 1), "row": i})
		elif q.has("ch") and (edit.is_empty() or not on):
			var w := Game.bold.get_string_size(v, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
			tx(Game.bold, 1790, y, v, 30, c, HORIZONTAL_ALIGNMENT_RIGHT)
			for k in 2:
				var x: float = [1790.0 - w - 48.0, 1798.0][k]
				tx(Game.bold, x + 10, y, "‹›"[k], 32, fade(c, 0.8))
				hot.append({"r": Rect2(x - 6, y - 36, 48, 52), "f": func(): row = i; _alter(i, -1 if k == 0 else 1), "row": i})
		else:
			tx(Game.bold if on else Game.light, 1826, y, Game.fit(Game.bold, v, 30, 480), 30, c, HORIZONTAL_ALIGNMENT_RIGHT)
		hot.append({"r": full, "f": func(): row = i; (_do(i) if not q.has("two") else null), "row": i})
	if row < r.size() and r[row].has("hint"):
		para(Game.light, 1096, 246.0 + r.size() * 62.0 + 10.0, Game.t(r[row].hint), 25, fade(CHALK, 0.85), 730, 2)
	_foot([[Game.t("Espace écouter en boucle") if not playing else Game.t("Espace arrêter"), _loop], [Game.t("M couper le clic") if tic else Game.t("M remettre le clic"), func(): tic = not tic]], [[Game.t("Échap retour"), _open.bind("")]])

func _draw_panel() -> void:
	tx(Game.bold, 90, 150, Game.t(TITLES[panel]), 84, INK)
	tx(mid, 92, 196, Game.fit(mid, n.e.title, 26, 700), 26, soft())
	if panel == "verif" and issues.is_empty():
		both(Game.light, Vector2(960, 420), Game.t("Aucun problème trouvé"), 34)
	if panel == "quitter":
		tx(mid, 92, 236, Game.t("Des changements ne sont pas enregistrés"), 26, INK)
	var r := rows()
	var f := _first()
	for k in mini(9, r.size() - f):
		var i := f + k
		var q: Dictionary = r[i]
		var on := i == row
		var y := row_y(k)
		_side(false)
		tx(Game.bold if on or q.get("bold", false) else mid, 880, y, Game.fit(Game.bold, q.l, 36, 770), 36, soft(0.0 if on else 0.2), HORIZONTAL_ALIGNMENT_RIGHT)
		_side(true)
		var v: String = q.v
		if on and not edit.is_empty():
			v = edit.buf + ("|" if fmod(real, 1.0) < 0.5 else "")
			while v.length() > 2 and Game.bold.get_string_size(v, HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x > 780:
				v = v.substr(1)     # la fin du texte reste visible
		elif on and tapping:
			var z := tap_fit(taps)
			v = Game.t("%d frappes") % taps.size() if z.is_empty() else Game.t("%s BPM, Entrée pour garder") % num(60.0 / z[1])
		elif on and q.has("ch"):
			v = "‹  %s  ›" % v
		tx(Game.bold if on else Game.light, 1040, y, Game.fit(Game.bold, v, 36, 790), 36, q.get("col", ray() if on else fade(CHALK, 0.78)))
		if q.has("ch"):
			hot.append({"r": Rect2(300, y - 48, 600, 68), "f": func(): row = i; _alter(i, -1), "row": i})
			hot.append({"r": Rect2(1020, y - 48, 800, 68), "f": func(): row = i; (_do(i) if q.has("txt") else _alter(i, 1)), "row": i})
		else:
			hot.append({"r": Rect2(100, y - 48, 1720, 68), "f": func(): row = i; _do(i), "row": i})
	if row < r.size() and r[row].has("hint"):
		both(Game.light, Vector2(960, 936), Game.t(r[row].hint), 26)
	_foot([[Game.t("Flèches choisir et modifier"), Callable()], [Game.t("Entrée valider"), _do.bind(row)]], [[Game.t("Échap retour"), _open.bind("")]])

func _draw_help() -> void:
	tx(Game.bold, 90, 150, Game.t("Aide"), 84, INK)
	_side(true)
	tx(Game.light, 1040, 150, Game.t("Pose des notes, écoute, teste, partage"), 30, fade(CHALK, 0.85))
	for i in HELP.size():
		var y := 262.0 + i * 43.0
		_side(false)
		tx(Game.bold, 880, y, Game.t(HELP[i][0]), 28, INK, HORIZONTAL_ALIGNMENT_RIGHT)
		_side(true)
		tx(Game.light, 1040, y, Game.t(HELP[i][1]), 28, CHALK)
	_foot([], [[Game.t("Échap retour"), _open.bind("")]])
