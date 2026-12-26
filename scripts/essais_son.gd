extends Node
## `-- --son` : l'étirement garde la hauteur et le calage.
var main
## `-- --son long` : dix minutes de musique, mémoire et fluidité pendant la préparation.
func long_song() -> void:
	var a: AudioStreamWAV = load("res://scripts/etirer.gd").new().run([load("res://audio/totalite_base.wav")], 1.0)[0]
	var bytes := PackedByteArray()
	while bytes.size() < 600 * a.mix_rate * (4 if a.stereo else 2):
		bytes.append_array(a.data)
	var w := AudioStreamWAV.new()
	w.format = a.format
	w.stereo = a.stereo
	w.mix_rate = a.mix_rate
	w.data = bytes
	DirAccess.make_dir_recursive_absolute("user://morceaux/long")
	w.save_to_wav("user://morceaux/long/a.wav")
	bytes.clear()
	w = null
	var notes := []
	for i in 4000:
		notes.append([0.5 + i * 0.145, i % 4, 0.0])
	var ch := {"Dix minutes": {"soleil": notes, "lune": []}}
	FileAccess.open("user://morceaux/long/notes.json", FileAccess.WRITE).store_string(JSON.stringify(ch))
	FileAccess.open("user://morceaux/long/song.json", FileAccess.WRITE).store_string(JSON.stringify({"id": "long", "title": "Long", "artist": "", "genre": "essai", "mapper": "", "kind": "auto", "audio": "a.wav", "bpm": 120.0, "duration": 600.0, "preview": 60.0, "gates": [], "sections": [{"t": 0.0, "name": "", "intensity": 0.5}], "beats": [], "colors": ["ff7a3d", "5fe6d2"], "order": ["Dix minutes"], "stats": {"Dix minutes": {"n": 4000, "nps": 7.0, "star": 3.0}}}))
	Game.load_library()
	var i := Game.index_of("long")
	for r in [150, 70]:
		Game.opt.rate = r
		var m0 := OS.get_static_memory_usage()
		var peak := 0
		var worst := 0.0
		var t0 := Time.get_ticks_msec()
		var first := Time.get_ticks_usec()
		main.prepare(i)
		first = Time.get_ticks_usec() - first
		await get_tree().process_frame
		while not main.prepare(i):
			await get_tree().process_frame
			worst = maxf(worst, get_process_delta_time())
			peak = maxi(peak, OS.get_static_memory_usage())
		print("10 min à %d %% : prêt en %.1f s, départ bloqué %.0f ms, pire image %.0f ms, mémoire en plus %d Mo, durée %.1f" % [r, (Time.get_ticks_msec() - t0) / 1000.0, first / 1000.0, worst * 1000, (peak - m0) / 1048576, main.cache.values()[-1][0].get_length()])
	get_tree().quit()

func _ready() -> void:
	if OS.get_cmdline_user_args().has("long"):
		long_song()
		return
	var sr := 44100
	var n := sr * 20
	var b := PackedByteArray()
	b.resize(n * 4)
	for i in n:
		var c := i % (sr / 2)
		var v := int(6000.0 * sin(TAU * 440.0 * i / sr) + (22000.0 * exp(-c / 250.0) * sin(TAU * 90.0 * c / sr)))
		b.encode_s16(i * 4, v)
		b.encode_s16(i * 4 + 2, v)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.stereo = true
	w.mix_rate = sr
	w.data = b
	var ok := true
	var ref_hz := 0.0
	for s: float in [1.0, 0.7, 0.75, 1.25, 1.5, 1.9]:
		var o: AudioStreamWAV = w if s == 1.0 else load("res://scripts/etirer.gd").new().run([w], s)[0]
		var x := o.data
		var m := x.size() / 4
		var zc := 0
		var last := 0.0
		var lp := 0.0
		# 440 Hz mesuré entre deux percussions, là où il est seul
		var per := int(o.mix_rate * 0.5 / s)
		var cnt := 0
		for i in range(o.mix_rate * 2, m - o.mix_rate * 2):
			var q := fposmod(i, per) / per
			if q < 0.45 or q > 0.85:
				last = 0.0
				continue
			var v := float(x.decode_s16(i * 4))
			cnt += 1
			if last < 0.0 and v >= 0.0:
				zc += 1
			last = v if v != 0.0 else last
		var hz := float(zc) * o.mix_rate / cnt
		# attaque : premier dépassement franc après chaque percussion attendue
		var worst := 0.0
		var sum := 0.0
		var num := 0
		for k in range(3, int(20.0 / 0.5) - 5):
			var want := k * 0.5 / s
			var best := 0
			var at := 0
			for i in range(int((want - 0.04) * o.mix_rate), int((want + 0.04) * o.mix_rate)):
				var v := absi(x.decode_s16(i * 4))
				if v > best:
					best = v
					at = i
			var e: float = (float(at) / o.mix_rate - want) * 1000.0 - 2.6
			sum += e
			num += 1
			worst = maxf(worst, absf(e))
		if s == 1.0:
			ref_hz = hz     # la même mesure sur l'original sert de témoin
		var good: bool = absf(hz / ref_hz - 1.0) < 0.015 and absf(sum / num) < 5.0 and worst < 6.0
		ok = ok and good
		print("%s ×%.2f : hauteur %.1f Hz (original %.1f), attaques décalées de %.1f ms en moyenne, %.1f au pire, durée %.2f s (attendu %.2f)" % ["ok   " if good else "ECHEC", s, hz, ref_hz, sum / num, worst, o.get_length(), 20.0 / s])
	var r = load("res://scripts/etirer.gd").new()
	var t0 := Time.get_ticks_msec()
	var three: Array = r.run(main._streams(2), 1.5, main.note_times(2))
	print("Totalité, 3 pistes : %d ms, %d pistes de %.1f s" % [Time.get_ticks_msec() - t0, three.size(), three[0].get_length()])
	# vraie musique : les attaques de l'original et du son étiré doivent coïncider
	for s: float in [0.75, 1.5]:
		var e1 = load("res://scripts/etirer.gd").new()
		var st: Array = e1.run(main._streams(0), s, main.note_times(0))
		var e2 = load("res://scripts/etirer.gd").new()
		e2.sr = e1.sr
		var src: Array = e1._low
		var m2 := PackedFloat32Array()
		e2._src = [null]
		e2._low = [null]
		for x in st.size():
			e2._decode(st[x], 0)
			var l: PackedFloat32Array = e2._low[0]
			if x == 0:
				m2 = l
			else:
				for i in mini(m2.size(), l.size()):
					m2[i] += l[i]
		# mélange d'origine, puis comparaison des ondes autour de chaque note de la carte
		var e3 = load("res://scripts/etirer.gd").new()
		e3.sr = e1.sr
		var m1 := PackedFloat32Array()
		var org: Array = main._streams(0)
		for x in org.size():
			e3._src = [null]
			e3._low = [null]
			e3._decode(org[x], 0)
			var l: PackedFloat32Array = e3._low[0]
			if x == 0:
				m1 = l
			else:
				for i in mini(m1.size(), l.size()):
					m1[i] += l[i]
		var fs: float = e1.sr / 8.0
		var seen := {}
		var lags := []
		for nt in Game.songs[0].charts.difficile.lune:
			if seen.has(nt[0]) or nt[0] < 1.0:
				continue
			seen[nt[0]] = true
			var a := int((nt[0] - 0.004) * fs)
			var o := int((nt[0] / s - 0.004) * fs)
			var len := int(0.035 * fs)
			var best := -2.0
			var lag := 0
			for q in range(-int(0.03 * fs), int(0.03 * fs)):
				if o + q < 0 or o + q + len > m2.size() or a + len > m1.size():
					continue
				var c := 0.0
				var ea := 0.0001
				var eb := 0.0001
				for i in len:
					c += m1[a + i] * m2[o + q + i]
					ea += m1[a + i] * m1[a + i]
					eb += m2[o + q + i] * m2[o + q + i]
				c /= sqrt(ea * eb)
				if c > best:
					best = c
					lag = q
			lags.append(absf(lag / fs * 1000.0))
		lags.sort()
		var pct: float = lags.filter(func(v): return v < 6.0).size() * 100.0 / lags.size()
		ok = ok and pct > 90.0
		print("%s Heure dorée ×%.2f : %d notes, %.0f %% à moins de 6 ms, médiane %.1f ms, 95e centile %.1f ms" % ["ok   " if pct > 90.0 else "ECHEC", s, lags.size(), pct, lags[lags.size() / 2], lags[int(lags.size() * 0.95)]])
	print("SON ", "OK" if ok else "ECHEC")
	get_tree().quit()
