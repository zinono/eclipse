extends Node
## Réglages, scores et ressources partagés.
const SAVE := "user://eclipse.json"
const SONG_IDS := ["heure_doree", "maree_de_minuit", "totalite"]
const DIFFS := ["facile", "normal", "difficile"]
const DIFF_NAMES := ["Facile", "Normal", "Difficile"]
const OLD_KEYS := [[KEY_D, KEY_F, KEY_J, KEY_K], [KEY_S, KEY_D, KEY_K, KEY_L], [KEY_LEFT, KEY_DOWN, KEY_UP, KEY_RIGHT]]
## [code, nom, effet, multiplicateur de score]
const MODS := [
	["EZ", "Facile", "frappes plus larges, dégâts divisés par deux", 0.5],
	["NF", "Sans échec", "impossible de perdre", 0.5],
	["HR", "Hard Rock", "frappes 30 % plus strictes, dégâts accrus", 1.15],
	["HD", "Caché", "les notes s’effacent avant d’arriver", 1.1],
	["FI", "Apparition", "les notes n’apparaissent qu’au dernier moment", 1.1],
	["FL", "Lampe", "seul le bas de la piste est éclairé", 1.2],
	["SD", "Mort subite", "la première erreur termine la partie", 1.0],
	["MR", "Miroir", "voies inversées", 1.0],
	["RD", "Aléatoire", "voies mélangées", 1.0],
	["AT", "Démo", "le jeu joue seul, sans enregistrer de score", 1.0]]
const EXCLUDES := {"EZ": ["HR"], "HR": ["EZ"], "HD": ["FI"], "FI": ["HD"], "NF": ["SD"], "SD": ["NF"]}
const SORTS := ["Titre", "Récents", "Difficulté", "BPM", "Record"]
const ANGLAIS := preload("res://scripts/anglais.gd")
const VITESSE_MAX := 20
const BAREME := 3            # version du calcul des scores

var opt := {"speed": 6, "offset": 0, "music": 8, "hits": 5, "fx": 1, "motion": 1, "track": 0, "full": 0, "menu_music": 1, "discord": 1, "hud": {"0": {}, "1": {}, "v": 2}, "lang": 0, "auteur": "", "aide": 0, "tuto": 0, "rate": 100, "pitch": 7, "pitch_v": 1, "sort": 0, "mods": [], "binds": [KEY_D, KEY_F, KEY_J, KEY_K, KEY_SPACE, KEY_ENTER], "auto": false}
var song_offsets := {}
var practice := 0
var held := {}               # réglages mis de côté pendant un essai depuis l'éditeur
var scores := {}
var prog: Dictionary = load("res://scripts/progres.gd").empty()     # expérience et succès
var songs: Array = []
var last_song := 0
var last_diff := 1
var bold: Font
var light: Font

func _ready() -> void:
	bold = _font(700)
	light = _font(400)
	load_library()
	if not FileAccess.file_exists(SAVE):
		opt.lang = 0 if OS.get_locale_language() == "fr" else 1     # premier lancement : langue de Windows
		last_diff = 0     # et on commence en Facile
	else:
		var d = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
		if d is Dictionary:
			for k in d.get("opt", {}):
				if k == "keys" and not d.opt.has("binds"):
					for i in 4:
						opt.binds[i] = OLD_KEYS[clampi(int(d.opt[k]), 0, 2)][i]
				elif k == "binds" and d.opt[k] is Array and d.opt[k].size() == 6:
					opt.binds = d.opt[k].map(func(x): return int(x))
				elif k == "nofail" and d.opt[k]:
					opt.mods.append("NF")
				elif k == "mods" and d.opt[k] is Array:
					opt.mods = d.opt[k].filter(func(x): return x != "AT")
				elif k == "hud":
					_read_hud(d.opt[k])
				elif opt.has(k) and not opt[k] is Array:
					opt[k] = str(d.opt[k]) if opt[k] is String else (bool(d.opt[k]) if opt[k] is bool else int(d.opt[k]))
			if int(d.get("opt", {}).get("board", 1)) == 0:     # classement masqué dans la 2.3
				for k in ["0", "1"]:
					var q := hud_of("classement", int(k))
					q[3] = 0
					opt.hud[k]["classement"] = q
			if not d.get("opt", {}).has("pitch_v"):
				opt.pitch = PITCH_LINKED     # anciens réglages : le pitch suit désormais la vitesse
			song_offsets = d.get("song_offsets", {})
			scores = d.get("scores", {})
			var pr = d.get("prog")
			if pr is Dictionary:
				for k in prog:
					if pr.has(k):
						prog[k] = int(pr[k]) if prog[k] is int else pr[k] if typeof(pr[k]) == typeof(prog[k]) else prog[k]
			var la = d.get("last")
			if la is Array and la.size() == 2 and index_of(str(la[0])) >= 0:
				last_song = index_of(str(la[0]))
				last_diff = clampi(int(la[1]), 0, songs[last_song].order.size() - 1)
	opt.auto = false

const NATIVE_COLORS := {"heure_doree": ["ff7a3d", "5fe6d2"], "maree_de_minuit": ["ff5c9a", "4db8ff"], "totalite": ["ff4a3d", "b79bff"]}

func load_library() -> void:
	songs.clear()
	for id in SONG_IDS:
		var s: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://charts/%s.json" % id))
		s.kind = "original"
		s.order = DIFFS.duplicate()
		s.colors = NATIVE_COLORS[id]
		s.beats = []
		var t := 0.0
		while t < s.duration:
			s.beats.append(t)
			t += 60.0 / s.bpm
		_stats(s)
		songs.append(s)
	var mine := []
	for d in DirAccess.get_directories_at("user://morceaux") if DirAccess.dir_exists_absolute("user://morceaux") else []:
		var p := "user://morceaux/%s/song.json" % d
		if FileAccess.file_exists(p):
			var s = JSON.parse_string(FileAccess.get_file_as_string(p))
			if s is Dictionary and str(s.get("base", "")) != "" and not str(s.base) in SONG_IDS:
				continue     # copie d'un morceau retiré du jeu : sa musique n'existe plus, le fichier reste sur le disque
			if s is Dictionary and s.has("order") and (s.has("charts") or s.has("stats")):
				if not s.has("stats"):
					_stats(s)
				elif s.get("kind", "") == "perso" and not s.get("gates", []).is_empty() and s.stats.values().any(func(q): return not q.has("lune")):
					var nf := "user://morceaux/%s/notes.json" % d     # niveau d'avant la 2.5
					var c = s.get("charts", JSON.parse_string(FileAccess.get_file_as_string(nf)) if FileAccess.file_exists(nf) else null)
					for k in c if c is Dictionary else {}:
						if s.stats.has(k):
							s.stats[k].lune = difficulty(c[k].get("lune", [])).star
				mine.append(s)
	mine.sort_custom(func(a, b): return a.title.naturalnocasecmp_to(b.title) < 0)
	songs.append_array(mine)
	_label_twins()
	last_song = clampi(last_song, 0, songs.size() - 1)

## Deux morceaux de même titre (versions accélérées, autres auteurs) restent distinguables.
func _label_twins() -> void:
	var seen := {}
	for s in songs:
		seen[s.title] = seen.get(s.title, []) + [s]
	for k in seen:
		if seen[k].size() > 1:
			var bpms := {}
			for s in seen[k]:
				bpms[bpm_text(s.bpm)] = bpms.get(bpm_text(s.bpm), 0) + 1
			for s in seen[k]:
				s.title = "%s (%s BPM%s)" % [k, bpm_text(s.bpm), (", " + s.get("mapper", "")) if bpms[bpm_text(s.bpm)] > 1 and s.get("mapper", "") != "" else ""]

func _stats(s: Dictionary) -> void:
	s.stats = {}
	for k in s.order:
		s.stats[k] = difficulty(s.charts[k].soleil)
		s.stats[k].lune = difficulty(s.charts[k].lune).star if not s.gates.is_empty() else 0.0

## Nombre de notes, notes par seconde en pointe et étoiles (densité soutenue, répétitions de voie, accords).
static func difficulty(c: Array) -> Dictionary:
	if c.is_empty():
		return {"n": 0, "nps": 0.0, "star": 0.0}
	var w := {}
	var last := [-9.0, -9.0, -9.0, -9.0]
	var prev := -9.0
	for n in c:
		var k := int(n[0] / 4.0)
		var v := 1.0
		if n[0] - last[n[1]] < 0.22:
			v += 0.35
		if absf(n[0] - prev) < 0.005:
			v *= 0.8
		if n[2] > 0.0:
			v += 0.25
		last[n[1]] = n[0]
		prev = n[0]
		w[k] = w.get(k, 0.0) + v
	var a: Array = w.values()
	a.sort()
	var top: float = a[int((a.size() - 1) * 0.92)] / 4.0
	var mid: float = a[a.size() / 2] / 4.0
	return {"n": c.size(), "nps": top, "star": 0.52 * pow(top * 0.75 + mid * 0.25, 0.92)}

## Les notes des morceaux importés ne sont lues qu'au moment de jouer.
func ensure(i: int) -> void:
	var s: Dictionary = songs[i]
	if not s.has("charts"):
		s.charts = JSON.parse_string(FileAccess.get_file_as_string("user://morceaux/%s/notes.json" % s.id))

func mod(id: String) -> bool:
	return opt.auto if id == "AT" else id in opt.mods

func toggle_mod(id: String) -> void:
	if id == "AT":
		opt.auto = not opt.auto
	elif id in opt.mods:
		opt.mods.erase(id)
	else:
		for x in EXCLUDES.get(id, []):
			opt.mods.erase(x)
		opt.mods.append(id)
	save()

func rate_mult() -> float:
	var r: float = opt.rate / 100.0
	return 1.0 + (r - 1.0) * 0.5 if r >= 1.0 else maxf(0.2, 1.0 - (1.0 - r) * 2.0)

func mod_mult() -> float:
	var m := rate_mult()
	for q in MODS:
		if mod(q[0]):
			m *= q[3]
	return m

const PITCH_LINKED := 7
## Comment jouer la vitesse choisie : [étirement du son, lecture accélérée]. Leur produit est la vitesse.
func speed_plan() -> Array:
	var r: float = opt.rate / 100.0
	if opt.rate == 100:
		return [1.0, 1.0]
	if opt.pitch == PITCH_LINKED:
		return [1.0, r]
	var p := pow(2.0, opt.pitch / 12.0)
	return [r / p, p] if absf(r / p - 1.0) > 0.004 else [1.0, r]

## Texte dans la langue choisie, à partir du français.
func t(s: String) -> String:
	return ANGLAIS.EN.get(s, s) if opt.lang == 1 else s

## Virgule ou point décimal.
## Nombre accordé : nb(1, "%d partie", "%d parties").
func nb(n: int, one: String, many: String) -> String:
	return t(one if n == 1 or (n == 0 and opt.lang == 0) else many) % n

func dot() -> String:
	return "." if opt.lang == 1 else ","

func pitch_text() -> String:
	if opt.pitch == PITCH_LINKED:
		return t("Pitch : suit la vitesse")
	if opt.pitch == 0:
		return t("Pitch : d’origine")
	return (t("Pitch : %+d demi-tons") if absi(opt.pitch) > 1 else t("Pitch : %+d demi-ton")) % opt.pitch

func mods_text() -> String:
	var o := []
	if opt.rate == 150:
		o.append("DT")
	elif opt.rate == 75:
		o.append("HT")
	elif opt.rate != 100:
		o.append(("%.2f" % (opt.rate / 100.0)).replace(".", dot()) + "x")
	for q in MODS:
		if mod(q[0]) and q[0] != "AT":
			o.append(q[0])
	return " ".join(o)

func key_label(i: int) -> String:
	var c: int = opt.binds[i]
	var n: String = {KEY_SPACE: t("Espace"), KEY_ENTER: t("Entrée"), KEY_LEFT: "←", KEY_RIGHT: "→", KEY_UP: "↑", KEY_DOWN: "↓", KEY_SHIFT: t("Maj"), KEY_CTRL: "Ctrl", KEY_BACKSPACE: t("Retour"), KEY_TAB: "Tab"}.get(c, "")
	if n != "":
		return n
	var l := DisplayServer.keyboard_get_label_from_physical(c) if DisplayServer.get_name() != "headless" else c
	return OS.get_keycode_string(l if l != 0 else c)

func offset_of(id: String) -> int:
	return int(opt.offset) + int(song_offsets.get(id, 0))

func shift_song_offset(id: String, d: int) -> void:
	song_offsets[id] = clampi(int(song_offsets.get(id, 0)) + d, -300, 300)
	save()

func index_of(id: String) -> int:
	for i in songs.size():
		if songs[i].id == id:
			return i
	return -1

func diff_name(song: int, d: int) -> String:
	var k: String = songs[song].order[d]
	return t(DIFF_NAMES[DIFFS.find(k)]) if k in DIFFS else k

func stream_of(s: Dictionary) -> AudioStream:
	var p := "user://morceaux/%s/%s" % [s.id, s.audio]
	return Importer.decode(p.get_extension(), FileAccess.get_file_as_bytes(p))

func remove_song(i: int) -> void:
	if songs[i].kind != "original":
		OS.move_to_trash(ProjectSettings.globalize_path("user://morceaux/" + songs[i].id))
		load_library()

## Plus grande taille, entre deux bornes, à laquelle le texte tient.
func fit_size(f: Font, s: String, most: int, least: int, w: float) -> int:
	while most > least and f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, most).x > w:
		most -= 2
	return most

func fit(f: Font, s: String, size: int, w: float) -> String:
	if f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= w:
		return s
	while s.length() > 1 and f.get_string_size(s + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > w:
		s = s.left(-1)
	return s.strip_edges() + "…"

## Rangs : du meilleur au moins bon, avec leur seuil et leur couleur.
const RANKS := [["S", 96.0, "ffce4a"], ["A", 90.0, "5fdc7f"], ["B", 80.0, "56aefc"], ["C", 70.0, "c58bff"], ["D", 0.0, "ff6472"]]

func rank_of(acc: float) -> String:
	for q in RANKS:
		if acc >= q[1]:
			return q[0]
	return "D"

func rank_color(r: String) -> Color:
	for q in RANKS:
		if q[0] == r:
			return Color(q[2])
	return Color("fff1df")

## Points d'une partie, comme les compte le serveur (`valeur` dans serveur/src/scores.js).
func pp(star: float, acc: float, full: bool, mods: Array, rate: int, bright := 0.0) -> float:
	star *= pow(rate / 100.0, 0.92)
	if acc < 70.0 or star <= 0.0 or "AT" in mods:
		return 0.0
	var m := 1.0
	for q in MODS:
		if q[0] in mods:
			m *= q[3]
	return 12.0 * pow(minf(star, 12.0), 1.9) * pow((acc - 60.0) / 40.0, 2.0) * minf(1.5, m) * (1.05 if full else 1.0) * (1.0 + 0.1 * bright)

## Seules les cartes du jeu et de la communauté donnent des points.
func gives_pp(song: int, diff: int) -> bool:
	var s: Dictionary = songs[song]
	return s.kind == "original" or (s.kind == "perso" and s.get("enligne", false))

func star_of(song: int, diff: int) -> float:
	return songs[song].stats[songs[song].order[diff]].star

## Étoiles du côté Lune, 0 si on ne peut pas y aller.
func moon_star(song: int, diff: int) -> float:
	return float(songs[song].stats[songs[song].order[diff]].get("lune", 0.0))

## Étoiles du chemin suivi, `share` étant la part des frappes côté Lune (`chemin` dans serveur/src/jeu.js).
func star_path(song: int, diff: int, share: float) -> float:
	var a := star_of(song, diff)
	var b := moon_star(song, diff)
	return pow(lerpf(pow(a, 1.9), pow(b, 1.9), share), 1.0 / 1.9) if b > 0.0 and share > 0.0 else a

## pp d'une partie finie.
func pp_of(r: Dictionary) -> float:
	var n: int = maxi(1, r.counts[0] + r.counts[1] + r.counts[2] + r.counts[3])
	return pp(star_path(r.song, r.diff, r.moon / 100.0), snappedf(r.acc, 0.01), r.counts[3] == 0 and r.combo == n, r.modlist, r.rate, float(r.get("eclats", 0)) / n)

## Secondes entre l'apparition d'une note et sa frappe.
func approach_of(speed: int) -> float:
	return 2.5 - speed * 0.16 if speed <= 12 else 0.58 - (speed - 12) * 0.035

## Éléments du HUD : nom, taille, coin haut gauche en Spectacle puis en Lecture. Les tailles sont celles du texte à 100 %.
const HUD := {
	"score": ["Score", Vector2(400, 66), Vector2(1450, 60), Vector2(1450, 60)],
	"precis": ["Précision et rang", Vector2(230, 42), Vector2(1620, 128), Vector2(1620, 128)],
	"pp": ["pp", Vector2(230, 74), Vector2(1620, 172), Vector2(1620, 172)],
	"mult": ["Multiplicateur", Vector2(160, 50), Vector2(1690, 246), Vector2(1690, 246)],
	"titre": ["Titre", Vector2(640, 122), Vector2(70, 60), Vector2(70, 60)],
	"combo": ["Combo", Vector2(320, 112), Vector2(800, 344), Vector2(340, 504)],
	"jugement": ["Jugement", Vector2(320, 52), Vector2(800, 448), Vector2(800, 984)],
	"lune": ["Réserve de Lune", Vector2(130, 134), Vector2(1296, 560), Vector2(1262, 470)],
	"message": ["Messages", Vector2(440, 84), Vector2(740, 166), Vector2(220, 380)],
	"classement": ["Classement", Vector2(372, 218), Vector2(64, 712), Vector2(64, 712)],
	"ecart": ["Barre d’écart", Vector2(512, 26), Vector2(704, 1050), Vector2(704, 1046)],
}

## Place d'un élément : [x, y, taille, visible], pour la piste donnée ou la piste en cours.
func hud_of(id: String, track := -1) -> Array:
	track = int(opt.track) if track < 0 else track
	var d: Vector2 = HUD[id][2 + track]
	return opt.hud[str(track)].get(id, [d.x, d.y, 1.0, 1]).duplicate()

func _read_hud(d) -> void:
	for k in ["0", "1"]:
		var m = d.get(k) if d is Dictionary else null
		for id in m if m is Dictionary else {}:
			var q = m[id]
			if HUD.has(id) and q is Array and q.size() == 4 and q.all(func(v): return (v is float or v is int) and is_finite(v)):
				opt.hud[k][id] = [clampf(q[0], 0, 1900), clampf(q[1], 0, 1070), clampf(q[2], 0.5, 2.0), int(q[3] > 0)]
		if d is Dictionary and int(d.get("v", 1)) < 2:     # avant la 2.5 : jugement collé au combo, barre d'écart plus courte
			var o: Dictionary = opt.hud[k]
			if o.has("combo"):
				o["jugement"] = [o.combo[0], minf(1070.0, o.combo[1] + 104.0 * o.combo[2]), o.combo[2], o.combo[3]]
			if o.has("ecart"):
				o.ecart[0] = maxf(0.0, o.ecart[0] - 106.0 * o.ecart[2])

## Jamais joué, et l'initiation pas encore proposée.
func newcomer() -> bool:
	return opt.tuto == 0 and prog.parties == 0 and scores.is_empty()

func bpm_text(b: float) -> String:
	return ("%.1f" % b).trim_suffix(".0").replace(".", dot())

func _font(w: int) -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Bahnschrift", "DIN Alternate", "Segoe UI", "sans-serif"])
	f.font_weight = w
	return f

func save() -> void:
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f:
		var o := opt.duplicate()
		o.merge(held, true)
		f.store_string(JSON.stringify({"opt": o, "scores": scores, "song_offsets": song_offsets, "prog": prog, "last": [songs[last_song].id, last_diff]}))

## Pistes séparées d'un morceau d'origine, ou de sa copie ; vide pour une musique seule.
static func stems_of(s: Dictionary) -> String:
	return s.id if s.kind == "original" else s.get("base", "")

## Record d'un ancien calcul, ou d'une carte modifiée depuis. Le barème 3 ne change que la Lune, donc les morceaux d'origine.
func outdated(song: int, b: Dictionary, diff: int) -> bool:
	if songs[song].kind == "perso":
		return b.get("h", "") != print_of(song, diff)
	return int(b.get("v", 1)) < (BAREME if songs[song].kind == "original" else 2)

## Empreinte des notes d'une difficulté, pour les niveaux modifiables.
func print_of(song: int, diff: int) -> String:
	return songs[song].get("empreintes", {}).get(songs[song].order[diff], "")

## Empreinte d'une carte, la même chez tous les joueurs qui ont les mêmes notes.
func chart_print(song: int, diff: int) -> String:
	if print_of(song, diff) != "":
		return print_of(song, diff)
	ensure(song)
	return load("res://scripts/niveau.gd").empreinte(songs[song].charts[songs[song].order[diff]], songs[song].gates)

func best(song: int, diff: int) -> Dictionary:
	return scores.get(songs[song].id + "/" + songs[song].order[diff], {})

func submit(song: int, diff: int, r: Dictionary) -> bool:
	var b := best(song, diff)
	# un record de l'ancien barème est gardé à part : il ne se compare plus
	var old: bool = not b.is_empty() and outdated(song, b, diff)
	if b.is_empty() or old or r.score > b.score:
		var keep = b if old else b.get("ancien")
		scores[songs[song].id + "/" + songs[song].order[diff]] = {"score": r.score, "rank": r.rank, "acc": r.acc, "combo": r.combo, "mods": r.mods, "v": BAREME}
		if songs[song].kind == "perso":
			scores[songs[song].id + "/" + songs[song].order[diff]].h = print_of(song, diff)
		if keep != null:
			scores[songs[song].id + "/" + songs[song].order[diff]].ancien = keep
		save()
		return true
	return false

func thousands(n: int) -> String:
	var s := str(n)
	var o := ""
	for i in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			o += "," if opt.lang == 1 else " "
		o += s[i]
	return o
