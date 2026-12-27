extends RefCounted
## Analyse d'un morceau : attaques par bande, tempo, calage, sections, puis partitions automatiques.
const N := 512
const HOP := 256
const LAG := 0.0096   # retard entre une attaque et son pic, mesuré sur des morceaux de tempo connu
var rate := 22050.0
var dt := HOP / 22050.0
var frames := 0
var low := PackedFloat32Array()    # nouveauté spectrale par bande
var mid := PackedFloat32Array()
var high := PackedFloat32Array()
var energy := PackedFloat32Array()
var body := PackedFloat32Array()   # énergie médium, pour les tenues
var centro := PackedFloat32Array()
var bass := PackedFloat32Array()   # énergie grave : c'est elle qui fait les drops
var bpm := 120.0
var phase := 0.0
var confidence := 0.0
var length := 0.0
var _x := PackedFloat32Array()
var _win := PackedFloat32Array()
var _cos := PackedFloat32Array()
var _sin := PackedFloat32Array()
var _rev := PackedInt32Array()
var _out: Array = []
var _m := Mutex.new()
var quit := false     # on n'a plus besoin du résultat : s'arrêter vite

func run(stream: AudioStream) -> void:
	length = stream.get_length()
	rate = AudioServer.get_mix_rate() / 2.0
	dt = HOP / rate
	var total := int(minf(length, 1200.0) * rate)
	var pb := stream.instantiate_playback()
	pb.start(0.0)
	while _x.size() < total and not quit:
		var b: PackedVector2Array = pb.mix_audio(2.0, mini(32768, total - _x.size()))
		if b.is_empty():
			break
		var c := PackedFloat32Array()
		c.resize(b.size())
		for i in b.size():
			c[i] = (b[i].x + b[i].y) * 0.5
		_x.append_array(c)
	pb.stop()
	frames = maxi(0, (_x.size() - N) / HOP)
	_tables()
	var chunk := 512
	var jobs := ceili(float(frames) / chunk)
	_out.resize(jobs)
	if jobs > 0:
		var g := WorkerThreadPool.add_group_task(_spectra.bind(chunk), jobs)
		WorkerThreadPool.wait_for_group_task_completion(g)
	if quit:
		return
	for a in [low, mid, high, energy, body, centro, bass]:
		a.resize(frames)
	var k := 0
	for o in _out:
		for i in o[0].size():
			low[k] = o[0][i]
			mid[k] = o[1][i]
			high[k] = o[2][i]
			energy[k] = o[3][i]
			body[k] = o[4][i]
			centro[k] = o[5][i]
			bass[k] = o[6][i]
			k += 1
	_out.clear()
	_x.clear()

const KEPT := ["rate", "dt", "frames", "length", "low", "mid", "high", "energy", "body", "centro", "bass"]
## Garde les mesures à côté du niveau : les refaire prend plusieurs secondes.
func keep(p: String) -> void:
	var f := FileAccess.open(p, FileAccess.WRITE)
	if f:
		f.store_var([2] + KEPT.map(func(k): return get(k)))

func recall(p: String) -> bool:
	var f := FileAccess.open(p, FileAccess.READ)
	var v = f.get_var() if f and f.get_length() > 8 and f.get_length() < 30000000 else null
	if not v is Array or v.size() != KEPT.size() + 1 or not v[0] is int or v[0] != 2:
		return false
	for i in KEPT.size():
		if typeof(v[i + 1]) != typeof(get(KEPT[i])) or (i > 3 and v[i + 1].size() != v[3]):
			return false
	for i in KEPT.size():
		set(KEPT[i], v[i + 1])
	return frames > 0

func _tables() -> void:
	_win.resize(N)
	_rev.resize(N)
	for i in N:
		_win[i] = 0.5 - 0.5 * cos(TAU * i / (N - 1))
		var r := 0
		for b in 9:
			r |= ((i >> b) & 1) << (8 - b)
		_rev[i] = r
	for i in N / 2:
		_cos.append(cos(TAU * i / N))
		_sin.append(-sin(TAU * i / N))

## Spectres d'un bloc d'images : deux images réelles par transformée complexe.
func _spectra(job: int, chunk: int) -> void:
	if quit:
		return
	var a := job * chunk
	var b := mini(frames, a + chunk)
	var res := []
	for i in 7:
		var p := PackedFloat32Array()
		p.resize(b - a)
		res.append(p)
	var half := N / 2
	var prev := PackedFloat32Array()
	prev.resize(half)
	var re := PackedFloat32Array()
	var im := PackedFloat32Array()
	re.resize(N)
	im.resize(N)
	var lo_end := int(160.0 / rate * N) + 1
	var mid_end := int(2500.0 / rate * N)
	var f := maxi(0, a - 2)
	while f < b:
		var p0 := f * HOP
		var p1 := mini(f + 1, frames - 1) * HOP
		for i in N:
			var r := _rev[i]
			re[r] = _x[p0 + i] * _win[i]
			im[r] = _x[p1 + i] * _win[i]
		var size := 2
		while size <= N:
			var h := size >> 1
			var step := N / size
			for s in range(0, N, size):
				var w := 0
				for j in range(s, s + h):
					var q := j + h
					var tr := re[q] * _cos[w] - im[q] * _sin[w]
					var ti := re[q] * _sin[w] + im[q] * _cos[w]
					re[q] = re[j] - tr
					im[q] = im[j] - ti
					re[j] += tr
					im[j] += ti
					w += step
			size <<= 1
		for u in 2:
			var fl := 0.0
			var fm := 0.0
			var fh := 0.0
			var e := 0.0
			var bd := 0.0
			var bs := 0.0
			var cs := 0.0
			var ct := 0.0001
			for i in range(1, half):
				var r2 := re[N - i]
				var i2 := im[N - i]
				var xr := (re[i] + r2) * 0.5 if u == 0 else (im[i] + i2) * 0.5
				var xi := (im[i] - i2) * 0.5 if u == 0 else (r2 - re[i]) * 0.5
				var pw := xr * xr + xi * xi
				var m := log(1.0 + 12.0 * sqrt(pw))
				var d := m - prev[i]
				prev[i] = m
				e += pw
				if d > 0.0:
					if i < lo_end:
						fl += d
					elif i < mid_end:
						fm += d
					else:
						fh += d
				if i < lo_end:
					bs += pw
				if i >= lo_end and i < mid_end:
					bd += pw
					cs += d * i if d > 0.0 else 0.0
					ct += maxf(d, 0.0)
			var t := f + u - a
			if t >= 0 and t < b - a:
				res[0][t] = fl / lo_end
				res[1][t] = fm / (mid_end - lo_end)
				res[2][t] = fh / (half - mid_end)
				res[3][t] = e
				res[4][t] = bd
				res[5][t] = cs / ct
				res[6][t] = bs
		f += 2
	_m.lock()
	_out[job] = res
	_m.unlock()

func time_of(f: float) -> float:
	return f * dt + LAG     # une attaque ressort quand elle atteint le centre de la fenêtre

func novelty() -> PackedFloat32Array:
	var v := PackedFloat32Array()
	v.resize(frames)
	for i in frames:
		v[i] = low[i] * 1.3 + mid[i] + high[i] * 0.6
	# retire la moyenne locale
	var o := PackedFloat32Array()
	o.resize(frames)
	var sum := 0.0
	var w := 20
	for i in mini(w, frames):
		sum += v[i]
	for i in frames:
		if i + w < frames:
			sum += v[i + w]
		if i - w - 1 >= 0:
			sum -= v[i - w - 1]
		o[i] = maxf(0.0, v[i] - sum / (2 * w + 1) * 1.05)
	return o

func _mag(v: PackedFloat32Array, f: float) -> Vector2:
	var c := cos(TAU * f * dt)
	var s := sin(TAU * f * dt)
	var x := 1.0
	var y := 0.0
	var a := 0.0
	var b := 0.0
	for i in v.size():
		a += v[i] * x
		b += v[i] * y
		var nx := x * c - y * s
		y = x * s + y * c
		x = nx
	return Vector2(a, b)

var _tv := PackedFloat32Array()
var _tr := PackedFloat32Array()
var _tf := PackedFloat32Array()
func _tempo_job(i: int) -> void:
	var f := _tf[i] / 60.0
	var s := _mag(_tv, f).length() + 0.9 * _mag(_tv, f * 2.0).length() + 0.5 * _mag(_tv, f * 4.0).length()
	_tr[i] = s

func _scan(from: float, to: float, step: float, prior: bool) -> float:
	_tf.clear()
	var b := from
	while b <= to:
		_tf.append(b)
		b += step
	_tr.resize(_tf.size())
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(_tempo_job, _tf.size()))
	var best := 0
	var bs := -1.0
	for i in _tf.size():
		var s := _tr[i] * (exp(-0.5 * pow(log(_tf[i] / 138.0) / log(2.0) / 0.55, 2.0)) if prior else 1.0)
		if s > bs:
			bs = s
			best = i
	return _tf[best]

func find_tempo() -> void:
	var v := novelty()
	# au-delà de quatre minutes, un extrait suffit pour dégrossir ; le tempo fin se cherche sur tout le morceau
	var part := int(180.0 / dt)
	_tv = v.slice((frames - part) / 2, (frames + part) / 2) if length > 240.0 and frames > part else v
	var res := clampf(20.0 / maxf(length, 20.0), 0.12, 0.5)
	bpm = _scan(72.0, 200.0, res, true)
	_tv = v
	bpm = _scan(bpm - res, bpm + res, res / 20.0, false)
	if absf(bpm - roundf(bpm)) < 0.06:
		bpm = roundf(bpm)
	elif absf(bpm * 2.0 - roundf(bpm * 2.0)) < 0.05:
		bpm = roundf(bpm * 2.0) / 2.0
	var sum := 0.0
	for x in v:
		sum += x
	var m := _mag(v, bpm / 60.0 * 4.0)
	confidence = maxf(m.length(), maxf(_mag(v, bpm / 60.0 * 2.0).length(), _mag(v, bpm / 60.0).length())) / maxf(sum, 0.001)
	# calage : peigne sur les basses et l'ensemble
	var spb := 60.0 / bpm
	var bs := -1.0
	for k in 96:
		var ph := spb * k / 96.0
		var s := 0.0
		var t := ph
		while t < length:
			var i := int((t - LAG) / dt)
			if i >= 1 and i < frames - 1:
				var q := (t - LAG) / dt - i
				s += (low[i] * (1.0 - q) + low[i + 1] * q) * 2.0 + v[i] * (1.0 - q) + v[i + 1] * q
			t += spb
		if s > bs:
			bs = s
			phase = ph
	# premier temps de la mesure : là où les changements d'énergie sont les plus nets
	var score := [0.0, 0.0, 0.0, 0.0]
	var n := int((length - phase) / spb)
	for b in range(4, n - 4):
		var d := _avg(energy, phase + b * spb, phase + (b + 4) * spb) - _avg(energy, phase + (b - 4) * spb, phase + b * spb)
		score[b % 4] += maxf(d, 0.0) ** 1.5 + 0.02 * _peak(low, phase + b * spb)
	phase += score.find(score.max()) * spb
	while phase - 4 * spb >= 0.0:
		phase -= 4 * spb

func _avg(a: PackedFloat32Array, t0: float, t1: float) -> float:
	var i0 := clampi(int(t0 / dt), 0, frames)
	var i1 := clampi(int(t1 / dt), 0, frames)
	var s := 0.0
	for i in range(i0, i1):
		s += a[i]
	return s / maxi(1, i1 - i0)

func _peak(a: PackedFloat32Array, t: float, w := 0.026) -> float:
	var m := 0.0
	for i in range(maxi(0, int((t - LAG - w) / dt)), mini(frames, int((t - LAG + w) / dt) + 1)):
		m = maxf(m, a[i])
	return m

const SECTIONS := 2       # version du découpage : les morceaux découpés avant sont refaits
var _cum: Array = []

## Découpe le morceau là où la musique change vraiment, à n'importe quel temps, puis nomme chaque partie.
## `beats` = instants des temps, `kiai` = passages forts marqués par l'auteur d'une carte.
func sections(beats: Array, kiai: Array = []) -> Array:
	var n := beats.size() - 1
	if n < 12:
		return [{"t": 0.0, "name": "", "intensity": 0.6}]
	# force, graves, frappes de batterie et brillance de chaque temps, ramenées à la même échelle
	var f := [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
	for b in n:
		var t0: float = beats[b]
		var t1: float = maxf(beats[b + 1], t0 + 0.05)
		f[0].append(log(_avg(energy, t0, t1) + 0.0001))
		f[1].append(log(_avg(bass, t0, t1) + 0.0001))
		f[2].append(_avg(low, t0, t1))
		f[3].append(_avg(high, t0, t1))
	var w := [1.0, 1.1, 0.9, 0.7]
	for k in 4:
		var q := Array(f[k])
		q.sort()
		# un silence ne doit pas écraser tout le reste
		var top: float = q[int(q.size() * 0.92)]
		var bottom: float = maxf(q[int(q.size() * 0.08)], top - 3.5) if k < 2 else q[int(q.size() * 0.08)]
		var span := maxf(top - bottom, 0.7 if k < 2 else top * 0.25 + 0.0001)
		for b in n:
			f[k][b] = clampf((f[k][b] - bottom) / span, -0.4, 1.3) * w[k]
	_cum = []
	for k in 4:
		var c := PackedFloat64Array([0.0])
		var c2 := PackedFloat64Array([0.0])
		for b in n:
			c.append(c[b] + f[k][b])
			c2.append(c2[b] + f[k][b] * f[k][b])
		_cum.append([c, c2])
	var bar := _bar_of(n)
	var forced := {}
	for q in kiai:
		for x in q:
			var b := _beat_near(beats, x)
			if b > 3 and b < n - 3 and absf(beats[b] - x) < 0.6 * (beats[b + 1] - beats[b]):
				forced[b] = x
	# meilleur découpage : chaque coupure doit gagner plus qu'elle ne coûte, et coûte moins cher sur une mesure
	var cost := PackedFloat64Array()
	var from := PackedInt32Array()
	cost.resize(n + 1)
	from.resize(n + 1)
	cost[0] = 0.0
	for e in range(1, n + 1):
		cost[e] = INF
		for s in range(maxi(0, e - 128), e if e < 4 else e - 3):
			if e - s < 8 and s > 0 and e < n and not forced.has(s) and not forced.has(e):
				continue
			if is_inf(cost[s]):
				continue
			var p := 0.0
			if s > 0:
				var m := posmod(s - bar, 16)
				p = 3.4 if m == 0 else (3.9 if m == 8 else (4.6 if m % 4 == 0 else 7.5))
				if forced.has(s):
					p = -1000.0
			var c: float = cost[s] + _spread(s, e) + p
			if c < cost[e]:
				cost[e] = c
				from[e] = s
	var cuts := []
	var e := n
	while e > 0:
		e = from[e]
		cuts.push_front(e)
	cuts.append(n)
	# chaque coupure va se poser sur le temps où le son saute le plus fort
	for i in range(1, cuts.size() - 1):
		if forced.has(cuts[i]):
			continue
		var up := _level(cuts[i], cuts[i + 1]) > _level(cuts[i - 1], cuts[i])
		var j := jump_near(beats[cuts[i]], minf(1.6, 4.2 * 60.0 / bpm_of(beats)), up)
		var b := _beat_near(beats, beats[cuts[i]] + j[0])
		if j[1] > 0.25 and b > cuts[i - 1] + 3 and b < cuts[i + 1] - 3:
			cuts[i] = b
	var lv := []
	for i in cuts.size() - 1:
		lv.append(_level(cuts[i], cuts[i + 1]))
	var so := []
	for i in lv.size():
		for k in cuts[i + 1] - cuts[i]:
			so.append(lv[i])
	so.sort()
	var hi: float = so[int(so.size() * 0.88)]
	var lo: float = minf(so[int(so.size() * 0.08)], hi - 0.8)
	var out := []
	var last := {}
	var since := -999.0
	for i in lv.size():
		var x := clampf((lv[i] - lo) / (hi - lo), 0.0, 1.0)
		var t: float = forced.get(cuts[i], beats[cuts[i]])
		var strong := false
		for k in kiai:
			strong = strong or (t >= k[0] - 0.05 and t < k[1] - 0.3)
		var c := 1.0 if strong or x > 0.74 else (0.62 if x > 0.36 else 0.3)
		if not kiai.is_empty() and not strong and c == 1.0:
			c = 0.75     # l'auteur a dit où sont les passages forts
		# saut entre les quatre temps d'avant et les quatre d'après : un drop se sent d'un coup
		var a: int = cuts[i]
		var jump := (_level(a, mini(n, a + 4)) - _level(maxi(0, a - 4), a)) / (hi - lo) if a >= 4 else 0.0
		var hit: bool = i > 0 and c == 1.0 and last.intensity < 1.0 and ((strong and forced.has(a)) or (jump > 0.30 and lv[i] - lv[i - 1] > 0.2 * (hi - lo))) and t - since > 9.0
		if i > 0 and not hit and absf(c - last.intensity) < 0.05:
			continue     # rien ne change pour le joueur
		var nm := ""
		if hit:
			nm = "DROP"
			since = t
			# une montée ne porte son nom que si elle mène quelque part
			if last.name == "" and last.intensity > 0.3 and last.intensity < 1.0 and t - last.t < 26.0 and last.t > 0.0:
				last.name = "Montée"
		elif c == 0.3 and i > 0:
			nm = "Calme"
		last = {"t": snappedf(t, 0.0001), "intensity": c, "name": nm}
		out.append(last)
	out[0].t = 0.0
	out[0].name = ""
	return out

## Dispersion autour de la moyenne entre deux temps.
func _spread(s: int, e: int) -> float:
	var r := 0.0
	for q in _cum:
		var m: float = q[0][e] - q[0][s]
		r += q[1][e] - q[1][s] - m * m / (e - s)
	return r

## Force ressentie : le volume et la brillance d'abord, la batterie seule ne fait pas un drop.
const FORCE := [1.25, 0.5, 0.35, 1.1]
func _level(s: int, e: int) -> float:
	var r := 0.0
	for k in _cum.size():
		r += FORCE[k] * (_cum[k][0][e] - _cum[k][0][s]) / maxi(1, e - s)
	return r

func bpm_of(beats: Array) -> float:
	return 60.0 * (beats.size() - 1) / maxf(1.0, beats[-1] - beats[0])

## Temps, sur seize, où les grands changements tombent le plus souvent.
func _bar_of(n: int) -> int:
	var sc := PackedFloat32Array()
	sc.resize(16)
	for b in range(4, n - 4):
		var d := absf(_level(b, b + 4) - _level(b - 4, b))
		sc[b % 16] += d * d * d
	var best := 0
	for k in 16:
		if sc[k] + 0.6 * sc[(k + 8) % 16] + 0.25 * (sc[(k + 4) % 16] + sc[(k + 12) % 16]) > sc[best] + 0.6 * sc[(best + 8) % 16] + 0.25 * (sc[(best + 4) % 16] + sc[(best + 12) % 16]):
			best = k
	return best

func _beat_near(beats: Array, t: float) -> int:
	var i := beats.bsearch(t)
	return i - 1 if i > 0 and (i >= beats.size() or t - beats[i - 1] < beats[i] - t) else i

## Écart entre un instant et le vrai saut de volume le plus proche, pour vérifier les drops.
func jump_near(t: float, w := 2.0, up := true) -> Array:
	var best := [0.0, -INF]
	var x := t - w
	while x < t + w:
		var d := log(_avg(bass, x, x + 0.6) + _avg(energy, x, x + 0.6) + 0.001) - log(_avg(bass, x - 0.6, x) + _avg(energy, x - 0.6, x) + 0.001)
		if not up:
			d = -d
		if d > best[1]:
			best = [x - t, d]
		x += 0.01
	return best

## Pour chaque groupe de deux mesures : le rythme tombe-t-il sur des tiers de temps plutôt que sur des quarts ?
func triplets(v: PackedFloat32Array, loc: PackedFloat32Array) -> Array:
	var spb := 60.0 / bpm
	var n := maxi(1, ceili((length - phase) / spb / 8.0))
	var a := []
	a.resize(n)
	a.fill(0.0)
	var b := a.duplicate()
	for i in range(2, frames - 2):     # chaque attaque nette vote pour la division dont elle est la plus proche
		if v[i] <= loc[i] * 2.0 or v[i] <= v[i - 1] or v[i] < v[i + 1]:
			continue
		var f := 0.5 * (v[i - 1] - v[i + 1]) / minf(-0.000001, v[i - 1] - 2.0 * v[i] + v[i + 1])
		var u := (time_of(i + f) - phase) / spb
		var m := int(u / 8.0)
		var p := fposmod(u, 1.0)
		p = minf(p, 1.0 - p)     # symétrique : 1/3 et 2/3, 1/4 et 3/4
		if u < 0.0 or m >= n or p < 0.125:
			continue
		if p > 0.2917 and p < 0.4167:
			a[m] += minf(6.0, v[i] / loc[i])
		else:
			b[m] += minf(6.0, v[i] / loc[i])
	var r := range(n).map(func(m): return log((a[m] + 2.0) / (b[m] + 2.0)))
	var o := []
	for m in r.size():     # un groupe isolé doit être très net
		o.append(r[m] * 0.5 + (r[maxi(0, m - 1)] + r[mini(r.size() - 1, m + 1)]) * 0.25 > 0.3)
	return o

## Niveau moyen autour de chaque image.
func _around(v: PackedFloat32Array) -> PackedFloat32Array:
	var loc := PackedFloat32Array()
	loc.resize(frames)
	var sum := 0.0
	var w := int(2.5 / dt)
	for i in mini(w, frames):
		sum += v[i]
	for i in frames:
		if i + w < frames:
			sum += v[i + w]
		if i - w - 1 >= 0:
			sum -= v[i - w - 1]
		loc[i] = sum / (2 * w + 1) + 0.004
	return loc

## Attaques jouables : [temps, force, grave, centre spectral, position dans le temps]
func onsets() -> Array:
	var v := novelty()
	var spb := 60.0 / bpm
	var out := []
	var loc := _around(v)
	if confidence > 0.09:
		var three := triplets(v, loc)
		for b in ceili((length - 0.4 - phase) / spb):
			var tri: bool = three[mini(b / 8, three.size() - 1)]
			for k in 3 if tri else 4:
				var t := phase + (b + k / (3.0 if tri else 4.0)) * spb
				if t > length - 0.4:
					break
				var i := clampi(int(roundf((t - LAG) / dt)), 0, frames - 1)
				var s := _peak(v, t, minf(0.028, spb / 10.0)) / loc[i]
				if s > 1.2 and t > 0.05:
					var g: int = b * 4 + ([0, 1, 3][k] if tri else k)
					out.append([t, s * ([1.5, 1.0, 1.15][k] if tri else [1.5, 0.92, 1.2, 0.92][k]), _peak(low, t), centro[mini(i + 1, frames - 1)], g % 16, g])
	else:
		# tempo flottant : on suit directement les attaques
		for i in range(2, frames - 2):
			if v[i] > v[i - 1] and v[i] >= v[i + 1] and v[i] > loc[i] * 2.0 and v[i] >= v[i - 2] and v[i] >= v[i + 2]:
				out.append([time_of(i), v[i] / loc[i], low[i], centro[i], 0, out.size() * 2])
	return out

## Motifs de quatre à huit notes : roulements, escaliers brisés, trilles, balancements.
const PATTERNS := [[0, 2, 1, 3], [3, 1, 2, 0], [0, 3, 1, 2], [2, 0, 3, 1], [0, 2, 0, 3, 1, 3, 1, 2], [1, 3, 0, 2, 3, 1, 2, 0], [0, 1, 2, 3, 1, 3, 0, 2], [3, 2, 1, 0, 2, 0, 3, 1], [0, 2, 0, 2, 1, 3, 1, 3], [3, 0, 2, 0, 3, 1, 2, 1]]

func chart(on: Array, secs: Array, gates: Array, gap: float, level: float, doubles: int, easy: bool) -> Array:
	var spb := 60.0 / bpm
	var order := on.filter(func(o):
		for g in gates:
			if o[0] > g - spb * 0.6 and o[0] < g + spb * 1.9:
				return false
		var c := 0.6
		for s in secs:
			if s.t <= o[0] + 0.02:
				c = s.intensity
		return o[1] >= level * (1.35 - 0.45 * c))
	order.sort_custom(func(a, b): return a[1] > b[1])
	# garde les attaques les plus fortes en respectant l'écart minimal
	var cell := {}
	var acc := []
	for o in order:
		var c := int(o[0] / gap)
		var ok := true
		for k in [c - 1, c, c + 1]:
			if cell.has(k) and absf(cell[k] - o[0]) < gap - 0.006:
				ok = false
		if ok:
			cell[c] = o[0]
			acc.append(o)
	acc.sort_custom(func(a, b): return a[0] < b[0])
	var med := 1.0
	var strong := 9.0
	if acc.size() > 4:
		var l := acc.map(func(o): return o[2])
		l.sort()
		med = l[int(l.size() * 0.7)]
		l = acc.map(func(o): return o[1])
		l.sort()
		strong = l[int(l.size() * 0.62)]
	# rythme de chaque mesure : deux mesures au même rythme, au même endroit de la phrase, partagent leur motif
	var bars := {}
	for o in acc:
		var b := int(o[5]) / 16
		bars[b] = bars.get(b, 0) | (1 << (int(o[5]) % 16))
	var out := []
	var busy := [-1.0, -1.0, -1.0, -1.0]
	var hit_t := [-9.0, -9.0, -9.0, -9.0]
	var seq := [0, 0, 0]       # trois dernières voies jouées, pour casser les escaliers
	var last_t := -9.0
	var since := 9
	var bar := -1
	var pat: Array = PATTERNS[0]
	var step := 0
	var held := -1
	var held_end := -1.0
	for i in acc.size():
		var o: Array = acc[i]
		var b := int(o[5]) / 16
		if b != bar:
			bar = b
			step = 0
			pat = PATTERNS[posmod(hash([bars[b], b % 4, (b / 8) % 3]), PATTERNS.size())]
		var lane: int = pat[step % pat.size()]
		step += 1
		if o[0] > held_end:
			held = -1
		# pendant une tenue, l'autre main joue
		if held >= 0 and lane / 2 == held / 2:
			lane = (lane + 2) % 4
		# évite de refrapper une voie qui vient de servir, accords compris
		var pick := -1
		var spare := -1
		var dir := posmod(seq[2] - seq[1], 4)
		var climbing: bool = dir % 2 == 1 and posmod(seq[1] - seq[0], 4) == dir
		for q in [lane, (lane + 2) % 4, 3 - lane, (lane / 2) * 2 + 1 - lane % 2]:
			if busy[q] > o[0] - 0.02 or (held >= 0 and q / 2 == held / 2):
				continue
			if o[0] - hit_t[q] < 0.17 or (hit_t[q] > last_t - 0.001 and o[0] - last_t < 0.25):
				continue
			if climbing and posmod(q - seq[2], 4) == dir:
				spare = q     # quatrième marche : seulement faute de mieux
				continue
			pick = q
			break
		if pick < 0:
			pick = spare
		if pick < 0:
			continue
		seq = [seq[1], seq[2], pick]
		lane = pick
		var nx: float = acc[i + 1][0] if i + 1 < acc.size() else o[0] + spb * 2
		var du := 0.0
		since += 1
		var e0 := _avg(body, o[0] + 0.03, o[0] + 0.12)
		if since > (2 if easy else 1) and nx - o[0] >= spb * 0.95 and nx - o[0] > 0.42:
			if _avg(body, o[0] + (nx - o[0]) * 0.5, o[0] + (nx - o[0]) * 0.75) > e0 * 0.4:
				du = minf(nx - o[0] - maxf(0.17, spb * 0.25), spb * 4.0)
		elif not easy and since > 7 and held < 0 and int(o[4]) % 4 == 0 and o[1] >= strong and _avg(body, o[0] + spb * 0.5, o[0] + spb * 1.8) > e0 * 0.45:
			du = spb * 1.75
			held = lane
			held_end = o[0] + du
		for g in gates:
			if o[0] < g:
				du = minf(du, g - o[0] - spb * 0.25)
		du = minf(du, length - o[0] - 0.3)
		if du < 0.28:
			du = 0.0
			if held == lane:
				held = -1
		else:
			since = 0
		out.append([snappedf(o[0], 0.0001), lane, snappedf(du, 0.0001)])
		busy[lane] = o[0] + du + (0.1 if du > 0 else 0.0)
		# accords : contretemps marqués (caisse claire), et temps forts dans les cartes denses
		var snare: bool = int(o[4]) in [4, 12] and o[1] >= strong
		var kick: bool = int(o[4]) % (8 if doubles < 2 else 4) == 0 and o[2] > med * 1.05
		if doubles > 0 and not easy and (snare or kick):
			var l2 := (lane + 2) % 4 if snare else 3 - lane
			if busy[l2] <= o[0] - 0.02 and (held < 0 or l2 / 2 != held / 2) and o[0] - hit_t[l2] >= 0.17 and (hit_t[l2] < last_t - 0.001 or o[0] - last_t >= 0.25):
				hit_t[l2] = o[0]
				out.append([snappedf(o[0], 0.0001), l2, 0.0])
				busy[l2] = o[0]
		hit_t[lane] = o[0]
		last_t = o[0]
	return out

## Réglages d'une difficulté pour chart() : écart minimal, force exigée, accords, facile. Expert suit le tempo.
func dense(lv: int, side: int) -> Array:
	if lv == 3:
		var q := 15.0 / bpm
		while q < 0.072:     # au-delà, plus personne ne suit
			q *= 2.0
		return [[minf(q * 0.96, 0.15), 1.35, 2, false], [minf(q * 0.96, 0.13), 1.05, 2, false]][side]
	return [[[0.42, 3.4, 0, true], [0.23, 2.6, 0, false], [0.155, 1.9, 1, false]], [[0.32, 2.8, 0, true], [0.185, 2.0, 1, false], [0.1, 1.35, 2, false]]][side][lv]

## Côté Lune d'une carte faite par quelqu'un : la même, en miroir, avec des attaques que l'auteur avait laissées.
func moon_of(sun: Array, on: Array, secs: Array, gates: Array) -> Array:
	var out := []
	var ts := []
	var lanes := [[], [], [], []]
	for q in sun:
		out.append([q[0], 3 - q[1], q[2]])
		lanes[3 - q[1]].append([q[0], q[0] + q[2]])
		if ts.is_empty() or q[0] - ts[-1] > 0.004:
			ts.append(q[0])
	if ts.size() < 2:
		return out
	var gaps := range(1, ts.size()).map(func(i): return ts[i] - ts[i - 1])
	gaps.sort()
	var gap := clampf(gaps[int(gaps.size() * 0.15)] * 0.92, 0.07, 0.45)     # jamais plus serré que la carte
	var same := maxf(0.17, gap)
	var left := int(sun.size() * 0.22)
	var order := on.duplicate()
	order.sort_custom(func(a, b): return a[1] > b[1])
	for o in order:
		if left <= 0:
			break
		var t: float = snappedf(o[0], 0.0001)
		var c := 0.6
		for s in secs:
			if s.t <= t + 0.02:
				c = s.intensity
		if c < 0.45 or t < ts[0] or t > ts[-1] or gates.any(func(g): return t > g - 0.1 and t < g + 0.3):
			continue
		var i: int = ts.bsearch(t)
		if (i < ts.size() and ts[i] - t < gap) or (i > 0 and t - ts[i - 1] < gap):
			continue
		var best := -1
		var room := same
		for l in 4:
			var j: int = lanes[l].bsearch_custom([t, t], func(x, y): return x[0] < y[0])
			var r := 9.0
			if j < lanes[l].size():
				r = lanes[l][j][0] - t
			if j > 0:
				r = minf(r, t - lanes[l][j - 1][1])
			if r > room:
				room = r
				best = l
		if best < 0:
			continue
		ts.insert(i, t)
		lanes[best].insert(lanes[best].bsearch_custom([t, t], func(x, y): return x[0] < y[0]), [t, t])
		out.append([t, best, 0.0])
		left -= 1
	out.sort_custom(func(a, b): return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	return out

## Élargit les attaques : un décalage d'une demi-image ne doit pas les faire se rater.
static func _blur(v: PackedFloat32Array) -> PackedFloat32Array:
	var o := v.duplicate()
	for i in range(2, v.size() - 2):
		o[i] = v[i] * 0.375 + (v[i - 1] + v[i + 1]) * 0.25 + (v[i - 2] + v[i + 2]) * 0.0625
	return o

## Avance d'une autre version de la même musique, en secondes : [écart, ressemblance de 0 à 1].
func gap_with(o) -> Array:
	var a := _blur(novelty())
	var b := _blur(o.novelty())
	var n := mini(mini(a.size(), b.size()), int(90.0 / dt))
	var most := mini(int(2.0 / dt), n / 4)
	var all := PackedFloat32Array()
	for d in range(-most, most + 1):     # le début compte : c'est lui qui départage une musique en boucle
		var s := 0.0
		for i in range(maxi(0, -d), mini(n, b.size() - d)):
			s += a[i] * b[i + d]
		all.append(s)
	var top := 0.0
	for s in all:
		top = maxf(top, s)
	var at := most * 9
	for k in all.size():     # à égalité, le plus petit écart
		if all[k] >= top * 0.985 and absi(k - most) < absi(at):
			at = k - most
	while at + most + 1 < all.size() and all[at + most + 1] > all[at + most]:
		at += 1
	while at + most > 0 and all[at + most - 1] > all[at + most]:
		at -= 1
	var best := all[at + most]
	var ea := 0.0
	var eb := 0.0
	for i in range(maxi(0, -at), mini(n, b.size() - at)):
		ea += a[i] * a[i]
		eb += b[i + at] * b[i + at]
	var k := at + most
	var f := 0.0
	if k > 0 and k < all.size() - 1 and all[k - 1] + all[k + 1] < 2.0 * all[k]:
		f = 0.5 * (all[k - 1] - all[k + 1]) / (all[k - 1] - 2.0 * all[k] + all[k + 1])
	return [(at + f) * dt, best / maxf(0.000001, sqrt(ea * eb))]

## Morceau complet à partir de l'audio seul.
func auto_song(empty := false) -> Dictionary:
	find_tempo()
	var spb := 60.0 / bpm
	var beats := []
	var t := phase
	while t < length:
		beats.append(snappedf(t, 0.0001))
		t += spb
	var secs := sections(beats)
	var gates := []
	var prev := 0.0
	for i in range(1, secs.size()):
		var g: float = secs[i].t - 2.0 * spb
		if g - prev > 13.0 and secs[i].t < length - 12.0 and g > 6.0:
			gates.append(snappedf(g, 0.0001))
			prev = g
	if empty:
		return {"bpm": bpm, "beats": beats, "sections": secs, "gates": gates, "order": [], "charts": {}}
	var on := onsets()
	var o := {"bpm": bpm, "beats": beats, "sections": secs, "gates": gates, "order": ["facile", "normal", "difficile", "Expert"], "charts": {}}
	for k in 4:
		o.charts[o.order[k]] = {}
		for sd in 2:
			var p := dense(k, sd)
			o.charts[o.order[k]][["soleil", "lune"][sd]] = chart(on, secs, gates, p[0], p[1], p[2], p[3])
	return o
