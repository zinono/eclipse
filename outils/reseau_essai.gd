extends Node
# Le vrai jeu contre le serveur d'essai de ce PC : -- --reseau_essai --serveur http://127.0.0.1:8791 [dossier de captures]
var main
var bad := 0
var n := 0
var dir := ""
const NIV := preload("res://scripts/niveau.gd")
func ok(c: bool, s: String) -> void:
	n += 1
	if not c:
		bad += 1
		print("ECHEC ", s)

func shot(nm: String, wait := 1.0) -> void:
	await get_tree().create_timer(wait).timeout
	if dir != "":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(dir.path_join(nm + ".png"))

func screen() -> void:
	await get_tree().process_frame
	while main.busy or main.screen == null:
		await get_tree().process_frame

## Partie complète jouée par un robot à travers les vraies touches enregistrées.
func played(i: int, d: int, miss: int) -> Node:
	var p: Node2D = load("res://scripts/play.gd").new()
	p.main = main
	p.simulated = true
	p.setup(i, d)
	var todo := []
	for s in p.segs:
		for q in s[p.side]:
			todo.append([q.t + randfn(0.0, 0.018), q.lane, true])
			todo.append([q.t + maxf(q.dur, 0.06) + 0.01, q.lane, false])
	todo = todo.filter(func(x): return not x[2] or randi() % miss > 0)
	todo.sort_custom(func(a, b): return a[0] < b[0])
	var k := 0
	while not p.finished and not p.dead and p.t < 400.0:
		p.t += 1.0 / 144.0
		while k < todo.size() and todo[k][0] <= p.t:
			p._log(todo[k][1], todo[k][2])
			p._act(todo[k][1], todo[k][2])
			k += 1
		p.tick(1.0 / 144.0)
	return p

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 3:
		dir = a[3]
	seed(7)
	while not Reseau.ready_to_ask:
		await get_tree().process_frame
	ok(Reseau.open() and "discord" in Reseau.liens, "serveur joint")
	ok(Reseau.stretch("Zed", "motdepasse").length() == 64, "étirement")
	var tag := Crypto.new().generate_random_bytes(3).hex_encode()
	var r: Dictionary
	# joué sans compte : le meilleur score de chaque carte attend le premier compte
	Game.opt.rate = 100
	Game.opt.mods = []
	for miss in [30, 200, 20]:
		var g := played(2, 0, miss)
		var gr: Dictionary = g.result()
		g.free()
		r = await Reseau.submit(gr)
	var kept := Reseau._waiting()
	ok(r.get("garde", false) and kept.size() == 1 and kept[0].qui == "", "un seul score gardé sans compte : %d" % kept.size())
	r = await Reseau.sign_up("a", "motdepasse1")
	ok(r.e == "pseudo", "pseudo trop court : " + r.e)
	r = await Reseau.sign_up("Astre" + tag, "court")
	ok(r.e == "court", "mot de passe court")
	r = await Reseau.sign_up("Astre" + tag, "motdepasse1")
	ok(r.ok and r.d.secours is String and Reseau.connected(), "inscription " + r.e)
	var code: String = r.d.get("secours", "")
	while Reseau.sending:
		await get_tree().process_frame
	r = await Reseau.ask("GET", "/v1/scores?carte=" + Reseau.carte(2, 0).uri_encode())
	ok(r.ok and r.d.mien != null and int(r.d.mien.score) == int(kept[0].score) and Reseau._waiting().is_empty(), "score d'avant le compte envoyé : %s" % [r.d.get("mien")])
	r = await Reseau.sync({"bio": "Je joue la nuit", "embleme": 5, "c1": "ff5c9a", "c2": "5fe6d2"})
	ok(r.ok and int(Reseau.joueur.embleme) == 5, "profil " + r.e)
	# une partie, son score, son enregistrement
	Game.opt.rate = 100
	Game.opt.mods = ["HD"]
	var p = played(0, 1, 60)
	var res: Dictionary = p.result()
	ok(not res.dead and res.trace.length() > 100, "partie du robot : %s, enregistrement %d" % [res.counts, res.trace.length()])
	r = await Reseau.submit(res)
	ok(r.ok and int(r.d.place) >= 1, "score envoyé " + r.e)
	var mine: float = Game.pp_of(res)
	ok(roundi(mine) == int(r.d.valeur) and mine > 1.0, "mêmes pp dans le jeu et au serveur : %.2f, %s" % [mine, r.d.valeur])
	var lst := await Reseau.ask("GET", "/v1/scores?carte=" + Reseau.carte(0, 1).uri_encode())
	ok(lst.ok and lst.d.scores.any(func(x): return roundi(x.points) == int(r.d.valeur)), "pp dans la liste des scores")
	var rp: Dictionary = p.read_replay(res.trace)
	ok(not rp.is_empty() and rp.empreinte == Game.chart_print(0, 1), "enregistrement lisible")
	for fps in [60.0, 144.0, 37.0]:
		var q: Node2D = load("res://scripts/play.gd").new()
		q.main = main
		q.simulated = true
		q.rejeu = rp.merged({"nom": "moi"})
		q.setup(0, 1)
		while not q.finished and not q.dead and q.t < 400.0:
			q.t += 1.0 / fps
			q.tick(1.0 / fps)
		var x: Dictionary = q.result()
		ok(x.counts == res.counts and x.combo == res.combo, "rejeu à %d im/s : %s, attendu %s" % [fps, x.counts, res.counts])
		ok(absf(x.score - res.score) < res.score * 0.01, "score du rejeu à %d im/s : %d, attendu %d" % [fps, x.score, res.score])
		q.free()
	for s in ["", "AAAA", res.trace.left(200), "A".repeat(4000)]:
		ok(p.read_replay(s).is_empty(), "enregistrement abîmé refusé")
	p.free()
	# publier, retélécharger dans un autre compte
	Game.opt.mods = []
	var id := NIV.copie(2, false)
	Game.load_library()
	var i := Game.index_of(id)
	r = await Reseau.publish(i, "Premier essai", false)
	ok(r.e == "droits", "publier sans confirmer : " + r.e)
	r = await Reseau.publish(i, "Premier essai", true)
	ok(r.ok, "publier " + r.e)
	ok(Reseau.carte(Game.index_of(id), 0).begins_with("c:"), "carte en ligne")
	r = await Reseau.ask("GET", "/v1/maps/" + id)
	ok(r.ok and int(r.d.map.rev) == int(Game.songs[Game.index_of(id)].rev), "version gardée")
	var m: Dictionary = r.d.map
	await Reseau.sign_out()
	ok(not Reseau.connected() and not FileAccess.file_exists(Reseau.COMPTE), "déconnexion")
	r = await Reseau.sign_in("Astre" + tag, "mauvais mot")
	ok(r.e == "identifiants", "mauvais mot de passe")
	r = await Reseau.sign_up("Lune" + tag, "motdepasse2")
	ok(r.ok, "second compte " + r.e)
	Game.remove_song(Game.index_of(id))
	r = await Reseau.fetch(m)
	i = Game.index_of(id)
	ok(r.ok and i >= 0 and Game.songs[i].get("recu", "") == "Astre" + tag and Game.songs[i].enligne, "map reçue " + str(r))
	var bad_m := m.duplicate()
	bad_m.sha = "0".repeat(64)
	r = await Reseau.fetch(bad_m)
	ok(r.e == "abime", "fichier différent de son empreinte refusé")
	p = played(i, 1, 90)
	res = p.result()
	p.free()
	r = await Reseau.submit(res)
	ok(r.ok, "score sur une map de la commu " + r.e)
	r = await Reseau.ask("POST", "/v1/maps/%s/commentaire" % id, {"texte": "Trop bien, le passage à la Lune !"})
	ok(r.ok, "commentaire")
	r = await Reseau.ask("POST", "/v1/maps/%s/aime" % id, {"oui": true})
	ok(r.ok and int(r.d.aimes) == 1, "aimer")
	# un joueur passe devant : la partie de celui de devant est proposée, et l'autre l'apprend
	p = played(0, 1, 4)
	res = p.result()
	p.free()
	r = await Reseau.submit(res)
	ok(r.ok and r.d.rival is Dictionary and int(r.d.rival.score) > int(res.score) and int(r.d.rival.rejeu) == 1, "rival juste devant : %s" % [r.d.get("rival")])
	await Reseau.sign_out()
	r = await Reseau.sign_in("Astre" + tag, "motdepasse1")
	await Reseau.look()
	ok(Reseau.news.get("coms", []).size() == 1 and Reseau.news.coms[0].pseudo == "Lune" + tag, "commentaire annoncé : %s" % [Reseau.news])
	Reseau.news["places"] = [{"carte": "o:heure_doree/normal", "pseudo": "Lune" + tag, "titre": null}]
	Reseau.news["combien"] = 2
	Reseau.news["maps"] = [{"titre": "Marée haute"}, {"titre": "Un titre assez long pour déborder"}]
	main.menu_at = 8
	main.show_menu()
	await screen()
	await shot("nouvelles", 1.8)
	await Reseau.seen()
	Reseau.news_next = 0
	await Reseau.look()
	ok(Reseau.news.get("coms", []).is_empty(), "nouvelles lues une fois")
	main.menu_at = 0
	await Reseau.sign_out()
	r = await Reseau.sign_in("Lune" + tag, "motdepasse2")
	ok(r.ok, "retour au second compte")
	# hors ligne : le score attend
	var real: String = Reseau.adresse
	Reseau.adresse = "http://127.0.0.1:9"
	res = played(1, 0, 70).result()
	r = await Reseau.submit(res)
	ok(r.get("garde", false) and Reseau._waiting().size() == 1, "score gardé sans réseau")
	Reseau.adresse = real
	await Reseau.flush()
	ok(Reseau._waiting().is_empty(), "score envoyé au retour")
	r = await Reseau.ask("GET", "/v1/scores?carte=" + Reseau.carte(1, 0).uri_encode())
	ok(r.ok and r.d.mien != null, "score en attente bien arrivé")
	# écrans
	for w in [["maps", {"tab": "maps"}], ["classement", {"tab": "classement"}], ["profil", {"tab": "profil"}], ["scores", {"tab": "scores", "song": 0, "diff": 1}]]:
		main.show_online(w[1])
		await screen()
		await shot(w[0], 1.8)
		ok(main.screen.tab == w[0] and main.screen.err == "", "écran " + w[0] + " " + main.screen.err)
		if w[0] == "maps":
			ok(not main.screen.items.is_empty() and main.screen.detail.has("coms"), "liste et fiche")
	# revoir la partie du premier joueur, puis revenir
	var s = main.screen
	var k: int = s.items.map(func(x): return x.pseudo).find("Astre" + tag)
	ok(k >= 0, "score visible des autres")
	s.pick(k)
	await get_tree().create_timer(0.6).timeout
	s.watch()
	while main.screen == s:
		await get_tree().process_frame
	await screen()
	ok(main.screen.get("rejeu") is Dictionary and Game.opt.mods == ["HD"], "partie relancée avec ses modificateurs")
	await shot("rejeu", 6.0)
	main.screen.leave()
	await screen()
	ok(main.screen.get("tab") == "scores" and Game.opt.mods == [], "retour aux scores, réglages rendus")
	s = main.screen
	s.set_tab("profil")
	s.sub = "succes"
	await shot("succes")
	s.sub = ""
	s.sign_up()
	for x in ["Zoé", "\t", "a", "b", "\b", "c"]:
		var e := InputEventKey.new()
		e.pressed = true
		if x in ["\t", "\b"]:
			e.keycode = KEY_TAB if x == "\t" else KEY_BACKSPACE
			s._input(e)
		else:
			for c in x:
				e = InputEventKey.new()
				e.pressed = true
				e.unicode = c.unicode_at(0)
				s._input(e)
	ok(s.form.fields[0].v == "Zoé" and s.form.fields[1].v == "ac", "saisie au clavier : %s %s" % [s.form.fields[0].v, s.form.fields[1].v])
	await shot("inscription")
	s.back()
	ok(s.form.is_empty() and main.screen == s, "Échap ferme le formulaire")
	# ami ajouté par son pseudo : inconnu, soi-même, puis pour de vrai
	s.set_tab("classement")
	for q in [["", "pseudo"], ["PersonneIci", "Aucun joueur"], [Reseau.joueur.pseudo, "toi"]]:
		s.add_friend()
		s.form.fields[0].v = q[0]
		s.submit_form()
		while s.working != "":
			await get_tree().process_frame
		ok(not s.form.is_empty() and s.say.contains(q[1]), "ami refusé « %s » : %s" % [q[0], s.say])
	var other := {"pseudo": ("Lune" if str(Reseau.joueur.pseudo).begins_with("Astre") else "Astre") + tag}
	s.add_friend()
	s.form.fields[0].v = " " + str(other.pseudo).to_upper() + " "
	s.submit_form()
	while s.working != "" or s.loading:
		await get_tree().process_frame
	ok(s.form.is_empty() and s.amis and s.items.any(func(x): return x.pseudo == other.pseudo), "ami ajouté par son nom : %s" % s.say)
	await shot("ami")
	s.amis = false
	s.set_tab("maps")
	await get_tree().create_timer(0.5).timeout
	s._publish(id)
	await shot("publier")
	var warned := func() -> bool: return s.form.get("info", []).any(func(x): return x.begins_with(Game.t("Attention : les notes de %s ont changé. Leurs scores en ligne seront archivés et ne compteront plus.").get_slice("%s", 0)))
	for w in 100:
		if not s.form.is_empty():
			break
		await get_tree().process_frame
	ok(not s.form.is_empty() and not warned.call(), "mêmes notes : pas d'avertissement")
	s.form = {}
	var ed = NIV.new()
	ed.open(id)
	ed.add(0, 0, ed.length - 1.0)
	ok(ed.save(), "map modifiée")
	Game.load_library()
	s._publish(id)
	for w in 300:
		if not s.form.is_empty():
			break
		await get_tree().process_frame
	ok(warned.call(), "notes changées : avertissement %s" % [s.form.get("info", [])])
	s.form = {}
	var f: Dictionary = played(0, 1, 80).result()
	main.show_results(f)
	await screen()
	await shot("resultat", 4.0)
	main.screen.rival = {"id": "x", "pseudo": "Astre", "score": int(f.score) + 5210, "rejeu": 1}
	await shot("rival", 0.3)
	var rs = main.screen
	rs._copy()
	while rs.said != Game.t("Image copiée : colle-la avec Ctrl V") and rs.panel_t < 20.0:
		await get_tree().process_frame
	ok(rs.said == Game.t("Image copiée : colle-la avec Ctrl V"), "image copiée : " + rs.said)
	ok(main.screen.net.is_valid_int(), "score envoyé : " + main.screen.net)
	main.show_menu()
	await screen()
	ok(Game.held.is_empty() and Game.opt.mods == [], "réglages rendus")
	await shot("menu", 1.5)
	# Discord : le jeu attend tant que le navigateur n'a pas fini
	r = await Reseau.link_start("discord")
	ok(r.ok and str(r.d.page).begins_with(Reseau.adresse + "/") and r.d.code.length() == 4, "lien Discord " + r.e)
	var lk := await Reseau.link_next(r.d.id, r.secret)
	ok(lk.ok and lk.d.etat == "attente", "attente du navigateur")
	lk = await Reseau.link_next(r.d.id, "faux")
	ok(not lk.ok, "secret faux refusé")
	# secours et suppression
	r = await Reseau.rescue("Astre" + tag, code, "nouveaumot3")
	ok(r.ok and r.d.secours != code, "code de secours " + r.e)
	r = await Reseau.new_word("nouveaumot3", "encoreunmot4")
	ok(r.ok, "changer le mot de passe " + r.e)
	r = await Reseau.erase("Astre" + tag, "encoreunmot4")
	ok(r.ok and not Reseau.connected(), "compte supprimé " + r.e)
	r = await Reseau.ask("GET", "/v1/maps/" + id)
	ok(r.e == "introuvable", "ses maps partent avec lui")
	print("RESEAU %s %d vérifications" % ["OK" if bad == 0 else "ECHEC(S) %d sur" % bad, n])
	get_tree().quit()
