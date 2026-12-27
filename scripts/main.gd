extends Node2D
## Racine : décor, musique, effets sonores et passage d'un écran à l'autre.
var bg: ShaderMaterial
var music: AudioStreamPlayer
var stems: AudioStreamSynchronized
var sfx := {}
var screen: Node2D
var veil: ColorRect
var stretch := 1.0            # étirement déjà contenu dans le son chargé
var pitch := 1.0              # vitesse de lecture ajoutée par-dessus
var cache := {}               # sons étirés, prêts à jouer
var job: Thread
var job_key := ""
var job_run: RefCounted
var plan_seen: Array = [1.0, 1.0]
var plan_age := 0.0
const EXTRAIT := 14.0         # secondes préparées d'abord pour l'écoute au menu
var job_from := 0.0
var part := {}                # dernier extrait étiré
var sizes := {}
var base := 0.0               # début, dans le morceau, du son chargé
var loaded: Array = [1.0, 1.0]
var pending := false          # une écoute attend son extrait
var pend_age := 0.0
var loading := false          # une partie attend son morceau
var cancel := false
var sky: ColorRect
var spectrum: AudioEffectSpectrumAnalyzerInstance
var spec := PackedFloat32Array()
var phase := 0.0
var phase_to := 0.0
var beat := 0.0
var intensity := 0.3
var intensity_to := 0.3
var crown := 0.0
var crown_to := 0.0
var cx := 0.69
var cx_to := 0.69
var rayon := 1.0
var rayon_to := 1.0
var clock := 0.0
var preview_id := -1
var busy := false
var testing := false
var post: ColorRect
var pm: ShaderMaterial
var ca := Color("ff7a3d")
var cb := Color("5fe6d2")
var ca_to := ca
var cb_to := cb
var scene_a := 0
var scene_b := 0
var scene_mix := 1.0
var drop := 0.0
var montee := 0.0            # 0 à 1 avant un drop
var montee_to := 0.0
var heat := 0.0
var heat_to := 0.0
var travel := 0.0
var zoom := 0.0
var aberr := 0.0
var glitch := 0.0
var flash := 0.0
var gris := 0.0
var waves := [Vector4(), Vector4(), Vector4(), Vector4()]
var wave_i := 0
var muffle := 0.0
var muffle_to := 0.0
var lowpass := AudioEffectLowPassFilter.new()
var kick := 0.0
var bass_slow := 0.0
var env: Environment
var online := {}              # où l'on était dans l'espace en ligne
var board := {}              # derniers scores en ligne demandés par une partie
var menu_at := 8              # écran du menu où revenir : 8 accueil, 0 morceaux
var discord: Node
var panel_next := -1          # panneau du menu à rouvrir une seule fois
var hush := -1.0              # 1 quand la musique du menu est coupée
var last_menu := -1           # morceau à montrer en revenant au menu

func _ready() -> void:
	Input.use_accumulated_input = false
	get_window().title = "Éclipse"
	spec.resize(32)
	for b in ["Music", "Sfx"]:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
	AudioServer.add_bus_effect(1, AudioEffectSpectrumAnalyzer.new())
	AudioServer.add_bus_effect(1, lowpass)
	AudioServer.set_bus_effect_enabled(1, 1, false)
	AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())
	spectrum = AudioServer.get_bus_effect_instance(1, 0)
	apply_volumes()
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CANVAS
	e.glow_enabled = true
	e.glow_intensity = 0.55
	e.glow_strength = 1.05
	e.glow_bloom = 0.0
	e.glow_hdr_threshold = 1.0
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	we.environment = e
	env = e
	add_child(we)
	var r := ColorRect.new()
	r.size = Vector2(1920, 1080)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg = ShaderMaterial.new()
	bg.shader = load("res://shaders/ciel.gdshader")
	r.material = bg
	add_child(r)
	sky = r
	post = ColorRect.new()
	post.size = Vector2(1920, 1080)
	post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post.z_index = 100
	pm = ShaderMaterial.new()
	pm.shader = load("res://shaders/ecran.gdshader")
	post.material = pm
	add_child(post)
	apply_fx()
	get_window().files_dropped.connect(_dropped)
	music = AudioStreamPlayer.new()
	music.bus = "Music"
	add_child(music)
	for n in ["hit_0", "miss", "move", "tick", "select", "lune", "soleil", "couronne", "pret", "echec", "fin"]:
		var p := AudioStreamPlayer.new()
		p.stream = load("res://audio/sfx_%s.wav" % n)
		p.bus = "Sfx"
		p.max_polyphony = 8
		p.volume_db = {"hit_0": -9.0, "move": -10.0, "tick": -8.0, "pret": -8.0, "miss": -9.0}.get(n, -6.0)
		add_child(p)
		sfx[n] = p
	var cl := CanvasLayer.new()
	cl.layer = 20
	add_child(cl)
	veil = ColorRect.new()
	veil.size = Vector2(1920, 1080)
	veil.color = Color(0.05, 0.02, 0.06, 1)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_child(veil)
	discord = load("res://scripts/discord.gd").new()
	discord.main = self
	add_child(discord)
	var args := OS.get_cmdline_user_args()
	for q in ["originaux", "drops", "mondes", "verif", "reseau_essai", "recaler", "anglais_vues", "parties"]:     # outils du projet, absents du jeu distribué
		if args.has("--" + q):
			testing = true
			menu_at = 0
			var o: Node = load("res://outils/%s.gd" % q).new()
			o.main = self
			add_child(o)
			return
	if args.has("--sim") or args.has("--ui") or args.has("--shots") or args.has("--perf") or args.has("--import") or args.has("--son") or args.has("--editeur"):
		testing = true
		menu_at = 0
		var t: Node = load("res://scripts/essais_editeur.gd" if args.has("--editeur") else "res://scripts/essais_son.gd" if args.has("--son") else "res://scripts/mesure.gd" if args.has("--perf") else ("res://scripts/essais_import.gd" if args.has("--import") else "res://scripts/essais.gd")).new()
		t.main = self
		add_child(t)
		return
	if Game.opt.full == 1:
		get_window().mode = Window.MODE_FULLSCREEN
	show_menu()

func play_sfx(n: String) -> void:
	sfx[n].play()

func apply_volumes() -> void:
	AudioServer.set_bus_volume_db(1, linear_to_db(maxf(0.0001, pow(Game.opt.music / 10.0, 1.6) * (1.0 - maxf(hush, 0.0)))))
	AudioServer.set_bus_volume_db(2, linear_to_db(maxf(0.0001, pow(Game.opt.hits / 6.0, 1.6))))

## Musique du menu coupée : le volume tombe après l'analyse du son, l'astre continue donc de battre.
func _hush(dt: float) -> void:
	var want := 1.0 if Game.opt.menu_music == 0 and (screen == null or (screen.has_method("quiet") and screen.quiet())) else 0.0
	if hush != want:
		hush = want if hush < 0.0 else move_toward(hush, want, dt * 5.0)
		apply_volumes()

func apply_fx() -> void:
	env.glow_enabled = Game.opt.fx == 1
	post.visible = Game.opt.fx == 1
	bg.set_shader_parameter("rich", Game.opt.fx)
	bg.set_shader_parameter("calme", 1.0 - Game.opt.fx)
	pm.set_shader_parameter("droite", float(Game.opt.track))
	# la piste de lecture lisse déjà ses bords elle-même
	get_viewport().msaa_2d = Viewport.MSAA_4X if Game.opt.fx == 1 else (Viewport.MSAA_DISABLED if Game.opt.track == 1 else Viewport.MSAA_2X)

## Effets légers : plus rien ne bouge vite ni ne clignote derrière les notes.
func light() -> bool:
	return Game.opt.fx == 0

## Place de l'astre à l'écran.
func star() -> Vector2:
	return Vector2(cx * 1920.0, 380.0)

func _dropped(files: PackedStringArray) -> void:
	if screen and screen.has_method("import_files") and not busy:
		screen.import_files(files)

## Force des mouvements et des éclairs, selon le réglage.
func force() -> float:
	return 1.0 if Game.opt.motion == 1 else 0.3

func look(i: int) -> void:
	ca_to = Color(Game.songs[i].colors[0])
	cb_to = Color(Game.songs[i].colors[1])

func set_scene(k: int) -> void:
	if k != scene_b:
		scene_a = scene_b
		scene_b = k
		scene_mix = 0.0

## Onde de choc à une position de l'écran (0 à 1).
func wave(at: Vector2, power: float) -> void:
	waves[wave_i] = Vector4(at.x, at.y, 0.0, power * (0.4 + 0.6 * force()))
	wave_i = (wave_i + 1) % 4

func big_drop() -> void:
	drop = 1.0
	zoom = 1.0 * force()
	aberr = 1.3 * force()
	flash = 0.09 if Game.opt.motion == 1 else 0.015
	wave(Vector2(cx, 0.352), 1.5)

func _key(i: int, s: float) -> String:
	return "%s|%.4f" % [Game.songs[i].id, s]

func _streams(i: int) -> Array:
	return _fetch(_info(i))[0]

## Instants de toutes les notes, triés.
func note_times(i: int) -> Array:
	return _fetch(_info(i))[1]

func _info(i: int) -> Dictionary:
	var s: Dictionary = Game.songs[i]
	return {"id": s.id, "kind": s.kind, "base": s.get("base", ""), "audio": s.get("audio", ""), "charts": s.get("charts")}

## Lit les pistes et les notes d'un morceau ; appelé hors du fil principal.
static func _fetch(s: Dictionary) -> Array:
	var st := []
	var src := Game.stems_of(s)
	if src != "":
		for n in ["base", "soleil", "lune"]:
			st.append(load("res://audio/%s_%s.wav" % [src, n]))
	else:
		st.append(Game.stream_of(s))
	if st.has(null):
		return [[], []]
	var ch = s.charts
	if ch == null:
		ch = JSON.parse_string(FileAccess.get_file_as_string("user://morceaux/%s/notes.json" % s.id))
	var seen := {}
	for d in ch.values() if ch is Dictionary else []:
		for k in ["soleil", "lune"]:
			for n in d[k]:
				seen[float(n[0])] = true
	var a := seen.keys()
	a.sort()
	return [st, a]

## Lance un étirement ; un autre en cours est d'abord arrêté.
func _begin(k: String, i: int, s: float, from := 0.0, length := 0.0) -> void:
	if job == null:
		job_key = k
		job_from = from
		job_run = load("res://scripts/etirer.gd").new()
		job = Thread.new()
		job.start(job_run.work.bind(_fetch.bind(_info(i)), s, from, length))
	elif job_key != k:
		job_run.stop = true

## Vrai si le son à la vitesse choisie est prêt ; sinon le prépare en arrière-plan.
func prepare(i: int) -> bool:
	var s: float = Game.speed_plan()[0]
	var k := _key(i, s)
	if s == 1.0:
		return true
	if cache.has(k):
		var v = cache[k]     # remis en fin de liste : le moins récent part en premier
		cache.erase(k)
		cache[k] = v
		return true
	_begin(k, i, s)
	return false

func _weight(res: Array) -> int:
	var n := 0
	for w in res:
		n += w.data.size()
	return n

func _poll_job() -> void:
	if job and not job.is_alive():
		var res: Array = job.wait_to_finish()
		if not job_run.stop:
			# vide si l'étirement a échoué : on retombe sur la lecture accélérée
			if job_key.ends_with("|extrait"):
				part = {"key": job_key, "from": job_from, "res": res}
			else:
				cache[job_key] = res
				sizes[job_key] = _weight(res)
				var sum := 0
				for k in cache:
					sum += sizes[k]
				while cache.size() > 1 and sum > 320000000:
					sum -= sizes[cache.keys()[0]]
					cache.erase(cache.keys()[0])
		job = null
		job_run = null

func _exit_tree() -> void:
	if job:
		job_run.stop = true
		job.wait_to_finish()

func seek(t: float) -> void:
	music.play(maxf(0.0, t - base) / stretch)

## Position dans le morceau, en secondes de la musique d'origine.
func song_pos() -> float:
	return base + music.get_playback_position() * stretch

## Écoute au menu : d'abord un court extrait à la bonne vitesse, puis le morceau entier en arrière-plan.
func _follow_speed(dt: float) -> void:
	var p := Game.speed_plan()
	plan_age = plan_age + dt if p == plan_seen else 0.0
	plan_seen = p
	if preview_id < 0 or preview_id >= Game.songs.size() or busy:
		return
	pend_age += dt
	if not pending:
		if not music.playing:
			return
		if loaded == p:
			if p[0] != 1.0 and pend_age > 1.2:
				prepare(preview_id)     # la partie se lancera sans attente
			return
		if plan_age < 0.3:
			return
	elif pend_age < 0.12:
		return     # défilement rapide : attendre que le choix se pose
	var at: float = Game.songs[preview_id].preview if pending else song_pos()
	var full := _key(preview_id, p[0])
	if p[0] == 1.0 or cache.has(full):
		load_song(preview_id, true)
	else:
		var k := full + "|extrait"
		var fits: bool = part.get("key", "") == k and at >= part.from - 0.01 and at < part.from + EXTRAIT - 4.0
		if not fits:
			_begin(k, preview_id, p[0], at, EXTRAIT)
			return
		_use(preview_id, part.res, p, part.from)
	loaded = p
	_listen(at)

func _listen(at: float) -> void:
	if pending:
		music.volume_db = -40.0
		create_tween().tween_property(music, "volume_db", -4.0, 0.7)
	else:
		music.volume_db = -4.0
	pending = false
	pend_age = 0.0
	seek(at)

func load_song(i: int, fast := false) -> void:
	var p := Game.speed_plan() if fast else [1.0, 1.0]
	_use(i, cache.get(_key(i, p[0]), []) if p[0] != 1.0 else [], p, 0.0)

## Charge les pistes : `made` si le son étiré existe, sinon l'original, lu plus vite au besoin.
func _use(i: int, made: Array, p: Array, from: float) -> void:
	base = from if not made.is_empty() else 0.0
	stretch = p[0] if not made.is_empty() else 1.0
	pitch = p[1] if p[0] == 1.0 or not made.is_empty() else p[0] * p[1]
	muffle_to = 0.0
	look(i)
	music.stop()
	music.pitch_scale = pitch
	music.stream_paused = false
	music.volume_db = 0.0
	var src := Game.stems_of(Game.songs[i])
	if src == "":
		stems = null
		music.stream = Game.stream_of(Game.songs[i]) if made.is_empty() else made[0]
		return
	stems = AudioStreamSynchronized.new()
	stems.stream_count = 3
	var k := 0
	for n in ["base", "soleil", "lune"]:
		stems.set_sync_stream(k, load("res://audio/%s_%s.wav" % [src, n]) if made.is_empty() else made[k])
		k += 1
	set_stem(1, 1.0)
	set_stem(2, 0.0)
	music.stream = stems

func set_stem(k: int, v: float) -> void:
	if stems == null:
		return
	stems.set_sync_stream_volume(k, linear_to_db(maxf(v, 0.0001)))

func preview(i: int) -> void:
	if preview_id == i and (music.playing or pending):
		return
	preview_id = i
	pending = true
	pend_age = 0.0
	var p := Game.speed_plan()
	if p[0] == 1.0 or cache.has(_key(i, p[0])):
		load_song(i, true)
		loaded = p
		_listen(Game.songs[i].preview)
	else:
		music.stop()
		look(i)

func swap(make: Callable) -> void:
	if busy:
		return
	busy = true
	var t := create_tween()
	t.tween_property(veil, "color:a", 1.0 if screen == null else 0.85, 0.22)
	t.tween_callback(func():
		if screen:
			screen.queue_free()
		screen = make.call()
		add_child(screen)
		sky.visible = not screen.has_method("both")     # le menu a son propre ciel
		busy = false)
	t.tween_property(veil, "color:a", 0.0, 0.45)

func _new(path: String) -> Node2D:
	var s: Node2D = load(path).new()
	s.main = self
	return s

func show_menu() -> void:
	if not busy:
		release_held()
	swap(func():
		cx_to = 0.69
		_calm()
		phase_to = 0.0
		crown_to = 0.0
		intensity_to = 0.45
		return _new("res://scripts/menu.gd"))

func start_song(i: int, d: int, r := {}) -> void:
	if busy:
		return
	if r.is_empty():
		release_held()
	menu_at = 0
	Game.last_song = i
	Game.last_diff = d
	Game.save()
	if not prepare(i):
		busy = true
		loading = true
		cancel = false
		while not prepare(i):
			await get_tree().process_frame
			if cancel:
				break
		busy = false
		loading = false
		if cancel:
			cancel = false
			if job:
				job_run.stop = true
			release_held()
			return
	swap(func():
		preview_id = -1
		pending = false
		cx_to = 0.5
		_calm()
		phase_to = 0.0
		crown_to = 0.0
		load_song(i, true)
		var p := _new("res://scripts/play.gd")
		p.rejeu = r
		p.setup(i, d)
		return p)

## Revoit une partie : ses modificateurs et sa vitesse remplacent les réglages le temps de la regarder.
func start_replay(i: int, d: int, r: Dictionary) -> void:
	if busy:
		return
	if Game.held.is_empty():
		Game.held = {"rate": Game.opt.rate, "mods": Game.opt.mods, "auto": Game.opt.auto}
	Game.opt.rate = r.vitesse
	Game.opt.mods = r.mods.duplicate()
	Game.opt.auto = false
	Game.practice = 0
	start_song(i, d, r)

func release_held() -> void:
	if not Game.held.is_empty():
		Game.opt.merge(Game.held, true)
		Game.held = {}

func show_online(st: Dictionary) -> void:
	if busy:
		return
	release_held()
	swap(func():
		_calm()
		phase_to = 0.0
		crown_to = 0.0
		var s := _new("res://scripts/enligne.gd")
		s.st = st
		return s)

## Les trois pistes d'un morceau d'origine, ensemble.
func mixed(id: String) -> AudioStream:
	var s := AudioStreamSynchronized.new()
	s.stream_count = 3
	for k in 3:
		s.set_sync_stream(k, load("res://audio/%s_%s.wav" % [id, ["base", "soleil", "lune"][k]]))
	return s

## Ouvre l'éditeur sur un niveau modifiable.
func edit_level(id: String, more := {}) -> bool:
	var n = load("res://scripts/niveau.gd").new()
	if busy or Game.index_of(id) < 0 or not n.open(id):
		return false
	show_editor({"n": n}.merged(more))
	return true

func show_editor(st: Dictionary) -> void:
	swap(func():
		preview_id = -1
		pending = false
		music.stop()
		_calm()
		phase_to = 0.0
		crown_to = 0.0
		var s := _new("res://scripts/editeur.gd")
		s.st = st
		return s)

## Vraie partie à partir de la position de l'éditeur, sans modificateur ni score enregistré.
func test_level(st: Dictionary) -> void:
	if busy:
		return
	var i := Game.index_of(st.n.id)
	Game.songs[i] = st.n.song()
	if Game.held.is_empty():
		Game.held = {"rate": Game.opt.rate, "mods": Game.opt.mods, "auto": Game.opt.auto}
	Game.opt.rate = 100
	Game.opt.mods = []
	Game.opt.auto = false
	Game.practice = 0
	swap(func():
		_calm()
		cx_to = 0.5
		crown_to = 0.0
		_use(i, [st.stream] if st.has("stream") else [], [1.0, 1.0], 0.0)
		var p := _new("res://scripts/play.gd")
		p.essai = st
		p.setup(i, Game.songs[i].order.find(st.n.cur))
		return p)

## Initiation, sur la musique du premier morceau et sans modificateur.
func start_tuto() -> void:
	if busy:
		return
	if Game.held.is_empty():
		Game.held = {"rate": Game.opt.rate, "mods": Game.opt.mods, "auto": Game.opt.auto}
	Game.opt.rate = 100
	Game.opt.mods = []
	Game.opt.auto = false
	Game.practice = 0
	swap(func():
		preview_id = -1
		pending = false
		cx_to = 0.5
		_calm()
		phase_to = 0.0
		crown_to = 0.0
		load_song(0)
		var p := _new("res://scripts/play.gd")
		p.tuto = load("res://scripts/initiation.gd").new()
		p.setup(0, 0)
		return p)

## Placement du HUD, sur une démo du premier morceau.
func arrange_hud() -> void:
	if busy:
		return
	if Game.held.is_empty():
		Game.held = {"rate": Game.opt.rate, "mods": Game.opt.mods, "auto": Game.opt.auto}
	Game.opt.rate = 100
	Game.opt.mods = []
	Game.opt.auto = true
	Game.practice = 0
	swap(func():
		preview_id = -1
		pending = false
		cx_to = 0.5
		_calm()
		phase_to = 0.0
		crown_to = 0.0
		load_song(0)
		var p := _new("res://scripts/play.gd")
		p.arrange = true
		p.setup(0, 1)
		return p)

func end_test(r: Dictionary, st: Dictionary) -> void:
	if busy:
		return
	release_held()
	if r.counts[0] + r.counts[1] + r.counts[2] + r.counts[3] > 0:
		st.say = Game.t("Essai : %s de précision, %d ratés") % [(Game.t("%.2f %%") % r.acc).replace(".", Game.dot()), r.counts[3]]
	show_editor(st)

func show_results(r: Dictionary) -> void:
	swap(func():
		music.stop()
		cx_to = 0.72
		_calm()
		crown_to = 0.0
		intensity_to = 0.4
		var s := _new("res://scripts/results.gd")
		s.r = r
		return s)

func _calm() -> void:
	set_scene(0)
	rayon_to = 1.0
	heat_to = 0.0
	montee_to = 0.0
	muffle_to = 0.0
	gris = 0.0

func pulse(v := 1.0) -> void:
	beat = maxf(beat, v)

func _process(dt: float) -> void:
	clock += dt
	_poll_job()
	_follow_speed(dt)
	_hush(dt)
	if Reseau.discord != "":
		discord.id = Reseau.discord
	phase = lerpf(phase, phase_to, 1.0 - exp(-dt * 5.0))
	crown = lerpf(crown, crown_to, 1.0 - exp(-dt * 6.0))
	intensity = lerpf(intensity, intensity_to, 1.0 - exp(-dt * 2.0))
	cx = lerpf(cx, cx_to, 1.0 - exp(-dt * 4.0))
	rayon = lerpf(rayon, rayon_to, 1.0 - exp(-dt * 4.0))
	beat *= exp(-dt * 7.0)
	for i in 32:
		var lo := 45.0 * pow(2.0, i * 0.25)
		var m := spectrum.get_magnitude_for_frequency_range(lo, lo * 1.19).length()
		var v := clampf((linear_to_db(maxf(m, 0.00001)) + 62.0 + i * 0.5) / 50.0, 0.0, 1.0)
		spec[i] = maxf(v, spec[i] - dt * 2.2)
	# la grosse caisse réelle s'ajoute aux temps de la carte
	var bass := (spec[1] + spec[2] + spec[3] + spec[4]) * 0.25
	kick = maxf(kick * exp(-dt * 9.0), clampf((bass - bass_slow) * 3.0, 0.0, 1.0))
	bass_slow = lerpf(bass_slow, bass, 1.0 - exp(-dt * 6.0))
	var hit := clampf(maxf(beat, kick * 0.9), 0.0, 1.5)
	ca = ca.lerp(ca_to, 1.0 - exp(-dt * 4.0))
	cb = cb.lerp(cb_to, 1.0 - exp(-dt * 4.0))
	scene_mix = minf(1.0, scene_mix + dt * 1.6)
	drop *= exp(-dt * 1.8)
	zoom = maxf(0.0, zoom * exp(-dt * 4.0) - dt * 0.02)
	aberr *= exp(-dt * 4.5)
	glitch = maxf(0.0, glitch * exp(-dt * 7.0) - dt * 0.05)
	flash *= exp(-dt * 6.0)
	montee = lerpf(montee, montee_to, 1.0 - exp(-dt * (6.0 if montee_to > montee else 22.0)))
	bg.set_shader_parameter("montee", 0.0 if light() else montee * force())
	heat = lerpf(heat, heat_to, 1.0 - exp(-dt * 3.0))
	var soft := 0.22 if light() else 1.0
	travel += dt * soft * (0.35 + 1.5 * intensity * intensity + hit * 1.1 * intensity + drop * 4.0) * (0.6 + 0.4 * force())
	muffle = move_toward(muffle, muffle_to, dt * (12.0 if muffle_to > muffle else 7.0))
	AudioServer.set_bus_effect_enabled(1, 1, muffle > 0.01)
	lowpass.cutoff_hz = 18000.0 * pow(650.0 / 18000.0, muffle)
	for i in 4:
		if waves[i].w > 0.0:
			waves[i].z += dt * 1.15
			if waves[i].z >= 1.0:
				waves[i].w = 0.0
	if post.visible:
		pm.set_shader_parameter("onde", waves)
		pm.set_shader_parameter("aberr", aberr + (0.03 + 0.10 * hit * intensity) * force())
		pm.set_shader_parameter("zoom", zoom)
		pm.set_shader_parameter("glitch", glitch)
		pm.set_shader_parameter("gris", gris)
		pm.set_shader_parameter("clock", clock)
		pm.set_shader_parameter("flash", ca.lerp(cb, phase).lerp(Color.WHITE, 0.4))
		pm.set_shader_parameter("flash_k", flash)
		pm.set_shader_parameter("foyer", Vector2(cx, 0.352))
	bg.set_shader_parameter("spec", spec)
	for q in [["ca", ca], ["cb", cb], ["scene_a", scene_a], ["scene_b", scene_b], ["scene_mix", scene_mix], ["drop", drop * soft], ["heat", heat * soft], ["travel", travel]]:
		bg.set_shader_parameter(q[0], q[1])
	bg.set_shader_parameter("phase", phase)
	bg.set_shader_parameter("beat", hit * soft)
	bg.set_shader_parameter("intensity", intensity * (0.6 if light() else 1.0))
	bg.set_shader_parameter("crown", crown)
	bg.set_shader_parameter("cx", cx)
	bg.set_shader_parameter("rayon", rayon)
	bg.set_shader_parameter("clock", clock)
