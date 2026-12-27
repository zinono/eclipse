extends "res://scripts/eclipse.gd"
## Accueil, choix du morceau et de la difficulté, réglages, import, création.
var sel := 0
var diff := 1
var panel := 8            # 0 morceaux, 1 réglages, 2 import, 3 modificateurs, 4 touches, 5 calibrage, 6 création, 7 niveau reçu déjà présent, 8 accueil, 9 première fois
var editing := false       # le niveau importé s'ouvre aussitôt dans l'éditeur
const PRO := preload("res://scripts/progres.gd")
const BLASON := preload("res://scripts/blason.gd")
const NIVEAU := preload("res://scripts/niveau.gd")
var view: Array = []      # morceaux affichés, après recherche et tri
var query := ""
var typing := false
var waiting := -1         # touche en cours d'attribution
var taps := PackedFloat32Array()
const CALIB_BEAT := 0.6
const KEYROWS := ["Voie 1", "Voie 2", "Voie 3", "Voie 4", "Bifurcation", "Couronne"]
var row := 0
var anim: Array = []
var scroll := 0.0
# mise en scène : encre sur le jour, craie sur la nuit
const SUN := [1, 2, 10, 11]          # modificateurs qui allègent, qui corsent, neutres
const MOON := [3, 4, 5, 6, 7]
const MID := [0, 12, 8, 9]
const SHORT := {"EZ": "Frappes larges, dégâts divisés par deux", "NF": "Impossible de perdre", "HR": "Frappes 30 % plus strictes", "HD": "Les notes s’effacent en chemin", "FI": "Les notes surgissent tard", "FL": "Seul le bas est éclairé", "SD": "Une erreur et c’est fini", "AT": "Le jeu joue seul, sans score"}
var leaving := false
var title_t := 0.0
var dial := 0.0
var glow: Array = []                 # allumage progressif de chaque médaillon
var last_b := -1
var status := ""
var status_t := 0.0
var kill_t := -9.0
var real := 0.0
const ROWS := ["Vitesse des notes", "Piste", "Touches", "Décalage général", "Calibrer le décalage", "Volume musique", "Musique du menu", "Volume des effets", "Effets visuels", "Mouvements et éclairs", "Affichage", "HUD en jeu", "Statut Discord", "Langue / Language", "Initiation"]
const GROUPS := {0: "Jeu", 5: "Son", 8: "Image", 12: "Autre"}      # première ligne de chaque groupe
const HELP := ["Plus c’est rapide, plus les notes sont espacées et faciles à lire. F3 et F4 la changent en pleine partie.", "Lecture : de face, sobre et nette. Spectacle : en perspective, avec le décor.", "Les quatre voies, la bifurcation et la couronne.", "Si tu tapes juste mais que le jeu dit tôt ou tard, règle-le ici.", "Tape au rythme de vingt clics : le jeu trouve ton décalage tout seul.", "La musique, au menu et en jeu.", "Coupée : silence dans les menus, la musique ne joue qu’en partie. Touche S à l’accueil.", "Les sons du menu, des erreurs et des changements de côté.", "Légers : fond calme et meilleure fluidité. Complets : lueurs, rayons et particules.", "Doux : presque pas de secousses ni d’éclairs, conseillé si tu y es sensible.", "F11 marche partout dans le jeu.", "Score, pp, combo, classement… : place, agrandis ou masque chaque élément où tu veux.", "Tes amis voient que tu joues à ÉCLIPSE et sur quel morceau, si Discord est ouvert sur ce PC.", "Tout le jeu change aussitôt.", "Frapper, tenir, changer de côté, Couronne : quatre gestes en moins d’une minute."]
const SLIDE := {0: ["speed", 1, Game.VITESSE_MAX, 1], 3: ["offset", -200, 200, 5], 5: ["music", 0, 10, 1], 7: ["hits", 0, 10, 1]}
const PICK := {1: ["track", "Spectacle", "Lecture"], 6: ["menu_music", "Coupée", "Active"], 8: ["fx", "Légers", "Complets"], 9: ["motion", "Doux", "Forts"], 10: ["full", "Fenêtre", "Plein écran"], 12: ["discord", "Caché", "Visible"], 13: ["lang", "Français", "English"]}
const HOME := [["Jouer", "Choisis un morceau et une difficulté", ""], ["Communauté", "Maps des joueurs, classements, amis", "O"], ["Créer", "Fais ton propre niveau", "N"], ["Importer", "Cartes osu!, Quaver, StepMania ou musique", "I"], ["Réglages", "Vitesse, touches, son, image, langue", "Tab"], ["Quitter", "", "Échap"]]
const LOTS := ["Tous", "Du jeu", "Importés", "Niveaux"]
var lot := 0              # famille de morceaux affichée
var quit_t := -9.0
const LINKS := [["Choisir des fichiers sur mon PC", ""], ["Cartes osu!mania 4K", "https://osu.ppy.sh/beatmapsets?m=3&q=keys%3D4"], ["Cartes Quaver", "https://quavergame.com/mapsets"], ["Packs Etterna / StepMania", "https://etternaonline.com/packs"], ["Musiques Newgrounds", "https://www.newgrounds.com/audio"]]

func _ready() -> void:
	z_index = 110
	build()
	glow.resize(mod_rows())
	glow.fill(0.0)
	sel = Game.last_song
	if main.last_menu >= 0:
		sel = main.last_menu
		main.last_menu = -1
		if main.panel_next < 0:
			main.menu_at = 0
	panel = main.menu_at
	if main.panel_next >= 0:
		panel = main.panel_next
		row = 11
		main.panel_next = -1
	diff = Game.last_diff
	_reset()
	Importer.progress.connect(func(s): _status(s))
	Importer.done.connect(_imported)
	main.preview(sel)

## Silence demandé au menu, sauf pour calibrer le décalage.
func quiet() -> bool:
	return panel != 5

func mute() -> void:
	change(6, 1)
	_status(Game.t("Musique du menu coupée") if Game.opt.menu_music == 0 else Game.t("Musique du menu remise"))

func _reset() -> void:
	sel = clampi(sel, 0, Game.songs.size() - 1)
	diff = clampi(diff, 0, Game.songs[sel].order.size() - 1)
	anim.resize(Game.songs.size())
	for i in anim.size():
		anim[i] = 1.0 if i == sel else 0.0
	_filter()

func _plain(s: String) -> String:
	s = s.to_lower()
	for q in [["àáâäãå", "a"], ["ç", "c"], ["èéêë", "e"], ["ìíîï", "i"], ["ñ", "n"], ["òóôöõø", "o"], ["ùúûü", "u"], ["ýÿ", "y"], ["œ", "oe"], ["æ", "ae"]]:
		for c in q[0]:
			s = s.replace(c, q[1])
	return s

func _filter() -> void:
	view = []
	var words := _plain(query).split(" ", false)
	for i in Game.songs.size():
		var s: Dictionary = Game.songs[i]
		if lot > 0 and lot != {"original": 1, "perso": 3}.get(s.kind, 2):
			continue
		var hay := _plain(s.title + " " + s.get("artist", "") + " " + s.get("mapper", "") + " " + s.genre)
		if Array(words).all(func(w): return hay.contains(w)):
			view.append(i)
	var key := func(i: int) -> float:
		var s: Dictionary = Game.songs[i]
		match int(Game.opt.sort):
			1: return -float(s.get("added", 0))
			2: return s.stats[s.order[mini(1, s.order.size() - 1)]].star
			3: return s.bpm
			4:
				var m := 0.0
				for d in s.order.size():
					m = maxf(m, Game.best(i, d).get("score", 0))
				return -m
		return 0.0
	if Game.opt.sort > 0:
		var ks := {}
		for i in view:
			ks[i] = key.call(i)
		view.sort_custom(func(a, b): return ks[a] < ks[b] if ks[a] != ks[b] else a < b)
	if not view.is_empty() and not view.has(sel):
		choose(view[0])

func step(d: int) -> void:
	if not view.is_empty():
		choose(view[posmod(view.find(sel) + d, view.size())])

func _status(s: String) -> void:
	status = s
	status_t = real

func import_files(files: PackedStringArray) -> void:
	if Importer.busy:
		_status(Game.t("Un import est déjà en cours"))
		return
	var as_level := ""
	editing = panel == 6 and Array(files).any(func(f): return f.get_extension().to_lower() in Importer.AUDIO)
	if editing:
		as_level = "vide" if row == rows_of().size() - 1 else "auto"
	else:
		panel = 2
	_status(Game.t("Import en cours"))
	Importer.start(files, as_level)

func _imported(ids: Array, errors: Array) -> void:
	var s := ""
	if ids.size() > 0:
		s = (Game.t("%d morceaux ajoutés") if ids.size() > 1 else Game.t("%d morceau ajouté")) % ids.size()
		sel = Game.index_of(ids[0])
		diff = mini(1, Game.songs[sel].order.size() - 1)
		query = ""
		lot = 0
		if panel == 2:
			panel = 0
			main.menu_at = 0
		main.play_sfx("select")
	for e in errors.slice(0, 2):
		s += ("    " if s != "" else "") + e
	if errors.size() > 2:
		s += Game.t("    et %d autres erreurs") % (errors.size() - 2)
	_reset()
	_status(s)
	if panel != 5:
		main.preview_id = -1
		main.preview(sel)
	if not Importer.waiting.is_empty():
		_open(7)
	elif editing and not ids.is_empty() and panel in [0, 6, 8]:
		_edit(ids[0])
	editing = false

# ------------------------------------------------ éditeur de niveaux
func _edit(id: String, more := {}) -> void:
	if id != "" and not main.busy and not Importer.busy:
		if main.edit_level(id, more):
			main.menu_at = 0
			leaving = true
			main.play_sfx("select")
		else:
			_status(Game.t("Ce niveau est illisible"))

func edit() -> void:
	if Game.songs[sel].kind == "perso" and Game.songs[sel].get("recu", "") == "":
		_edit(Game.songs[sel].id)
	else:
		_open(6)

func _copy(empty: bool, moon := false) -> void:
	if main.busy or Importer.busy:
		return
	var id := NIVEAU.copie(sel, empty)
	if id == "":
		_status(Game.t("Copie impossible"))
		return
	Game.load_library()
	sel = Game.index_of(id)
	query = ""
	lot = 0
	_reset()
	_edit(id, {"eclipse": true} if moon else {})

## Espace en ligne : maps de la communauté, classements, compte.
func online(st: Dictionary) -> void:
	if not main.busy and not Importer.busy:
		main.play_sfx("select")
		main.show_online(st)

func board() -> void:
	online({"tab": "scores", "song": sel, "diff": diff})

func rows_of() -> Array:
	if panel == 7:
		return [[Game.t("Remplacer par la version reçue"), _accept], [Game.t("Garder la mienne"), _open.bind(0)]]
	if panel == 9:
		return [[Game.t("Apprendre à jouer, 45 secondes"), main.start_tuto], [Game.t("Jouer tout de suite"), func(): Game.opt.tuto = 1; Game.save(); _open(0)]]
	var o := []
	if Game.songs[sel].kind == "perso" and Game.songs[sel].get("recu", "") == "":
		o.append([Game.t("Modifier ce niveau"), edit, Game.t("Reprends là où tu t’es arrêté")])
		o.append([Game.t("Le publier en ligne"), online.bind({"tab": "maps", "publier": Game.songs[sel].id}), Game.t("Pour que tout le monde y joue")])
	if Game.songs[sel].kind == "carte" and Game.songs[sel].gates.is_empty():
		o.append([Game.t("Version ÉCLIPSE"), _copy.bind(false, true), Game.t("Le jeu ajoute la Lune et les bifurcations")])
	o.append([Game.t("Copier et modifier"), _copy.bind(false), Game.t("Garde les notes, l’original ne bouge pas")])
	o.append([Game.t("Carte vide"), _copy.bind(true), Game.t("La même musique, sans aucune note")])
	o.append([Game.t("Notes automatiques"), _pick, Game.t("Le jeu écoute et place les notes, tu retouches")])
	o.append([Game.t("Carte vide"), _pick, Game.t("Tu poses tout toi-même")])
	return o

func _pick() -> void:
	DisplayServer.file_dialog_show(Game.t("Choisir une musique"), OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS), "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILE,
		PackedStringArray([Game.t("*.mp3,*.ogg,*.wav,*.flac;Musiques")]),
		func(ok: bool, paths: PackedStringArray, _f: int): if ok and not paths.is_empty(): import_files(paths))

func _accept() -> void:
	var ids: Array = Importer.accept()
	_open(0)
	if not ids.is_empty():
		sel = Game.index_of(ids[0])
		query = ""
		lot = 0
		_reset()
		main.preview_id = -1
		main.preview(sel)
		_status(Game.t("Niveau mis à jour"))

func _draw_list() -> void:
	var o := rows_of()
	if panel in [7, 9]:
		tx(Game.bold, 90, 150, Game.t("Niveau déjà présent") if panel == 7 else Game.t("Première fois ?"), 84, INK)
		tx(mid, 92, 200, Game.t("« %s » : une version plus récente vient d’arriver") % Importer.waiting[0].niveau.e.title if panel == 7 else Game.t("Quatre gestes à connaître, un par un. Impossible de perdre."), 28, INK)
		for i in o.size():
			both(Game.bold if i == row else Game.light, Vector2(960, row_y(i) + 60), o[i][0], 46 if i == row else 38)
			hot.append({"r": Rect2(260, row_y(i) - 2, 1400, 90), "f": func(): row = i; o[i][1].call(), "row": i})
	else:
		# au jour, partir du morceau choisi ; à la nuit, d'une nouvelle musique
		tx(Game.bold, 90, 150, Game.t("Créer un niveau"), 84, INK)
		var cut := o.size() - 2
		tx(mid, 90, 300, Game.t("À partir de ce morceau"), 28, soft())
		tx(Game.bold, 90, 350, Game.fit(Game.bold, Game.songs[sel].title, 44, 700), 44, INK)
		for i in o.size():
			var night := i >= cut
			_side(night)
			if i == cut:
				tx(Game.light, 1130, 300, Game.t("À partir d’un fichier audio"), 28, fade(CHALK, 0.8))
				tx(Game.bold, 1130, 350, Game.t("Nouvelle musique"), 44, CHALK)
			var x := 1130.0 if night else 90.0
			var y := 460.0 + (i - cut if night else i) * 112.0
			var c := CHALK if night else INK
			var on := i == row
			var r := Rect2(x - 24, y - 52, 700, 100)
			pill(r, fade(c, 0.16 if on else 0.06), c if on else Color.TRANSPARENT, 3 if on else 0, 30)
			tx(Game.bold, x + 8, y - 6, o[i][0], 36, c)
			tx(Game.light if night else mid, x + 8, y + 28, o[i][2], 24, fade(c, 0.85))
			hot.append({"r": r, "f": func(): row = i; o[i][1].call(), "row": i})
		tx(Game.light, 1130, 720, Game.t("Tu peux aussi glisser une musique ici"), 26, fade(CHALK, 0.8))
		_side(false)
		tx(mid, 90, 460.0 + cut * 112.0 + 10.0, Game.t("Pour un autre morceau : Jouer, puis E"), 24, soft())
	_foot([[Game.t("Échap retour"), _open.bind(main.menu_at)]], [[Game.t("Entrée valider"), func(): o[row][1].call()]])

func _process(dt: float) -> void:
	real += dt
	if real > 1.5 and not main.testing and not leaving:
		Importer.retime()
	for i in anim.size():
		anim[i] = lerpf(anim[i], 1.0 if i == sel else 0.0, 1.0 - exp(-dt * 13.0))
	if panel == 5:
		pass
	elif main.music.playing:
		var p: float = main.song_pos()
		var b := int(p / (60.0 / Game.songs[sel].bpm))
		if b != last_b:
			last_b = b
			main.pulse(0.8)
			wave = 0.0
	elif main.preview_id >= 0 and not main.busy and not main.pending:
		main.preview_id = -1
		main.preview(sel)
	_stage(dt)

func choose(i: int) -> void:
	if i != sel:
		sel = i
		title_t = 0.0
		diff = clampi(diff, 0, Game.songs[sel].order.size() - 1)
		Game.practice = 0
		main.play_sfx("move")
		main.preview(i)

func set_diff(d: int) -> void:
	d = clampi(d, 0, Game.songs[sel].order.size() - 1)
	if d != diff:
		diff = d
		main.play_sfx("move")

func go() -> void:
	if not main.busy and not Importer.busy and view.has(sel):
		main.play_sfx("select")
		leaving = true
		main.start_song(sel, diff)

## Renonce à lancer la partie pendant la préparation du son.
func _cancel() -> void:
	main.cancel = true
	leaving = false
	main.play_sfx("move")

func _search() -> void:
	typing = true
	main.play_sfx("move")

func _sort() -> void:
	set_sort((Game.opt.sort + 1) % Game.SORTS.size())

func set_sort(k: int) -> void:
	Game.opt.sort = k
	Game.save()
	_filter()
	main.play_sfx("move")

func set_lot(k: int) -> void:
	lot = posmod(k, LOTS.size())
	_filter()
	main.play_sfx("move")

func luck() -> void:
	var a := view.filter(func(i): return i != sel)
	if not a.is_empty():
		choose(a.pick_random())

func home_go(i: int) -> void:
	row = i
	match i:
		0: _open(9 if Game.newcomer() and not main.testing else 0)
		1: online({"tab": "maps"})
		2: _open(6)
		3: _open(2)
		4: _open(1)
		5: _quit()

func _quit() -> void:
	if real - quit_t < 3.0:
		get_tree().quit()
	row = 5
	quit_t = real
	main.play_sfx("move")
	_status(Game.t("Appuie encore pour quitter"))

## Le jeu rouvre sur le dernier morceau choisi.
func _exit_tree() -> void:
	Game.last_song = clampi(sel, 0, Game.songs.size() - 1)
	Game.last_diff = clampi(diff, 0, Game.songs[Game.last_song].order.size() - 1)
	Game.save()

func remove() -> void:
	if Game.songs[sel].kind == "original":
		_status(Game.t("Les morceaux d’origine ne se suppriment pas"))
	elif real - kill_t < 3.0:
		main.music.stop()
		main.preview_id = -1
		Game.remove_song(sel)
		_reset()
		_status(Game.t("Morceau envoyé à la corbeille"))
		main.preview(sel)
		kill_t = -9.0
	else:
		kill_t = real
		_status(Game.t("Appuie encore sur Suppr pour retirer « %s »") % Game.songs[sel].title)

func open_link(i: int) -> void:
	main.play_sfx("move")
	if LINKS[i][1] != "":
		OS.shell_open(LINKS[i][1])
		return
	DisplayServer.file_dialog_show(Game.t("Importer des musiques ou des cartes"), OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS), "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILES,
		PackedStringArray([Game.t("*.eclipse,*.osz,*.qp,*.zip,*.smzip,*.osu,*.qua,*.sm,*.ssc,*.mp3,*.ogg,*.wav,*.flac;Musiques et cartes")]),
		func(ok: bool, paths: PackedStringArray, _f: int): if ok and not paths.is_empty(): import_files(paths))

func change(r: int, d: int) -> void:
	if r == 2 or r == 4:
		_open(4 if r == 2 else 5)
		return
	if r == 11:
		main.last_menu = sel
		main.arrange_hud()
		return
	if r == 14:
		main.play_sfx("select")
		main.start_tuto()
		return
	if SLIDE.has(r):
		var q: Array = SLIDE[r]
		Game.opt[q[0]] = clampi(Game.opt[q[0]] + d * q[3], q[1], q[2])
	else:
		if d != 0:
			Game.opt[PICK[r][0]] = 1 - Game.opt[PICK[r][0]]
	if r == 10:
		get_window().mode = Window.MODE_FULLSCREEN if Game.opt.full == 1 else Window.MODE_WINDOWED
	main.apply_volumes()
	main.apply_fx()
	main.play_sfx("move")
	Game.save()

## Clic sur une réglette : la valeur va sous la souris.
func slide(r: int) -> void:
	row = r
	var q: Array = SLIDE[r]
	var v := lerpf(q[1], q[2], clampf((get_local_mouse_position().x - 1040.0) / 300.0, 0.0, 1.0))
	change(r, roundi((v - Game.opt[q[0]]) / q[3]))

func value(r: int) -> String:
	if r == 2:
		return "%s %s %s %s" % [Game.key_label(0), Game.key_label(1), Game.key_label(2), Game.key_label(3)]
	if r == 4:
		return Game.t("Lancer")
	if r == 11:
		return Game.t("Personnaliser")
	if r == 14:
		return Game.t("Lancer")
	return "%+d ms" % Game.opt.offset if r == 3 else str(Game.opt[SLIDE[r][0]])

func _open(p: int) -> void:
	if panel == 5 and p != 5:
		main.preview_id = -1
		main.preview(sel)
	var from := panel
	panel = p
	if p == 0 or p == 8:
		main.menu_at = p
	panel_t = 0.0
	hot.clear()     # les zones de l'ancien panneau ne valent plus
	row = {0: 0, 6: 2, 2: 3, 1: 4}.get(from, 0) if p == 8 else {4: 2, 5: 4}.get(from, 0) if p == 1 else 0
	typing = false
	waiting = -1
	main.play_sfx("move")
	if p == 5:
		_start_calib()

# ------------------------------------------------ calibrage
func _start_calib() -> void:
	taps.clear()
	var sr := 44100
	var n := int(sr * CALIB_BEAT)
	var b := PackedByteArray()
	b.resize(n * 2)
	for i in 2600:
		b.encode_s16(i * 2, int(22000.0 * exp(-i / 420.0) * sin(TAU * 1250.0 * i / sr)))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = sr
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = n
	w.data = b
	main.stems = null
	main.preview_id = -2     # le clic du calibrage remplace l'écoute
	main.stretch = 1.0
	main.base = 0.0
	main.pending = false
	main.muffle_to = 0.0
	main.music.pitch_scale = 1.0
	main.music.volume_db = 0.0
	main.music.stream = w
	main.music.play()

func _tap() -> void:
	var p: float = main.music.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
	taps.append(fposmod(p + CALIB_BEAT / 2.0, CALIB_BEAT) - CALIB_BEAT / 2.0)
	main.pulse(1.0)
	if taps.size() >= 20:
		var ms := calib_result()
		Game.opt.offset = clampi(ms, -200, 200)
		Game.save()
		_open(1)
		row = 3
		_status(Game.t("Décalage réglé à %+d ms") % ms)

## Médiane des frappes, sans les quatre premières (le temps de prendre le rythme).
func calib_result() -> int:
	var a := Array(taps.slice(4))
	a.sort()
	return roundi(1000.0 * (a[a.size() / 2] + a[(a.size() - 1) / 2]) / 2.0)

# ------------------------------------------------ modificateurs
func mod_rows() -> int:
	return Game.MODS.size() + 3

func change_mod(r: int, d: int) -> void:
	if r == 0:
		Game.opt.rate = clampi(Game.opt.rate + d * 5, 70, 150)
		Game.save()
	elif r == 12:
		var n := posmod(Game.opt.pitch + d, 14)
		Game.opt.pitch = n if n <= 7 else n - 14
		Game.save()
		if Game.opt.rate == 100:
			_status(Game.t("Le pitch s’entend quand la vitesse n’est pas à 1×"))
	elif r <= Game.MODS.size():
		Game.toggle_mod(Game.MODS[r - 1][0])
	else:
		Game.practice = posmod(Game.practice + d, Game.songs[sel].sections.size() + 1)
	main.play_sfx("move")

## Comme « Adjust pitch » : la musique monte ou descend avec la vitesse, ou garde sa hauteur.
func toggle_pitch() -> void:
	row = 12
	Game.opt.pitch = 0 if Game.opt.pitch == Game.PITCH_LINKED else Game.PITCH_LINKED
	change_mod(12, 0)

func section_name(k: int) -> String:
	if k == 0:
		return Game.t("Morceau entier")
	var q: Dictionary = Game.songs[sel].sections[k - 1]
	return "%d:%02d %s" % [int(q.t) / 60, int(q.t) % 60, Game.t(q.name)]

func _type(e: InputEventKey) -> void:
	if e.keycode == KEY_BACKSPACE:
		query = query.left(-1)
	elif e.keycode == KEY_ESCAPE:
		query = ""
		typing = false
	elif e.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_TAB]:
		typing = false
	elif e.keycode == KEY_DOWN or e.keycode == KEY_UP:
		step(1 if e.keycode == KEY_DOWN else -1)
		return
	elif e.unicode >= 32 and query.length() < 40:
		query += char(e.unicode)
	_filter()

func _bind(e: InputEventKey) -> void:
	var k: int = e.physical_keycode if e.physical_keycode != 0 else e.keycode
	if k == KEY_KP_ENTER:
		k = KEY_ENTER
	if k == KEY_ESCAPE:
		waiting = -1
		return
	if k in [KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F11]:
		_status(Game.t("Cette touche est réservée"))
		return
	var other: int = Game.opt.binds.find(k)
	if other >= 0:
		Game.opt.binds[other] = Game.opt.binds[waiting]     # échange plutôt que doublon
	Game.opt.binds[waiting] = k
	waiting = -1
	Game.save()
	main.play_sfx("select")

func _input(e: InputEvent) -> void:
	if main.busy:
		if main.loading and leaving and not click(e) and e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
			_cancel()
		return
	if click(e):
		return
	if e is InputEventMouseButton and e.pressed:
		if panel == 0 and e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			step(1)
		elif panel == 0 and e.button_index == MOUSE_BUTTON_WHEEL_UP:
			step(-1)
	if e is InputEventMouseMotion and waiting < 0:
		for h in hot:
			if h.has("row") and h.r.has_point(get_local_mouse_position()):
				row = h.row
	if not (e is InputEventKey and e.pressed):
		return
	if waiting >= 0:
		if not e.echo:
			_bind(e)
		return
	if typing:
		_type(e)
		return
	if panel == 5 and e.keycode != KEY_ESCAPE:
		if not e.echo:
			_tap()
		return
	match e.keycode:
		KEY_M:
			if panel in [0, 3] and not e.echo:
				_open(0 if panel == 3 else 3)
		KEY_U:
			if panel in [0, 8] and not e.echo and Maj.state not in ["", "charge"]:
				Maj.act()
		KEY_E:
			if panel == 0 and not e.echo:
				edit()
		KEY_O:
			if panel in [0, 8] and not e.echo:
				online({"tab": "maps"})
		KEY_C:
			if not e.echo:
				if panel == 0:
					board()
				elif panel == 8:
					go()
		KEY_N:
			if panel in [0, 6, 8] and not e.echo:
				_open(main.menu_at if panel == 6 else 6)
		KEY_L:
			if panel in [0, 8] and not e.echo:
				change(13, 1)
		KEY_S:
			if panel in [0, 8] and not e.echo:
				mute()
		KEY_P:
			if panel == 3 and not e.echo:
				toggle_pitch()
		KEY_F:
			if panel == 8:
				_open(0)
			if panel == 0:
				_search()
		KEY_T:
			if panel == 0 and not e.echo:
				_sort()
		KEY_G:
			if panel == 0 and not e.echo:
				set_lot(lot + 1)
		KEY_R:
			if panel == 0 and not e.echo:
				luck()
		KEY_TAB:
			if not e.echo:
				_open(main.menu_at if panel == 1 else 1)
		KEY_I:
			if not e.echo:
				_open(main.menu_at if panel == 2 else 2)
		KEY_DELETE:
			if panel == 0 and not e.echo and not Importer.busy:
				remove()
		KEY_ESCAPE:
			if panel in [4, 5]:
				_open(1)
			elif panel == 0 and query != "":
				query = ""
				_filter()
			elif panel == 0:
				_open(8)
			elif panel == 9:
				_open(8)
			elif panel < 8:
				_open(0 if panel in [3, 7] else main.menu_at)
			elif not e.echo:
				_quit()
		KEY_UP, KEY_DOWN:
			var d := 1 if e.keycode == KEY_DOWN else -1
			if panel > 0:
				if panel == 3:
					var ord := SUN + MID + MOON
					row = ord[posmod(ord.find(row) + d, ord.size())]
				else:
					row = posmod(row + d, [1, ROWS.size(), LINKS.size(), 1, 6, 1, rows_of().size() if panel == 6 else 1, 2, HOME.size(), 2][panel])
				main.play_sfx("move")
			else:
				step(d)
		KEY_LEFT, KEY_RIGHT:
			var d := 1 if e.keycode == KEY_RIGHT else -1
			if panel == 1:
				change(row, d)
			elif panel == 3:
				if row in [0, 11, 12]:
					change_mod(row, d)
				else:
					_cross(d)
			elif panel == 0:
				set_diff(diff + d)
			elif panel == 8:
				step(d)
			elif panel == 6:
				var cut := rows_of().size() - 2
				row = cut + mini(row, 1) if d > 0 and row < cut else (row - cut if d < 0 and row >= cut else row)
				main.play_sfx("move")
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if e.echo:
				return
			if panel == 1:
				change(row, 1 if not SLIDE.has(row) else 0)
			elif panel == 3:
				if row == 0:
					Game.opt.rate = 100
					change_mod(0, 0)
				elif row == 12:
					toggle_pitch()
				else:
					change_mod(row, 1)
			elif panel == 4:
				waiting = row
			elif panel == 8:
				home_go(row)
			elif panel >= 6:
				rows_of()[row][1].call()
			elif panel == 2:
				open_link(row)
			else:
				go()
		KEY_F11:
			Game.opt.full = 0 if get_window().mode == Window.MODE_FULLSCREEN else 1
			change(10, 0)

## Passe d'un côté à l'autre de la frontière.
func _cross(d: int) -> void:
	if row in SUN:
		row = (0 if SUN.find(row) < 2 else 8) if d > 0 else row
	elif row in MOON:
		row = (0 if MOON.find(row) < 2 else 9) if d < 0 else row
	elif row == 8:
		row = 9 if d > 0 else 11
	else:
		row = 7 if d > 0 else 8
	main.play_sfx("move")

# ------------------------------------------------ mise en scène
func row_y(i: int) -> float:
	if panel == 1:
		return 226.0 + i * 43.5 + GROUPS.keys().filter(func(k): return k > 0 and k <= i).size() * 24.0
	return 330.0 + i * 96.0

## Place de l'astre, sa taille et sa phase selon l'écran.
func _stage(dt: float) -> void:
	title_t += dt
	panel_t += dt
	wave = minf(1.0, wave + dt * 1.5)
	var p := Vector2(960, 400)
	var r := 200.0
	var k := 0.0
	var n: int = Game.songs[sel].order.size()
	k = lerpf(-0.6, 0.78, float(diff) / (n - 1)) if n > 1 else clampf(Game.songs[sel].stats[Game.songs[sel].order[0]].star / 6.0, 0.0, 1.0) * 1.4 - 0.6
	match panel:
		1, 4:
			p = Vector2(960, row_y(row) - 13)
			r = 24.0
			k = 0.0
		2:
			p = Vector2(960, 380)
			r = 170.0
			k = -0.3
		3:
			p = Vector2(960, 330)
			r = 160.0
			var m := Game.mod_mult()
			k = clampf(m - 1.0, 0.0, 0.96) if m >= 1.0 else maxf(-0.96, (m - 1.0) / 0.8)
		6, 7, 9:
			p = Vector2(960, 200)
			r = 60.0
			k = 0.0
		8:
			p = Vector2(960, 430)
			r = 210.0
		5:
			p = Vector2(960, 300)
			r = 130.0
			k = 0.0
	if leaving:
		k = lerpf(-0.95, 0.9, main.job_run.progress) if main.loading and main.job_run else 1.0
	var e := 1.0 - exp(-dt * 11.0)
	pos = pos.lerp(p, e)
	rad = lerpf(rad, r, e)
	kk = lerpf(kk, k, 1.0 - exp(-dt * (16.0 if leaving else 6.0)))
	dial = lerpf(dial, _dial_angle(Game.opt.rate / 100.0), 1.0 - exp(-dt * 14.0))
	for i in glow.size():
		glow[i] = move_toward(glow[i], 1.0 if _active(i) else 0.0, dt * 7.0)
	paint(28.0 if panel == 3 else 88.0)

func _active(i: int) -> bool:
	return Game.opt.rate != 100 if i == 0 else (Game.practice > 0 if i == 11 else Game.opt.pitch != 0 if i == 12 else Game.mod(Game.MODS[i - 1][0]))

func _dial_angle(r: float) -> float:
	return deg_to_rad((r - 1.0) / (0.3 if r < 1.0 else 0.5) * 120.0)

func _at(r: float, a: float) -> Vector2:
	return pos + Vector2(sin(a), -cos(a)) * r

func _draw() -> void:
	hot.clear()
	duals.clear()
	_side(false)
	match panel:
		0: _draw_songs()
		1: _draw_settings()
		2: _draw_import()
		3: _draw_mods()
		4: _draw_keys()
		5: _draw_calib()
		6, 7, 9: _draw_list()
		8: _draw_home()
	draw_set_transform(Vector2.ZERO)
	if leaving and main.loading:
		both(Game.bold, Vector2(960, 976), Game.t("Préparation du son  %d %%") % int(100 * (main.job_run.progress if main.job_run else 0.0)), 28)
		hot.clear()     # pendant l'attente, seule l'annulation répond
		_button([Game.t("Échap annuler"), _cancel], 90, false)
		draw_set_transform(Vector2.ZERO)
	elif status != "" and (real - status_t < 7.0 or Importer.busy):
		both(Game.bold, Vector2(960, 976), Game.fit(Game.bold, status + ("…" if Importer.busy else ""), 28, 1500), 28)

## Annonce de mise à jour, puis langue.
func _draw_news(x: float, y: float) -> void:
	if Maj.state != "":
		var s := Maj.text()
		chip(x, y, s, true, Maj.act if Maj.state != "charge" else func(): pass, false, 26)

## Accueil : les grandes destinations au jour, le joueur et le morceau en écoute à la nuit.
func _draw_home() -> void:
	tx(Game.bold, 86, 160, "ÉCLIPSE", 104, INK)
	tx(mid, 90, 204, Game.t("Version %s") % Maj.version, 24, soft())
	_draw_news(230, 204)
	for i in HOME.size():
		var y := 320.0 + i * 104.0
		var on := i == row
		var r := Rect2(66, y - 58, 560, 96)
		if on:
			pill(r, INK)
		var c := day() if on else INK
		var nm := Game.t(HOME[i][0])
		var z := 50 if i < 5 else 38
		var ty := y - 6.0 if i < 5 else y + 4.0
		tx(Game.bold, 104, ty, nm, z, c)
		if HOME[i][1] != "":
			tx(mid, 105, y + 24, Game.t(HOME[i][1]), 23, c if on else soft(0.12))
		var kc := Game.t(HOME[i][2]) if HOME[i][2] != "" else (Game.t("Entrée") if on else "")
		if kc != "":
			var w := Game.bold.get_string_size(kc, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 20.0
			pill(Rect2(592 - w, ty - 32, w, 36), Color.TRANSPARENT, fade(c, 0.5), 2, 10)
			tx(Game.bold, 602 - w, ty - 7, kc, 22, c)
		hot.append({"r": r, "f": home_go.bind(i), "row": i})
	# le morceau en écoute, à cheval sur la frontière
	var s: Dictionary = Game.songs[sel]
	var sl := 150.0 * exp(-title_t * 9.0)
	var size := Game.fit_size(Game.bold, s.title, 84, 50, 620)
	both(Game.bold, Vector2(960, 850), Game.fit(Game.bold, s.title, size, 620), size, sl)
	both(Game.light, Vector2(960, 898), Game.fit(Game.light, s.artist if s.get("artist", "") != "" else Game.t(s.genre), 28, 560), 28, sl * 0.6)
	hot.append({"r": Rect2(pos - Vector2(rad, rad), Vector2(rad, rad) * 2.0), "f": go})
	_side(true)
	_draw_who()
	tx(Game.light, 1340, 268, Game.t("En écoute"), 26, fade(CHALK, 0.8))
	var ms := "S  " + (Game.t("Couper la musique") if Game.opt.menu_music == 1 else Game.t("Remettre la musique"))
	chip(1830.0 - Game.bold.get_string_size(ms, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x - 28.0, 268, ms, Game.opt.menu_music == 0, mute, true, 24)
	tx(Game.bold, 1340, 316, Game.fit(Game.bold, s.title, 40, 490), 40, CHALK)
	var nm := Game.diff_name(sel, diff)
	var sts := "★ " + ("%.1f" % s.stats[s.order[diff]].star).replace(".", Game.dot())
	if Game.moon_star(sel, diff) > 0.0:
		sts += Game.t("   Lune ") + ("%.1f" % Game.moon_star(sel, diff)).replace(".", Game.dot())
	tx(Game.light, 1340, 356, Game.fit(Game.light, nm, 28, 470 - Game.bold.get_string_size(sts, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x), 28, fade(CHALK, 0.9))
	tx(Game.bold, 1830, 356, sts, 30, ray(), HORIZONTAL_ALIGNMENT_RIGHT)
	var b := Game.best(sel, diff)
	tx(Game.light, 1340, 398, Game.t("Pas encore de record") if b.is_empty() else Game.t("Record %s") % Game.thousands(int(b.score)), 26, fade(CHALK, 0.8))
	badge(Vector2(1812, 390), b.get("rank", ""), 18)
	var w := chip(1340, 456, "C  " + Game.t("Jouer ce morceau"), true, go, true, 28)
	chip(1340 + w + 14, 456, "‹", false, step.bind(-1), true, 28)
	chip(1340 + w + 72, 456, "›", false, step.bind(1), true, 28)
	draw_rect(Rect2(1340, 512, 490, 2), fade(CHALK, 0.22))
	tx(Game.light, 1340, 562, Game.t("En ligne"), 26, fade(CHALK, 0.8))
	var ways := [["Classement mondial", {"tab": "classement"}], ["Ajouter un ami", {"tab": "classement", "ajout": true}], ["Publier un niveau", {"tab": "maps", "choisir": true}]]
	if not Reseau.open():
		tx(Game.light, 1340, 610, Game.t("Bientôt ouvert"), 32, CHALK)
	else:
		for i in ways.size():
			var y := 612.0 + i * 56.0
			var r := Rect2(1322, y - 38, 530, 54)
			var over := r.has_point(_mouse())
			if over:
				pill(r, fade(CHALK, 0.12))
			tx(Game.bold if over else Game.light, 1340, y, Game.t(ways[i][0]), 33, ray() if over else CHALK)
			tx(Game.bold, 1830, y, "›", 33, ray(), HORIZONTAL_ALIGNMENT_RIGHT)
			hot.append({"r": r, "f": online.bind(ways[i][1])})
	draw_rect(Rect2(1340, 762, 490, 2), fade(CHALK, 0.22))
	tx(Game.light, 1340, 818, Game.t("Langue"), 26, fade(CHALK, 0.8))
	var x := 1830.0
	for k in [1, 0]:
		var nl: String = PICK[13][k + 1]
		x -= Game.bold.get_string_size(nl, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x + 28.0
		chip(x, 820, nl, Game.opt.lang == k, func(): if Game.opt.lang != k: change(13, 1), true, 26)
		x -= 12.0
	_draw_since()
	if not (leaving and main.loading):
		_foot([[Game.t("Flèches choisir, changer de morceau"), Callable()]], [])

## Depuis la dernière visite : places perdues, messages, nouvelles maps. Un clic y mène.
func _draw_since() -> void:
	Reseau.look()
	var n := Reseau.news
	var o := []
	var p: Array = n.get("places", [])
	if not p.is_empty():
		var at := Reseau.spot(str(p[0].carte))
		var nm: String = Game.songs[at[0]].title if not at.is_empty() else str(p[0].titre) if p[0].get("titre") else Game.t("une carte")
		o.append([Game.t("%s t’a dépassé sur %s") % [p[0].pseudo, nm] if p.size() == 1 else Game.t("%d places perdues, dont %s") % [p.size(), nm], {"tab": "scores", "song": at[0], "diff": at[1]} if not at.is_empty() else {"tab": "maps", "q": nm}])
	var c: Array = n.get("coms", [])
	if not c.is_empty():
		o.append([Game.t("%s a commenté %s") % [c[0].pseudo, c[0].titre] if c.size() == 1 else Game.t("%d commentaires sur tes maps") % c.size(), {"tab": "maps", "q": c[0].titre}])
	if int(n.get("combien", 0)) > 0:
		o.append([Game.nb(int(n.combien), "%d nouvelle map", "%d nouvelles maps") + " : " + ", ".join(n.maps.slice(0, 3).map(func(m): return m.titre)), {"tab": "maps"}])
	if o.is_empty():
		return
	draw_rect(Rect2(1340, 858, 490, 2), fade(CHALK, 0.22))
	tx(Game.light, 1340, 900, Game.t("Depuis ta dernière visite"), 26, GOLD)
	chip(1784, 900, "×", false, Reseau.seen, true, 24)
	for i in o.size():
		var y := 944.0 + i * 42.0
		var r := Rect2(1322, y - 30, 530, 41)
		var over := r.has_point(_mouse())
		if over:
			pill(r, fade(CHALK, 0.12))
		tx(Game.bold if over else Game.light, 1340, y, Game.fit(Game.bold, o[i][0], 24, 466), 24, ray() if over else CHALK)
		tx(Game.bold, 1830, y, "›", 25, ray(), HORIZONTAL_ALIGNMENT_RIGHT)
		hot.append({"r": r, "f": func():
			Reseau.seen()
			online(o[i][1])})

func _draw_songs() -> void:
	tx(Game.bold, 88, 122, Game.t("Morceaux"), 68, INK)
	_draw_news(420, 118)
	# recherche, familles et tri : toujours visibles, l'actif est plein
	var bar := Rect2(76, 146, 550, 50)
	pill(bar, fade(INK, 0.10 if not typing else 0.04), INK if typing else fade(INK, 0.3), 3 if typing else 2)
	if typing or query != "":
		tx(Game.bold, 100, 181, query + ("|" if typing and fmod(real, 1.0) < 0.5 else ""), 27, INK)
		chip(574, 180, "×", false, func(): query = ""; typing = false; _filter())
	else:
		tx(Game.bold, 100, 181, "F", 25, INK)
		tx(mid, 126, 181, Game.t("Chercher un titre, un artiste"), 25, soft(0.12))
	hot.append({"r": bar, "f": _search})
	for q in [[240.0, "G", LOTS, lot, set_lot], [288.0, "T", Game.SORTS, int(Game.opt.sort), set_sort]]:
		tx(Game.bold, 84, q[0], q[1], 22, INK)
		var x := 112.0
		for k in q[2].size():
			x += chip(x, q[0], Game.t(q[2][k]), k == q[3], q[4].bind(k), false, 21) + 7.0
	# liste : la sélection reste au centre
	const H := 66.0
	const N := 6.0
	var at := maxi(0, view.find(sel))
	scroll = lerpf(scroll, clampf(at - 2.5, 0.0, maxf(0.0, view.size() - N)), 0.2)
	for j in range(maxi(0, int(scroll) - 1), mini(view.size(), int(scroll + N) + 2)):
		var y := 354.0 + (j - scroll) * H
		var vis := smoothstep(334.0, 353.0, y) * (1.0 - smoothstep(700.0, 742.0, y))
		if vis < 0.01:
			continue
		var i: int = view[j]
		var s: Dictionary = Game.songs[i]
		var on := i == sel
		var r := Rect2(66, y - 36, 570, 62)
		if anim[i] > 0.02:
			pill(r, fade(INK, vis * anim[i]))
		elif r.has_point(_mouse()):
			pill(r, fade(INK, vis * 0.10))
		var c := fade(INK.lerp(day(), anim[i]), vis)
		tx(Game.bold, 96, y - 5, Game.fit(Game.bold, s.title, 30, 400), 30, c)
		tx(mid, 97, y + 17, Game.fit(mid, s.artist if s.get("artist", "") != "" else Game.t(s.genre), 20, 380), 20, fade(c, 0.85))
		var lo := 99.0
		var hi := 0.0
		var rk := ""
		for d in s.order.size():
			lo = minf(lo, s.stats[s.order[d]].star)
			hi = maxf(hi, s.stats[s.order[d]].star)
			rk = str(Game.best(i, d).get("rank", rk))
		var st := "★ %.1f" % hi if hi - lo < 0.05 else "★ %.1f à %.1f" % [lo, hi]
		tx(mid, 612, y + 17, Game.t(st).replace(" à ", "–").replace(".", Game.dot()), 20, fade(c, 0.85), HORIZONTAL_ALIGNMENT_RIGHT)
		badge(Vector2(596, y - 14), rk, 15, vis)
		hot.append({"r": r, "f": (go if on else choose.bind(i))})
	if view.is_empty():
		tx(mid, 96, 380, Game.t("Aucun morceau trouvé"), 32, INK)
	elif view.size() > N:
		var h := 390.0 * N / view.size()
		pill(Rect2(646, 322, 6, 390), fade(INK, 0.12))
		pill(Rect2(646, 322 + (390.0 - h) * scroll / (view.size() - N), 6, h), INK)
	# le titre se recompose de part et d'autre de la frontière
	var s: Dictionary = Game.songs[sel]
	var sl := 150.0 * exp(-title_t * 9.0)
	var big := Game.fit_size(Game.bold, s.title, 140, 76, 1500)
	both(Game.bold, Vector2(960, 876), Game.fit(Game.bold, s.title, big, 1560), big, sl)
	var info := Game.fit(Game.light, Game.t(s.genre) if s.kind == "auto" else s.genre, 28, 420)
	if s.get("artist", "") != "":
		info = Game.fit(Game.light, s.artist, 28, 420)
	if s.kind in ["carte", "perso"] and s.mapper != "":
		info += Game.t(", carte de ") + Game.fit(Game.light, s.mapper, 28, 300)
	if s.get("dapres", "") != "" and s.get("dapres", "") != s.mapper:
		info += Game.t(", d’après ") + Game.fit(Game.light, s.dapres, 28, 260)
	elif s.kind == "auto":
		info += Game.t(", carte automatique")
	both(Game.light, Vector2(960, 926), info, 28, sl * 0.6)
	hot.append({"r": Rect2(pos - Vector2(rad, rad), Vector2(rad, rad) * 2.0), "f": go})
	_side(true)
	_draw_right(s)
	if not (leaving and main.loading):
		_foot([[Game.t("Échap accueil"), _open.bind(8)], [Game.t("R hasard"), luck], [Game.t("I importer"), _open.bind(2)], [Game.t("E éditer"), edit], [Game.t("Suppr retirer"), remove]], [[Game.t("Tab réglages"), _open.bind(1)], [Game.t("C classement"), board], [Game.t("M modificateurs"), _open.bind(3)], [Game.t("Entrée jouer"), go, true]])

## Nom de difficulté choisi : réduit pour tenir, puis coupé sur deux lignes.
func _draw_name(s: String, y: float, c: Color) -> void:
	var size := Game.fit_size(Game.bold, s, 42, 30, 360)
	if Game.bold.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= 360:
		tx(Game.bold, 1344, y, s, size, c)
		return
	size = Game.fit_size(Game.bold, s, 25, 22, 690)
	var cut := 1
	for k in range(1, s.length() + 1):
		if Game.bold.get_string_size(s.left(k), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > 360:
			break
		cut = k
	var sp := s.rfind(" ", cut)
	if sp > cut / 2:
		cut = sp
	tx(Game.bold, 1344, y - 19, s.left(cut).strip_edges(), size, c)
	tx(Game.bold, 1344, y + 7, Game.fit(Game.bold, s.substr(cut).strip_edges(), size, 360), size, c)

## Le joueur, en haut à droite : son niveau, son nom s'il est connecté.
func _draw_who() -> void:
	var l: Array = PRO.level(Game.prog.xp)
	var j: Dictionary = Reseau.joueur
	var nm: String = j.get("pseudo", "") if Reseau.connected() else Game.t("Se connecter") if Reseau.open() else ""
	BLASON.draw(self, Vector2(1794, 104), 36, int(j.get("embleme", 2)), BLASON.col(j.get("c1", "ff7a3d")), BLASON.col(j.get("c2", "5fe6d2")))
	tx(Game.bold, 1740, 100, nm, 32, CHALK, HORIZONTAL_ALIGNMENT_RIGHT)
	tx(Game.light, 1740, 132, Game.t("Niveau %d") % l[0], 24, fade(CHALK, 0.85), HORIZONTAL_ALIGNMENT_RIGHT)
	draw_rect(Rect2(1540, 144, 200, 5), fade(CHALK, 0.25))
	draw_rect(Rect2(1540, 144, 200.0 * l[1] / l[2], 5), GOLD)
	hot.append({"r": Rect2(1430, 60, 410, 96), "f": online.bind({"tab": "profil"})})

func _draw_right(s: Dictionary) -> void:
	_draw_who()
	var sp: float = Game.opt.rate / 100.0
	var hard := pow(sp, 0.92)     # les étoiles suivent la densité
	var n: int = s.order.size()
	var first := clampi(diff - 1, 0, maxi(0, n - 3))
	tx(Game.light, 1340, 214, Game.t("Difficulté"), 26, fade(CHALK, 0.8))
	tx(Game.light, 1830, 214, Game.t("‹ › %d sur %d") % [diff + 1, n], 24, fade(CHALK, 0.8), HORIZONTAL_ALIGNMENT_RIGHT)
	for q in mini(3, n):
		var d := first + q
		var y := 280.0 + q * 74.0
		var on := d == diff
		var r := Rect2(1316, y - 47, 538, 66)
		var c := INK if on else CHALK
		if on:
			pill(r, ray())
		elif r.has_point(_mouse()):
			pill(r, fade(CHALK, 0.12))
		var f: Font = Game.bold if on else Game.light
		var nm := Game.diff_name(sel, d)
		if s.order[d] == "facile" and not s.gates.is_empty():
			tx(mid if on else Game.light, 1344, y + 13, Game.t("impossible de perdre"), 21, fade(c, 0.9))
			tx(f, 1344, y - 12, nm, 36, c)
		elif on:
			_draw_name(nm, y, c)
		else:
			var z := Game.fit_size(f, nm, 34, 26, 370)
			tx(f, 1344, y - 2, Game.fit(f, nm, z, 370), z, c)
		var moon := Game.moon_star(sel, d)
		tx(Game.bold, 1828, y - (10 if moon > 0.0 else 1), "★ " + ("%.1f" % (s.stats[s.order[d]].star * hard)).replace(".", Game.dot()), 34 if on else 30, c if on or sp == 1.0 else GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
		if moon > 0.0:     # l'autre côté est plus fourni : autant le savoir avant d'appuyer sur Espace
			tx(mid if on else Game.light, 1828, y + 12, Game.t("Lune ") + ("%.1f" % (moon * hard)).replace(".", Game.dot()), 21, fade(c, 0.9), HORIZONTAL_ALIGNMENT_RIGHT)
		hot.append({"r": r, "f": set_diff.bind(d)})
	# les chiffres de la carte, à la vitesse choisie
	var st: Dictionary = s.stats[s.order[diff]]
	var vals := [["Durée", "%d:%02d" % [int(s.duration / sp) / 60, int(s.duration / sp) % 60]], ["BPM", Game.bpm_text(s.bpm * sp)], ["Notes", str(int(st.n))], ["Par seconde", ("%.1f" % (st.nps * sp)).replace(".", Game.dot())]]
	for k in 4:
		var x: float = 1340 + [0, 118, 262, 370][k]
		tx(Game.light, x, 502, Game.t(vals[k][0]), 22, fade(CHALK, 0.75))
		tx(Game.bold, x, 538, vals[k][1], Game.fit_size(Game.bold, vals[k][1], 32, 22, 130), CHALK if sp == 1.0 or k == 2 else GOLD)
	draw_rect(Rect2(1340, 564, 490, 2), fade(CHALK, 0.22))
	var b := Game.best(sel, diff)
	var best_pp := Game.t("%d pp au mieux") % roundi(Game.pp(maxf(Game.star_of(sel, diff), Game.moon_star(sel, diff)), 100.0, true, Game.opt.mods, Game.opt.rate, 1.0)) if Game.gives_pp(sel, diff) and not Game.opt.auto else ""
	if b.is_empty():
		tx(Game.light, 1340, 616, Game.t("Pas encore de record"), 28, fade(CHALK, 0.8))
		if best_pp != "":
			tx(Game.bold, 1830, 616, best_pp, 26, fade(CHALK, 0.9), HORIZONTAL_ALIGNMENT_RIGHT)
	else:
		var old := Game.outdated(sel, b, diff)
		tx(Game.light, 1340, 612, (Game.t("Ancienne carte") if s.kind == "perso" else Game.t("Ancien barème")) if old else Game.t("Record"), 26, fade(CHALK, 0.8))
		var sc := Game.thousands(int(b.score))
		tx(Game.bold, 1830, 616, sc, 42, CHALK, HORIZONTAL_ALIGNMENT_RIGHT)
		badge(Vector2(1830 - Game.bold.get_string_size(sc, HORIZONTAL_ALIGNMENT_LEFT, -1, 42).x - 36, 602), b.rank, 20)
		tx(Game.bold, 1340, 650, best_pp, 24, fade(CHALK, 0.9))
		tx(Game.light, 1830, 650, Game.t("%s %%%s") % [("%.2f" % b.acc).replace(".", Game.dot()), "" if old or b.get("mods", "") == "" else ", " + b.mods], 24, fade(CHALK, 0.8), HORIZONTAL_ALIGNMENT_RIGHT)
	var m := Game.mods_text()
	var line := "%s   ×%s" % [m, ("%.2f" % Game.mod_mult()).replace(".", Game.dot())] if m != "" else ""
	if Game.opt.auto:
		line += Game.t("   Démo")
	if Game.practice > 0:
		line += Game.t("   Entraînement")
	line = line.strip_edges()
	var r := Rect2(1316, 676, 538, 54)
	pill(r, fade(GOLD if line != "" else CHALK, 0.20 if r.has_point(_mouse()) else 0.10))
	tx(Game.light, 1344, 712, Game.t("Modificateurs"), 25, fade(CHALK, 0.85))
	tx(Game.bold, 1828, 712, Game.fit(Game.bold, line, 27, 300) if line != "" else Game.t("aucun"), 27, GOLD if line != "" else fade(CHALK, 0.85), HORIZONTAL_ALIGNMENT_RIGHT)
	hot.append({"r": r, "f": _open.bind(3)})

## Tableau posé sur la frontière : l'intitulé au jour, la valeur à la nuit, l'astre en curseur.
func _table(names: Array, vals: Array, size: int) -> void:
	for i in names.size():
		var on := i == row
		var f: Font = Game.bold if on else Game.light
		_side(false)
		tx(Game.bold if on else mid, 880, row_y(i), Game.t(names[i]), size, soft(0.0 if on else 0.2), HORIZONTAL_ALIGNMENT_RIGHT)
		_side(true)
		tx(f if not on else Game.bold, 1040, row_y(i), vals[i], size, ray() if on else fade(CHALK, 0.78))

func _draw_settings() -> void:
	tx(Game.bold, 90, 150, Game.t("Réglages"), 84, INK)
	for i in ROWS.size():
		var y := row_y(i)
		var on := i == row
		_side(false)
		if on:
			pill(Rect2(300, y - 39, 600, 54), fade(INK, 0.10))
		if GROUPS.has(i):
			tx(Game.bold, 90, y, Game.t(GROUPS[i]), 40, INK)
			if i > 0:
				draw_rect(Rect2(90, y - 46, 830, 2), fade(INK, 0.18))
		tx(Game.bold if on else mid, 880, y, Game.t(ROWS[i]), 33, soft(0.0 if on else 0.12), HORIZONTAL_ALIGNMENT_RIGHT)
		hot.append({"r": Rect2(300, y - 40, 600, 56), "f": func(): row = i, "row": i})
		_side(true)
		if GROUPS.has(i) and i > 0:
			draw_rect(Rect2(1000, y - 46, 830, 2), fade(CHALK, 0.15))
		if SLIDE.has(i):
			var q: Array = SLIDE[i]
			var k: float = float(Game.opt[q[0]] - q[1]) / (q[2] - q[1])
			pill(Rect2(1040, y - 15, 300, 8), fade(CHALK, 0.25))
			var o := 150.0 if i == 3 else 0.0     # le décalage part du milieu
			pill(Rect2(1040 + minf(o, 300 * k), y - 15, maxf(absf(300 * k - o), 8), 8), ray())
			draw_circle(Vector2(1040 + 300 * k, y - 11), 14 if on else 10, ray() if on else CHALK, true, -1, true)
			hot.append({"r": Rect2(1024, y - 36, 332, 50), "f": slide.bind(i), "row": i})
			chip(1376, y, "‹", false, func(): row = i; change(i, -1), true, 26)
			tx(Game.bold, 1424, y, value(i), 33, ray() if on else CHALK)
			chip(1424 + (130 if i == 3 else 52), y, "›", false, func(): row = i; change(i, 1), true, 26)
		elif PICK.has(i):
			var x := 1040.0
			for k in 2:
				x += chip(x, y, Game.t(PICK[i][k + 1]), Game.opt[PICK[i][0]] == k, func(): row = i; if Game.opt[PICK[i][0]] != k: change(i, 1), true, 27) + 12.0
		else:
			var w := chip(1040, y, Game.t("Changer") if i == 2 else value(i), false, func(): row = i; change(i, 1), true, 27)
			if i == 2:
				tx(Game.bold, 1056 + w, y, value(i), 33, ray() if on else CHALK)
		hot.append({"r": Rect2(1020, y - 40, 800, 56), "f": func(): row = i, "row": i})
	both(Game.light, Vector2(960, 962), Game.t(HELP[row]) if real - status_t > 5.0 else "", 27)
	_foot([[Game.t("Échap retour"), _open.bind(main.menu_at)]], [[Game.t("Flèches choisir et modifier"), Callable()]])

func _draw_keys() -> void:
	tx(Game.bold, 90, 150, Game.t("Touches"), 84, INK)
	var vals := []
	for i in 6:
		vals.append(Game.t("Appuie sur une touche") if waiting == i else Game.key_label(i))
		hot.append({"r": Rect2(300, row_y(i) - 60, 1320, 90), "f": func(): row = i; waiting = i, "row": i})
	_table(KEYROWS, vals, 50)
	_foot([[Game.t("Échap retour"), _open.bind(1)], [Game.t("Flèches choisir"), Callable()]], [[Game.t("Entrée modifier"), func(): waiting = row]])

func _draw_import() -> void:
	tx(Game.bold, 90, 150, Game.t("Importer"), 84, INK)
	for q in [[290, Game.t("Cartes 4 touches"), ".osz   .qp   .zip   .sm", Game.t("Notes d’origine, décor automatique")], [440, Game.t("Musique seule"), ".mp3   .ogg   .wav   .flac", Game.t("Une carte est créée pour toi")], [590, Game.t("Niveaux ÉCLIPSE"), ".eclipse", Game.t("Reçus d’un autre joueur")]]:
		tx(Game.bold, 90, q[0], q[1], 40, INK)
		tx(Game.bold, 90, q[0] + 46, q[2], 30, INK)
		tx(mid, 90, q[0] + 86, q[3], 26, soft())
	both(Game.bold, Vector2(960, 800), Game.t("Glisse tes fichiers ici"), 110)
	both(Game.light, Vector2(960, 860), Game.t("n’importe où dans la fenêtre"), 30)
	_side(true)
	for i in LINKS.size():
		var y := 290.0 + i * 74
		var on := i == row
		var f: Font = Game.bold if on else Game.light
		tx(f, 1300, y, Game.fit(f, Game.t(LINKS[i][0]), 36, 540), 36, ray() if on else fade(CHALK, 0.78))
		if on:
			draw_circle(Vector2(1276, y - 12), 9, ray())
		hot.append({"r": Rect2(1270, y - 48, 580, 70), "f": func(): row = i; open_link(i), "row": i})
	_foot([[Game.t("Échap retour"), _open.bind(main.menu_at)], [Game.t("Flèches choisir"), Callable()]], [[Game.t("Entrée ouvrir"), func(): open_link(row)]])

# ------------------------------------------------ modificateurs
func _draw_mods() -> void:
	tx(Game.bold, 90, 150, Game.t("Soleil"), 84, INK)
	tx(mid, 92, 196, Game.t("Allège la partie, baisse le score"), 26, soft())
	for j in SUN.size():
		_mod(SUN[j], Vector2(134, 300 + j * 132), false)
	_side(true)
	tx(Game.bold, 1330, 150, Game.t("Lune"), 84, CHALK)
	tx(Game.light, 1332, 196, Game.t("Corse la partie, monte le score"), 26, fade(CHALK, 0.8))
	for j in MOON.size():
		_mod(MOON[j], Vector2(1374, 300 + j * 132), true)
	draw_set_transform(Vector2.ZERO)
	# vitesse : une planète sur son cadran, le tempo normal pile sur la frontière
	for i in 17:
		var v := 0.7 + i * 0.05
		var a := _dial_angle(v)
		var c := CHALK if a > 0.001 else INK
		var main_tick: bool = i in [0, 1, 6, 11, 16]
		draw_line(_at(rad + 62, a), _at(rad + (84 if main_tick else 74), a), c, 4.0 if main_tick else 2.0, true)
	var pl := _at(rad + 73, dial)
	draw_circle(pl, 25.0 if row == 0 else 19.0, CHALK if dial < 0.02 else INK)
	draw_circle(pl, 19.0 if row == 0 else 15.0, INK if dial < -0.02 else GOLD)
	var lab: String = ("%.2f" % (Game.opt.rate / 100.0)).replace(".", Game.dot()) + {150: "  DT", 75: "  HT"}.get(int(Game.opt.rate), "")
	both(Game.bold, _at(rad + 134 + 26 * absf(sin(dial)), dial) + Vector2(0, 11), "‹ %s ›" % lab if row == 0 else lab, 32)
	hot.append({"r": Rect2(700, 60, 260, 485), "f": func(): row = 0; change_mod(0, -1)})
	hot.append({"r": Rect2(960, 60, 260, 485), "f": func(): row = 0; change_mod(0, 1)})
	both(Game.bold if row == 12 or Game.opt.rate != 100 else Game.light, Vector2(960, 584), "‹ %s ›" % Game.pitch_text() if row == 12 else Game.pitch_text(), 34)
	hot.append({"r": Rect2(720, 548, 480, 56), "f": toggle_pitch, "row": 12})
	both(Game.bold, Vector2(960, 744), "×" + ("%.2f" % Game.mod_mult()).replace(".", Game.dot()), 170)
	both(Game.light, Vector2(960, 794), Game.t("multiplicateur de score"), 28)
	for q in [[8, 830.0, Game.t("Miroir"), INK], [9, 1090.0, Game.t("Aléatoire"), CHALK]]:
		_medal(q[0], Vector2(q[1], 872), 38, q[0] == 9)
		draw_string(Game.bold, Vector2(q[1] - 150, 950), q[2], HORIZONTAL_ALIGNMENT_CENTER, 300, 30, q[3])
		hot.append({"r": Rect2(q[1] - 100, 825, 200, 140), "f": func(): row = q[0]; change_mod(q[0], 1), "row": q[0]})
	_foot([[Game.t("Échap retour"), _open.bind(0)], [Game.t("Flèches choisir"), Callable()]], [["P pitch", toggle_pitch], [Game.t("Entrée activer"), func(): change_mod(row, 1)]])

func _mod(i: int, at: Vector2, night: bool) -> void:
	var c := CHALK if night else INK
	_medal(i, at, 44, night)
	var nm := Game.t("Entraînement")
	var info := section_name(Game.practice)
	var mu := ""
	if i == 11:
		info = "‹ %s ›" % Game.fit(Game.light, info, 24, 380) if row == 11 else Game.fit(Game.light, info, 24, 400)
	else:
		var q: Array = Game.MODS[i - 1]
		nm = Game.t(q[1])
		info = Game.t(SHORT[q[0]])
		mu = "" if q[3] == 1.0 else "×" + ("%.2f" % q[3]).replace(".", Game.dot()).trim_suffix("0")
	tx(Game.bold, at.x + 68, at.y + 2, nm, 40, c)
	tx(Game.light if night else mid, at.x + 68, at.y + 36, info, 24, fade(c, 0.8) if night else soft())
	tx(Game.bold, at.x + 456, at.y + 2, mu, 32, c.lerp(GOLD, glow[i]) if night else c, HORIZONTAL_ALIGNMENT_RIGHT)
	hot.append({"r": Rect2(at.x - 56, at.y - 58, 530, 118), "f": func(): row = i; change_mod(i, 1), "row": i})

## Médaillon : cercle vide au repos, plein quand il est actif, une lune en orbite sous le curseur.
func _medal(i: int, at: Vector2, r: float, night: bool) -> void:
	var c := CHALK if night else INK
	var g: float = glow[i]
	draw_circle(at, r, c, false, 3.0, true)
	if g > 0.01:
		draw_circle(at, r * ease(g, 0.4), c)
	if row == i:
		draw_circle(at, r + 11, fade(c, 0.45), false, 2.0, true)
		draw_circle(at + Vector2.from_angle(real * 2.6) * (r + 11), 7, c)
	var back := (Color("0b0d1a") if night else day()).lerp(c, 0.0)
	_glyph(i, at, r * 0.55, c.lerp(back, g), back.lerp(c, g))

func _glyph(i: int, p: Vector2, r: float, c: Color, back: Color) -> void:
	match i:
		1: # grand soleil tranquille
			draw_circle(p, r, c)
		2: # astre retenu par l'horizon
			draw_circle(p - Vector2(0, r * 0.3), r * 0.6, c)
			draw_arc(p - Vector2(0, r * 0.3), r * 1.1, PI * 0.15, PI * 0.85, 24, c, 5.0, true)
		3: # cible étroite
			draw_circle(p, r * 0.32, c)
			for k in 4:
				var u := Vector2.from_angle(k * PI / 2)
				draw_line(p + u * r * 0.62, p + u * r * 1.15, c, 5.0)
		4, 5: # bandes qui s'effacent, ou qui apparaissent
			for k in 4:
				var h := r * (0.42 - 0.11 * k)
				var y := -r + k * r * 0.56 if i == 4 else r - k * r * 0.56 - h
				draw_rect(Rect2(p + Vector2(-r * 0.8, y), Vector2(r * 1.6, h)), c)
		6: # faisceau
			draw_colored_polygon(PackedVector2Array([p + Vector2(-r * 0.2, -r), p + Vector2(r * 0.2, -r), p + Vector2(r, r * 0.8), p + Vector2(-r, r * 0.8)]), c)
		7: # astre fendu
			draw_circle(p, r, c)
			draw_polyline(PackedVector2Array([p + Vector2(r * 0.25, -r * 1.1), p + Vector2(-r * 0.2, -r * 0.1), p + Vector2(r * 0.25, r * 0.1), p + Vector2(-r * 0.2, r * 1.1)]), back, 6.0)
		8: # deux moitiés face à face
			for k in [-1.0, 1.0]:
				var pts := PackedVector2Array()
				for q in 17:
					pts.append(p + Vector2(k * (r * 0.16 + sin(PI * q / 16.0) * r * 0.85), -cos(PI * q / 16.0) * r))
				draw_colored_polygon(pts, c)
		9: # astres éparpillés
			for q in [Vector2(-0.65, -0.5), Vector2(0.5, -0.7), Vector2(-0.05, 0.1), Vector2(0.7, 0.5), Vector2(-0.6, 0.72)]:
				draw_circle(p + q * r, r * 0.23, c)
		10: # lecture
			draw_colored_polygon(PackedVector2Array([p + Vector2(-r * 0.6, -r * 0.85), p + Vector2(r * 0.95, 0), p + Vector2(-r * 0.6, r * 0.85)]), c)
		11: # orbite en boucle
			draw_circle(p, r * 0.8, c, false, 5.0, true)
			draw_circle(p + Vector2(r * 0.8, 0), r * 0.32, c)

func _draw_calib() -> void:
	tx(Game.bold, 90, 150, Game.t("Calibrage"), 84, INK)
	tx(mid, 92, 200, Game.t("Ferme les yeux et tape une touche sur chaque clic."), 28, INK)
	# la frontière est l'instant exact du clic : tôt côté jour, tard côté nuit
	for i in taps.size():
		var x := clampf(taps[i] / 0.2, -1, 1) * 420.0
		draw_circle(Vector2(960 + x, 500 + i * 12), 8, fade(INK if x < 0 else ray(), 0.35 if i < 4 else 1.0))
	tx(Game.bold, 480, 620, Game.t("tôt"), 40, INK, HORIZONTAL_ALIGNMENT_RIGHT)
	tx(Game.bold, 1440, 620, Game.t("tard"), 40, CHALK)
	both(Game.bold, Vector2(960, 890), "%d / 20" % taps.size(), 150)
	_foot([[Game.t("Échap annuler"), _open.bind(1)]], [[Game.t("N’importe quelle touche"), Callable()]])
