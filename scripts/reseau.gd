extends Node
## Liaison avec le serveur du jeu : compte, scores en attente, maps. Sans réseau, le jeu marche comme avant.
signal changed                  # connexion, déconnexion, profil modifié
const COMPTE := "user://compte.json"
const ATTENTE := "user://attente.json"
const ANNONCE := "https://raw.githubusercontent.com/zinono/eclipse/main/serveur.json"
const PRO := preload("res://scripts/progres.gd")
const ERREURS := {
	"reseau": "Pas de connexion au serveur", "ferme": "L’espace en ligne n’est pas encore ouvert", "panne": "Le serveur a un souci, réessaie plus tard", "trop_vite": "Trop d’essais, attends un peu",
	"identifiants": "Pseudo, mot de passe ou code incorrect", "pseudo": "Pseudo : 3 à 16 lettres, chiffres, _ . ou -", "pseudo_interdit": "Ce pseudo n’est pas permis", "pseudo_pris": "Ce pseudo est déjà pris",
	"connexion": "Connecte-toi d’abord", "banni": "Ce compte est suspendu", "expire": "Trop tard, recommence", "indisponible": "Cette connexion n’est pas disponible", "introuvable": "Introuvable", "joueur_inconnu": "Aucun joueur de ce nom", "soi_meme": "C’est toi !", "pseudo_vide": "Écris un pseudo",
	"texte_interdit": "Ce texte n’est pas permis", "titre": "Il faut un titre", "droits": "Confirme que tu peux partager cette musique", "trop_gros": "Niveau trop lourd : 20 Mo au plus. Dans l’éditeur, Fiche, remplace la musique par un mp3",
	"pas_a_toi": "Ce niveau appartient à un autre joueur", "retiree": "Ce niveau a été retiré", "deja": "Cette version est déjà en ligne", "trop": "Limite atteinte", "vide": "Écris quelque chose", "fichier": "Fichier refusé",
	"autre_version": "Ta version du niveau n’est plus celle en ligne", "incoherent": "Score refusé", "valeur": "Demande refusée", "interdit": "Réservé aux modérateurs", "abime": "Fichier abîmé ou illisible", "copie": "Cette map existe déjà en ligne, avec les mêmes notes", "occupe": "Une autre version vient d’être envoyée, réessaie", "sans_rejeu": "Mets le jeu à jour pour envoyer tes scores", "differents": "Les deux mots de passe sont différents", "court": "Mot de passe : 8 caractères au moins"}
var adresse := ""
var discord := ""                # identifiant public du jeu chez Discord, pour le statut
var liens: Array = []            # connexions proposées par le serveur : discord, google
var jeton := ""
var joueur := {}
var ready_to_ask := false
var sending := false
var news := {}
var news_next := 0

func _ready() -> void:
	var c = JSON.parse_string(FileAccess.get_file_as_string("res://serveur.json")) if FileAccess.file_exists("res://serveur.json") else null
	if c is Dictionary:
		adresse = _clean(c.get("adresse"))
		discord = _digits(c.get("discord"))
	var a := OS.get_cmdline_user_args()
	var k := a.find("--serveur")
	var tests := a.size() > 0
	if k >= 0 and k + 1 < a.size() and a[k + 1].begins_with("http://127.0.0.1:"):
		adresse = a[k + 1]
	elif tests:
		adresse = ""     # les essais ne touchent jamais le vrai serveur
	if tests:
		discord = ""
	var d = JSON.parse_string(FileAccess.get_file_as_string(COMPTE)) if FileAccess.file_exists(COMPTE) else null
	if d is Dictionary and d.get("jeton") is String and d.get("joueur") is Dictionary:
		jeton = d.jeton
		joueur = d.joueur
	if not tests:
		# l'adresse peut changer sans mise à jour du jeu
		var r := await _http("GET", ANNONCE, PackedStringArray(), PackedByteArray(), 8.0)
		var n = JSON.parse_string(r.body.get_string_from_utf8()) if r.code == 200 else null
		if n is Dictionary and _clean(n.get("adresse")) != "":
			adresse = _clean(n.adresse)
		if n is Dictionary and _digits(n.get("discord")) != "":
			discord = _digits(n.discord)
	await hello()

func _clean(x) -> String:
	return x.trim_suffix("/") if x is String and x.begins_with("https://") and x.length() < 200 else ""

func _digits(x) -> String:
	return x if x is String and x.length() > 10 and x.length() < 25 and x.is_valid_int() else ""

func hello() -> void:
	if adresse != "":
		var r := await ask("GET", "/v1")
		if r.ok:
			liens = r.d.get("liens", [])
		if jeton != "":
			var m := await ask("GET", "/v1/moi")
			if m.ok:
				_who(m.d.joueur)
			elif m.code == 401 or m.code == 403:
				forget()
			flush()
	ready_to_ask = true
	changed.emit()

func open() -> bool:
	return adresse != ""

func connected() -> bool:
	return jeton != "" and adresse != ""

## Attend un travail, puis rend la réponse seulement si l'écran qui l'a demandé existe encore.
func after(who: Node, work: Callable, then: Callable) -> void:
	var r = await work.call()
	if is_instance_valid(who) and not who.is_queued_for_deletion():
		then.call(r)

func text(e: String) -> String:
	return Game.t(ERREURS.get(e, "Le serveur a un souci, réessaie plus tard"))

func _http(m: String, url: String, h: PackedStringArray, body: PackedByteArray, limit: float, file := "", watch := Callable()) -> Dictionary:
	var q := HTTPRequest.new()
	q.use_threads = true
	q.timeout = limit
	q.body_size_limit = 40000000
	q.max_redirects = 3
	if file != "":
		q.download_file = file
	add_child(q)
	var err := q.request_raw(url, h, {"GET": HTTPClient.METHOD_GET, "POST": HTTPClient.METHOD_POST, "PUT": HTTPClient.METHOD_PUT, "DELETE": HTTPClient.METHOD_DELETE}[m], body)
	if err != OK:
		q.queue_free()
		return {"code": 0, "body": PackedByteArray(), "h": PackedStringArray()}
	var out := []
	q.request_completed.connect(func(res, code, hh, b): out.append_array([res, code, hh, b]))
	while out.is_empty():
		if watch.is_valid() and q.get_body_size() > 0:
			watch.call(float(q.get_downloaded_bytes()) / q.get_body_size())
		await get_tree().process_frame
	q.queue_free()
	return {"code": out[1] if out[0] == HTTPRequest.RESULT_SUCCESS else 0, "h": out[2], "body": out[3]}

## Demande au serveur. Renvoie {ok, code, d, e} : `e` est un code d'erreur à passer à text().
func ask(m: String, path: String, b := {}, raw := PackedByteArray(), file := "", watch := Callable()) -> Dictionary:
	if adresse == "":
		return {"ok": false, "code": 0, "d": {}, "e": "ferme"}
	var h := PackedStringArray(["User-Agent: Eclipse/" + Maj.version])
	if jeton != "":
		h.append("Authorization: Bearer " + jeton)
	var body := raw
	if m == "POST":
		h.append("Content-Type: application/json")
		body = JSON.stringify(b).to_utf8_buffer()
	var r := await _http(m, adresse + path, h, body, 180.0 if not raw.is_empty() or file != "" else 15.0, file, watch)
	if file != "" and r.code == 200:
		return {"ok": true, "code": 200, "d": {}, "e": "", "h": r.h}
	var d = JSON.parse_string(r.body.get_string_from_utf8()) if r.body.size() > 0 else null
	if not d is Dictionary:
		return {"ok": false, "code": r.code, "d": {}, "e": "reseau" if r.code == 0 else "panne"}
	var e := str(d.get("erreur", ""))
	if e == "connexion" and jeton != "":
		forget()
	return {"ok": r.code == 200 and e == "", "code": r.code, "d": d, "e": e}

# ---------------------------------------------------------------- compte
## Mot de passe étiré ici (PBKDF2, 40 000 tours) : le serveur ne voit jamais le vrai.
static func stretch(pseudo: String, word: String) -> String:
	var c := Crypto.new()
	var key := word.to_utf8_buffer()
	var salt := ("eclipse-compte-1|" + pseudo.to_lower()).to_utf8_buffer()
	salt.append_array(PackedByteArray([0, 0, 0, 1]))
	var u := c.hmac_digest(HashingContext.HASH_SHA256, key, salt)
	var a := [u.decode_s64(0), u.decode_s64(8), u.decode_s64(16), u.decode_s64(24)]
	for i in 39999:
		u = c.hmac_digest(HashingContext.HASH_SHA256, key, u)
		a[0] ^= u.decode_s64(0)
		a[1] ^= u.decode_s64(8)
		a[2] ^= u.decode_s64(16)
		a[3] ^= u.decode_s64(24)
	for i in 4:
		u.encode_s64(i * 8, a[i])
	return u.hex_encode()

func _stretch(pseudo: String, word: String) -> String:
	var o := [""]
	var id := WorkerThreadPool.add_task(func(): o[0] = stretch(pseudo, word))
	while not WorkerThreadPool.is_task_completed(id):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(id)
	return o[0]

func _who(j: Dictionary) -> void:
	for k in joueur:
		if k in ["passe", "liens"] and not j.has(k):
			j[k] = joueur[k]
	joueur = j
	# la progression la plus avancée l'emporte, sur ce PC comme en ligne
	Game.prog.xp = maxi(Game.prog.xp, int(j.get("xp", 0)))
	for s in j.get("succes", []):
		if not Game.prog.succes.has(s):
			Game.prog.succes[s] = 0
	_keep()
	changed.emit()

func _keep() -> void:
	var f := FileAccess.open(COMPTE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"jeton": jeton, "joueur": joueur}))

func forget() -> void:
	news = {}
	news_next = 0
	jeton = ""
	joueur = {}
	if FileAccess.file_exists(COMPTE):
		DirAccess.remove_absolute(COMPTE)
	changed.emit()

func _enter(r: Dictionary) -> Dictionary:
	if r.ok and r.d.has("jeton"):
		jeton = r.d.jeton
		joueur = {}
		news = {}
		news_next = 0
		_who(r.d.joueur)
		sync()
		flush()
	return r

func sign_up(pseudo: String, word: String) -> Dictionary:
	if word.length() < 8:
		return {"ok": false, "code": 0, "d": {}, "e": "court"}
	return _enter(await ask("POST", "/v1/inscription", {"pseudo": pseudo, "passe": await _stretch(pseudo, word)}))

func sign_in(pseudo: String, word: String) -> Dictionary:
	return _enter(await ask("POST", "/v1/connexion", {"pseudo": pseudo, "passe": await _stretch(pseudo, word)}))

func rescue(pseudo: String, code: String, word: String) -> Dictionary:
	if word.length() < 8:
		return {"ok": false, "code": 0, "d": {}, "e": "court"}
	return _enter(await ask("POST", "/v1/secours", {"pseudo": pseudo, "code": code, "passe": await _stretch(pseudo, word)}))

func new_word(old: String, word: String) -> Dictionary:
	if word.length() < 8:
		return {"ok": false, "code": 0, "d": {}, "e": "court"}
	var p: String = joueur.pseudo
	var b := {"passe": await _stretch(p, word)}
	if joueur.get("passe", false):
		b.ancien = await _stretch(p, old)
	return _enter(await ask("POST", "/v1/passe", b))

func sign_out() -> void:
	await ask("POST", "/v1/deconnexion")
	forget()

func erase(pseudo: String, word: String) -> Dictionary:
	var b := {"pseudo": pseudo}
	if joueur.get("passe", false):
		b.passe = await _stretch(joueur.pseudo, word)
	var r := await ask("POST", "/v1/adieu", b)
	if r.ok:
		forget()
	return r

## Discord ou Google : le navigateur s'ouvre, le jeu attend le résultat. `flux` garde de quoi le demander.
func link_start(who: String) -> Dictionary:
	var secret := Crypto.new().generate_random_bytes(32).hex_encode()
	var r := await ask("POST", "/v1/lien/debut", {"fournisseur": who, "defi": secret.sha256_text()})
	if r.ok:
		r.secret = secret
	return r

func link_next(id: String, secret: String, pseudo := "") -> Dictionary:
	var b := {"id": id, "secret": secret}
	if pseudo != "":
		b.pseudo = pseudo
	return _enter(await ask("POST", "/v1/lien/suite", b))

## Envoie la progression locale et les changements de profil.
func sync(x := {}) -> Dictionary:
	if not connected():
		return {"ok": false, "code": 0, "d": {}, "e": "connexion"}
	var b := x.duplicate()
	b.xp = Game.prog.xp
	b.succes = Game.prog.succes.keys()
	var r := await ask("POST", "/v1/moi", b)
	if r.ok:
		_who(r.d.joueur)
	return r

# ---------------------------------------------------------------- scores
## Nom d'une carte pour le serveur : d'origine, de la communauté, ou importée (reconnue à ses notes).
func carte(i: int, d: int) -> String:
	var s: Dictionary = Game.songs[i]
	if s.kind == "original":
		return "o:%s/%s" % [s.id, s.order[d]]
	if s.kind == "perso" and s.get("enligne", false):
		return "c:%s/%s" % [s.id, s.order[d]]
	return "i:" + Game.chart_print(i, d)

## Retrouve une carte du serveur dans la bibliothèque : [morceau, difficulté], ou vide.
func spot(c: String) -> Array:
	if not c.left(2) in ["o:", "c:"]:
		return []
	var k := c.substr(2)
	var cut := k.find("/")
	var i := Game.index_of(k.left(cut))
	var d: int = Game.songs[i].order.find(k.substr(cut + 1)) if i >= 0 else -1
	return [i, d] if d >= 0 else []

## Ce qui s'est passé depuis la dernière visite, demandé toutes les cinq minutes au plus.
func look() -> void:
	if not connected() or Time.get_ticks_msec() < news_next:
		return
	news_next = Time.get_ticks_msec() + 300000
	var r := await ask("GET", "/v1/nouvelles")
	if r.ok:
		news = r.d

## Tout est vu : le serveur repart de là.
func seen() -> void:
	var n := int(news.get("quand", 0))
	news = {}
	if n > 0:
		await ask("POST", "/v1/nouvelles", {"quand": n})

func _waiting() -> Array:
	var a = JSON.parse_string(FileAccess.get_file_as_string(ATTENTE)) if FileAccess.file_exists(ATTENTE) else null
	return a if a is Array else []

func _wait(a: Array) -> void:
	if a.is_empty():
		if FileAccess.file_exists(ATTENTE):
			DirAccess.remove_absolute(ATTENTE)
		return
	var f := FileAccess.open(ATTENTE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(a.slice(-120)))

## Envoie un score ; sans réseau, il part à la prochaine connexion.
func submit(r: Dictionary) -> Dictionary:
	var b := {"carte": carte(r.song, r.diff), "empreinte": Game.chart_print(r.song, r.diff), "comptes": r.counts, "combo": r.combo, "score": r.score, "eclats": int(r.get("eclats", 0)), "mods": r.modlist, "vitesse": r.rate, "rejeu": r.trace, "qui": joueur.get("id", "")}
	if not connected():     # gardé pour le compte créé plus tard : le meilleur score de chaque carte suffit
		b.qui = ""
		var a := _waiting()
		var old := a.filter(func(x): return x.get("qui", "") == "" and x.carte == b.carte)
		if old.is_empty() or old[0].score < b.score:
			_wait(a.filter(func(x): return not x in old) + [b])
		return {"ok": false, "code": 0, "d": {}, "e": "connexion", "garde": true}
	var q := await ask("POST", "/v1/scores", b)
	if not q.ok and q.code in [0, 429, 500, 502, 503]:
		_wait(_waiting() + [b])
		q.garde = true
	elif q.ok:
		joueur.points = q.d.get("points", 0)
		_keep()
		sync()
	return q

func flush() -> void:
	if sending or not connected():
		return
	sending = true
	var left := _waiting()
	for x in left:     # joués avant d'avoir un compte : ils reviennent au premier qui se connecte ici
		if x.get("qui", "") == "":
			x.qui = joueur.get("id", "")
	_wait(left)
	while not left.is_empty():
		var b: Dictionary = left[0]
		if b.get("qui", "") == joueur.get("id", ""):     # jamais au nom d'un autre compte
			b.comptes = b.comptes.map(func(x): return int(x))
			var q := await ask("POST", "/v1/scores", b)
			if not q.ok and q.code in [0, 429, 500, 502, 503]:
				break
		left.pop_front()
		_wait(left)
	sending = false

# ---------------------------------------------------------------- maps
## Télécharge et installe un niveau. Renvoie {ok, e, id}.
func fetch(m: Dictionary, watch := Callable()) -> Dictionary:
	var to := "user://reception_%s.eclipse" % str(m.id).left(12)
	var r := await ask("GET", "/v1/maps/%s/fichier" % str(m.id).uri_encode(), {}, PackedByteArray(), to, watch)
	if not r.ok:
		DirAccess.remove_absolute(to)
		return {"ok": false, "e": r.e, "id": ""}
	var out := []
	var mine: bool = joueur.get("id", "") == m.auteur.id
	var id := WorkerThreadPool.add_task(func(): out.append(_install(to, m, mine)))
	while not WorkerThreadPool.is_task_completed(id):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(id)
	DirAccess.remove_absolute(to)
	if out[0]:
		Game.load_library()
	return {"ok": out[0], "e": "" if out[0] else "abime", "id": m.id}

static func _install(p: String, m: Dictionary, mine: bool) -> bool:
	var N = load("res://scripts/niveau.gd")
	if FileAccess.get_sha256(p) != str(m.sha):
		return false
	var r: Dictionary = N.unpack(p)
	if r.is_empty() or r.niveau.id != m.id:
		return false
	if FileAccess.file_exists(N.path_of(m.id).path_join("song.json")):
		N.keep_version(m.id)
		r.niveau.drop_draft()
	r.niveau.enligne = true
	r.niveau.recu = "" if mine else str(m.auteur.pseudo)
	return r.niveau.install(r.bytes, r.rev)

## Publie un niveau de la bibliothèque. `say` reçoit l'avancement.
func publish(i: int, note: String, rights: bool) -> Dictionary:
	var N = load("res://scripts/niveau.gd")
	var s: Dictionary = Game.songs[i]
	Game.ensure(i)
	var to := "user://envoi.eclipse"
	var out := []
	var task := WorkerThreadPool.add_task(func(): out.append(N.pack(s.id, to)))
	while not WorkerThreadPool.is_task_completed(task):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	var bytes := FileAccess.get_file_as_bytes(to)
	var sum := FileAccess.get_sha256(to)
	DirAccess.remove_absolute(to)
	if not out[0] or bytes.is_empty():
		return {"ok": false, "code": 0, "d": {}, "e": "abime"}
	if bytes.size() > 20 * 1024 * 1024:
		return {"ok": false, "code": 0, "d": {}, "e": "trop_gros"}
	var d := []
	for k in s.order:
		var c: Dictionary = s.charts[k]
		var hits := func(a: Array) -> int: return a.reduce(func(q, n): return q + (2 if n[2] > 0.0 else 1), 0)
		var sun: int = hits.call(c.soleil)
		var moon: int = hits.call(c.lune)
		d.append({"nom": k, "notes": mini(c.soleil.size(), c.lune.size()) if not c.lune.is_empty() and not s.gates.is_empty() else c.soleil.size(), "max": maxi(1, sun + moon), "portes": s.gates.size(), "etoiles": snappedf(clampf(s.stats[k].star, 0.0, 15.0), 0.01), "empreinte": Game.chart_print(i, s.order.find(k))})
	var raw = N.read(N.path_of(s.id).path_join("song.json"))
	var r := await ask("POST", "/v1/maps", {"id": s.id, "titre": raw.title, "artiste": s.artist, "texte": note, "droits": rights, "bpm": s.bpm, "duree": s.duration, "c1": s.colors[0].right(6), "c2": s.colors[1].right(6), "rev": int(s.rev), "taille": bytes.size(), "sha": sum, "diffs": d})
	if not r.ok:
		return r
	r = await ask("PUT", "/v1/maps/%s/fichier" % s.id, {}, bytes)
	if r.ok:
		raw.enligne = true
		N.write(N.path_of(s.id).path_join("song.json"), raw)
		Game.load_library()
		PRO.grant("publie")
		Game.save()
		sync()
	return r
