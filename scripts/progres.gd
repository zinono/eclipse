extends RefCounted
## Progression du joueur, gardée sur ce PC : expérience, niveau, succès et titres.
## [identifiant, nom, ce qu'il faut faire, titre débloqué]
const SUCCES := [
	["premier", "Première lumière", "Finir une partie", "Débutant"],
	["dix", "Habitué", "Finir 10 parties", ""],
	["cent", "Increvable", "Finir 100 parties", "Vétéran"],
	["combo100", "En rythme", "Combo de 100", ""],
	["combo500", "Marathon", "Combo de 500", "Marathonien"],
	["rang_s", "Éclat", "Obtenir un rang S", ""],
	["parfait", "Sans une ombre", "Finir sans rater une seule note", "Sans faute"],
	["cent_pc", "Éclipse totale", "100 % de précision en Normal ou plus", "Éclipse totale"],
	["trois_s", "Trinité", "Rang S en Normal sur trois morceaux d’origine", "Astronome"],
	["lune", "Côté obscur", "Plus de 70 % des notes côté Lune, au moins rang B", "Lunaire"],
	["soleil", "Plein soleil", "Rang A sans quitter le Soleil", "Solaire"],
	["couronnes", "Roi soleil", "Trois Couronnes dans une partie", "Couronné"],
	["transits", "Passeur", "Trois transits parfaits dans une partie", ""],
	["rapide", "Vitesse lumière", "Finir à 1,5× avec au moins 85 %", "Éclair"],
	["strict", "Main de fer", "Rang A avec Hard Rock", ""],
	["aveugle", "Les yeux fermés", "Rang B avec Lampe, Caché ou Apparition", "Noctambule"],
	["subite", "Sur un fil", "Finir en Mort subite", "Funambule"],
	["dur", "Supernova", "Finir une carte de 5 étoiles ou plus", "Supernova"],
	["minuit", "Oiseau de nuit", "Jouer entre minuit et 5 heures", ""],
	["createur", "Architecte", "Enregistrer un niveau dans l’éditeur", "Architecte"],
	["publie", "Étoile montante", "Publier un niveau en ligne", "Compositeur"],
	["explore", "Explorateur", "Jouer 5 niveaux de la communauté", "Explorateur"],
	["defi", "Rendez-vous", "Jouer le défi du jour", ""],
	["defis7", "Fidèle", "Jouer 7 défis du jour", "Fidèle"],
	["niveau10", "Constellation", "Atteindre le niveau 10", ""],
	["niveau30", "Galaxie", "Atteindre le niveau 30", "Galactique"]]

static func empty() -> Dictionary:
	return {"xp": 0, "parties": 0, "notes": 0, "secondes": 0, "succes": {}, "vues": [], "defis": [], "titre": ""}

## Expérience pour passer du niveau n au suivant.
static func need(n: int) -> int:
	return 500 + 180 * n

## [niveau, expérience dans ce niveau, expérience du niveau]
static func level(xp: int) -> Array:
	var n := 1
	while xp >= need(n) and n < 999:
		xp -= need(n)
		n += 1
	return [n, xp, need(n)]

static func info(id: String) -> Array:
	for q in SUCCES:
		if q[0] == id:
			return q
	return []

static func grant(id: String) -> bool:
	if Game.prog.succes.has(id):
		return false
	Game.prog.succes[id] = int(Time.get_unix_time_from_system())
	return true

## Compte une partie finie. Renvoie {gain, avant, apres, neufs}.
static func add(r: Dictionary) -> Dictionary:
	var p: Dictionary = Game.prog
	var s: Dictionary = Game.songs[r.song]
	var before: int = level(p.xp)[0]
	var hits: int = r.counts[0] + r.counts[1] + r.counts[2]
	var star: float = s.stats[s.order[r.diff]].star * pow(r.rate / 100.0, 0.92)
	var gain := int(hits * pow(r.acc / 100.0, 2.0) * (1.0 + star * 0.3) * (0.4 if r.dead else 1.0) * clampf(r.mult, 0.3, 1.5))
	if r.full:
		gain += 100
	p.xp += gain
	p.notes += hits
	p.secondes += int(s.duration * r.progress / (r.rate / 100.0))
	var got := []
	var win := func(id: String, ok: bool):
		if ok and grant(id):
			got.append(id)
	if not r.dead:
		p.parties += 1
		win.call("premier", true)
		win.call("dix", p.parties >= 10)
		win.call("cent", p.parties >= 100)
		win.call("rang_s", r.rank == "S")
		win.call("parfait", r.full)
		var easy: bool = s.order[r.diff] == "facile" or s.stats[s.order[r.diff]].star < 1.0
		win.call("cent_pc", r.acc >= 99.995 and not easy)
		win.call("trois_s", Game.SONG_IDS.filter(func(id): return ["normal", "difficile"].any(func(d): return Game.scores.get(id + "/" + d, {}).get("rank", "") == "S")).size() >= 3)
		win.call("lune", not r.guided and r.moon >= 70.0 and r.rank in ["S", "A", "B"])
		win.call("soleil", not r.guided and not s.gates.is_empty() and r.moon <= 0.0 and r.rank in ["S", "A"])
		win.call("couronnes", r.crowns >= 3)
		win.call("transits", r.transits >= 3)
		win.call("rapide", r.rate >= 150 and r.acc >= 85.0)
		win.call("strict", "HR" in r.modlist and r.rank in ["S", "A"])
		win.call("aveugle", ["FL", "HD", "FI"].any(func(m): return m in r.modlist) and r.rank in ["S", "A", "B"])
		win.call("subite", "SD" in r.modlist)
		win.call("dur", star >= 5.0 and not "NF" in r.modlist)
		win.call("minuit", Time.get_datetime_dict_from_system().hour < 5)
		if s.get("recu", "") != "" and not s.id in p.vues:
			p.vues.append(s.id)
		win.call("explore", p.vues.size() >= 5)
	win.call("combo100", r.combo >= 100)
	win.call("combo500", r.combo >= 500)
	var after: int = level(p.xp)[0]
	win.call("niveau10", after >= 10)
	win.call("niveau30", after >= 30)
	Game.save()
	return {"gain": gain, "avant": before, "apres": after, "neufs": got}

## Le défi du jour vient d'être joué.
static func daily(day: int) -> Array:
	var got := []
	if not Game.prog.defis.has(day):
		Game.prog.defis.append(day)
	if grant("defi"):
		got.append("defi")
	if Game.prog.defis.size() >= 7 and grant("defis7"):
		got.append("defis7")
	Game.save()
	return got

static func titles() -> Array:
	var o := [""]
	for q in SUCCES:
		if q[3] != "" and Game.prog.succes.has(q[0]):
			o.append(q[3])
	return o
