extends Node
## Statut « Joue à ÉCLIPSE » : parle à l'application Discord de ce PC, sans rien envoyer sur le réseau.
## Tout se passe dans un fil à part ; sans Discord, le jeu n'en sait rien.
var main
var id := ""                 # identifiant public de l'application Discord du jeu
var pipes: Array = range(10)
var gap := 4000              # ms entre deux envois : Discord en refuse davantage
var retry := 20000           # ms entre deux recherches de Discord
var state := ""              # "", "relié", "affiché", "erreur", "refusé" : pour les essais
var thread: Thread
var lock := Mutex.new()
var quit := false
var want := ""               # activité voulue, en JSON ; vide pour ne rien montrer
var age := 9.0
var since := 0               # début de la session
var last := {}               # dernière partie vue : [clé, début, fin]

func _ready() -> void:
	since = int(Time.get_unix_time_from_system())

func _exit_tree() -> void:
	if thread:
		lock.lock()
		quit = true
		lock.unlock()
		thread.wait_to_finish()

func _process(dt: float) -> void:
	age += dt
	if age < 0.5:
		return
	age = 0.0
	if id == "":
		return
	var w := JSON.stringify(activity()) if Game.opt.discord == 1 else ""
	lock.lock()
	want = w
	lock.unlock()
	if thread == null and w != "":
		thread = Thread.new()
		thread.start(_run.bind(id), Thread.PRIORITY_LOW)

func _cut(s: String) -> String:
	s = s.strip_edges()
	return s.left(120) if s.length() > 1 else s + "  "

## Ce que les amis voient : l'écran en cours, et le morceau pendant une partie.
func activity() -> Dictionary:
	var s = main.screen
	var a := {"details": Game.t("Dans les menus"), "timestamps": {"start": since}}
	if s == null or not is_instance_valid(s) or s.get_script() == null:
		return a
	match s.get_script().resource_path.get_file():
		"play.gd":
			if s.arrange:
				a.details = Game.t("Règle son HUD")
			elif not s.essai.is_empty():
				a.details = Game.t("Crée un niveau")
			else:
				var bits := [Game.diff_name(s.song_i, s.diff)]
				if s.star > 0.0:
					bits.append("★ " + ("%.1f" % s.star).replace(".", Game.dot()))
				if Game.mods_text() != "":
					bits.append(Game.mods_text())
				a.details = _cut(s.song.title)
				a.state = _cut(" · ".join(bits))
				if s.auto:
					a.state = _cut(Game.t("Regarde une démo"))
				elif not s.rejeu.is_empty():
					a.state = _cut(Game.t("Regarde la partie de %s") % s.rejeu.nom)
				if s.paused:
					a.state = Game.t("En pause")
					a.erase("timestamps")
				else:
					# les heures ne bougent que si la musique a vraiment sauté : pas d'envoi inutile
					var t0 := int(Time.get_unix_time_from_system() - s.t / s.rate)
					if last.get("who") != s.get_instance_id() or absi(last.t0 - t0) > 2:
						last = {"who": s.get_instance_id(), "t0": t0}
					a.timestamps = {"start": last.t0, "end": last.t0 + int(s.song.duration / s.rate)}
		"results.gd":
			a.details = _cut(Game.songs[s.r.song].title)
			a.state = _cut(Game.t("Rang %s, %s") % [s.r.rank, (Game.t("%.2f %%") % s.r.acc).replace(".", Game.dot())]) if not s.r.dead and not s.r.auto and s.r.rejeu == "" else Game.t("Regarde les résultats")
		"editeur.gd":
			a.details = Game.t("Crée un niveau")
		"enligne.gd":
			a.details = Game.t("Explore les maps des joueurs")
	return a

# ------------------------------------------------ fil à part
func _pack(op: int, d: Dictionary) -> PackedByteArray:
	var j := JSON.stringify(d).to_utf8_buffer()
	var b := PackedByteArray()
	b.resize(8)
	b.encode_u32(0, op)
	b.encode_u32(4, j.size())
	b.append_array(j)
	return b

func _find(app: String) -> FileAccess:
	for n in pipes:
		# si Discord est absent, le moteur crée le canal au lieu d'échouer : l'écriture rate, on le rend aussitôt
		var f := FileAccess.open("pipe://..\\discord-ipc-%d" % n, FileAccess.READ_WRITE)
		if f:
			if f.store_buffer(_pack(0, {"v": 1, "client_id": app})):
				return f
			f.close()
	return null

func _run(app: String) -> void:
	var f: FileAccess = null
	var ready := false
	var sent := ""
	var sent_t := -99999
	var try_t := -99999
	var n := 0
	while true:
		lock.lock()
		var w := want
		var stop := quit
		lock.unlock()
		if stop:
			break
		var now := Time.get_ticks_msec()
		if f == null:
			if w != "" and now - try_t > retry:
				try_t = now
				f = _find(app)
				ready = false
				sent = ""
		elif w == "":
			f.close()     # statut coupé : Discord l'efface dès que le canal se ferme
			f = null
			state = ""
			try_t = -99999
		else:
			var alive := true
			if not ready or now - sent_t > 1000:
				while alive and f.get_length() >= 8:
					var h := f.get_buffer(8)
					var ln := h.decode_u32(4) if h.size() == 8 else 999999
					if ln > 65536:
						alive = false
						break
					var body := f.get_buffer(ln)
					match h.decode_u32(0):
						1:
							if not ready:
								ready = true
								state = "relié"
							elif body.get_string_from_utf8().contains('"evt":"ERROR"'):
								state = "erreur"
							elif state == "relié":
								state = "affiché"
						2:
							state = "refusé"
							f.close()
							return     # identifiant refusé : inutile d'insister
						3:
							h.encode_u32(0, 4)
							h.append_array(body)
							alive = f.store_buffer(h)
				if f.get_error() != OK:
					alive = false
			if alive and ready and w != sent and now - sent_t >= gap:
				n += 1
				alive = f.store_buffer(_pack(1, {"cmd": "SET_ACTIVITY", "nonce": str(n), "args": {"pid": OS.get_process_id(), "activity": JSON.parse_string(w)}}))
				sent = w
				sent_t = now
			if not alive:
				f.close()     # Discord fermé : on le cherchera de nouveau plus tard
				f = null
				state = ""
		OS.delay_msec(100)
	if f:
		f.close()
