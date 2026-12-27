extends Node
## Import de musiques (carte automatique) et de cartes 4K : osu!mania, Quaver, StepMania/Etterna.
signal progress(text)
signal done(ids, report)
const DIR := "user://morceaux"
const AUDIO := ["mp3", "ogg", "wav", "flac"]
const FLAC := preload("res://scripts/flac.gd")
var bad_tempo := 0
const NIVEAU := preload("res://scripts/niveau.gd")
var mode := ""               # "auto" ou "vide" : une musique devient un niveau modifiable
var waiting: Array = []      # niveaux reçus plus récents que les nôtres, à confirmer
const ANALYSE := preload("res://scripts/analyse.gd")
var thread: Thread
var busy := false

func start(paths: PackedStringArray, as_level := "") -> void:
	if busy:
		return
	busy = true
	mode = as_level
	waiting = []
	thread = Thread.new()
	thread.start(_work.bind(paths))

func _exit_tree() -> void:
	if redo_an:
		redo_an.quit = true
	if redo:
		redo.wait_to_finish()
	if thread:
		thread.wait_to_finish()

# ------------------------------------------------ morceaux importés avant la version 2 : drops recalés
var redo: Thread
var redo_an
signal retimed(id)
## Un morceau à la fois, au menu, sans rien demander. Les notes ne changent pas.
func retime() -> void:
	if redo or busy:
		return
	for s in Game.songs:
		if s.kind in ["carte", "auto"] and int(s.get("decoupe", 1)) < ANALYSE.SECTIONS and s.get("beats", []).size() > 12:
			redo_an = ANALYSE.new()
			redo = Thread.new()
			redo.start(_retime.bind(s.id, s.audio, s.beats), Thread.PRIORITY_LOW)
			return

func _retime(id: String, audio: String, beats: Array) -> void:
	var st := Game.stream_of({"id": id, "audio": audio})
	var a := []
	if st:
		redo_an.run(st)
		if not redo_an.quit:
			a = redo_an.sections(beats)
	_retimed.call_deferred(id, a)

func _retimed(id: String, a: Array) -> void:
	redo.wait_to_finish()
	redo = null
	var stopped: bool = redo_an.quit
	redo_an = null
	var p := DIR.path_join(id).path_join("song.json")
	var d = NIVEAU.read(p)
	var i := Game.index_of(id)
	if stopped or not d is Dictionary or i < 0:
		return
	if not a.is_empty():
		d.sections = a
		Game.songs[i].sections = a
	d.decoupe = ANALYSE.SECTIONS
	Game.songs[i].decoupe = ANALYSE.SECTIONS
	NIVEAU.write(p, d)
	retimed.emit(id)

func _work(paths: PackedStringArray) -> void:
	var ids := []
	var rep := []
	for p in paths:
		_tell(Game.t("Lecture de ") + p.get_file())
		var r := import_path(p)
		ids.append_array(r.ids)
		rep.append_array(r.errors)
	_end.call_deferred(ids, rep)

func _end(ids: Array, rep: Array) -> void:
	thread.wait_to_finish()
	thread = null
	busy = false
	mode = ""
	Game.load_library()
	done.emit(ids, rep)

func _tell(s: String) -> void:
	(func(): progress.emit(s)).call_deferred()

## Renvoie {ids, errors}. Utilisable aussi sans fil d'exécution, pour les essais.
func import_path(p: String) -> Dictionary:
	var ids := []
	var errors := []
	var ext := p.get_extension().to_lower()
	var files := {}     # chemin relatif -> octets (ou chemin à lire)
	if DirAccess.dir_exists_absolute(p):
		_list(p, "", files, 0)
	elif ext in ["osz", "qp", "zip", "smzip"]:
		var z := ZIPReader.new()
		if z.open(p) != OK:
			return {"ids": [], "errors": [p.get_file() + Game.t(" : archive illisible")]}
		for f in z.get_files():
			if f.get_extension().to_lower() in ["osu", "qua", "sm", "ssc", "mp3", "ogg", "wav", "flac", "jpg", "jpeg", "png"]:
				files[f] = [z, f]     # lu seulement au moment voulu : les packs peuvent être énormes
	elif ext == "eclipse":
		return _receive(p)
	elif ext in AUDIO:
		return _auto(p.get_file().get_basename(), ext, FileAccess.get_file_as_bytes(p), p.get_file())
	elif ext in ["osu", "qua", "sm", "ssc"]:
		_list(p.get_base_dir(), "", files, 2)
	else:
		return {"ids": [], "errors": [p.get_file() + Game.t(" : format non pris en charge")]}
	var maps := []
	var other := 0
	bad_tempo = 0
	var has_ssc := {}
	for f in files:
		if f.get_extension().to_lower() == "ssc":
			has_ssc[f.get_base_dir()] = true
	for f in files:
		var e: String = f.get_extension().to_lower()
		if not e in ["osu", "qua", "sm", "ssc"] or (e == "sm" and has_ssc.has(f.get_base_dir())):
			continue
		var txt := _bytes(files[f]).get_string_from_utf8().replace("\r", "")
		var found: Array = {"osu": parse_osu, "qua": parse_qua, "sm": parse_sm, "ssc": parse_sm}[e].call(txt)
		if found.is_empty():
			other += 1
		for m in found:
			m.dir = f.get_base_dir()
			maps.append(m)
	if maps.is_empty() and other == 0:
		for f in files:
			if f.get_extension().to_lower() in AUDIO:
				var r := _auto(f.get_file().get_basename(), f.get_extension().to_lower(), _bytes(files[f]), f.get_file())
				ids.append_array(r.ids)
				errors.append_array(r.errors)
		return {"ids": ids, "errors": errors if not ids.is_empty() or not errors.is_empty() else [p.get_file() + Game.t(" : rien à importer")]}
	if maps.is_empty():
		return {"ids": [], "errors": [p.get_file() + (Game.t(" : tempo négatif, non pris en charge") if bad_tempo > 0 else Game.t(" : aucune difficulté 4 touches"))]}
	# une entrée par fichier audio, qui regroupe ses difficultés
	var groups := {}
	for m in maps:
		var k: String = (m.dir + "/" + m.audio).to_lower()
		if not groups.has(k):
			groups[k] = []
		groups[k].append(m)
	for k in groups:
		var g: Array = groups[k]
		var af := _find(files, g[0].dir, g[0].audio)
		if af == "":
			errors.append(g[0].title + Game.t(" : fichier audio introuvable"))
			continue
		_tell(Game.t("Mise en scène de ") + g[0].title)
		var bytes := _bytes(files[af])
		var kind: String = af.get_extension().to_lower()
		if FLAC.start_of(bytes) >= 0:
			bytes = FLAC.new().to_wav(bytes)
			kind = "wav"
		var stream := decode(kind, bytes)
		if stream == null:
			errors.append(g[0].title + Game.t(" : audio illisible"))
			continue
		g.sort_custom(func(a, b): return a.notes.size() < b.notes.size())
		var an = ANALYSE.new()
		an.run(stream)
		var beats: Array = g[0].beats.filter(func(b): return b < an.length) if g[0].has("beats") else beats_from(g[0].timing, an.length)
		var kiai := []
		for m in g:
			if kiai.is_empty():
				kiai = m.kiai
		var s := {"kind": "carte", "title": g[0].title, "artist": g[0].artist, "genre": g[0].artist, "mapper": g[0].creator, "bpm": main_bpm(g[0].timing, an.length),
			"beats": beats, "sections": an.sections(beats, kiai), "gates": [], "order": [], "charts": {}}
		for m in g:
			var nm: String = m.version
			while s.charts.has(nm):
				nm += "+"
			s.order.append(nm)
			s.charts[nm] = {"soleil": clean(m.notes), "lune": []}
		var pal := []
		var art := _find(files, g[0].dir, g[0].art) if g[0].art != "" else ""
		if art != "":
			pal = palette_from(_bytes(files[art]), art.get_extension().to_lower())
		ids.append(_store(s, an, kind, bytes, pal, g[0].preview))
	return {"ids": ids, "errors": errors}

func _auto(title: String, ext: String, bytes: PackedByteArray, src: String) -> Dictionary:
	if FLAC.start_of(bytes) >= 0:     # gardé en wav : le jeu ne sait pas lire le FLAC directement
		var fl := FLAC.new()
		bytes = fl.to_wav(bytes)
		ext = "wav"
		if fl.tags.get("TITLE", "") != "":
			title = ("%s - " % fl.tags.ARTIST if fl.tags.get("ARTIST", "") != "" else "") + fl.tags.TITLE
	var stream := decode(ext, bytes)
	if stream == null or stream.get_length() < 8.0:
		return {"ids": [], "errors": [src + (Game.t(" : audio illisible") if stream == null else Game.t(" : morceau trop court"))]}
	_tell(Game.t("Création de la carte de ") + title)
	var an = ANALYSE.new()
	an.run(stream)
	var s: Dictionary = an.auto_song(mode == "vide")
	if mode != "":
		return _level(s, an, title, ext, bytes, src)
	if s.charts.normal.soleil.size() < 12:
		return {"ids": [], "errors": [src + Game.t(" : pas assez de rythme détecté")]}
	s.kind = "auto"
	title = title.replace("_", " ").strip_edges()
	s.title = title
	s.artist = ""
	if title.contains(" - "):
		s.artist = title.get_slice(" - ", 0)
		s.title = title.substr(title.find(" - ") + 3)
	s.genre = s.artist if s.artist != "" else "Carte automatique"
	s.mapper = ""
	return {"ids": [_store(s, an, ext, bytes, [], -1.0)], "errors": []}

## Niveau modifiable à partir d'une musique : tempo et décor détectés, notes au choix.
func _level(s: Dictionary, an, title: String, ext: String, bytes: PackedByteArray, src: String) -> Dictionary:
	title = title.replace("_", " ").strip_edges()
	s.title = title
	if title.contains(" - "):
		s.artist = title.get_slice(" - ", 0)
		s.title = title.substr(title.find(" - ") + 3)
	s.timing = [[an.phase, 60.0 / an.bpm]]
	s.mapper = Game.opt.auteur
	if mode == "vide":
		s.order = ["normal"]
		s.charts = {"normal": {"soleil": [], "lune": []}}
		s.gates = []
	var h: float = (title.hash() % 1000) / 1000.0
	s.colors = [Color.from_hsv(h, 0.68, 1.0).to_html(false), Color.from_hsv(fposmod(h + 0.3, 1.0), 0.6, 0.95).to_html(false)]
	s.preview = an.length * 0.35
	var n = NIVEAU.made(NIVEAU.propre(s), an.length, "", ext)
	if not n.install(bytes):
		return {"ids": [], "errors": [src + Game.t(" : enregistrement impossible")]}
	an.keep(NIVEAU.path_of(n.id).path_join("analyse.bin"))
	return {"ids": [n.id], "errors": []}

## Niveau reçu d'un autre joueur. Une version plus récente d'un niveau déjà présent attend une confirmation.
func _receive(p: String) -> Dictionary:
	var r := NIVEAU.unpack(p)
	if r.is_empty():
		return {"ids": [], "errors": [p.get_file() + Game.t(" : niveau abîmé ou refusé")]}
	var n = r.niveau
	var here = NIVEAU.read(NIVEAU.path_of(n.id).path_join("song.json"))
	if here is Dictionary:
		if here.get("kind") != "perso" or int(here.get("rev", 0)) >= r.rev:
			return {"ids": [], "errors": [n.e.title + Game.t(" : tu as déjà cette version, ou une plus récente")]}
		waiting.append(r)
		return {"ids": [], "errors": []}
	if not n.install(r.bytes, r.rev):
		return {"ids": [], "errors": [p.get_file() + Game.t(" : enregistrement impossible")]}
	return {"ids": [n.id], "errors": []}

## Remplace par les versions reçues ; les nôtres restent dans le dossier « versions ».
func accept() -> Array:
	var ids := []
	for r in waiting:
		NIVEAU.keep_version(r.niveau.id)
		r.niveau.drop_draft()
		if r.niveau.install(r.bytes, r.rev):
			ids.append(r.niveau.id)
	waiting = []
	Game.load_library()
	return ids

func _store(s: Dictionary, an, ext: String, bytes: PackedByteArray, pal: Array, preview: float) -> String:
	# l'audio fait partie de l'identité : les versions accélérées d'un même titre coexistent
	var hc := HashingContext.new()
	hc.start(HashingContext.HASH_MD5)
	hc.update(bytes)
	var sum := hc.finish().hex_encode()
	var old := ("%s|%s|%s" % [s.title, s.artist, s.mapper]).md5_text().substr(0, 12)
	s.id = ("%s|%s|%s|%s" % [s.title, s.artist, s.mapper, sum]).md5_text().substr(0, 12)
	if FileAccess.file_exists(DIR.path_join(old).path_join("audio." + ext)) and FileAccess.get_md5(DIR.path_join(old).path_join("audio." + ext)) == sum:
		s.id = old     # déjà importé avant ce changement : on garde ses records
	s.decoupe = ANALYSE.SECTIONS
	s.added = int(Time.get_unix_time_from_system())
	s.audio = "audio." + ext
	var last := 0.0
	for k in s.charts:
		for side in s.charts[k]:
			for n in s.charts[k][side]:
				last = maxf(last, n[0] + n[2])
	s.duration = minf(an.length - 0.05, last + 2.5)
	if preview < 0.0 or preview > an.length - 5.0:
		preview = an.length * 0.35
		for q in s.sections:
			if q.intensity >= 1.0:
				preview = q.t
				break
	s.preview = preview
	if pal.is_empty():
		var h: float = (s.title.hash() % 1000) / 1000.0
		pal = [Color.from_hsv(h, 0.68, 1.0).to_html(false), Color.from_hsv(fposmod(h + 0.3, 1.0), 0.6, 0.95).to_html(false)]
	s.colors = pal
	var d := DIR.path_join(s.id)
	DirAccess.make_dir_recursive_absolute(d)
	Game._stats(s)
	var f := FileAccess.open(d.path_join(s.audio), FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()
	f = FileAccess.open(d.path_join("notes.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(s.charts))
	f.close()
	s.erase("charts")
	f = FileAccess.open(d.path_join("song.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(s))
	f.close()
	return s.id

func _list(root: String, rel: String, out: Dictionary, depth: int) -> void:
	if depth > 3:
		return
	var d := DirAccess.open(root.path_join(rel))
	if d == null:
		return
	for f in d.get_files():
		if f.get_extension().to_lower() in ["osu", "qua", "sm", "ssc", "mp3", "ogg", "wav", "flac", "jpg", "jpeg", "png"]:
			out[rel.path_join(f)] = root.path_join(rel).path_join(f)
	if depth < 2:
		for s in d.get_directories():
			_list(root, rel.path_join(s), out, depth + 1)

func _bytes(v) -> PackedByteArray:
	if v is Array:
		return v[0].read_file(v[1])
	return v if v is PackedByteArray else FileAccess.get_file_as_bytes(v)

func _find(files: Dictionary, dir: String, name: String) -> String:
	var want := dir.path_join(name.replace("\\", "/")).simplify_path().to_lower()
	for f in files:
		if f.simplify_path().to_lower() == want:
			return f
	return ""

## Le contenu prime sur l'extension : beaucoup de fichiers sont mal nommés.
static func decode(ext: String, b: PackedByteArray) -> AudioStream:
	if b.size() < 100:
		return null
	var head := b.slice(0, 4).get_string_from_ascii()
	if head == "OggS":
		return AudioStreamOggVorbis.load_from_buffer(b)
	if head == "RIFF":
		return AudioStreamWAV.load_from_buffer(b)
	if ext == "mp3" or head.begins_with("ID3") or b[0] == 0xFF:
		var s := AudioStreamMP3.load_from_buffer(b)
		return s if s and s.get_length() > 0.0 else null
	return null

# ------------------------------------------------------------ outils communs
func beats_from(timing: Array, length: float) -> Array:
	var out := []
	for i in timing.size():
		var t: float = timing[i][0]
		var spb: float = timing[i][1]
		var end: float = timing[i + 1][0] if i + 1 < timing.size() else length
		if i == 0:
			t -= floorf(t / (spb * 4.0)) * spb * 4.0
		while t < end - 0.02 and out.size() < 20000:
			if t >= 0.0:
				out.append(snappedf(t, 0.0001))
			t += spb
	return out

func main_bpm(timing: Array, length: float) -> float:
	var w := {}
	for i in timing.size():
		var end: float = timing[i + 1][0] if i + 1 < timing.size() else length
		var b := snappedf(60.0 / timing[i][1], 0.01)
		w[b] = w.get(b, 0.0) + end - timing[i][0]
	var best := 120.0
	var m := -INF
	for b in w:
		if w[b] > m:
			m = w[b]
			best = b
	return best

func clean(notes: Array) -> Array:
	notes.sort_custom(func(a, b): return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	var out := []
	var end := [-1.0, -1.0, -1.0, -1.0]
	for n in notes:
		if n[0] > end[n[1]] + 0.004:
			var d: float = n[2] if n[2] >= 0.06 else 0.0
			out.append([snappedf(n[0], 0.0001), n[1], snappedf(d, 0.0001)])
			end[n[1]] = n[0] + d
	return out

func palette_from(b: PackedByteArray, ext: String) -> Array:
	var im := Image.new()
	var err := im.load_png_from_buffer(b) if b.size() > 4 and b[0] == 0x89 else im.load_jpg_from_buffer(b)
	if err != OK or im.is_empty():
		return []
	im.convert(Image.FORMAT_RGB8)
	im.resize(40, 24, Image.INTERPOLATE_BILINEAR)
	var bins := []
	bins.resize(18)
	bins.fill(0.0)
	for y in 24:
		for x in 40:
			var c := im.get_pixel(x, y)
			bins[int(c.h * 17.99)] += c.s * c.v
	var a := bins.find(bins.max())
	if bins[a] < 8.0:
		return []
	var bb := -1
	for i in 18:
		var d := mini(posmod(i - a, 18), posmod(a - i, 18))
		if d >= 4 and (bb < 0 or bins[i] > bins[bb]):
			bb = i
	if bins[bb] < bins[a] * 0.08:
		bb = (a + 8) % 18
	return [Color.from_hsv((a + 0.5) / 18.0, 0.68, 1.0).to_html(false), Color.from_hsv((bb + 0.5) / 18.0, 0.6, 0.95).to_html(false)]

# ------------------------------------------------------------ osu!mania
func parse_osu(txt: String) -> Array:
	var kv := {}
	var sec := ""
	var timing := []
	var greens := []
	var notes := []
	var art := ""
	var keys := 0
	for raw in txt.split("\n"):
		var l := raw.strip_edges()
		if l == "" or l.begins_with("//"):
			continue
		if l.begins_with("["):
			sec = l
			if sec == "[HitObjects]":
				keys = int(float(kv.get("CircleSize", "0")))
				if int(kv.get("Mode", "0")) != 3 or keys != 4:
					return []
			continue
		match sec:
			"[General]", "[Metadata]", "[Difficulty]":
				var i := l.find(":")
				if i > 0:
					kv[l.substr(0, i).strip_edges()] = l.substr(i + 1).strip_edges()
			"[Events]":
				var p := l.split(",")
				if p.size() >= 3 and p[0] == "0" and art == "":
					art = p[2].trim_prefix("\"").trim_suffix("\"")
			"[TimingPoints]":
				var p := l.split(",")
				if p.size() >= 2:
					var red := p.size() < 7 or p[6].strip_edges() == "1"
					if red and float(p[1]) > 0.0:
						timing.append([float(p[0]) / 1000.0, float(p[1]) / 1000.0])
					greens.append([float(p[0]) / 1000.0, p.size() >= 8 and (int(p[7]) & 1) == 1])
			"[HitObjects]":
				var p := l.split(",")
				if p.size() >= 5:
					var t := float(p[2]) / 1000.0
					var du := 0.0
					if int(p[3]) & 128 and p.size() >= 6:
						du = float(p[5].get_slice(":", 0)) / 1000.0 - t
					notes.append([t, clampi(int(float(p[0]) * 4.0 / 512.0), 0, 3), maxf(du, 0.0)])
	if notes.is_empty() or timing.is_empty():
		return []
	timing.sort_custom(func(a, b): return a[0] < b[0])
	var kiai := []
	var on := -1.0
	for g in greens:
		if g[1] and on < 0.0:
			on = g[0]
		elif not g[1] and on >= 0.0:
			kiai.append([on, g[0]])
			on = -1.0
	if on >= 0.0:
		kiai.append([on, 99999.0])
	var tu: String = kv.get("TitleUnicode", "")
	var au: String = kv.get("ArtistUnicode", "")
	return [{"title": tu if tu != "" else kv.get("Title", Game.t("Sans titre")), "artist": au if au != "" else kv.get("Artist", ""), "creator": kv.get("Creator", ""), "version": kv.get("Version", "4K"),
		"audio": kv.get("AudioFilename", ""), "art": art, "preview": float(kv.get("PreviewTime", "-1")) / 1000.0, "timing": timing, "kiai": kiai, "notes": notes}]

# ------------------------------------------------------------ Quaver
func parse_qua(txt: String) -> Array:
	var kv := {}
	var sec := ""
	var items := {"TimingPoints": [], "HitObjects": []}
	for raw in txt.split("\n"):
		if raw.strip_edges() == "":
			continue
		if not raw.begins_with(" ") and not raw.begins_with("-"):
			var i := raw.find(":")
			if i > 0:
				sec = raw.substr(0, i)
				kv[sec] = raw.substr(i + 1).strip_edges().trim_prefix("'").trim_suffix("'").trim_prefix("\"").trim_suffix("\"")
			continue
		if not items.has(sec):
			continue
		var l := raw
		if raw.begins_with("- "):
			items[sec].append({"_": 0})
			l = "  " + raw.substr(2)
		# ignore les sous-listes (sons de touches)
		if l.begins_with("   ") or l.begins_with("  -") or items[sec].is_empty():
			continue
		var i := l.find(":")
		if i > 0:
			items[sec][-1][l.substr(0, i).strip_edges()] = l.substr(i + 1).strip_edges()
	if kv.get("Mode", "Keys4") != "Keys4" or items.HitObjects.is_empty():
		return []
	var timing := []
	for p in items.TimingPoints:
		if float(p.get("Bpm", "0")) > 0.0:
			timing.append([float(p.get("StartTime", "0")) / 1000.0, 60.0 / float(p.Bpm)])
	if timing.is_empty():
		return []
	var notes := []
	for h in items.HitObjects:
		var t := float(h.get("StartTime", "0")) / 1000.0
		var e := float(h.get("EndTime", "0")) / 1000.0
		notes.append([t, clampi(int(h.get("Lane", "1")) - 1, 0, 3), maxf(0.0, e - t) if e > 0.0 else 0.0])
	return [{"title": kv.get("Title", Game.t("Sans titre")), "artist": kv.get("Artist", ""), "creator": kv.get("Creator", ""), "version": kv.get("DifficultyName", "4K"), "audio": kv.get("AudioFile", ""),
		"art": kv.get("BackgroundFile", ""), "preview": float(kv.get("SongPreviewTime", "-1")) / 1000.0, "timing": timing, "kiai": [], "notes": notes}]

# ------------------------------------------------------------ StepMania / Etterna
func _pairs(s: String) -> Array:
	var o := []
	for p in s.split(","):
		if p.contains("="):
			o.append([float(p.get_slice("=", 0)), float(p.get_slice("=", 1))])
	return o

func parse_sm(txt: String) -> Array:
	var re := RegEx.create_from_string("//[^\\n]*")
	txt = re.sub(txt, "", true)
	var head := {}
	var charts := []
	var cur = null
	var i := 0
	while true:
		i = txt.find("#", i)
		if i < 0:
			break
		var c := txt.find(":", i)
		var e := txt.find(";", i)
		if c < 0:
			break
		if e < 0:
			e = txt.length()
		var k := txt.substr(i + 1, c - i - 1).strip_edges().to_upper()
		var v := txt.substr(c + 1, e - c - 1).strip_edges()
		i = e + 1
		if k == "NOTEDATA":
			cur = {}
			charts.append(cur)
		elif k == "NOTES" and cur == null:
			var f := v.split(":")
			if f.size() >= 6:
				charts.append({"STEPSTYPE": f[0].strip_edges(), "CREDIT": f[1].strip_edges(), "DIFFICULTY": f[2].strip_edges(), "METER": f[3].strip_edges(), "NOTES": f[5]})
		elif cur != null:
			cur[k] = v
		else:
			head[k] = v
	var out := []
	for ch in charts:
		if ch.get("STEPSTYPE", "") != "dance-single" or ch.get("NOTES", "") == "":
			continue
		var bpms := _pairs(ch.get("BPMS", head.get("BPMS", "")))
		var stops := _pairs(ch.get("STOPS", head.get("STOPS", "")))
		var delays := _pairs(ch.get("DELAYS", head.get("DELAYS", "")))
		var warps := _pairs(ch.get("WARPS", head.get("WARPS", "")))
		if bpms.is_empty():
			continue
		if bpms.any(func(b): return b[1] <= 0.0) or stops.any(func(b): return b[1] < 0.0):
			bad_tempo += 1
			continue
		bpms.sort_custom(func(a, b): return a[0] < b[0])
		# ligne de temps : chaque évènement donne un repère [temps musical, secondes, durée d'un temps]
		var marks := {}
		for b in bpms:
			marks[b[0]] = true
		for w in warps:
			marks[w[0]] = true
			marks[w[0] + w[1]] = true
		for q in stops + delays:
			marks[q[0]] = true
		var ms := marks.keys()
		ms.sort()
		var in_warp := func(beat: float) -> bool:
			for w in warps:
				if beat >= w[0] - 0.0001 and beat < w[0] + w[1] - 0.0001:
					return true
			return false
		var spb_at := func(beat: float) -> float:
			var r: float = 60.0 / bpms[0][1]
			for b in bpms:
				if b[0] <= beat + 0.0001:
					r = 60.0 / b[1]
			return r
		var sum_at := func(list: Array, beat: float) -> float:
			var r := 0.0
			for q in list:
				if absf(q[0] - beat) < 0.0001:
					r += q[1]
			return r
		var trace := []     # [temps musical, secondes à la note, secondes après l'arrêt, durée d'un temps (0 dans un saut)]
		var clock: float = -float(ch.get("OFFSET", head.get("OFFSET", "0"))) + ms[0] * spb_at.call(ms[0])
		for j in ms.size():
			if j > 0:
				clock = trace[-1][2] + (ms[j] - ms[j - 1]) * trace[-1][3]
			var hit: float = clock + sum_at.call(delays, ms[j])
			trace.append([ms[j], hit, hit + sum_at.call(stops, ms[j]), 0.0 if in_warp.call(ms[j]) else spb_at.call(ms[j])])
		var at := func(beat: float) -> float:
			var lo := 0
			var hi := trace.size() - 1
			while lo < hi:
				var m := (lo + hi + 1) / 2
				if trace[m][0] <= beat + 0.0001:
					lo = m
				else:
					hi = m - 1
			var q: Array = trace[lo]
			return q[1] if absf(beat - q[0]) < 0.0001 else q[2] + (beat - q[0]) * (q[3] if beat > q[0] else spb_at.call(beat))
		var notes := []
		var open := {}
		var measures: PackedStringArray = ch.NOTES.split(",")
		for m in measures.size():
			var rows := []
			for r in measures[m].split("\n"):
				if r.strip_edges().length() >= 4:
					rows.append(r.strip_edges())
			for r in rows.size():
				var line: String = rows[r]
				if line == "0000":
					continue
				var beat := m * 4.0 + 4.0 * r / rows.size()
				if in_warp.call(beat):
					continue     # injouable : la musique saute ce passage
				var t: float = at.call(beat)
				for l in 4:
					match line[l]:
						"1": notes.append([t, l, 0.0])
						"2", "4":
							notes.append([t, l, 0.0])
							open[l] = notes[-1]
						"3":
							if open.has(l):
								open[l][2] = t - open[l][0]
								open.erase(l)
		if notes.is_empty():
			continue
		var tl := []
		for x in trace:
			if x[3] > 0.0:
				tl.append([x[2], x[3]])
		var last_t: float = notes[-1][0] + notes[-1][2] + 30.0
		var bl := []
		var k := -8
		while k < 20000:
			var bt: float = at.call(float(k))
			if bt > last_t:
				break
			if bt >= 0.0 and not in_warp.call(float(k)) and (bl.is_empty() or bt > bl[-1] + 0.02):
				bl.append(snappedf(bt, 0.0001))
			k += 1
		var tt: String = head.get("TITLETRANSLIT", "") if head.get("TITLE", "") == "" else head.TITLE
		var nm: String = ch.get("DIFFICULTY", "4K")
		if ch.get("METER", "") != "":
			nm += " " + ch.METER
		out.append({"title": tt if tt != "" else Game.t("Sans titre"), "artist": head.get("ARTIST", ""), "creator": head.get("CREDIT", "") if head.get("CREDIT", "") != "" else ch.get("CREDIT", ""), "version": nm,
			"audio": ch.get("MUSIC", head.get("MUSIC", "")), "art": head.get("BACKGROUND", ""), "preview": float(head.get("SAMPLESTART", "-1")), "timing": tl, "beats": bl, "kiai": [], "notes": notes})
	return out
