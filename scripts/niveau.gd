extends RefCounted
## Un niveau en cours d'édition : données et opérations, sans affichage.
## Une note est [temps, voie, durée]. Aucun tableau n'est modifié sur place : chaque opération
## en crée de nouveaux, si bien qu'une copie de l'état suffit pour annuler exactement.
const DIR := "user://morceaux"
const SIDES := ["soleil", "lune"]
const VERSIONS := 10
const UNDO := 300
const TOL := 0.004           # deux instants plus proches que ça n'en font qu'un
const GAP := 0.05            # air laissé entre une tenue et la note suivante
const MAX_NOTES := 30000
static var clip: Array = []  # presse-papiers, commun à toutes les difficultés : [décalage en temps, durée en temps, côté, voie]

var id := ""
var audio := ""
var base := ""               # morceau d'origine dont on relit les trois pistes
var added := 0
var enligne := false         # publié, ou reçu de l'espace en ligne
var recu := ""                # pseudo de l'auteur, si le niveau vient d'un autre joueur
var length := 60.0
var e := {}                  # title, artist, genre, mapper, colors, preview, order, charts, gates, sections, timing, n
var cur := ""                # difficulté en cours
var undo: Array = []
var redo: Array = []
var saved_n := 0
var next_n := 1
var change := 0              # augmente à chaque modification, pour les calculs mis de côté
var beats: Array = []
var spbs: Array = []         # durée du temps qui commence à beats[i]
var bars: Array = []         # vrai sur un premier temps de mesure

# ---------------------------------------------------------------- lecture
static func new_id() -> String:
	return Crypto.new().generate_random_bytes(6).hex_encode()

static func path_of(i: String) -> String:
	return DIR.path_join(i)

static func _num(x, lo: float, hi: float) -> float:
	return clampf(float(x), lo, hi) if (x is float or x is int) and is_finite(float(x)) else NAN

static func _txt(x, most := 120) -> String:
	if not x is String:
		return ""
	var o := ""
	for c: String in x.left(most):
		if c.unicode_at(0) >= 32 and not c.unicode_at(0) in [0x7f, 0x202e, 0x202d, 0x2066, 0x2067]:
			o += c
	return o.strip_edges()

## Ne garde que les champs connus, vérifiés un à un. `strict` : la moindre valeur fausse fait refuser le niveau.
static func propre(d, strict := false) -> Dictionary:
	if not d is Dictionary or not d.get("charts") is Dictionary or not d.get("order") is Array:
		return {}
	var o := {"title": _txt(d.get("title")), "artist": _txt(d.get("artist")), "genre": _txt(d.get("genre")), "mapper": _txt(d.get("mapper")), "dapres": _txt(d.get("dapres"), 80)}
	if o.title == "":
		o.title = "Sans titre"
	o.order = []
	o.charts = {}
	for nm in d.order.slice(0, 40):
		if not nm is String or not d.charts.get(nm) is Dictionary:
			if strict:
				return {}
			continue
		var k := _txt(nm, 80)
		if k == "" or o.charts.has(k):
			if strict:
				return {}
			continue
		var c := {}
		for sd in SIDES:
			var li = d.charts[nm].get(sd, [])
			if not li is Array or li.size() > MAX_NOTES:
				return {}
			var out := []
			for n in li:
				var ok: bool = n is Array and n.size() == 3
				var t := _num(n[0], -1.0, 7200.0) if ok else NAN
				var l := _num(n[1], -1.0, 4.0) if ok else NAN
				var u := _num(n[2], -1.0, 7200.0) if ok else NAN
				if is_nan(t) or is_nan(l) or is_nan(u) or t < 0.0 or u < 0.0 or l < 0.0 or l > 3.0 or l != floorf(l):
					if strict:
						return {}
					continue
				out.append([snappedf(t, 0.0001), int(l), snappedf(u, 0.0001)])
			out.sort_custom(_before)
			c[sd] = out
		o.order.append(k)
		o.charts[k] = c
	if o.order.is_empty():
		return {}
	o.gates = []
	for g in d.get("gates", []) if d.get("gates") is Array else []:
		var t := _num(g, 0.0, 7200.0)
		if not is_nan(t) and o.gates.size() < 500:
			o.gates.append(snappedf(t, 0.0001))
		elif strict:
			return {}
	o.gates.sort()
	o.sections = []
	for q in d.get("sections", []) if d.get("sections") is Array else []:
		var t := _num(q.get("t"), 0.0, 7200.0) if q is Dictionary else NAN
		var v := _num(q.get("intensity"), 0.0, 1.0) if q is Dictionary else NAN
		if not is_nan(t) and not is_nan(v) and o.sections.size() < 500:
			o.sections.append({"t": snappedf(t, 0.0001), "name": _txt(q.get("name"), 40), "intensity": v})
			var m := _num(q.get("monde", -1), -1.0, 50.0)     # décor imposé ; absent : choisi par le jeu
			if not is_nan(m) and m >= 0.0:
				o.sections[-1].monde = int(m)
		elif strict:
			return {}
	o.sections.sort_custom(func(a, b): return a.t < b.t)
	if o.sections.is_empty():
		o.sections.append({"t": 0.0, "name": "", "intensity": 0.6})
	o.sections[0].t = 0.0
	o.timing = []
	for q in d.get("timing", []) if d.get("timing") is Array else []:
		var t := _num(q[0], -60.0, 7200.0) if q is Array and q.size() == 2 else NAN
		var v := _num(q[1], 0.0, 100.0) if q is Array and q.size() == 2 else NAN
		if not is_nan(t) and not is_nan(v) and v >= 0.1 and v <= 3.0 and o.timing.size() < 2000:
			o.timing.append([t, v])
		elif strict:
			return {}
	o.timing.sort_custom(func(a, b): return a[0] < b[0])
	if o.timing.is_empty():
		var bs: Array = d.beats.filter(func(b): return b is float or b is int) if d.get("beats") is Array else []
		var bp := _num(d.get("bpm"), 20.0, 600.0)
		o.timing = timing_of(bs, 120.0 if is_nan(bp) else bp)
	o.colors = []
	for c in d.get("colors", []) if d.get("colors") is Array else []:
		if c is String and c.length() <= 9 and Color.html_is_valid(c):
			o.colors.append(Color.html(c).to_html(false))
	if o.colors.size() != 2:
		o.colors = ["ff7a3d", "5fe6d2"]
	var pv := _num(d.get("preview"), 0.0, 7200.0)
	o.preview = 0.0 if is_nan(pv) else pv
	return o

## Retrouve les changements de tempo à partir des seuls temps : [départ, durée d'un temps].
static func timing_of(bs: Array, bpm: float) -> Array:
	if bs.size() < 2:
		return [[float(bs[0]) if bs.size() == 1 else 0.0, 60.0 / bpm]]
	var out := []
	var i := 0
	while i < bs.size() - 1:
		var spb: float = bs[i + 1] - bs[i]
		var j := i + 1
		while j + 1 < bs.size() and absf(bs[i] + (j + 1 - i) * spb - bs[j + 1]) < 0.003:
			j += 1
			spb = (bs[j] - bs[i]) / (j - i)
		var ref := 60.0 / bpm
		if absf(spb - ref) < 0.0003 and absf(bs[i] + (j - i) * ref - bs[j]) < 0.002:
			spb = ref
		out.append([float(bs[i]), clampf(spb, 0.1, 3.0)])
		var cut: float = bs[j + 1] - bs[j] if j + 1 < bs.size() else INF
		if cut < spb and not (j + 2 < bs.size() and absf(bs[j + 2] - bs[j + 1] - cut) < 0.003):
			j += 1     # temps écourté par le changement de tempo
		i = j
	return out

static func _before(a: Array, b: Array) -> bool:
	return a[0] < b[0] if a[0] != b[0] else a[1] < b[1]

static func read(p: String):
	return JSON.parse_string(FileAccess.get_file_as_string(p)) if FileAccess.file_exists(p) else null

## Ouvre un niveau. Un brouillon laissé par un arrêt brutal est repris ; annuler revient à la version enregistrée.
func open(i: String) -> bool:
	id = i
	var d = read(path_of(i).path_join("song.json"))
	var c := propre(d)
	if c.is_empty():
		return false
	audio = _txt(d.get("audio")).get_file()
	base = d.get("base", "") if d.get("base", "") in Game.SONG_IDS else ""
	added = int(d.get("added", 0))
	enligne = d.get("enligne") is bool and d.enligne
	recu = _txt(d.get("recu"))
	length = maxf(5.0, _length())
	e = c
	e.n = 0
	cur = e.order[mini(1, e.order.size() - 1)]
	grid()
	var b := propre(read(path_of(i).path_join("brouillon.json")))
	if not b.is_empty():
		_push()
		var n: int = e.n
		e = b
		e.n = n
		_after(true)
	return true

func recovered() -> bool:
	return FileAccess.file_exists(path_of(id).path_join("brouillon.json"))

func _length() -> float:
	var st: AudioStream = load("res://audio/%s_base.wav" % base) if base != "" else Game.stream_of({"id": id, "audio": audio})
	return st.get_length() if st else 0.0

# ---------------------------------------------------------------- écriture
static func empreinte(c: Dictionary, gates: Array) -> String:
	var s := PackedStringArray()
	for sd in SIDES:
		for n in c[sd]:
			s.append("%.4f,%d,%.4f" % n)
		s.append(sd)
	for g in gates:
		s.append("%.4f" % g)
	return ";".join(s).md5_text()

func last_note() -> float:
	var t := 0.0
	for k in e.charts:
		for sd in SIDES:
			for n in e.charts[k][sd]:
				t = maxf(t, n[0] + n[2])
	return t

## Le morceau tel que le jeu le lit.
func song() -> Dictionary:
	var s := {"id": id, "kind": "perso", "audio": audio, "added": added, "rev": int(Time.get_unix_time_from_system())}
	if base != "":
		s.base = base
	if enligne:
		s.enligne = true
	if recu != "":
		s.recu = recu
	for k in ["title", "artist", "genre", "mapper", "dapres", "colors", "preview", "gates", "sections", "timing"]:
		s[k] = e[k]
	s.beats = beats
	s.bpm = main_bpm()
	s.charts = {}
	for k in e.order:
		s.charts[k] = e.charts[k].duplicate()
	var last := last_note()
	s.duration = minf(length - 0.05, last + 2.5) if last > 0.0 else length - 0.05
	s.preview = clampf(s.preview, 0.0, maxf(0.0, length - 5.0))
	s.order = e.order
	Game._stats(s)
	var o: Array = e.order.duplicate()
	o.sort_custom(func(a, b): return s.stats[a].star < s.stats[b].star if s.stats[a].star != s.stats[b].star else e.order.find(a) < e.order.find(b))
	s.order = o
	s.empreintes = {}
	for k in o:
		s.empreintes[k] = empreinte(s.charts[k], s.gates)
	return s

func main_bpm() -> float:
	return Importer.main_bpm(e.timing, length)

## Écrit à côté puis remplace : une coupure ne laisse jamais un fichier à moitié écrit.
static func write(p: String, d: Dictionary) -> bool:
	var f := FileAccess.open(p + ".tmp", FileAccess.WRITE)
	if f == null:
		return false
	var ok := f.store_string(JSON.stringify(d, "", true, true))
	f.close()
	return ok and DirAccess.rename_absolute(p + ".tmp", p) == OK

static func keep_version(i: String) -> void:
	var p := path_of(i).path_join("song.json")
	if not FileAccess.file_exists(p):
		return
	var d := path_of(i).path_join("versions")
	DirAccess.make_dir_recursive_absolute(d)
	var n := int(Time.get_unix_time_from_system())
	while FileAccess.file_exists(d.path_join("%d.json" % n)):
		n += 1
	DirAccess.copy_absolute(p, d.path_join("%d.json" % n))
	var li := Array(DirAccess.get_files_at(d)).filter(func(x): return x.get_basename().is_valid_int())
	li.sort()
	while li.size() > VERSIONS:
		DirAccess.remove_absolute(d.path_join(li.pop_front()))

func save() -> bool:
	keep_version(id)
	if not write(path_of(id).path_join("song.json"), song()):
		return false
	drop_draft()
	saved_n = e.n
	return true

func draft() -> void:
	if dirty():
		write(path_of(id).path_join("brouillon.json"), song())

func drop_draft() -> void:
	DirAccess.remove_absolute(path_of(id).path_join("brouillon.json"))

func dirty() -> bool:
	return e.n != saved_n

# ---------------------------------------------------------------- annulation
func _snap() -> Dictionary:
	var c := e.duplicate()
	c.charts = {}
	for k in e.charts:
		c.charts[k] = e.charts[k].duplicate()
	c.cur = cur
	return c

func _push() -> void:
	undo.append(_snap())
	if undo.size() > UNDO:
		undo.pop_front()
	redo.clear()
	e.n = next_n
	next_n += 1

func _after(tempo := false) -> void:
	change += 1
	if tempo:
		grid()

func _back(from: Array, to: Array) -> bool:
	if from.is_empty():
		return false
	to.append(_snap())
	e = from.pop_back()
	cur = e.cur
	e.erase("cur")
	_after(true)
	return true

func step_back() -> bool:
	return _back(undo, redo)

func step_forward() -> bool:
	return _back(redo, undo)

# ---------------------------------------------------------------- grille
func grid() -> void:
	beats = []
	spbs = []
	bars = []
	var tm: Array = e.timing
	for i in tm.size():
		var t: float = tm[i][0]
		var spb: float = tm[i][1]
		var end: float = tm[i + 1][0] if i + 1 < tm.size() else length
		if i == 0:
			t -= floorf(t / (spb * 4.0)) * spb * 4.0
		var k := 0
		while t < end - 0.02 and beats.size() < 20000:
			if t >= 0.0:
				beats.append(snappedf(t, 0.0001))
				spbs.append(spb)
				bars.append(k % 4 == 0)
			t += spb
			k += 1
	if beats.is_empty():
		beats = [0.0]
		spbs = [0.5]
		bars = [true]

## Position en temps (1,5 : au milieu du deuxième temps).
func u_of(t: float) -> float:
	var i := clampi(beats.bsearch(t, false) - 1, 0, beats.size() - 1)
	var u: float = i + (t - beats[i]) / spbs[i]
	return minf(u, i + 0.9999) if i < beats.size() - 1 else u

func t_of(u: float) -> float:
	var i := clampi(floori(u + 0.00001), 0, beats.size() - 1)
	var t: float = beats[i] + (u - i) * spbs[i]
	return minf(t, beats[i + 1]) if i < beats.size() - 1 else t

func snap(t: float, div: int) -> float:
	var u := roundf(u_of(t) * div) / div
	var x := t_of(u)
	while x < -0.0001:
		u += 1.0 / div
		x = t_of(u)
	while x > length - 0.05:
		u -= 1.0 / div
		x = t_of(u)
	return snappedf(maxf(x, 0.0), 0.0001)

## Déplace un instant d'un nombre de temps, en restant sur la grille.
func shift(t: float, du: float) -> float:
	return near(u_of(t) + du)

## Instant d'une position ; tout près d'une subdivision, c'est elle qui compte, pour que les arrondis ne s'ajoutent pas.
func near(u: float) -> float:
	var t := t_of(u)
	var g := t_of(roundf(u * 48.0) / 48.0)
	return snappedf(g if absf(g - t) < 0.0004 else t, 0.0001)

# ---------------------------------------------------------------- notes
func notes(side: int) -> Array:
	return e.charts[cur][SIDES[side]]

func _put(side: int, a: Array) -> void:
	a.sort_custom(_before)
	e.charts[cur][SIDES[side]] = a

static func key(side: int, n: Array) -> Array:
	return [side, n[1], n[0]]

## Indice de la première note à partir de cet instant.
static func from(a: Array, t: float) -> int:
	return a.bsearch_custom([t, -1, 0.0], _before)

## Note qui occupe une voie à cet instant.
func at(side: int, lane: int, t: float, tol := TOL):
	for n in notes(side):
		if n[0] > t + tol:
			break
		if n[1] == lane and t <= n[0] + n[2] + tol:
			return n
	return null

## Durée possible avant la note suivante sur la même voie.
func room(side: int, lane: int, t: float, dur: float) -> float:
	var a := notes(side)
	for i in range(from(a, t + TOL), a.size()):
		if a[i][1] == lane:
			dur = minf(dur, a[i][0] - t - GAP)
			break
	dur = minf(dur, length - 0.05 - t)
	return snappedf(dur, 0.0001) if dur >= 0.06 else 0.0

func add(side: int, lane: int, t: float, dur := 0.0) -> bool:
	if at(side, lane, t) != null or t < 0.0 or t > length - 0.05 or notes(side).size() >= MAX_NOTES:
		return false
	_push()
	var n := [snappedf(t, 0.0001), lane, room(side, lane, t, dur)]
	var a: Array = notes(side).duplicate()
	a.insert(a.bsearch_custom(n, _before), n)
	e.charts[cur][SIDES[side]] = a
	_after()
	return true

func resize(side: int, n: Array, dur: float) -> bool:
	dur = room(side, n[1], n[0], dur)
	if absf(dur - n[2]) < 0.0001:
		return false
	_push()
	e.charts[cur][SIDES[side]] = notes(side).map(func(x): return [x[0], x[1], dur] if x == n else x)
	_after()
	return true

## `sel` : ensemble de clés [côté, voie, temps].
func erase(sel: Dictionary) -> int:
	var c := [[], []]
	var gone := 0
	for sd in 2:
		c[sd] = notes(sd).filter(func(n): return not sel.has(key(sd, n)))
		gone += notes(sd).size() - c[sd].size()
	if gone > 0:
		_push()
		for sd in 2:
			e.charts[cur][SIDES[sd]] = c[sd]
		_after()
	return gone

func picked(sel: Dictionary) -> Array:
	var o := []
	for sd in 2:
		for n in notes(sd):
			if sel.has(key(sd, n)):
				o.append([sd, n])
	return o

## Remplace des notes par d'autres ; une nouvelle note chasse celles qu'elle recouvre. Renvoie la nouvelle sélection.
func _swap(out: Dictionary, put: Array) -> Dictionary:
	_push()
	var sel := {}
	for sd in 2:
		var lanes := [[], [], [], []]
		var fresh := {}
		for q in put:
			if q[0] == sd and q[1][0] >= 0.0 and q[1][0] <= length - 0.05:
				var n: Array = [q[1][0], q[1][1], minf(q[1][2], length - 0.05 - q[1][0])]
				if not fresh.has(key(sd, n)):
					fresh[key(sd, n)] = n
					lanes[n[1]].append(n)
		var a := []
		for n in notes(sd):
			if out.has(key(sd, n)):
				continue
			var hit := false
			for m in lanes[n[1]]:
				if n[0] <= m[0] + m[2] + TOL and m[0] <= n[0] + n[2] + TOL:
					hit = true
					break
			if not hit:
				a.append(n)
		for k in fresh:
			a.append(fresh[k])
			sel[k] = true
		_put(sd, a.slice(0, MAX_NOTES))
	_after()
	return sel

func move(sel: Dictionary, du: float, dlane: int, dside: int) -> Dictionary:
	var p := picked(sel)
	if p.is_empty() or (du == 0.0 and dlane == 0 and dside == 0):
		return sel
	for q in p:
		dlane = clampi(dlane, -q[1][1], 3 - q[1][1])
		if q[0] + dside < 0 or q[0] + dside > 1:
			dside = 0
	var o := []
	for q in p:
		var n: Array = q[1]
		var t := shift(n[0], du)
		o.append([q[0] + dside, [t, n[1] + dlane, maxf(0.0, snappedf(shift(n[0] + n[2], du) - t, 0.0001)) if n[2] > 0.0 else 0.0]])
		if t < 0.0 or t > length - 0.05:
			return sel
	return _swap(sel, o)

func mirror(sel: Dictionary) -> Dictionary:
	var p := picked(sel)
	return sel if p.is_empty() else _swap(sel, p.map(func(q): return [q[0], [q[1][0], 3 - q[1][1], q[1][2]]]))

func copy(sel: Dictionary) -> int:
	var p := picked(sel)
	if p.is_empty():
		return 0
	var u0 := INF
	for q in p:
		u0 = minf(u0, u_of(q[1][0]))
	clip = p.map(func(q): return [u_of(q[1][0]) - u0, u_of(q[1][0] + q[1][2]) - u_of(q[1][0]) if q[1][2] > 0.0 else 0.0, q[0], q[1][1]])
	return clip.size()

func paste(t: float) -> Dictionary:
	if clip.is_empty():
		return {}
	var u0 := u_of(t)
	var o := []
	for c in clip:
		var a := near(u0 + c[0])
		o.append([c[2], [a, c[3], maxf(0.0, snappedf(near(u0 + c[0] + c[1]) - a, 0.0001)) if c[1] > 0.0 else 0.0]])
	return _swap({}, o)

## Notes et bifurcations jouées en direct, en une seule étape à annuler.
func record(put: Array, gates: Array) -> Dictionary:
	if put.is_empty() and gates.is_empty():
		return {}
	# deux frappes rapprochées sur une voie : la première s'arrête avant la seconde
	put = put.duplicate(true)
	put.sort_custom(func(a, b): return a[1][0] < b[1][0])
	for i in put.size():
		for j in range(i + 1, put.size()):
			if put[j][0] == put[i][0] and put[j][1][1] == put[i][1][1] and put[j][1][0] > put[i][1][0] + TOL:
				var d: float = minf(put[i][1][2], put[j][1][0] - put[i][1][0] - GAP)
				put[i][1][2] = snappedf(d, 0.0001) if d >= 0.06 else 0.0
				break
	var sel := _swap({}, put)
	for g in gates:
		if not e.gates.any(func(x): return absf(x - g) < 0.3):
			e.gates = e.gates + [g]
	e.gates = e.gates.duplicate()
	e.gates.sort()
	_after()
	return sel

## Remplace tout un côté, par exemple par une copie ou une carte générée.
func fill(side: int, a: Array) -> void:
	_push()
	_put(side, a.slice(0, MAX_NOTES))
	_after()

# ---------------------------------------------------------------- bifurcations et sections
func toggle_gate(t: float) -> bool:
	_push()
	var had: Array = e.gates.filter(func(g): return absf(g - t) >= 0.02)
	var on: bool = had.size() == e.gates.size()
	if on:
		had.append(t)
		had.sort()
	e.gates = had
	_after()
	return on

func move_gate(old: float, t: float) -> void:
	if absf(old - t) < TOL or e.gates.any(func(g): return g != old and absf(g - t) < 0.02):
		return
	_push()
	var a: Array = e.gates.map(func(g): return t if g == old else g)
	a.sort()
	e.gates = a
	_after()

## Section qui contient cet instant.
func section_at(t: float) -> int:
	var k := 0
	for i in e.sections.size():
		if e.sections[i].t <= t + TOL:
			k = i
	return k

func add_section(t: float) -> int:
	var k := section_at(t)
	if absf(e.sections[k].t - t) < 0.02 or t <= 0.0:
		return k
	_push()
	var a: Array = e.sections.duplicate()
	a.insert(k + 1, {"t": t, "name": "", "intensity": 0.62})
	e.sections = a
	_after()
	return k + 1

func set_section(k: int, field: String, v) -> void:
	if e.sections[k].get(field) == v or (field == "monde" and v == e.sections[k].get("monde", -1)):
		return
	if field == "t" and (k == 0 or v <= e.sections[k - 1].t + 0.02 or (k + 1 < e.sections.size() and v >= e.sections[k + 1].t - 0.02)):
		return
	_push()
	var a: Array = e.sections.duplicate()
	a[k] = a[k].duplicate()
	a[k][field] = v
	if field == "monde" and v < 0:
		a[k].erase("monde")
	e.sections = a
	_after()

func drop_section(k: int) -> void:
	if k == 0:
		return
	_push()
	var a: Array = e.sections.duplicate()
	a.remove_at(k)
	e.sections = a
	_after()

## Bifurcations d'une carte qui n'en a pas : deux temps avant chaque changement, là où aucune difficulté n'est gênée.
func crossroads() -> Array:
	var want := []
	for i in range(1, e.sections.size()):
		want.append(e.sections[i].t - 2.0 * spbs[clampi(int(u_of(e.sections[i].t)), 0, spbs.size() - 1)])
	var last := last_note()
	if want.is_empty():
		for i in range(1, int(last / 30.0)):
			want.append(i * 30.0)
	var out := []
	var prev := 0.0
	for w in want:
		var at := int(u_of(maxf(0.0, w)))
		var best := -1.0
		var least := 60.0
		for i in range(maxi(1, at - 8), mini(beats.size(), at + 5)):
			var g: float = beats[i]
			if g - prev < 13.0 or g < 6.0 or g > last - 10.0:
				continue
			var cost := absf(i - at) * 0.12
			for k in e.charts:
				for q in e.charts[k].soleil:
					if q[0] > g + 0.16 or cost >= least:
						break
					if q[2] > 0.0 and q[0] + q[2] > g + 0.02 and q[0] <= g:
						cost += 1.5
					elif q[0] > g - 0.05:
						cost += 0.5
			if cost < least:
				least = cost
				best = g
		if best > 0.0:
			out.append(snappedf(best, 0.0001))
			prev = best
	return out

## Pose d'un coup les bifurcations et le côté Lune de chaque difficulté.
func moonrise(gates: Array, moons: Dictionary) -> void:
	_push()
	e.gates = gates
	# une tenue à cheval sur une bifurcation s'arrête juste avant
	var cut := func(a: Array) -> Array:
		return a.map(func(q):
			if q[2] > 0.0:
				for g in gates:
					if q[0] <= g and q[0] + q[2] > g + 0.02:
						var d: float = g - 0.08 - q[0]
						return [q[0], q[1], snappedf(d, 0.0001) if d > 0.1 else 0.0]
			return q)
	for k in moons:
		if e.charts.has(k):
			e.charts[k] = {"soleil": cut.call(e.charts[k].soleil), "lune": cut.call(moons[k].slice(0, MAX_NOTES))}
	_after()

## Remplace la musique en gardant tout le reste, décalé de `d` secondes, puis enregistre.
func change_music(bytes: PackedByteArray, ext: String, len: float, d: float) -> bool:
	var nm := "audio_%d.%s" % [int(Time.get_unix_time_from_system()), ext]
	var f := FileAccess.open(path_of(id).path_join(nm), FileAccess.WRITE)
	if f == null or not f.store_buffer(bytes):
		return false
	f.close()
	audio = nm
	base = ""
	length = len
	_push()
	undo.clear()     # annuler rendrait les anciens instants sur la nouvelle musique
	if absf(d) >= 0.002:
		var go := func(t: float) -> float: return snappedf(clampf(t + d, 0.0, len - 0.05), 0.0001)
		for k in e.charts:
			for sd in SIDES:
				e.charts[k][sd] = e.charts[k][sd].map(func(q): return [go.call(q[0]), q[1], q[2]])
		e.gates = e.gates.map(go)
		e.timing = e.timing.map(func(q): return [q[0] + d, q[1]])
		e.sections = e.sections.map(func(q):
			var z: Dictionary = q.duplicate()
			z.t = go.call(q.t) if q.t > 0.0 else 0.0
			return z)
		e.preview = go.call(e.preview)
	_after(true)
	if not save():
		return false
	# les musiques dont plus aucune version ne se sert s'en vont
	var used := {nm: true}
	for v in DirAccess.get_files_at(path_of(id).path_join("versions")):
		var o = read(path_of(id).path_join("versions").path_join(v))
		if o is Dictionary:
			used[str(o.get("audio", ""))] = true
	for x in DirAccess.get_files_at(path_of(id)):
		if x.begins_with("audio") and not used.has(x):
			DirAccess.remove_absolute(path_of(id).path_join(x))
	return true

# ---------------------------------------------------------------- fiche, tempo, difficultés
func set_field(field: String, v) -> void:
	if e[field] == v:
		return
	_push()
	e[field] = v
	_after()

## Tempo en vigueur à cet instant.
func tempo_at(t: float) -> int:
	var k := 0
	for i in e.timing.size():
		if e.timing[i][0] <= t + TOL:
			k = i
	return k

## Change le départ et la durée d'un temps. `follow` : tout ce qui est posé suit la grille.
func set_tempo(k: int, start: float, spb: float, follow: bool) -> bool:
	spb = clampf(spb, 0.1, 3.0)
	var tm: Array = e.timing
	if (k > 0 and start <= tm[k - 1][0] + 0.05) or (k + 1 < tm.size() and start >= tm[k + 1][0] - 0.05) or (k > 0 and start < 0.0) or absf(start) > length:
		return false
	if tm[k] == [start, spb]:
		return false
	_push()
	var old: Array = tm[k]
	var end: float = tm[k + 1][0] if k + 1 < tm.size() else INF
	var a := tm.duplicate()
	a[k] = [start, spb]
	e.timing = a
	if follow:
		var go := func(t: float) -> float:
			if (k > 0 and t < old[0] - TOL) or t >= end - TOL:
				return t
			var u: float = (t - old[0]) / old[1]
			if absf(roundf(u * 48.0) / 48.0 - u) * old[1] < 0.0004:
				u = roundf(u * 48.0) / 48.0
			return snappedf(clampf(start + u * spb, 0.0, minf(end - 0.001, length - 0.05)), 0.0001)
		for c in e.charts:
			for sd in SIDES:
				var o := []
				for n in e.charts[c][sd]:
					var t: float = go.call(n[0])
					o.append([t, n[1], maxf(0.0, snappedf(go.call(n[0] + n[2]) - t, 0.0001)) if n[2] > 0.0 else 0.0])
				o.sort_custom(_before)
				e.charts[c][sd] = o
		e.gates = e.gates.map(func(g): return go.call(g))
		e.sections = e.sections.map(func(q):
			var z: Dictionary = q.duplicate()
			z.t = go.call(q.t) if q.t > 0.0 else 0.0
			return z)
	_after(true)
	return true

func set_timing(a: Array) -> void:
	_push()
	e.timing = a
	_after(true)

func add_tempo(t: float) -> bool:
	var k := tempo_at(t)
	if absf(e.timing[k][0] - t) < 0.05 or (k + 1 < e.timing.size() and e.timing[k + 1][0] - t < 0.05) or t <= 0.05:
		return false
	var a: Array = e.timing.duplicate()
	a.insert(k + 1, [t, a[k][1]])
	set_timing(a)
	return true

func drop_tempo(k: int) -> bool:
	if e.timing.size() < 2:
		return false
	var a: Array = e.timing.duplicate()
	a.remove_at(k)
	set_timing(a)
	return true

## Nom unique ; « Facile », « Normal » et « Difficile » reprennent les noms du jeu, traduits et réglés comme tels.
func diff_name(s: String, except := "") -> String:
	s = _txt(s, 60)
	for i in 3:
		if s.to_lower() in [Game.DIFFS[i], Game.DIFF_NAMES[i].to_lower(), Game.ANGLAIS.EN.get(Game.DIFF_NAMES[i], "normal").to_lower()]:
			s = Game.DIFFS[i]
	if s == "":
		s = "4K"
	var o := s
	var k := 2
	while e.charts.has(o) and o != except:
		o = "%s %d" % [s, k]
		k += 1
	return o

func add_diff(nm: String, like := "") -> void:
	if e.order.size() >= 40:
		return
	_push()
	nm = diff_name(nm)
	e.charts[nm] = e.charts[like].duplicate() if like != "" else {"soleil": [], "lune": []}
	e.order = e.order + [nm]
	cur = nm
	_after()

func rename_diff(nm: String) -> void:
	nm = diff_name(nm, cur)
	if nm == cur:
		return
	_push()
	e.charts[nm] = e.charts[cur]
	e.charts.erase(cur)
	e.order = e.order.map(func(x): return nm if x == cur else x)
	cur = nm
	_after()

func drop_diff() -> bool:
	if e.order.size() < 2:
		return false
	_push()
	var i: int = e.order.find(cur)
	e.charts.erase(cur)
	e.order = e.order.filter(func(x): return x != cur)
	cur = e.order[mini(i, e.order.size() - 1)]
	_after()
	return true

# ---------------------------------------------------------------- vérification
## Liste de {t, side, lane, diff, bad, text} ; `bad` empêche le partage.
func problems() -> Array:
	var o := []
	for c in e.order:
		for sd in 2:
			var li: Array = e.charts[c][SIDES[sd]]
			if li.is_empty() and sd == 0:
				o.append({"t": 0.0, "side": 0, "lane": -1, "diff": c, "bad": true, "text": "Aucune note côté Soleil"})
			elif li.is_empty() and not e.gates.is_empty():
				o.append({"t": e.gates[0], "side": 1, "lane": -1, "diff": c, "bad": false, "text": "Côté Lune vide, alors qu’une bifurcation y mène"})
			var end := [-1.0, -1.0, -1.0, -1.0]
			var was := [-1.0, -1.0, -1.0, -1.0]
			var g := 0
			for n in li:
				var w := ""
				var bad := true
				while g < e.gates.size() and e.gates[g] < n[0] - 0.15:
					g += 1
				if n[0] + n[2] > length:
					w = "Note hors du morceau"
				elif was[n[1]] >= 0.0 and n[0] - was[n[1]] < 0.02:
					w = "Notes superposées"
				elif n[0] <= end[n[1]] + TOL:
					w = "Note dans une tenue"
				elif g < e.gates.size():
					bad = false
					if absf(e.gates[g] - n[0]) <= 0.15 and e.gates[g] < n[0]:
						w = "Note trop proche après une bifurcation"
					elif n[2] > 0.0 and e.gates.any(func(x): return n[0] <= x and n[0] + n[2] > x + 0.02):
						w = "Tenue à cheval sur une bifurcation"
				was[n[1]] = n[0]
				end[n[1]] = maxf(end[n[1]], n[0] + n[2]) if n[2] > 0.0 else end[n[1]]
				if w != "" and o.size() < 400:
					o.append({"t": n[0], "side": sd, "lane": n[1], "diff": c, "bad": bad, "text": w})
	return o

# ---------------------------------------------------------------- création et partage
## Niveau prêt à être écrit, à partir de données déjà vérifiées.
static func made(c: Dictionary, len: float, src_base := "", ext := "") -> RefCounted:
	var n = load("res://scripts/niveau.gd").new()
	n.id = new_id()
	n.base = src_base
	n.audio = "" if ext == "" else "audio." + ext
	n.added = int(Time.get_unix_time_from_system())
	n.length = len
	n.e = c
	n.e.n = 0
	n.cur = c.order[0]
	n.grid()
	return n

## Écrit un nouveau dossier ; la description vient en dernier, pour qu'un dossier incomplet reste invisible.
func install(bytes: PackedByteArray, rev := 0) -> bool:
	var d := path_of(id)
	if DirAccess.make_dir_recursive_absolute(d) != OK:
		return false
	if not bytes.is_empty():
		var p := d.path_join(audio)
		if not FileAccess.file_exists(p) or FileAccess.get_file_as_bytes(p) != bytes:
			var f := FileAccess.open(p, FileAccess.WRITE)
			if f == null or not f.store_buffer(bytes):
				return false
			f.close()
	var s := song()
	if rev > 0:
		s.rev = rev
	return write(d.path_join("song.json"), s)

## Copie un morceau de la bibliothèque. `empty` : seulement la musique, le tempo et le décor.
static func copie(i: int, empty: bool) -> String:
	var s: Dictionary = Game.songs[i]
	Game.ensure(i)
	var raw: Dictionary = s.duplicate()
	if s.kind != "original":
		var d = read(path_of(s.id).path_join("song.json"))
		if d is Dictionary:
			raw.title = d.get("title", s.title)     # sans la précision ajoutée aux homonymes
	else:
		raw.timing = [[0.0, 60.0 / s.bpm]]
	var c := propre(raw)
	if c.is_empty():
		return ""
	if c.genre == "Carte automatique":
		c.genre = ""
	var me: String = Game.opt.auteur
	if empty:
		c.order = ["normal"]
		c.charts = {"normal": {"soleil": [], "lune": []}}
		c.gates = []
	c.title = (Game.t("%s, mon niveau") if empty else Game.t("%s, ma version")) % c.title
	c.mapper = me
	# l'auteur des notes reste cité, même après plusieurs copies
	var own: bool = s.kind == "perso" and s.get("recu", "") == ""
	if empty:
		c.dapres = ""
	elif s.kind == "original":
		c.dapres = "ÉCLIPSE"
	elif c.dapres == "" and not own:
		c.dapres = _txt(s.get("recu", "") if s.get("recu", "") != "" else raw.get("mapper", ""), 80)
	var src := Game.stems_of(s)
	var st: AudioStream = load("res://audio/%s_base.wav" % src) if src != "" else Game.stream_of(s)
	if st == null:
		return ""
	var n = made(c, st.get_length(), src, "" if src != "" else s.audio.get_extension())
	var bytes := PackedByteArray() if src != "" else FileAccess.get_file_as_bytes(path_of(s.id).path_join(s.audio))
	return n.id if n.install(bytes) else ""

## Un seul fichier, la carte et sa musique. Renvoie faux si l'écriture échoue.
static func pack(i: String, to: String) -> bool:
	var d = read(path_of(i).path_join("song.json"))
	if not d is Dictionary:
		return false
	var o := propre(d)
	if o.is_empty():
		return false
	o.format = 1
	o.id = i
	o.rev = d.get("rev", 0)
	var au: String = str(d.get("audio", "")).get_file()
	if d.get("base", "") in Game.SONG_IDS:
		o.base = d.base
		au = ""
	var z := ZIPPacker.new()
	if z.open(to + ".tmp") != OK:
		return false
	var ok := z.start_file("niveau.json") == OK and z.write_file(JSON.stringify(o, "", true, true).to_utf8_buffer()) == OK
	z.close_file()
	if au != "":
		var b := FileAccess.get_file_as_bytes(path_of(i).path_join(au))
		ok = ok and not b.is_empty() and z.start_file("audio." + au.get_extension()) == OK and z.write_file(b) == OK
		z.close_file()
	z.close()
	if not ok:
		DirAccess.remove_absolute(to + ".tmp")
		return false
	return DirAccess.rename_absolute(to + ".tmp", to) == OK

## Tailles annoncées par l'archive, lues avant toute décompression ; vide si elle ne ressemble pas à un niveau.
static func sizes(p: String) -> Dictionary:
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null or f.get_length() < 22 or f.get_length() > 200000000:
		return {}
	var n := f.get_length()
	var q := mini(n, 65557)
	f.seek(n - q)
	var b := f.get_buffer(q)
	var k := q - 22
	while k >= 0 and b.decode_u32(k) != 0x06054b50:
		k -= 1
	if k < 0:
		return {}
	var count := b.decode_u16(k + 10)
	var size := b.decode_u32(k + 12)
	var at := b.decode_u32(k + 16)
	if count < 1 or count > 2 or size > 4096 or at + size > n:
		return {}
	f.seek(at)
	b = f.get_buffer(size)
	var o := {}
	k = 0
	for i in count:
		if k + 46 > b.size() or b.decode_u32(k) != 0x02014b50:
			return {}
		var ln := b.decode_u16(k + 28)
		if k + 46 + ln > b.size():
			return {}
		o[b.slice(k + 46, k + 46 + ln).get_string_from_utf8()] = b.decode_u32(k + 24)
		k += 46 + ln + b.decode_u16(k + 30) + b.decode_u16(k + 32)
	return o if o.size() == count else {}

## Lit un fichier reçu. Renvoie {niveau, bytes, rev}, ou {} si quoi que ce soit cloche.
static func unpack(p: String) -> Dictionary:
	var sz := sizes(p)
	if not sz.has("niveau.json") or sz["niveau.json"] > 30000000:
		return {}
	var au := ""
	for k in sz:
		if k != "niveau.json":
			au = k
			if not k in ["audio.mp3", "audio.ogg", "audio.wav"] or sz[k] > 180000000:
				return {}
	var z := ZIPReader.new()
	if z.open(p) != OK:
		return {}
	var js := JSON.new()
	var raw := z.read_file("niveau.json")
	if raw.size() != sz["niveau.json"] or js.parse(raw.get_string_from_utf8()) != OK:
		return {}
	var d = js.data
	var c := propre(d, true)
	if c.is_empty() or _num(d.get("format"), 0.0, 99.0) != 1.0:
		return {}
	var i = d.get("id")
	var ok := RegEx.create_from_string("^[0-9a-f]{12}$")
	if not i is String or ok.search(i) == null:
		return {}
	var bs = d.get("base", "")
	if not (bs is String and (bs == "" or bs in Game.SONG_IDS)) or (bs == "") == (au == ""):
		return {}
	var bytes := PackedByteArray()
	var st: AudioStream
	if au != "":
		bytes = z.read_file(au)
		if bytes.size() != sz[au]:
			return {}
		st = Importer.decode(au.get_extension(), bytes)
	else:
		st = load("res://audio/%s_base.wav" % bs)
	z.close()
	if st == null or st.get_length() < 5.0:
		return {}
	var n = made(c, st.get_length(), bs, au.get_extension())
	n.id = i
	if n.last_note() > n.length:
		return {}
	var rv := _num(d.get("rev"), 0.0, 4e9)
	return {"niveau": n, "bytes": bytes, "rev": 1 if is_nan(rv) else maxi(1, int(rv))}
