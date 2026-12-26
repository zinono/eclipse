extends Node
## Mises à jour : la version publiée est comparée à celle-ci, téléchargée en arrière-plan, vérifiée,
## puis mise en place à la fermeture du jeu ou tout de suite avec U.
signal changed
var version := "1.0"
var page := ""               # adresse du dépôt GitHub ; vide : pas de mise à jour
var state := ""              # "", "charge", "prete", "moteur" (tout le jeu est à reprendre), "protege"
var next := ""
var dir := ""
var http: HTTPRequest
var want := ""               # empreinte attendue

func _ready() -> void:
	var c = JSON.parse_string(FileAccess.get_file_as_string("res://version.json"))
	if c is Dictionary:
		version = str(c.get("version", version))
		page = str(c.get("page", ""))
	dir = OS.get_executable_path().get_base_dir()
	# seulement dans le jeu distribué, jamais depuis le projet ni pendant les essais
	if page == "" or not FileAccess.file_exists(_pck()) or OS.get_executable_path().get_file().get_basename() != "Eclipse":
		return
	for a in OS.get_cmdline_user_args():
		if a != "--maj-essai":
			return
	DirAccess.remove_absolute(_pck() + ".ancien")
	http = HTTPRequest.new()
	http.use_threads = true
	http.timeout = 15.0
	add_child(http)
	http.request_completed.connect(_seen, CONNECT_ONE_SHOT)
	http.request(page + "/releases/latest/download/version.json")

func _pck() -> String:
	return dir.path_join("Eclipse.pck")

## Vrai si a est plus récente que b : 1.10 vient après 1.9.
static func newer(a: String, b: String) -> bool:
	var x := a.split(".")
	var y := b.split(".")
	for i in maxi(x.size(), y.size()):
		var p := int(x[i]) if i < x.size() else 0
		var q := int(y[i]) if i < y.size() else 0
		if p != q:
			return p > q
	return false

func _seen(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	# sans connexion ou sans réponse, on joue normalement
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return
	var d = JSON.parse_string(body.get_string_from_utf8())
	if not d is Dictionary or not newer(str(d.get("version", "0")), version):
		return
	next = str(d.version)
	want = str(d.get("sha256", "")).to_lower()
	if not next.is_valid_filename() or want.length() != 64:
		return
	var v := Engine.get_version_info()
	if str(d.get("moteur", "")) != "%d.%d.%d" % [v.major, v.minor, v.patch]:
		_to("moteur")
		return
	if FileAccess.file_exists(_pck() + ".new") and await _good(_pck() + ".new"):
		_ready_to_go()
		return
	if FileAccess.open(_pck() + ".part", FileAccess.WRITE) == null:
		_to("protege")
		return
	_to("charge")
	http.timeout = 0.0
	http.download_file = _pck() + ".part"
	http.request_completed.connect(_got, CONNECT_ONE_SHOT)
	http.request(page + "/releases/download/v%s/Eclipse.pck" % next)

func _got(result: int, code: int, _h: PackedStringArray, _b: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and code == 200 and await _good(_pck() + ".part"):
		DirAccess.remove_absolute(_pck() + ".new")
		if DirAccess.rename_absolute(_pck() + ".part", _pck() + ".new") == OK:
			_ready_to_go()
			return
	DirAccess.remove_absolute(_pck() + ".part")     # incomplet ou abîmé : on réessaiera au prochain lancement
	_to("")

## Le fichier reçu est-il exactement celui qui a été publié ?
func _good(path: String) -> bool:
	var got := [""]
	var id := WorkerThreadPool.add_task(func(): got[0] = FileAccess.get_sha256(path))
	while not WorkerThreadPool.is_task_completed(id):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(id)
	return got[0] == want

func _ready_to_go() -> void:
	_to("prete")
	if OS.get_cmdline_user_args().has("--maj-essai"):
		act()

func _to(s: String) -> void:
	state = s
	changed.emit()

func text() -> String:
	match state:
		"charge":
			var n := http.get_body_size()
			return Game.t("Mise à jour %s : %d %%") % [next, 100.0 * http.get_downloaded_bytes() / n if n > 0 else 0.0]
		"prete": return Game.t("U redémarrer en version %s") % next
		"moteur": return Game.t("U télécharger la version %s") % next
		"protege": return Game.t("U télécharger la version %s") % next
	return ""

func act() -> void:
	if state == "prete":
		if _swap():
			OS.create_process(OS.get_executable_path(), [])
		get_tree().quit()
	elif state in ["moteur", "protege"]:
		OS.shell_open(page + "/releases/latest")

## Remplace le jeu par la nouvelle version ; l'ancienne est remise si quelque chose bloque.
func _swap() -> bool:
	state = ""
	if DirAccess.rename_absolute(_pck(), _pck() + ".ancien") != OK:
		return false
	if DirAccess.rename_absolute(_pck() + ".new", _pck()) != OK:
		DirAccess.rename_absolute(_pck() + ".ancien", _pck())
		return false
	return true

func _exit_tree() -> void:
	if state == "prete":
		_swap()
