extends "res://scripts/eclipse.gd"
## Espace en ligne : maps de la communauté, classement, scores d'une carte, compte.
## Partout pareil : une liste au jour, le détail à la nuit.
const NIVEAU := preload("res://scripts/niveau.gd")
const PRO := preload("res://scripts/progres.gd")
const BLASON := preload("res://scripts/blason.gd")
const PLAY := preload("res://scripts/play.gd")
const TABS := [["maps", "Maps"], ["classement", "Classement"], ["profil", "Profil"]]
const TRIS := [["recents", "les plus récentes"], ["aimes", "les plus aimées"], ["jouees", "les plus téléchargées"], ["faciles", "les plus faciles"], ["durs", "les plus dures"]]
const FILTRES := ["Toutes", "Sélection", "Mes préférées", "Les miennes"]
const ROW_H := 82.0
const TOP := 292.0
const SHOWN := 8
var st := {}                 # {tab, song, diff, joueur, id} à l'ouverture ; rendu à la fermeture
var tab := "maps"
var items: Array = []
var at := 0
var scroll := 0.0
var more := false
var page := 0
var loading := false
var gen := 0                 # les réponses d'une ancienne demande sont ignorées
var err := ""
var q := ""
var tri := 0
var filtre := 0
var amis := false
var detail := {}             # fiche de la map ou du joueur choisi
var detail_at := 0.0
var want := ""
var place := 0
var mine := {}
var working := ""            # travail en cours, affiché en bas
var part := 0.0
var say := ""
var say_t := -99.0
var real := 0.0
var form := {}               # formulaire ouvert
var focus := 0
var link := {}               # connexion Discord ou Google en cours
var link_t := 0.0
var typing := false          # recherche
var sub := ""                # profil : "" ou "succes"
var row := 0
var sure := ""
var sure_t := -9.0
var com_scroll := 0

func _ready() -> void:
	z_index = 110
	build()
	pos = Vector2(960, 120)
	rad = 44.0
	tab = st.get("tab", "maps")
	q = st.get("q", "")
	st.erase("q")
	Reseau.changed.connect(_net)
	if st.has("publier"):
		_publish(st.publier)
		st.erase("publier")
	load_tab()
	if st.has("voir"):
		_replay.call_deferred(st.voir, Reseau.carte(st.song, st.diff), st.song, st.diff)
		st.erase("voir")
	if st.has("ajout"):
		st.erase("ajout")
		add_friend()
	elif st.has("choisir"):
		st.erase("choisir")
		choose_level()

func _net() -> void:
	if form.is_empty() and link.is_empty():
		load_tab()

func _exit_tree() -> void:
	main.online = {"tab": tab, "song": st.get("song", 0), "diff": st.get("diff", 0)}

func _process(dt: float) -> void:
	real += dt
	panel_t += dt
	wave = minf(1.0, wave + dt)
	kk = lerpf(kk, {"maps": -0.5, "classement": 0.3, "profil": -0.2, "scores": 0.6, "moderation": -0.9}[tab], 1.0 - exp(-dt * 6.0))
	scroll = lerpf(scroll, clampf(at - SHOWN / 2.0 + 0.5, 0.0, maxf(0.0, items.size() - SHOWN)), 1.0 - exp(-dt * 14.0))
	if detail_at > 0.0 and real >= detail_at:
		detail_at = 0.0
		_fetch_detail()
	if not link.is_empty():
		link_t -= dt
		if link_t < 0.0 and not link.busy:
			link.busy = true
			Reseau.after(self, Reseau.link_next.bind(link.id, link.secret), _linked)
	paint(20.0)

func tell(s: String) -> void:
	say = s
	say_t = real

## Lance un travail réseau : un seul à la fois.
func work(what: String, go: Callable, then: Callable) -> void:
	if working != "":
		return
	working = what
	part = 0.0
	Reseau.after(self, go, func(r):
		working = ""
		then.call(r))

# ---------------------------------------------------------------- listes
func set_tab(t: String) -> void:
	if t != tab:
		tab = t
		sub = ""
		q = ""
		typing = false
		panel_t = 0.0
		main.play_sfx("move")
		load_tab()

func load_tab() -> void:
	items = []
	at = 0
	scroll = 0.0
	page = 0
	more = false
	detail = {}
	want = ""
	err = ""
	row = 0
	mine = {}
	_load()

func _load() -> void:
	gen += 1
	var g := gen
	var path := ""
	match tab:
		"maps":
			path = "/v1/maps?tri=%s&page=%d&q=%s" % [TRIS[tri][0], page, q.uri_encode()]
			if filtre == 1:
				path += "&choix=1"
			elif filtre == 2:
				path += "&aimees=1"
			elif filtre == 3:
				path += "&auteur=" + str(Reseau.joueur.get("id", "personne"))
			if st.get("auteur", "") != "":
				path += "&auteur=" + str(st.auteur).uri_encode()
		"classement": path = "/v1/classement" + ("?amis=1" if amis else "")
		"scores": path = "/v1/scores?carte=%s%s" % [Reseau.carte(st.song, st.diff).uri_encode(), "&amis=1" if amis else ""]
		"moderation": path = "/v1/moderation"
		_: return
	loading = true
	Reseau.after(self, Reseau.ask.bind("GET", path), func(r):
		if g != gen:
			return
		loading = false
		if not r.ok:
			err = Reseau.text(r.e)
			return
		var a: Array = r.d.get({"maps": "maps", "classement": "joueurs", "moderation": "alertes"}.get(tab, "scores"), [])
		items = items + a if page > 0 else a
		more = r.d.get("suite", false)
		place = int(r.d.place) if r.d.get("place") != null else 0
		mine = r.d.mien if r.d.get("mien") is Dictionary else {}
		pick(at))

func pick(i: int) -> void:
	if items.is_empty():
		return
	at = clampi(i, 0, items.size() - 1)
	if more and at > items.size() - 6 and not loading:
		page += 1
		_load()
	var id: String = _id()
	if id != want:
		want = id
		com_scroll = 0
		detail = {}
		detail_at = real + 0.18
		if tab == "maps":
			main.ca_to = BLASON.col(items[at].c1)
			main.cb_to = BLASON.col(items[at].c2)

func _id() -> String:
	if items.is_empty():
		return ""
	var x: Dictionary = items[at]
	return str(x.get("id", x.get("joueur", x.get("cible", ""))))

func _fetch_detail() -> void:
	var w := want
	if w == "" or tab == "moderation":
		return
	Reseau.after(self, Reseau.ask.bind("GET", ("/v1/maps/" if tab == "maps" else "/v1/joueurs/") + w.uri_encode()), func(r):
		if w == want and r.ok:
			detail = r.d)

func step(d: int) -> void:
	if not items.is_empty():
		pick(at + d)
		main.play_sfx("move")

# ---------------------------------------------------------------- maps
func here(m: Dictionary) -> int:
	return Game.index_of(str(m.id))

func newer(m: Dictionary) -> bool:
	var i := here(m)
	return i >= 0 and int(Game.songs[i].get("rev", 0)) < int(m.rev)

func open_map() -> void:
	if items.is_empty() or working != "":
		return
	var m: Dictionary = items[at]
	var i := here(m)
	if i >= 0 and not newer(m):
		main.last_menu = i
		main.play_sfx("select")
		main.show_menu()
		return
	work(Game.t("Téléchargement"), Reseau.fetch.bind(m, func(v): part = v), func(r):
		if not r.ok:
			tell(Reseau.text(r.e))
			return
		main.play_sfx("fin")
		tell(Game.t("« %s » est dans ta bibliothèque") % m.titre)
		main.preview_id = -1
		main.preview(Game.index_of(r.id)))

func like() -> void:
	if not _need() or items.is_empty():
		return
	var m: Dictionary = items[at]
	work(Game.t("Envoi"), Reseau.ask.bind("POST", "/v1/maps/%s/aime" % m.id, {"oui": not m.aime}), func(r):
		if r.ok:
			m.aime = r.d.aime
			m.aimes = r.d.aimes
			main.play_sfx("tick")
		else:
			tell(Reseau.text(r.e)))

func comment() -> void:
	if not _need() or items.is_empty():
		return
	var id := _id()
	ask_form(Game.t("Commenter"), [{"l": Game.t("Ton commentaire"), "v": "", "max": 240}], Game.t("Envoyer"), [Game.t("Reste sympa : trois signalements masquent un commentaire.")], func(v):
		return await Reseau.ask("POST", "/v1/maps/%s/commentaire" % id, {"texte": v[0]}), func(_r): detail_at = real + 0.01)

func report(genre: String, id: String) -> void:
	if _need():
		ask_form(Game.t("Signaler"), [{"l": Game.t("Que se passe-t-il ?"), "v": "", "max": 160}], Game.t("Envoyer"), [Game.t("Contenu volé, insultant ou cassé : un modérateur regardera.")], func(v):
			return await Reseau.ask("POST", "/v1/alerte", {"genre": genre, "cible": id, "raison": v[0]}), func(_r): tell(Game.t("Merci, c’est signalé")))

func erase_com(id) -> void:
	if twice("com%s" % id, Game.t("Clique encore pour effacer ce commentaire")):
		work(Game.t("Envoi"), Reseau.ask.bind("DELETE", "/v1/commentaires/%d" % int(id)), func(r):
			if not r.ok:
				tell(Reseau.text(r.e))
			detail_at = real + 0.01)

func withdraw() -> void:
	var m: Dictionary = items[at]
	if twice("map" + str(m.id), Game.t("Clique encore pour retirer « %s » du site. Ta copie reste sur ton PC") % m.titre):
		work(Game.t("Envoi"), Reseau.ask.bind("DELETE", "/v1/maps/" + str(m.id)), func(r):
			tell(Game.t("Map retirée") if r.ok else Reseau.text(r.e))
			load_tab())

func twice(k: String, s: String) -> bool:
	if sure == k and real - sure_t < 4.0:
		sure = ""
		return true
	sure = k
	sure_t = real
	tell(s)
	return false

func author_maps(id: String) -> void:
	st.auteur = id
	filtre = 0
	tab = "maps"
	load_tab()

func _need() -> bool:
	if Reseau.connected():
		return true
	tell(Game.t("Connecte-toi d’abord"))
	set_tab("profil")
	return false

## Niveaux de ce PC qu'on peut publier : les siens, pas ceux reçus d'un autre.
func mine_levels() -> Array:
	return range(Game.songs.size()).filter(func(i): return Game.songs[i].kind == "perso" and Game.songs[i].get("recu", "") == "")

func choose_level() -> void:
	if not _need():
		return
	var a := mine_levels()
	if a.is_empty():
		tell(Game.t("Crée d’abord un niveau : touche N dans le menu"))
		return
	form = {"title": Game.t("Publier un niveau"), "list": a.map(func(i): return [Game.songs[i].title, _publish.bind(Game.songs[i].id)]), "info": [Game.t("Seuls tes propres niveaux sont proposés."), Game.t("Les musiques copiées du jeu passent sans être renvoyées.")], "fields": []}
	focus = 0
	panel_t = 0.0

func _publish(id: String) -> void:
	form = {}
	if not _need():
		return
	var i := Game.index_of(id)
	if i < 0:
		return
	var n = NIVEAU.new()
	if not n.open(id):
		return
	var bad: Array = n.problems().filter(func(p): return p.get("bad", false))
	if not bad.is_empty():
		tell(Game.t("À corriger dans l’éditeur avant de publier : %s") % str(Game.t(bad[0].text)))
		return
	# déjà en ligne avec d'autres notes : les scores de ces difficultés quitteront le classement
	var lost_scores := ""
	if Game.songs[i].get("enligne", false):
		var r := await Reseau.ask("GET", "/v1/maps/" + id)
		if r.ok:
			var ch: Array = r.d.map.diffs.filter(func(x):
				var k: int = Game.songs[i].order.find(x.nom)
				return k < 0 or Game.chart_print(i, k) != x.empreinte).map(func(x): return Game.t({"facile": "Facile", "normal": "Normal", "difficile": "Difficile"}.get(x.nom, x.nom)))
			if not ch.is_empty():
				lost_scores = Game.t("Attention : les notes de %s ont changé. Leurs scores en ligne seront archivés et ne compteront plus.") % ", ".join(ch)
	ask_form(Game.t("Publier « %s »") % Game.fit(Game.bold, Game.songs[i].title, 60, 480), [{"l": Game.t("Un mot sur ton niveau, si tu veux"), "v": "", "max": 200}, {"l": Game.t("J’ai le droit de partager cette musique"), "v": false}], Game.t("Publier"),
		([lost_scores] if lost_scores != "" else []) + [Game.t("Tout le monde pourra le télécharger et y jouer."), Game.t("Partage seulement une musique à toi, libre de droits, ou avec l’accord de son auteur."), Game.t("Tu peux le retirer quand tu veux."), Game.t("20 Mo au plus.")], func(v):
		return await Reseau.publish(Game.index_of(id), v[0], v[1]), func(_r):
			main.play_sfx("fin")
			tell(Game.t("C’est en ligne"))
			tab = "maps"
			filtre = 3
			load_tab())

# ---------------------------------------------------------------- scores, joueurs
func watch() -> void:
	var x: Dictionary = items[at] if not items.is_empty() else {}
	if tab == "scores" and int(x.get("rejeu", 0)) == 1:
		_replay(x.joueur, Reseau.carte(st.song, st.diff), st.song, st.diff)

func _replay(who: String, carte: String, i: int, d: int) -> void:
	work(Game.t("Téléchargement"), Reseau.ask.bind("GET", "/v1/rejeu?joueur=%s&carte=%s" % [who.uri_encode(), carte.uri_encode()]), func(r):
		if not r.ok:
			tell(Reseau.text(r.e))
			return
		var p: Dictionary = PLAY.read_replay(str(r.d.donnees))
		if p.is_empty():
			tell(Game.t("Cette partie est illisible"))
		elif p.empreinte != Game.chart_print(i, d):
			tell(Game.t("Cette partie vient d’une autre version de la carte"))
		else:
			p.nom = r.d.pseudo
			main.play_sfx("select")
			main.start_replay(i, d, p))

## Retrouve une carte du serveur dans la bibliothèque : [morceau, difficulté], ou vide.
func find(carte: String) -> Array:
	return Reseau.spot(carte)

## Ajoute un ami par son pseudo : il n'a pas besoin d'avoir un score.
func quiet() -> bool:
	return true

func add_friend() -> void:
	if not _need():
		return
	ask_form(Game.t("Ajouter un ami"), [{"l": Game.t("Son pseudo exact"), "v": "", "max": 20}], Game.t("Ajouter"),
		[Game.t("Il n’a rien à accepter."), Game.t("Tu verras ses scores et sa place dans « Mes amis »."), Game.t("Pour qu’il te voie aussi, il doit t’ajouter de son côté.")], func(v):
		var nm: String = str(v[0]).strip_edges()
		if nm == "":
			return {"ok": false, "e": "pseudo_vide", "d": {}}
		var r = await Reseau.ask("GET", "/v1/joueurs/" + nm.uri_encode())
		if not r.ok:
			return {"ok": false, "e": "joueur_inconnu" if r.e == "introuvable" else r.e, "d": {}}
		if r.d.joueur.id == Reseau.joueur.get("id", ""):
			return {"ok": false, "e": "soi_meme", "d": {}}
		nm = r.d.joueur.pseudo
		r = await Reseau.ask("POST", "/v1/ami", {"id": r.d.joueur.id, "oui": true})
		if r.ok:
			r.d["pseudo"] = nm
		return r, func(r):
			main.play_sfx("tick")
			amis = true
			tab = "classement"
			load_tab()
			tell(Game.t("%s est dans tes amis") % r.d.pseudo))

func friend(j: Dictionary) -> void:
	if _need():
		work(Game.t("Envoi"), Reseau.ask.bind("POST", "/v1/ami", {"id": j.id, "oui": not j.ami}), func(r):
			if r.ok:
				j.ami = r.d.ami
				main.play_sfx("tick")
			else:
				tell(Reseau.text(r.e)))

func judge(action: String) -> void:
	var x: Dictionary = items[at]
	if action in ["bannir", "effacer", "cacher"] and not twice(action + str(x.cible), Game.t("Clique encore pour confirmer")):
		return
	work(Game.t("Envoi"), Reseau.ask.bind("POST", "/v1/moderation", {"action": action, "cible": str(x.cible)}), func(r):
		tell(Game.t("C’est fait") if r.ok else Reseau.text(r.e))
		load_tab())

# ---------------------------------------------------------------- formulaires et compte
## `go(valeurs)` renvoie la réponse du serveur ; `then` est appelé si elle est bonne.
func ask_form(title: String, fields: Array, ok: String, info: Array, go: Callable, then: Callable) -> void:
	form = {"title": title, "fields": fields, "ok": ok, "info": info, "go": go, "then": then}
	focus = 0
	panel_t = 0.0
	typing = false

func submit_form() -> void:
	if form.is_empty() or working != "" or not form.has("go"):
		return
	var f := form
	work(Game.t("Envoi"), f.go.bind(f.fields.map(func(x): return x.v)), func(r):
		if r.ok:
			form = {}
			f.then.call(r)
		else:
			tell(Reseau.text(r.e)))

func _welcome(r: Dictionary) -> void:
	main.play_sfx("fin")
	if r.d.get("secours") is String:
		var code: String = r.d.secours
		form = {"title": Game.t("Ton code de secours"), "fields": [], "code": code, "info": [Game.t("Note-le ou prends-le en photo."), Game.t("C’est le seul moyen de retrouver ton compte si tu oublies ton mot de passe."), Game.t("Il ne sera plus jamais affiché.")]}
		panel_t = 0.0
	else:
		tell(Game.t("Bonjour %s") % Reseau.joueur.pseudo)
	load_tab()

func sign_in() -> void:
	ask_form(Game.t("Se connecter"), [{"l": Game.t("Pseudo"), "v": "", "max": 16}, {"l": Game.t("Mot de passe"), "v": "", "max": 80, "secret": true}], Game.t("Se connecter"), [Game.t("Ton mot de passe est transformé sur ton PC : il ne part jamais tel quel.")], func(v):
		return await Reseau.sign_in(v[0], v[1]), _welcome)

func sign_up() -> void:
	ask_form(Game.t("Créer un compte"), [{"l": Game.t("Pseudo"), "v": "", "max": 16}, {"l": Game.t("Mot de passe, 8 caractères au moins"), "v": "", "max": 80, "secret": true}, {"l": Game.t("Encore le mot de passe"), "v": "", "max": 80, "secret": true}], Game.t("Créer mon compte"),
		[Game.t("Pas d’e-mail demandé."), Game.t("Choisis un mot de passe que tu n’utilises nulle part ailleurs."), Game.t("En créant un compte, tu acceptes les règles du jeu en ligne.")], func(v):
		if v[1] != v[2]:
			return {"ok": false, "e": "differents"}
		return await Reseau.sign_up(v[0], v[1]), _welcome)
	form.rules = true

func lost() -> void:
	ask_form(Game.t("Mot de passe oublié"), [{"l": Game.t("Pseudo"), "v": "", "max": 16}, {"l": Game.t("Code de secours"), "v": "", "max": 20}, {"l": Game.t("Nouveau mot de passe"), "v": "", "max": 80, "secret": true}], Game.t("Valider"), [Game.t("Le code donné à la création du compte."), Game.t("Tu en recevras un nouveau.")], func(v):
		return await Reseau.rescue(v[0], v[1], v[2]), _welcome)

func new_word() -> void:
	var has: bool = Reseau.joueur.get("passe", false)
	ask_form(Game.t("Changer le mot de passe") if has else Game.t("Ajouter un mot de passe"), ([{"l": Game.t("Mot de passe actuel"), "v": "", "max": 80, "secret": true}] if has else []) + [{"l": Game.t("Nouveau mot de passe"), "v": "", "max": 80, "secret": true}], Game.t("Valider"), [Game.t("Tes autres appareils seront déconnectés.")], func(v):
		return await Reseau.new_word(v[0] if has else "", v[-1]), _welcome)

func erase() -> void:
	var has: bool = Reseau.joueur.get("passe", false)
	ask_form(Game.t("Supprimer mon compte"), [{"l": Game.t("Retape ton pseudo"), "v": "", "max": 16}] + ([{"l": Game.t("Mot de passe"), "v": "", "max": 80, "secret": true}] if has else []), Game.t("Supprimer pour toujours"), [Game.t("Ton profil, tes scores, tes commentaires et tes maps en ligne seront effacés."), Game.t("C’est définitif."), Game.t("Tes niveaux et records sur ce PC restent.")], func(v):
		return await Reseau.erase(v[0], v[1] if has else ""), func(_r):
			tell(Game.t("Compte supprimé"))
			load_tab())

func edit_bio() -> void:
	ask_form(Game.t("Ma présentation"), [{"l": Game.t("Quelques mots sur toi"), "v": str(Reseau.joueur.get("bio", "")), "max": 160}], Game.t("Enregistrer"), [Game.t("Visible par tous les joueurs. Pas d’informations privées.")], func(v):
		return await Reseau.sync({"bio": v[0]}), func(_r): tell(Game.t("Profil enregistré")))

func with(who: String) -> void:
	work(Game.t("Connexion"), Reseau.link_start.bind(who), func(r):
		if not r.ok:
			tell(Reseau.text(r.e))
			return
		link = {"id": r.d.id, "secret": r.secret, "code": r.d.code, "busy": false, "nom": who.capitalize()}
		link_t = 3.0
		if str(r.d.page).begins_with(Reseau.adresse + "/"):
			OS.shell_open(r.d.page))

func _linked(r: Dictionary) -> void:
	if link.is_empty():
		return
	link.busy = false
	link_t = 2.5
	if not r.ok:
		if r.e != "reseau":
			link = {}
			tell(Reseau.text(r.e))
	elif r.d.etat == "pret":
		link = {}
		_welcome(r)
	elif r.d.etat == "nouveau":
		var l := link
		link = {}
		ask_form(Game.t("Choisis ton pseudo"), [{"l": Game.t("Pseudo"), "v": "", "max": 16}], Game.t("Créer mon compte"), [Game.t("Compte %s reconnu.") % l.nom, Game.t("En créant un compte, tu acceptes les règles du jeu en ligne.")], func(v):
			return await Reseau.link_next(l.id, l.secret, v[0]), _welcome)
		form.rules = true

func rules() -> void:
	OS.shell_open(Reseau.adresse + "/regles")

func profile_rows() -> Array:
	var j := Reseau.joueur
	var ti := PRO.titles()
	return [["Emblème", Game.t(BLASON.NOMS[clampi(int(j.get("embleme", 0)), 0, 11)]), func(d): _change({"embleme": posmod(int(j.get("embleme", 0)) + d, 12)})],
		["Couleur Soleil", "", func(d): _change({"c1": BLASON.COULEURS[posmod(BLASON.COULEURS.find(j.get("c1", "")) + d, 12)]})],
		["Couleur Lune", "", func(d): _change({"c2": BLASON.COULEURS[posmod(BLASON.COULEURS.find(j.get("c2", "")) + d, 12)]})],
		["Titre", Game.t(j.titre) if j.get("titre", "") != "" else Game.t("aucun"), func(d): _change({"titre": ti[posmod(ti.find(j.get("titre", "")) + d, ti.size())]})],
		["Présentation", Game.t("Modifier"), func(_d): edit_bio()],
		["Succès", "%d / %d" % [Game.prog.succes.size(), PRO.SUCCES.size()], func(_d): _sub("succes")],
		["Mes maps en ligne", Game.t("Voir"), func(_d): author_maps(j.id)],
		["Mot de passe", Game.t("Changer") if j.get("passe", false) else Game.t("Ajouter"), func(_d): new_word()]] + _link_rows() + [
		["Se déconnecter", "", func(_d): work(Game.t("Envoi"), Reseau.sign_out, func(_r): load_tab())],
		["Supprimer mon compte", "", func(_d): erase()]]

func _link_rows() -> Array:
	var o := []
	for l in Reseau.liens:
		if not l in Reseau.joueur.get("liens", []):
			o.append(["Lier " + l.capitalize(), "", func(_d): with(l)])
	return o

func _change(x: Dictionary) -> void:
	# affiché tout de suite, envoyé une fois le choix posé
	Reseau.joueur.merge(x, true)
	st.envoi = st.get("envoi", {}).merged(x, true)
	st.quand = real
	main.play_sfx("move")
	var when := real
	await get_tree().create_timer(0.8).timeout
	if st.get("quand") == when and not st.get("envoi", {}).is_empty():
		var e: Dictionary = st.envoi
		st.envoi = {}
		Reseau.after(self, Reseau.sync.bind(e), func(r): if not r.ok: tell(Reseau.text(r.e)))

func _sub(s: String) -> void:
	sub = s
	panel_t = 0.0
	main.play_sfx("move")

# ---------------------------------------------------------------- commandes
func leave() -> void:
	main.play_sfx("move")
	main.show_menu()

func back() -> void:
	if not link.is_empty():
		link = {}
	elif not form.is_empty():
		form = {}
	elif sub != "":
		_sub("")
	elif st.get("auteur", "") != "":
		st.auteur = ""
		load_tab()
	elif q != "":
		q = ""
		load_tab()
	else:
		leave()

func _type(e: InputEventKey) -> void:
	# recherche, ou champ d'un formulaire
	var f: Dictionary = {} if typing else form.fields[focus]
	var s: String = q if typing else (f.v if f.v is String else "")
	var most: int = 40 if typing else f.get("max", 40)
	match e.keycode:
		KEY_ESCAPE:
			if typing:
				typing = false
				if q != "":
					q = ""
					load_tab()
			else:
				back()
			return
		KEY_ENTER, KEY_KP_ENTER:
			if typing:
				typing = false
				load_tab()
			elif focus < form.fields.size() - 1:
				focus += 1
			else:
				submit_form()
			return
		KEY_TAB, KEY_DOWN, KEY_UP:
			if not typing:
				focus = posmod(focus + (-1 if e.keycode == KEY_UP or e.shift_pressed else 1), form.fields.size())
			return
		KEY_BACKSPACE:
			s = "" if e.ctrl_pressed else s.left(-1)
		KEY_V when e.ctrl_pressed:
			s += DisplayServer.clipboard_get().replace("\n", " ").replace("\r", "").strip_edges()
		_:
			if not typing and f.v is bool:
				if e.keycode == KEY_SPACE:
					f.v = not f.v
				return
			if e.unicode >= 32 and e.unicode != 127 and not (e.ctrl_pressed and not e.alt_pressed):
				s += char(e.unicode)
	if typing:
		q = s.left(most)
	elif f.v is String:
		f.v = s.left(most)

func _input(e: InputEvent) -> void:
	if main.busy or click(e):
		return
	if e is InputEventMouseButton and e.pressed and form.is_empty() and link.is_empty():
		var d: int = {MOUSE_BUTTON_WHEEL_DOWN: 1, MOUSE_BUTTON_WHEEL_UP: -1}.get(e.button_index, 0)
		if d != 0 and get_local_mouse_position().x > 960.0 and tab == "maps":
			com_scroll = clampi(com_scroll + d, 0, maxi(0, detail.get("coms", []).size() - 3))
		elif d != 0:
			step(d)
	if not (e is InputEventKey and e.pressed):
		return
	if e.keycode == KEY_F11 and not e.echo:
		var w := get_window()
		w.mode = Window.MODE_WINDOWED if w.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
		return
	if typing or (form.has("go") and not form.fields.is_empty() and link.is_empty()):
		_type(e)
		return
	if e.keycode == KEY_ESCAPE:
		if not e.echo:
			back()
		return
	if not link.is_empty() or e.echo and not e.keycode in [KEY_UP, KEY_DOWN]:
		return
	if form.has("list"):
		if e.keycode in [KEY_UP, KEY_DOWN]:
			focus = posmod(focus + (1 if e.keycode == KEY_DOWN else -1), form.list.size())
		elif e.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			form.list[focus][1].call()
		return
	if not form.is_empty():
		if e.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			form = {}
		return
	var prof: bool = tab == "profil" and Reseau.connected() and sub == ""
	match e.keycode:
		KEY_UP, KEY_DOWN:
			var d := 1 if e.keycode == KEY_DOWN else -1
			if prof:
				row = posmod(row + d, profile_rows().size())
				main.play_sfx("move")
			else:
				step(d)
		KEY_LEFT, KEY_RIGHT:
			var d := 1 if e.keycode == KEY_RIGHT else -1
			if prof and row < 4:
				profile_rows()[row][2].call(d)
			else:
				_next_tab(d)
		KEY_TAB: _next_tab(-1 if e.shift_pressed else 1)
		KEY_F:
			if tab == "maps":
				typing = true
			elif tab == "classement" and not items.is_empty() and detail.has("joueur"):
				friend(detail.joueur)
		KEY_A:
			if tab == "classement":
				add_friend()
		KEY_T:
			if tab == "maps":
				_sort()
		KEY_G:
			if tab == "maps":
				_filter()
			elif tab in ["classement", "scores"]:
				_friends()
		KEY_P:
			if tab == "maps":
				choose_level()
		KEY_J:
			if tab == "maps":
				like()
		KEY_C:
			if tab == "maps":
				comment()
		KEY_V:
			if tab == "scores":
				watch()
		KEY_ENTER, KEY_KP_ENTER:
			if tab == "maps":
				open_map()
			elif tab == "scores":
				watch()
			elif prof:
				profile_rows()[row][2].call(1)
			elif tab == "profil" and sub == "":
				sign_in()

func _next_tab(d: int) -> void:
	var a := TABS.map(func(x): return x[0])
	set_tab(a[posmod(a.find(tab) + d, a.size())])

func _sort() -> void:
	tri = (tri + 1) % TRIS.size()
	main.play_sfx("move")
	load_tab()

func _filter() -> void:
	filtre = (filtre + 1) % (4 if Reseau.connected() else 2)
	st.auteur = ""
	main.play_sfx("move")
	load_tab()

func _friends() -> void:
	if _need():
		amis = not amis
		main.play_sfx("move")
		load_tab()

# ---------------------------------------------------------------- dessin
func _draw() -> void:
	hot.clear()
	duals.clear()
	if not link.is_empty():
		_draw_link()
	elif not form.is_empty():
		_draw_form()
	else:
		_tabs()
		if not Reseau.open():
			_closed()
		else:
			match tab:
				"profil":
					if not Reseau.connected():
						_draw_door()
					elif sub == "succes":
						_draw_awards()
					else:
						_draw_me()
				_:
					_list()
					_side(true)
					if tab == "moderation":
						_draw_judge()
					elif not items.is_empty():
						if tab == "maps":
							_draw_map(items[at])
						else:
							_draw_player()
	draw_set_transform(Vector2.ZERO)
	if working != "":
		both(Game.bold, Vector2(960, 962), working + ("…" if part <= 0.0 else "  %d %%" % int(part * 100)), 28)
	elif real - say_t < 6.0:
		both(Game.bold, Vector2(960, 962), Game.fit(Game.bold, say, 28, 1600), 28)

## Bouton en gélule, comme dans le menu : la touche en gras, puis ce qu'il fait. `strong` le remplit. Renvoie sa largeur.
func btn(x: float, y: float, s: String, f: Callable, night: bool, size := 32, right := false, c := Color.TRANSPARENT, strong := false) -> float:
	size = roundi(size * 0.88)
	var k := (CHALK if night else INK) if c.a == 0.0 else c
	var cut := s.find(" ")
	var cap := s.left(cut) if cut == 1 or s.left(cut) in CAPS else ""
	if cap in ["À", "Y", "I"]:
		cap = ""
	var rest := s.substr(cut + 1) if cap != "" else s
	var thin: Font = Game.bold if strong else Game.light if night else mid
	var wc := Game.bold.get_string_size(cap, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + size * 0.36 if cap != "" else 0.0
	var pad := size * 0.62
	var w := wc + thin.get_string_size(rest, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + pad * 2.0
	var x0 := x - w if right else x
	var r := Rect2(x0, y - size * 1.13, w, size * 1.68)
	var over := r.has_point(_mouse())
	var full := strong or over
	pill(r, (ray() if strong and night else k) if full else fade(k, 0.11))
	if strong and over:
		pill(r.grow(5), Color.TRANSPARENT, k, 3)
	var ink := (INK if night else day()) if full else k
	tx(Game.bold, x0 + pad, y, cap, size, ink)
	tx(thin, x0 + pad + wc, y, rest, size, ink)
	hot.append({"r": r.grow(5), "f": f})
	return w

func _tabs() -> void:
	_side(false)
	var x := 90.0
	var all := TABS.duplicate()
	if tab == "scores":
		all[2] = ["scores", "Scores"]
	if Reseau.joueur.get("admin", false):
		all.append(["moderation", "Modération"])
	for k in all.size():
		if k == 2:
			_side(true)
			x = 1090.0
		var on: bool = all[k][0] == tab
		var night := k >= 2
		x += chip(x, 134, Game.t(all[k][1]), on, set_tab.bind(all[k][0]), night, 34) + 14.0
	_side(true)
	if Reseau.connected():
		var j := Reseau.joueur
		tx(Game.bold, 1770, 66, j.pseudo, 28, CHALK, HORIZONTAL_ALIGNMENT_RIGHT)
		BLASON.draw(self, Vector2(1806, 56), 25, int(j.get("embleme", 0)), BLASON.col(j.get("c1")), BLASON.col(j.get("c2")))

func _closed() -> void:
	both(Game.bold, Vector2(960, 480), Game.t("Bientôt ouvert"), 110)
	both(Game.light, Vector2(960, 550), Game.t("L’espace en ligne n’est pas encore ouvert. Le jeu te préviendra tout seul"), 32)
	_foot([], [[Game.t("Échap menu"), leave]])

## La liste, toujours côté jour.
func _list() -> void:
	_side(false)
	var head := ""
	match tab:
		"maps":
			var w := btn(90, 222, Game.t("F chercher") if q == "" and not typing else Game.t("Recherche : ") + q + ("|" if typing and fmod(real, 1.0) < 0.5 else ""), func(): typing = true, false, 28)
			w += btn(104 + w, 222, "T " + Game.t(TRIS[tri][1]), _sort, false, 28)
			btn(118 + w, 222, Game.t("Maps de ce joueur") if st.get("auteur", "") != "" else "G " + Game.t(FILTRES[filtre]), back if st.get("auteur", "") != "" else _filter, false, 28)
		"classement":
			var w := btn(90, 222, "G " + (Game.t("Mes amis") if amis else Game.t("Le monde entier")), _friends, false, 28)
			w += btn(104 + w, 222, "A " + Game.t("Ajouter un ami"), add_friend, false, 28)
			if place > 0:
				tx(mid, 132 + w, 222, Game.t("%de mondial" if place > 1 else "%der mondial") % place, 28, INK)
		"scores":
			var s: Dictionary = Game.songs[st.song]
			tx(Game.bold, 90, 200, Game.fit(Game.bold, "%s, %s" % [s.title, Game.diff_name(st.song, st.diff)], 32, 560), 32, INK)
			btn(870, 206, "G " + (Game.t("Mes amis") if amis else Game.t("Le monde")), _friends, false, 28, true)
			if not mine.is_empty():
				tx(mid, 90, 236, Game.t("Ta place : %d, avec %s") % [int(mine.place), Game.thousands(int(mine.score))], 26, INK)
		"moderation": tx(Game.bold, 90, 222, Game.t("Signalements"), 34, INK)
	if items.is_empty():
		head = Game.t("Chargement") if loading else err if err != "" else {"maps": Game.t("Aucune map ici pour l’instant"), "classement": Game.t("Personne pour l’instant"), "scores": Game.t("Aucun score : sois le premier"), "moderation": Game.t("Rien à signaler")}[tab]
		tx(mid, 90, TOP + 10, head, 36, INK)
		if err != "" and not loading:
			btn(90, TOP + 70, Game.t("Réessayer"), load_tab, false)
	elif tab == "classement" and amis and items.size() == 1:
		tx(mid, 90, TOP + ROW_H + 20, Game.t("Pas encore d’ami : ajoute-en un avec A"), 30, INK)
	for i in range(maxi(0, int(scroll) - 1), mini(items.size(), int(scroll) + SHOWN + 2)):
		var y := TOP + (i - scroll) * ROW_H
		var a := smoothstep(TOP - 60.0, TOP - 10.0, y) * (1.0 - smoothstep(TOP + (SHOWN - 0.6) * ROW_H, TOP + SHOWN * ROW_H, y))
		if a > 0.02:
			_row(i, y, a)
	var r: Array = [[Game.t("Tab onglets"), _next_tab.bind(1)], [Game.t("Échap menu"), back]]
	match tab:
		"maps": _foot([[Game.t("Flèches choisir"), Callable()], [Game.t("P publier un niveau"), choose_level]], r)
		_: _foot([[Game.t("Flèches choisir"), Callable()]], r)

func _row(i: int, y: float, a: float) -> void:
	var x: Dictionary = items[i]
	var on := i == at
	var c := fade(day() if on else soft(0.14), a)
	var f: Font = Game.bold if on else mid
	if on:
		pill(Rect2(62, y - 42, 836, 80), fade(INK, a))
	elif Rect2(60, y - 42, 830, 78).has_point(_mouse()):
		pill(Rect2(62, y - 42, 836, 80), fade(INK, a * 0.10))
	hot.append({"r": Rect2(60, y - 46, 830, 78), "f": (open_map if on and tab == "maps" else pick.bind(i))})
	if tab == "moderation":
		tx(f, 90, y, Game.fit(f, str(x.nom), 34, 560), 34, c)
		tx(mid, 90, y + 30, Game.fit(mid, "%s : %s" % [Game.t({"map": "map", "com": "commentaire", "joueur": "joueur"}[x.genre]), str(x.raisons)], 24, 700), 24, c)
		tx(Game.bold, 870, y, str(int(x.n)), 34, c, HORIZONTAL_ALIGNMENT_RIGHT)
		return
	if tab == "maps":
		var stars: Array = x.diffs.map(func(d): return float(d.etoiles))
		tx(f, 90, y, Game.fit(f, x.titre, 36, 560), 36, c)
		tx(mid, 90, y + 30, Game.fit(mid, "%s%s" % [x.artiste + ", " if x.artiste != "" else "", Game.t("par %s") % x.auteur.pseudo], 24, 560), 24, c)
		tx(Game.bold, 870, y, "★ " + _n(stars.min()) + (" – " + _n(stars.max()) if stars.size() > 1 else ""), 28, c, HORIZONTAL_ALIGNMENT_RIGHT)
		tx(mid, 870, y + 30, (Game.t("installée, ") if here(x) >= 0 else "") + Game.t("%d j’aime") % int(x.aimes), 24, c, HORIZONTAL_ALIGNMENT_RIGHT)
		return
	var me: bool = str(x.get("id", x.get("joueur", ""))) == str(Reseau.joueur.get("id", "-"))
	tx(Game.bold, 150, y + 8, str(i + 1), 40, c, HORIZONTAL_ALIGNMENT_RIGHT)
	BLASON.draw(self, Vector2(196, y - 4), 30, int(x.embleme), fade(BLASON.col(x.c1), a), fade(BLASON.col(x.c2), a))
	tx(Game.bold if on or me else mid, 244, y, str(x.pseudo) + (Game.t(" (toi)") if me else ""), 34, c)
	if tab == "scores":
		badge(Vector2(257, y + 22), str(x.rang), 14, a)
	tx(mid, 244 if tab != "scores" else 280, y + 30, Game.t(str(x.get("titre", ""))) if tab != "scores" else str(x.mods), 24, c)
	if tab == "classement":
		tx(Game.bold, 870, y, Game.thousands(int(x.points)) + " pp", 36, c, HORIZONTAL_ALIGNMENT_RIGHT)
		tx(mid, 870, y + 30, Game.t("niveau %d") % PRO.level(int(x.xp))[0], 24, c, HORIZONTAL_ALIGNMENT_RIGHT)
	else:
		tx(Game.bold, 870, y, Game.thousands(int(x.score)), 36, c, HORIZONTAL_ALIGNMENT_RIGHT)
		var won := roundi(float(x.get("points", 0)))
		tx(mid, 870, y + 30, ("%d pp   " % won if won > 0 else "") + (Game.t("%.2f %%") % float(x.precis)).replace(".", Game.dot()), 24, c, HORIZONTAL_ALIGNMENT_RIGHT)

func _n(v: float) -> String:
	return ("%.1f" % v).replace(".", Game.dot())

func _draw_map(m: Dictionary) -> void:
	var x := 1040.0
	tx(Game.bold, x, 236, Game.fit(Game.bold, m.titre, Game.fit_size(Game.bold, m.titre, 60, 38, 790), 790), Game.fit_size(Game.bold, m.titre, 60, 38, 790), CHALK)
	var w := 0.0
	if m.artiste != "":
		var s := Game.fit(Game.light, m.artiste, 28, 380)
		tx(Game.light, x, 282, s, 28, fade(CHALK, 0.85))
		w = Game.light.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x + 30
	w += btn(x + w, 282, Game.t("par %s") % m.auteur.pseudo, author_maps.bind(m.auteur.id), true, 28)
	if str(m.get("dapres", "")) != "" and m.dapres != m.auteur.pseudo:
		tx(Game.light, x + w + 16, 282, Game.fit(Game.light, Game.t("d’après %s") % m.dapres, 25, 770 - w), 25, fade(CHALK, 0.85))
	tx(Game.light, x, 330, "%s BPM, %d:%02d, %s, %s" % [Game.bpm_text(float(m.bpm)), int(m.duree) / 60, int(m.duree) % 60, Game.t("%d j’aime") % int(m.aimes), Game.nb(int(m.recus), "%d téléchargement", "%d téléchargements")], 26, fade(CHALK, 0.8))
	if m.choix:
		tx(Game.bold, 1830, 330, Game.t("Sélection"), 26, GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	var y := 376.0
	for d in m.diffs.slice(0, 4):
		tx(Game.light, x, y, Game.fit(Game.light, Game.t({"facile": "Facile", "normal": "Normal", "difficile": "Difficile"}.get(d.nom, d.nom)), 28, 480), 28, CHALK)
		tx(Game.bold, 1830, y, "★ " + _n(float(d.etoiles)), 28, GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
		if float(d.get("lune", 0)) > 0.0:
			tx(Game.bold, 1730, y, Game.t("Lune ") + _n(float(d.lune)), 24, ray(), HORIZONTAL_ALIGNMENT_RIGHT)
		tx(Game.light, 1590, y, Game.t("%d notes") % int(d.notes), 24, fade(CHALK, 0.7), HORIZONTAL_ALIGNMENT_RIGHT)
		y += 40
	if m.diffs.size() > 4:
		tx(Game.light, x, y, Game.t("et %d autres difficultés") % (m.diffs.size() - 4), 24, fade(CHALK, 0.7))
		y += 36
	if m.texte != "":
		y = para(Game.light, x, y + 6, m.texte, 26, fade(CHALK, 0.9), 790, 3)
	y += 24
	var i := here(m)
	var go := Game.t("Entrée télécharger, %s Mo") % _n(maxf(0.1, m.taille / 1048576.0)) if i < 0 else (Game.t("Entrée mettre à jour") if newer(m) else Game.t("Entrée jouer"))
	w = btn(x, y + 14, go, open_map, true, 32, false, Color.TRANSPARENT, true)
	btn(x + w + 14, y + 14, Game.t("J je n’aime plus") if m.aime else Game.t("J j’aime"), like, true, 28)
	if m.mienne:
		btn(1830, y + 14, Game.t("Retirer"), withdraw, true, 24, true, fade(CHALK, 0.8))
	else:
		btn(1830, y + 14, Game.t("Signaler"), report.bind("map", str(m.id)), true, 24, true, fade(CHALK, 0.8))
	y += 62
	draw_rect(Rect2(x, y - 18, 790, 2), fade(CHALK, 0.25))
	var cs: Array = detail.get("coms", [])
	tx(Game.bold, x, y + 22, Game.nb(int(m.coms), "%d commentaire", "%d commentaires"), 28, CHALK)
	btn(1830, y + 22, Game.t("C commenter"), comment, true, 26, true)
	y += 66
	for c in cs.slice(com_scroll):
		if y > 890:
			break
		BLASON.draw(self, Vector2(x + 20, y - 4), 20, int(c.embleme), BLASON.col(c.c1), BLASON.col(c.c2))
		tx(Game.bold, x + 52, y, c.pseudo, 24, CHALK)
		if c.mien:
			btn(1830, y, Game.t("Effacer"), erase_com.bind(c.id), true, 20, true, fade(CHALK, 0.7))
		else:
			btn(1830, y, Game.t("Signaler"), report.bind("com", str(int(c.id))), true, 20, true, fade(CHALK, 0.7))
		y = para(Game.light, x + 52, y + 30, c.texte, 24, fade(CHALK, 0.9), 700, 2) + 14

func _draw_player() -> void:
	if detail.get("joueur") == null:
		tx(Game.light, 1040, 300, Game.t("Chargement"), 30, fade(CHALK, 0.7))
		return
	var j: Dictionary = detail.joueur
	var y := _card(j, 1040, true)
	var x := 1040.0
	var me: bool = j.id == Reseau.joueur.get("id", "")
	if tab == "scores" and int(items[at].get("rejeu", 0)) == 1:
		x += btn(x, y, Game.t("V voir sa partie"), watch, true, 30, false, Color.TRANSPARENT, true) + 14
	if not me:
		x += btn(x, y, Game.t("Retirer des amis") if j.ami else Game.t("Ajouter en ami"), friend.bind(j), true, 28) + 14
	if int(j.maps) > 0:
		x += btn(x, y, Game.t("Ses maps (%d)") % int(j.maps), author_maps.bind(j.id), true, 28) + 14
	if not me:
		btn(1830, y, Game.t("Signaler"), report.bind("joueur", str(j.id)), true, 22, true, fade(CHALK, 0.7))
	y += 60
	tx(Game.bold, 1040, y, Game.t("Meilleures parties"), 30, CHALK)
	if int(j.get("bonus", 0)) > 0:
		tx(Game.light, 1830, y, Game.t("Bonus de maps jouées : +%d pp") % int(j.bonus), 24, fade(CHALK, 0.8), HORIZONTAL_ALIGNMENT_RIGHT)
	y += 46
	# comme dans osu! : la meilleure compte à 100 %, la suivante à 95 %, puis 90 %…
	var rank := -1
	for s in detail.scores:
		rank += 1
		if y > 930:
			break
		var f := find(str(s.carte))
		var nm := "%s, %s" % [Game.songs[f[0]].title, Game.diff_name(f[0], f[1])] if not f.is_empty() else (Game.t("Une map que tu n’as pas") if str(s.carte).begins_with("c:") else Game.t("Une carte importée"))
		badge(Vector2(1053, y - 10), str(s.rang), 15)
		tx(Game.light, 1080, y, Game.fit(Game.light, nm, 27, 420), 27, CHALK)
		tx(Game.light, 1080, y + 25, "%s  %s" % [(Game.t("%.2f %%") % float(s.precis)).replace(".", Game.dot()), s.mods], 21, fade(CHALK, 0.75))
		var won := float(s.get("points", 0))
		if won >= 0.5:
			var share := pow(0.95, rank)
			tx(Game.bold, 1830, y, "%d pp" % roundi(won), 28, CHALK, HORIZONTAL_ALIGNMENT_RIGHT)
			tx(Game.light, 1830, y + 25, Game.t("compte à %d %% : %d pp") % [roundi(share * 100.0), roundi(won * share)], 21, fade(CHALK, 0.75), HORIZONTAL_ALIGNMENT_RIGHT)
		if not f.is_empty():
			hot.append({"r": Rect2(1036, y - 28, 800, 56), "f": func(): st.song = f[0]; st.diff = f[1]; tab = "scores"; load_tab()})
		y += 58

## Carte de joueur : emblème, titre, niveau, points. Renvoie la hauteur suivante.
func _card(j: Dictionary, x: float, night: bool) -> float:
	var c := CHALK if night else INK
	var f: Font = Game.light if night else mid
	BLASON.draw(self, Vector2(x + 76, 292), 76, int(j.embleme), BLASON.col(j.c1), BLASON.col(j.c2))
	tx(Game.bold, x + 184, 264, j.pseudo, Game.fit_size(Game.bold, j.pseudo, 58, 36, 560), c)
	tx(Game.bold, x + 186, 304, Game.t(j.titre) if j.titre != "" else "", 28, GOLD if night else c)
	var l := PRO.level(int(j.xp))
	tx(f, x + 186, 344, Game.t("Niveau %d") % l[0], 28, c)
	draw_rect(Rect2(x + 330, 330, 400, 12), fade(c, 0.25))
	draw_rect(Rect2(x + 330, 330, 400.0 * l[1] / l[2], 12), GOLD if night else c)
	var y := 416.0
	var bits := [Game.thousands(int(j.points)) + " pp", Game.nb(int(j.parties), "%d partie", "%d parties"), Game.t("%d succès") % j.get("succes", []).size()]
	if int(j.get("place", 0)) > 0:
		bits.push_front(Game.t("Place %d") % int(j.place))
	tx(Game.bold, x, y, "   ".join(bits), 28, c)
	if j.bio != "":
		y = para(f, x, y + 44, j.bio, 26, c, 780, 3) - 20
	return y + 58

func _draw_judge() -> void:
	if items.is_empty():
		return
	var x: Dictionary = items[at]
	para(Game.light, 1040, 240, str(x.nom), 32, CHALK, 780, 5)
	para(Game.light, 1040, 460, str(x.raisons), 26, fade(CHALK, 0.8), 780, 6)
	var y := 680.0
	for a in {"map": [["montrer", "Laisser en ligne"], ["cacher", "Masquer"], ["choisir", "Mettre en sélection, ou l’enlever"]], "com": [["effacer", "Effacer le commentaire"]], "joueur": [["gracier", "Ne rien faire"], ["bannir", "Suspendre le joueur"]]}[x.genre]:
		btn(1040, y, Game.t(a[1]), judge.bind(a[0]), true, 34)
		y += 64

func _draw_door() -> void:
	_side(false)
	tx(Game.bold, 90, 300, Game.t("Rejoins la commu"), 76, INK)
	var y := 370.0
	for s in ["Tes scores au classement mondial", "Tes niveaux partagés avec tout le monde", "Les parties des meilleurs à regarder"]:
		draw_circle(Vector2(100, y - 10), 7, INK)
		tx(mid, 124, y, Game.t(s), 32, INK)
		y += 54
	tx(mid, 90, y + 30, Game.t("Pas d’e-mail demandé. Tu peux jouer sans compte."), 26, INK)
	_side(true)
	btn(1040, 310, Game.t("Se connecter"), sign_in, true, 46, false, Color.TRANSPARENT, true)
	btn(1040, 400, Game.t("Créer un compte"), sign_up, true, 46)
	y = 500.0
	for l in Reseau.liens:
		btn(1040, y, Game.t("Continuer avec %s") % l.capitalize(), with.bind(l), true, 38)
		y += 74
	btn(1040, y + 20, Game.t("Mot de passe oublié"), lost, true, 26, false, fade(CHALK, 0.85))
	btn(1040, y + 80, Game.t("Règles et vie privée"), rules, true, 26, false, fade(CHALK, 0.85))
	_foot([], [[Game.t("Tab onglets"), _next_tab.bind(1)], [Game.t("Échap menu"), leave]])

func _draw_me() -> void:
	_side(false)
	var j := Reseau.joueur
	if j.is_empty():
		return
	var y := _card(j, 90, false)
	tx(Game.bold, 90, y + 10, Game.t("Derniers succès"), 30, INK)
	y += 60
	var ks: Array = Game.prog.succes.keys()
	ks.reverse()
	for k in ks.slice(0, 6):
		var s := PRO.info(k)
		if not s.is_empty():
			draw_circle(Vector2(102, y - 10), 9, INK)
			tx(Game.bold, 128, y, Game.t(s[1]), 30, INK)
			tx(mid, 128, y + 28, Game.t(s[2]), 22, soft())
			y += 70
		if y > 900:
			break
	if ks.is_empty():
		tx(mid, 90, y, Game.t("Finis une partie pour gagner le premier"), 28, INK)
	_side(true)
	var rows := profile_rows()
	row = mini(row, rows.size() - 1)
	for i in rows.size():
		var yy := 236.0 + i * 60.0
		var on := i == row
		var f: Font = Game.bold if on else Game.light
		if on:
			pill(Rect2(1020, yy - 38, 832, 54), ray())
		tx(f, 1040, yy, Game.t(rows[i][0]), 32, INK if on else fade(CHALK, 0.85))
		if i in [1, 2]:
			if on:
				draw_circle(Vector2(1806, yy - 11), 21, INK)
			draw_circle(Vector2(1806, yy - 11), 18, BLASON.col(j.get("c1" if i == 1 else "c2")))
			if on:
				tx(Game.bold, 1776, yy, "‹ ›", 32, INK, HORIZONTAL_ALIGNMENT_RIGHT)
		else:
			tx(f, 1830, yy, "‹ %s ›" % rows[i][1] if on and i < 4 else rows[i][1], 32, INK if on else CHALK, HORIZONTAL_ALIGNMENT_RIGHT)
		hot.append({"r": Rect2(1030, yy - 42, 810, 58), "f": func(): row = i; rows[i][2].call(1)})
	_foot([[Game.t("Flèches choisir et modifier"), Callable()]], [[Game.t("Tab onglets"), _next_tab.bind(1)], [Game.t("Échap menu"), leave]])

func _draw_awards() -> void:
	for i in PRO.SUCCES.size():
		var s: Array = PRO.SUCCES[i]
		var night := i % 4 >= 2
		_side(night)
		var x: float = [90.0, 520.0, 1030.0, 1450.0][i % 4]
		var y := 226.0 + (i / 4) * 106.0
		var got: bool = Game.prog.succes.has(s[0])
		var c := CHALK if night else INK
		draw_circle(Vector2(x + 14, y - 10), 13, c if got else fade(c, 0.5), got, -1.0 if got else 2.0, true)
		tx(Game.bold, x + 40, y, Game.fit(Game.bold, Game.t(s[1]), 28, 340), 28, c if got else fade(c, 0.7) if night else soft(0.3))
		draw_multiline_string(Game.light if night else mid, Vector2(x + 40, y + 28), Game.t(s[2]), HORIZONTAL_ALIGNMENT_LEFT, 340, 21, 2, fade(c, 0.85) if night else soft(0.12))
	_foot([[Game.t("%d succès sur %d") % [Game.prog.succes.size(), PRO.SUCCES.size()], Callable()]], [[Game.t("Échap retour"), back]])

func _draw_form() -> void:
	_side(false)
	tx(Game.bold, 90, 250, Game.fit(Game.bold, form.title, 64, 800), 64, INK)
	var y := 360.0
	if form.has("code"):
		tx(Game.bold, 90, 470, form.code, 84, INK)
		btn(90, 560, Game.t("Copier"), func(): DisplayServer.clipboard_set(form.code); tell(Game.t("Code copié")), false)
	for i in form.fields.size():
		var f: Dictionary = form.fields[i]
		var on: bool = i == focus
		if f.v is bool:
			draw_rect(Rect2(92, y - 28, 34, 34), INK, false, 3.0)
			if f.v:
				draw_rect(Rect2(99, y - 21, 20, 20), INK)
			tx(Game.bold if on else mid, 146, y, f.l, Game.fit_size(Game.bold, f.l, 32, 22, 720), INK)
			hot.append({"r": Rect2(80, y - 46, 800, 66), "f": func(): focus = i; f.v = not f.v})
			y += 90
			continue
		tx(mid, 90, y, f.l, 26, soft(0.1))
		var s: String = "•".repeat(f.v.length()) if f.get("secret", false) else f.v
		var size := 40
		var w := Game.bold.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		while w > 770 and size > 24:
			size -= 2
			w = Game.bold.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		while w > 770:     # au-delà, on voit la fin
			s = s.substr(4)
			w = Game.bold.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		tx(Game.bold, 90, y + 52, s + ("|" if on and fmod(real, 1.0) < 0.55 else ""), size, INK)
		draw_rect(Rect2(90, y + 68, 780, 4 if on else 2), INK if on else soft(0.3))
		hot.append({"r": Rect2(80, y - 30, 800, 106), "f": func(): focus = i})
		y += 134
	for i in form.get("list", []).size():
		if absi(i - focus) > 6:
			continue
		y = 360.0 + (i - maxi(0, focus - 6)) * 58.0
		if y > 900:
			break
		if i == focus:
			pill(Rect2(66, y - 40, 820, 56), INK)
		tx(Game.bold if i == focus else mid, 98, y, Game.fit(Game.bold, form.list[i][0], 34, 760), 34, day() if i == focus else INK)
		hot.append({"r": Rect2(80, y - 42, 800, 56), "f": form.list[i][1]})
	if form.has("ok"):
		btn(90, y + 30, form.ok, submit_form, false, 40, false, Color.TRANSPARENT, true)
	_side(true)
	y = 360.0
	for s in form.info:
		y = para(Game.light, 1040, y, s, 32, CHALK, 760) + 22
	if form.get("rules", false):
		btn(1040, y + 20, Game.t("Lire les règles"), rules, true)
	_foot([], [[Game.t("Échap retour") if not form.has("code") else Game.t("Entrée c’est noté"), back]])

func _draw_link() -> void:
	both(Game.light, Vector2(960, 380), Game.t("Ton navigateur s’est ouvert. Vérifie qu’il affiche ce code :"), 34)
	both(Game.bold, Vector2(960, 560), link.code, 170)
	both(Game.light, Vector2(960, 650), Game.t("puis continue avec %s. Le jeu attend.") % link.nom, 34)
	_foot([], [[Game.t("Échap annuler"), back]])
