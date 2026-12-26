extends RefCounted
## Change la durée d'un son sans changer sa hauteur : des tranches courtes sont recollées là où les ondes coïncident.
## Toutes les pistes d'un morceau partagent les mêmes points de collage, elles restent donc synchrones.
const DEC := 8
var stop := false
var sr := 44100.0
var progress := 0.0                 # avancement, lu par l'écran
var marks := PackedInt32Array()     # percussions repérées
var _s := 1.0
var _src: Array = []
var _low: Array = []
var _mono := PackedFloat32Array()
var _ends := PackedInt32Array()     # repères : percussions et notes
var _soft := {}
var _parts: Array = []              # [début, fin] de chaque portion, traitées en parallèle
var _made: Array = []
var _bits: Array = []
var _lock := Mutex.new()
var _count := 0
var _h := 0
var _o := 0
var _tail := 0

## Tout se fait hors du fil principal, y compris la lecture des fichiers. `fetch` rend [pistes, instants des notes].
func work(fetch: Callable, s: float, from := 0.0, length := 0.0) -> Array:
	var q: Array = fetch.call()
	return [] if stop or q[0].is_empty() else run(q[0], s, q[1], from, length)

## `length` > 0 : seulement un extrait, à partir de `from`.
func run(streams: Array, s: float, notes: Array = [], from := 0.0, length := 0.0) -> Array:
	sr = AudioServer.get_mix_rate()
	_s = s
	_src.resize(streams.size())
	_low.resize(streams.size())
	_group(func(k): _read(streams[k], k, from, length), streams.size())
	for k in streams.size():
		_lighten(k)
		progress = 0.12 * (k + 1) / streams.size()
	if stop or _src[0].size() < sr:
		return []
	_mono = _low[0]
	for k in range(1, _low.size()):
		var b: PackedFloat32Array = _low[k]
		for i in mini(_mono.size(), b.size()):
			_mono[i] += b[i]
	_h = int(sr * (0.05 if s > 1.0 else 0.07) / DEC) * DEC
	_o = int(sr * 0.01)
	_tail = int(sr * 0.003)
	_find(notes, from)
	if stop:
		return []
	_made.resize(_parts.size())
	_group(_portion, _parts.size())
	if stop:
		return []
	_src.clear()
	_low.clear()
	var res := []
	for k in streams.size():
		var all := PackedByteArray()
		for p in _made.size():
			var b: PackedByteArray = _made[p][k]
			var n := b.size() - _tail * 4
			if p > 0:
				# le début de chaque portion se fond dans la suite de la précédente
				var prev: PackedByteArray = _made[p - 1][k]
				var z := prev.size() - _tail * 4
				for i in _tail * 2:
					b.encode_s16(i * 2, int(lerpf(prev.decode_s16(z + i * 2), b.decode_s16(i * 2), float(i / 2) / _tail)))
				_made[p - 1][k] = null
			all.append_array(b.slice(0, n))
		var w := AudioStreamWAV.new()
		w.format = AudioStreamWAV.FORMAT_16_BITS
		w.stereo = true
		w.mix_rate = int(sr)
		w.data = all
		res.append(w)
	progress = 1.0
	return res

func _group(f: Callable, n: int) -> void:
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(f, n))

func _decode(st: AudioStream, k: int) -> void:
	_read(st, k, 0.0, 0.0)
	_lighten(k)

func _read(st: AudioStream, k: int, from: float, length: float) -> void:
	var a := PackedVector2Array()
	var pb := st.instantiate_playback()
	pb.start(from)
	var total := int((st.get_length() - from) * sr)
	if length > 0.0:
		total = mini(total, int(length * sr))
	while a.size() < total and not stop:
		var b: PackedVector2Array = pb.mix_audio(1.0, mini(32768, total - a.size()))
		if b.is_empty():
			break
		a.append_array(b)
	pb.stop()
	_src[k] = a

## Version allégée, pour chercher les points de collage.
func _lighten(k: int) -> void:
	var a: PackedVector2Array = _src[k]
	_src[k] = null     # pas de copie à l'agrandissement
	var size := a.size() / DEC
	var step := 1 << 16
	_bits.resize(ceili(float(size) / step))
	_group(func(q):
		var m := PackedFloat32Array()
		m.resize(mini(step, size - q * step))
		for i in m.size():
			var x: int = (q * step + i) * DEC
			var v := a[x] + a[x + 4]
			m[i] = v.x + v.y
		_bits[q] = m, _bits.size())
	var all := PackedFloat32Array()
	for b in _bits:
		all.append_array(b)
	_bits.clear()
	if a.size() > 0:
		a.resize(a.size() + int(sr))     # silence de garde
	_src[k] = a
	_low[k] = all

## Débuts des percussions, en échantillons : sauts nets d'énergie, espacés d'au moins 85 ms.
func _attacks(m: PackedFloat32Array) -> PackedInt32Array:
	var hop := int(sr * 0.003 / DEC)
	var n := m.size() / hop
	var low := PackedFloat32Array()     # énergie d'ensemble, dominée par le grave
	var high := PackedFloat32Array()    # énergie des variations, dominée par l'aigu
	var step := 1500
	_bits.resize(ceili(float(n) / step))
	_group(func(q):
		var lo := PackedFloat32Array()
		var hi := PackedFloat32Array()
		for k in range(q * step, mini(n, (q + 1) * step)):
			var u := 0.0
			var v := 0.0
			for i in range(maxi(1, k * hop), (k + 1) * hop):
				var d := m[i] - m[i - 1]
				u += m[i] * m[i]
				v += d * d
			lo.append(u)
			hi.append(v)
		_bits[q] = [lo, hi], _bits.size())
	for b in _bits:
		low.append_array(b[0])
		high.append_array(b[1])
	_bits.clear()
	var res := PackedInt32Array()
	var floors := []
	for e in [low, high]:
		var o: PackedFloat32Array = e.duplicate()
		o.sort()
		floors.append(o[int(o.size() * 0.9)] * 0.35 + 0.000001)
	var last := 0.0     # le début du morceau compte déjà comme un repère
	for k in range(6, n):
		if k * hop * DEC - last <= sr * 0.085:
			continue
		for b in 2:
			var e: PackedFloat32Array = [low, high][b]
			var before := (e[k - 1] + e[k - 2] + e[k - 3] + e[k - 4] + e[k - 5]) / 5.0
			if e[k] > floors[b] and e[k] > before * 3.0:
				last = k * hop * DEC
				res.append(int(last - sr * 0.004))
				break
	return res

## Repères à respecter, et découpage du morceau en portions de quelques secondes.
func _find(notes: Array, from: float) -> void:
	var total := _mono.size() * DEC
	marks = _attacks(_mono)
	# les notes sans percussion nette servent aussi de repères, recollés en douceur
	var all := Array(marks)
	var gap := int(sr * 0.06)
	var near := 0
	var prev_soft := 0
	for x: float in notes:
		var p := int((x - from - 0.004) * sr)
		while near < marks.size() and marks[near] < p - gap:
			near += 1
		if p - prev_soft > gap and p < total - gap and (near >= marks.size() or marks[near] > p + gap):
			_soft[p] = true
			all.append(p)
			prev_soft = p
	all.sort()
	_ends = PackedInt32Array(all)
	var a := 0
	for x in _ends:
		var late := x - a
		if total - x > sr * 6.0 and (late > sr * 8.0 or (late > sr * 4.0 and not _soft.has(x))):
			_parts.append([a, x])
			a = x
	_parts.append([a, total])

## Chaque percussion tombe exactement à sa place ; entre deux, on colle au plus près de la suite naturelle.
func _portion(i: int) -> void:
	var a0: int = _parts[i][0]
	var end: int = _parts[i][1]
	var s := _s
	var m := _mono
	var w := int(sr * 0.022 / DEC)
	var seek := int(sr * 0.011 / DEC)
	var ends := PackedInt32Array()
	for x in range(_ends.bsearch(a0, false), _ends.size()):
		if _ends[x] >= end:
			break
		ends.append(_ends[x])
	ends.append(end)
	var origin := int(a0 / s)
	var cuts := PackedInt32Array([a0])     # début de chaque tranche dans l'original
	var outs := PackedInt32Array([origin]) # sa place dans le résultat
	var fades := PackedInt32Array([0])
	for a1 in ends:
		var o0 := int(a0 / s)
		var o1 := int(a1 / s)
		var n := maxi(2 if s < 1.0 else 1, roundi(float(o1 - o0) / _h))
		for k in range(1, n):
			if stop:
				return
			var t := o0 + int(float(o1 - o0) * k / n)
			var cont := cuts[-1] + t - outs[-1]
			var hi := maxi(0, a1 - (o1 - t) - int(sr * 0.002))     # ne pas entendre l'attaque suivante trop tôt
			var lo := mini(a0 + int(sr * 0.02), hi)       # ni rejouer la précédente
			var want := clampi(int(a0 + (t - o0) * s + float(o1 - o0) / n * (s - 1.0) / 2.0), lo, hi)
			var at := clampi(_match(m, cont, maxi(lo, want - seek * DEC), mini(hi, want + seek * DEC), w), 0, hi)
			cuts.append(at)
			outs.append(t)
			fades.append(mini(_o, (o1 - o0) / n / 2))
		if a1 < end:
			var at := a1
			if _soft.has(a1):
				at = _match(m, cuts[-1] + o1 - outs[-1], a1 - int(sr * 0.0035), a1 + int(sr * 0.0035), w)
			cuts.append(at)
			outs.append(o1)
			fades.append(int(sr * (0.007 if _soft.has(a1) else 0.003)))
		a0 = a1
	outs.append(int(end / s) + _tail)     # un peu de suite, pour le raccord
	var made := []
	for a: PackedVector2Array in _src:
		var b := PackedByteArray()
		b.resize((outs[-1] - origin) * 4)
		var y := 0
		for j in cuts.size():
			if stop:
				return
			var n := outs[j + 1] - outs[j]
			var part := a.slice(cuts[j], cuts[j] + n)
			part.resize(n)
			if j > 0:
				var f := mini(fades[j], n)
				var c := cuts[j - 1] + outs[j] - outs[j - 1]
				for x in mini(f, a.size() - c):
					part[x] = a[c + x].lerp(part[x], float(x) / f)
			for v in part:
				b.encode_s16(y, int(clampf(v.x, -1.0, 1.0) * 32767.0))
				b.encode_s16(y + 2, int(clampf(v.y, -1.0, 1.0) * 32767.0))
				y += 4
		made.append(b)
	_made[i] = made
	_lock.lock()
	_count += 1
	progress = 0.12 + 0.86 * _count / _parts.size()
	_lock.unlock()

## Point de [lo, hi] qui prolonge le mieux le son laissé en `cont`.
func _match(m: PackedFloat32Array, cont: int, lo: int, hi: int, w: int) -> int:
	var at := (lo + hi) / 2
	if cont / DEC + w >= m.size():
		return at
	var refe := m.slice(cont / DEC, cont / DEC + w)
	var best := -INF
	for q in range(maxi(0, lo / DEC), mini(m.size() - w, hi / DEC) + 1):
		var c := 0.0
		var e := 0.0001
		for i in range(0, w, 2):
			var v := m[q + i]
			c += v * refe[i]
			e += v * v
		c /= sqrt(e)
		if c > best:
			best = c
			at = q * DEC
	return _refine(at, cont)

## Le repérage se fait sur un son allégé ; on cale ensuite à l'échantillon près.
func _refine(at: int, cont: int) -> int:
	var best := -INF
	var res := at
	var w := int(sr * 0.012)
	for a: PackedVector2Array in _src:
		if cont + w > a.size() or at + w + DEC > a.size():
			return at
	for q in range(maxi(0, at - DEC + 1), at + DEC):
		var c := 0.0
		var e := 0.0001
		for i in range(0, w, 7):
			var u := Vector2.ZERO
			var v := Vector2.ZERO
			for a: PackedVector2Array in _src:
				u += a[cont + i]
				v += a[q + i]
			c += u.dot(v)
			e += v.length_squared()
		c /= sqrt(e)
		if c > best:
			best = c
			res = q
	return res
