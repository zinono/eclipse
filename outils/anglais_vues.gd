extends Node
# Captures en anglais : -- --anglais_vues --serveur <adresse> <dossier>
var main
func snap(n: String, w := 1.2) -> void:
	await get_tree().create_timer(w).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[3].path_join(n + ".png"))
func _ready() -> void:
	while not Reseau.ready_to_ask:
		await get_tree().process_frame
	Game.opt.lang = 1
	var tag := Crypto.new().generate_random_bytes(3).hex_encode()
	main.show_online({"tab": "profil"})
	while main.busy or main.screen == null:
		await get_tree().process_frame
	var s = main.screen
	await snap("en_porte")
	s.sign_up()
	await snap("en_compte", 0.5)
	s.form = {}
	await Reseau.sign_up("Moon" + tag, "motdepasse2")
	for id in ["premier", "rang_s", "lune", "couronnes"]:
		load("res://scripts/progres.gd").grant(id)
	s.load_tab()
	await snap("en_profil", 0.6)
	s.sub = "succes"
	await snap("en_succes", 0.4)
	for t in ["maps", "defi"]:
		s.set_tab(t)
		await snap("en_" + t)
	s.link = {"id": "x", "secret": "y", "code": "K7PQ", "busy": true, "nom": "Discord"}
	await snap("en_lien", 0.4)
	s.link = {}
	Reseau.adresse = ""
	await snap("en_ferme", 0.3)
	main.last_menu = 5
	main.show_menu()
	await snap("en_menu", 3.0)
	print("vues ok")
	get_tree().quit()
