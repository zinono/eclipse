extends RefCounted
## Décodeur FLAC : le moteur ne connaît pas ce format. Rend un fichier wav 16 bits, stéréo, 48 kHz au plus.
## Les trames sont indépendantes : chaque cœur du processeur en décode une part.
const MOST := 1200.0         # secondes, au-delà le fichier est refusé
var rate := 0
var channels := 0
var bits := 0
var total := 0
var md5 := PackedByteArray()
var tags := {}               # TITLE, ARTIST…
var b: PackedByteArray
var words: PackedInt32Array  # le fichier en mots de 32 bits, octet fort en tête
var frames: Array = []       # [octet de départ, premier échantillon, nombre, position des données]
var bad := false

## Début du flux FLAC, après une éventuelle étiquette ID3 ; -1 si ce n'en est pas un.
static func start_of(x: PackedByteArray) -> int:
	var k := 0
	if x.size() > 10 and x[0] == 0x49 and x[1] == 0x44 and x[2] == 0x33:
		k = 10 + ((x[6] & 127) << 21 | (x[7] & 127) << 14 | (x[8] & 127) << 7 | (x[9] & 127))
	return k if k + 42 < x.size() and x[k] == 0x66 and x[k + 1] == 0x4C and x[k + 2] == 0x61 and x[k + 3] == 0x43 else -1

## Octets d'un wav, ou vide si le fichier est abîmé.
func to_wav(x: PackedByteArray) -> PackedByteArray:
	var at := start_of(x)
	if at < 0:
		return PackedByteArray()
	b = x
	at = _meta(at + 4)
	if at < 0 or not _index(at):
		return PackedByteArray()
	words = _words()
	var step := maxi(1, ceili(rate / 48000.0)) if rate > 48000 else 1
	var n := clampi(OS.get_processor_count() - 1, 1, 8)
	n = mini(n, frames.size())
	var out := []
	out.resize(n)
	var th := []
	for i in n:
		var t := Thread.new()
		t.start(_part.bind(frames.size() * i / n, frames.size() * (i + 1) / n, step))
		th.append(t)
	for i in n:
		out[i] = th[i].wait_to_finish()
	if bad:
		return PackedByteArray()
	var pcm := PackedByteArray()
	for q in out:
		pcm.append_array(q)
	var h := PackedByteArray()
	h.resize(44)
	for q in [[0, 0x46464952], [4, 36 + pcm.size()], [8, 0x45564157], [12, 0x20746D66], [16, 16], [20, 0x00020001], [24, rate / step], [28, rate / step * 4], [32, 0x00100004], [36, 0x61746164], [40, pcm.size()]]:
		h.encode_u32(q[0], q[1])
	h.append_array(pcm)
	return h

func _words() -> PackedInt32Array:
	var c := b.duplicate()
	c.resize((b.size() + 3) / 4 * 4 + 300000)     # assez de vide pour ne jamais lire hors du fichier
	c.bswap32()
	return c.to_int32_array()

func _be(k: int, n: int) -> int:
	var v := 0
	for i in n:
		v = v << 8 | b[k + i]
	return v

## Blocs d'information. Renvoie le début du son.
func _meta(k: int) -> int:
	var last := false
	while not last:
		if k + 4 > b.size():
			return -1
		last = b[k] & 128
		var kind := b[k] & 127
		var n := _be(k + 1, 3)
		k += 4
		if k + n > b.size():
			return -1
		if kind == 0 and n >= 34:
			var v := _be(k + 10, 8)
			rate = v >> 44 & 0xFFFFF
			channels = (v >> 41 & 7) + 1
			bits = (v >> 36 & 31) + 1
			total = v & 0xFFFFFFFFF
			md5 = b.slice(k + 18, k + 34)
		elif kind == 4:
			_tags(k, k + n)
		k += n
	return k if rate >= 8000 and bits >= 8 and bits <= 32 and total <= rate * MOST else -1

func _tags(k: int, end: int) -> void:
	k += 4 + b.decode_u32(k)
	if k + 4 > end:
		return
	var n := mini(b.decode_u32(k), 200)
	k += 4
	for i in n:
		if k + 4 > end:
			return
		var ln := b.decode_u32(k)
		k += 4
		if ln > end - k:
			return
		if ln < 1000:
			var s := b.slice(k, k + ln).get_string_from_utf8()
			var cut := s.find("=")
			if cut > 0 and not tags.has(s.left(cut).to_upper()):
				tags[s.left(cut).to_upper()] = s.substr(cut + 1).strip_edges()
		k += ln

## Repère les trames : une entête n'est retenue que si sa somme de contrôle est bonne et si elle suit la précédente.
func _index(k: int) -> bool:
	var crc := PackedInt32Array()
	crc.resize(256)
	for i in 256:
		var c := i
		for q in 8:
			c = (c << 1 ^ 0x07) & 255 if c & 128 else c << 1
		crc[i] = c
	var next := 0            # prochain numéro de trame
	var done := 0            # prochain échantillon
	var size := b.size()
	while true:
		k = b.find(0xFF, k)
		if k < 0 or k + 6 > size:
			break
		if b[k + 1] & 0xFE != 0xF8:
			k += 1
			continue
		var p := k + 4
		# numéro codé comme un caractère UTF-8
		var v := b[p]
		p += 1
		var more := 0
		if v >= 0xC0:
			more = 1
			while more < 6 and v & (0x40 >> more):
				more += 1
			v &= 0x3F >> more
			if p + more + 3 > size:
				break
			for i in more:
				v = v << 6 | (b[p] & 63)
				p += 1
		var bs := b[k + 2] >> 4
		var sr := b[k + 2] & 15
		if p + 5 > size:
			break
		var n := 0
		if bs == 1:
			n = 192
		elif bs >= 2 and bs <= 5:
			n = 576 << (bs - 2)
		elif bs == 6:
			n = b[p] + 1
			p += 1
		elif bs == 7:
			n = _be(p, 2) + 1
			p += 2
		elif bs >= 8:
			n = 256 << (bs - 8)
		p += 1 if sr == 12 else 2 if sr in [13, 14] else 0
		var c := 0
		for i in range(k, mini(p, size)):
			c = crc[c ^ b[i]]
		if n == 0 or p >= size or c != b[p] or sr == 15 or v != (done if b[k + 1] & 1 else next):
			k += 1
			continue
		frames.append([k, done, n, p + 1])
		done += n
		next += 1
		k = p + 1
	if frames.is_empty() or (total > 0 and done < total):
		return false
	if total == 0:
		total = done
	return total <= rate * MOST

const SIZES := [0, 8, 12, 0, 16, 20, 24, 32]

## Décode une suite de trames en 16 bits stéréo entrelacés.
func _part(from: int, to: int, step: int) -> PackedByteArray:
	var all := PackedInt32Array()
	var first: int = frames[from][1]
	var last: int = mini(total, frames[to - 1][1] + frames[to - 1][2])
	all.resize(maxi(0, last - first))
	var shift := 0
	var ch := [PackedInt64Array(), PackedInt64Array()]
	var spare := PackedInt64Array()
	for fi in range(from, to):
		if bad:
			break
		var f: Array = frames[fi]
		var n: int = f[2]
		var mode := b[f[0] + 3] >> 4
		var sz: int = SIZES[b[f[0] + 3] >> 1 & 7]
		if sz == 0:
			sz = bits
		var count := mode + 1 if mode < 8 else 2
		if mode > 10 or count != channels:
			bad = true
			break
		var pos: int = f[3] * 8
		var limit: int = (frames[fi + 1][0] if fi + 1 < frames.size() else b.size()) * 8
		for c in count:
			var o: PackedInt64Array = ch[c] if c < 2 else spare
			o.resize(n + 32)     # 32 zéros devant : la prédiction peut lire en arrière sans test
			pos = _sub(o, n, pos, limit, sz + (1 if (mode == 8 and c == 1) or (mode == 9 and c == 0) or (mode == 10 and c == 1) else 0))
			if c < 2:
				ch[c] = o
			if pos < 0:
				bad = true
				return PackedByteArray()
		shift = sz - 16
		var x: PackedInt64Array = ch[0]
		var y: PackedInt64Array = ch[1 if count > 1 else 0]
		var at: int = f[1] - first
		var m := mini(n, all.size() - at)
		for i in m:
			var l := x[i + 32]
			var r := y[i + 32]
			if mode == 8:
				r = l - r
			elif mode == 9:
				l += r
			elif mode == 10:
				l = l << 1 | (r & 1)
				var d := r
				r = (l - d) >> 1
				l = (l + d) >> 1
			if shift > 0:
				l = mini((l + (1 << (shift - 1))) >> shift, 32767)
				r = mini((r + (1 << (shift - 1))) >> shift, 32767)
			elif shift < 0:
				l <<= -shift
				r <<= -shift
			all[at + i] = (l & 0xFFFF) | (r & 0xFFFF) << 16
	if step > 1:
		all = _thin(all, first, step)
	return all.to_byte_array()

## 96 ou 192 kHz : ramené à 48 kHz, avec un filtre court.
func _thin(a: PackedInt32Array, first: int, step: int) -> PackedInt32Array:
	var o := PackedInt32Array()
	var n := a.size()
	var i := posmod(-first, step)
	o.resize(maxi(0, ceili((n - i) / float(step))))
	for k in o.size():
		var l := 0
		var r := 0
		for j in range(1 - step, step):
			var v := a[clampi(i + j, 0, n - 1)]
			var w := step - absi(j)
			l += w * ((v << 48) >> 48)
			r += w * ((v << 32) >> 48)
		o[k] = (roundi(l / float(step * step)) & 0xFFFF) | (roundi(r / float(step * step)) & 0xFFFF) << 16
		i += step
	return o

## Une voie d'une trame, à partir du bit `pos`. Renvoie le bit suivant, ou -1.
func _sub(o: PackedInt64Array, n: int, pos: int, limit: int, sz: int) -> int:
	var w := words
	var wp := pos >> 5
	var nb := 32 - (pos & 31)
	var acc: int = w[wp] & 0xFFFFFFFF
	wp += 1
	# entête : genre, puis bits perdus
	if nb < 32:
		acc = (acc & ((1 << nb) - 1)) << 32 | (w[wp] & 0xFFFFFFFF)
		wp += 1
		nb += 32
	nb -= 8
	var head := acc >> nb & 255
	var waste := 0
	if head & 1:
		waste = 1
		while not (acc >> (nb - 1) & 1):
			nb -= 1
			waste += 1
			if nb < 2 or waste >= sz:
				return -1
		nb -= 1
		sz -= waste
	var kind := head >> 1 & 63
	var order := 0
	if head & 128:
		return -1
	if kind >= 32:
		order = kind - 31
	elif kind >= 8 and kind <= 12:
		order = kind - 8
	elif kind > 1:
		return -1
	if order > n:
		return -1
	var half := 1 << (sz - 1)
	var full := 1 << sz
	var raw := n if kind == 1 else 1 if kind == 0 else order
	for i in raw:
		while nb < sz:
			acc = (acc & ((1 << nb) - 1)) << 32 | (w[wp] & 0xFFFFFFFF) if nb < 31 else acc
			if nb >= 31:
				break
			wp += 1
			nb += 32
		var v := 0
		if nb >= sz:
			nb -= sz
			v = acc >> nb & (full - 1)
		else:     # 32 ou 33 bits à cheval : en deux fois
			var hi := acc & ((1 << nb) - 1)
			var left := sz - nb
			acc = w[wp] & 0xFFFFFFFF
			wp += 1
			nb = 32 - left
			v = hi << left | acc >> nb
		o[32 + i] = v - full if v >= half else v
	if kind == 0:
		var v := o[32]
		for i in n:
			o[32 + i] = v
	if kind < 2:
		if waste > 0:
			for i in n:
				o[32 + i] <<= waste
		return wp * 32 - nb
	# coefficients de prédiction
	var co := PackedInt64Array()
	co.resize(32)
	var sh := 0
	if nb < 32:
		acc = (acc & ((1 << nb) - 1)) << 32 | (w[wp] & 0xFFFFFFFF)
		wp += 1
		nb += 32
	if kind >= 32:
		nb -= 9
		var pr := (acc >> (nb + 5) & 15) + 1
		sh = acc >> nb & 31
		if pr == 16 or sh > 15:
			return -1
		for i in order:
			if nb < pr:
				acc = (acc & ((1 << nb) - 1)) << 32 | (w[wp] & 0xFFFFFFFF)
				wp += 1
				nb += 32
			nb -= pr
			var v := acc >> nb & ((1 << pr) - 1)
			co[i] = v - (1 << pr) if v >= 1 << (pr - 1) else v
		if nb < 32:
			acc = (acc & ((1 << nb) - 1)) << 32 | (w[wp] & 0xFFFFFFFF)
			wp += 1
			nb += 32
	else:
		var fixed: Array = [[], [1], [2, -1], [3, -3, 1], [4, -6, 4, -1]][order]
		for i in order:
			co[i] = fixed[i]
	# écarts, par paquets de même finesse
	nb -= 6
	var meth := acc >> (nb + 4) & 3
	var po := acc >> nb & 15
	if meth > 1 or (n >> po) << po != n or n >> po < order:
		return -1
	var pb := 4 + meth
	var esc := (1 << pb) - 1
	var i := 32 + order
	for part in 1 << po:
		var end := 32 + (part + 1) * (n >> po)
		if nb < 32:
			acc = (acc & ((1 << nb) - 1)) << 32 | (w[wp] & 0xFFFFFFFF)
			wp += 1
			nb += 32
		nb -= pb
		var k := acc >> nb & esc
		if k == esc:
			nb -= 5
			var rb := acc >> nb & 31
			while i < end:
				if nb < rb:
					acc = (acc & ((1 << nb) - 1)) << 32 | (w[wp] & 0xFFFFFFFF)
					wp += 1
					nb += 32
				nb -= rb
				var v := acc >> nb & ((1 << rb) - 1)
				o[i] = v - (1 << rb) if rb > 0 and v >= 1 << (rb - 1) else v
				i += 1
			continue
		var km := (1 << k) - 1
		while i < end:
			if nb < 32:
				acc = (acc & ((1 << nb) - 1)) << 32 | (w[wp] & 0xFFFFFFFF)
				wp += 1
				nb += 32
			nb -= 1
			var q := 0
			while not (acc >> nb & 1):
				q += 1
				if nb == 0:
					if wp >= w.size():
						return -1
					acc = w[wp] & 0xFFFFFFFF
					wp += 1
					nb = 32
				nb -= 1
			if nb < k:
				acc = (acc & ((1 << nb) - 1)) << 32 | (w[wp] & 0xFFFFFFFF)
				wp += 1
				nb += 32
			nb -= k
			q = q << k | (acc >> nb & km)
			o[i] = (q >> 1) ^ -(q & 1)
			i += 1
		if wp >= w.size():
			return -1
	if wp * 32 - nb > limit:
		return -1
	# la prédiction s'ajoute aux écarts
	var c0 := co[0]
	var c1 := co[1]
	var c2 := co[2]
	var c3 := co[3]
	var c4 := co[4]
	var c5 := co[5]
	var c6 := co[6]
	var c7 := co[7]
	var fin := 32 + n
	i = 32 + order
	for z in 32:
		o[z] = 0
	if order == 0:
		pass
	elif order <= 4:
		while i < fin:
			o[i] += (c0 * o[i - 1] + c1 * o[i - 2] + c2 * o[i - 3] + c3 * o[i - 4]) >> sh
			i += 1
	elif order <= 8:
		while i < fin:
			o[i] += (c0 * o[i - 1] + c1 * o[i - 2] + c2 * o[i - 3] + c3 * o[i - 4] + c4 * o[i - 5] + c5 * o[i - 6] + c6 * o[i - 7] + c7 * o[i - 8]) >> sh
			i += 1
	elif order <= 12:
		var c8 := co[8]
		var c9 := co[9]
		var c10 := co[10]
		var c11 := co[11]
		while i < fin:
			o[i] += (c0 * o[i - 1] + c1 * o[i - 2] + c2 * o[i - 3] + c3 * o[i - 4] + c4 * o[i - 5] + c5 * o[i - 6] + c6 * o[i - 7] + c7 * o[i - 8] + c8 * o[i - 9] + c9 * o[i - 10] + c10 * o[i - 11] + c11 * o[i - 12]) >> sh
			i += 1
	else:
		while i < fin:
			var s := 0
			for j in order:
				s += co[j] * o[i - 1 - j]
			o[i] += s >> sh
			i += 1
	if waste > 0:
		for z in range(32, fin):
			o[z] <<= waste
	return wp * 32 - nb
