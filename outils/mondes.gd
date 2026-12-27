extends Node
# Captures de chaque monde : -- --mondes <dossier> <monde> [min] ; min : piste de lecture, effets et mouvements au minimum ; puis un modificateur
var main
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	Game.opt.auto = true
	var low := a.size() > 3 and a[3] == "min"
	Game.opt.track = 1 if low else 0
	Game.opt.fx = 0 if low else 1
	Game.opt.motion = 0 if low else 1
	main.apply_fx()
	Game.opt.mods = [a[4]] if a.size() > 4 else []
	Game.opt.speed = 6
	var w := int(a[2])
	main.start_song(w % 3, 1)
	while main.screen == null or main.busy:
		await get_tree().process_frame
	var p = main.screen
	for i in p.scenes.size():
		p.scenes[i] = w
	var at: float = p.drops[0]
	p._jump(at - 1.6)
	p.section = -1
	main.seek(p.t)
	p.started = true
	for q in [["montee", 1.35], ["drop", 0.45], ["fort", 6.0], ["calme", 0.0]]:
		if q[0] == "calme":
			var c: float = p.song.sections[-2].t if p.song.sections[-2].intensity < 0.5 else p.song.sections[3].t
			p._jump(c + 3.0)
			main.seek(p.t)
			await get_tree().create_timer(3.0).timeout
		await get_tree().create_timer(q[1]).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(a[1].path_join(("n" if low else "m") + "".join(Game.opt.mods) + "%d_%s.png" % [w, q[0]]))
	print("monde ", w, " ", Engine.get_frames_per_second(), " im/s, montée ", main.montee_to)
	get_tree().quit()
