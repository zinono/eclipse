extends Node
## `-- --perf` : coût par image en jeu (processeur, carte graphique) et fréquence de l'écran.
var main
func _ready() -> void:
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	print("écran %.0f Hz, vsync %d, fenêtre %s" % [DisplayServer.screen_get_refresh_rate(), DisplayServer.window_get_vsync_mode(), get_window().size])
	Game.opt.auto = true
	main.start_song(2, 2)
	await get_tree().create_timer(1.0).timeout
	var p = main.screen
	p.t = 17.0 * p.spb * 4.0
	p.started = true
	for s in p.segs:
		for k in 2:
			for n in s[k]:
				if n.t < p.t:
					n.state = 2
	main.seek(p.t)
	for mode in ["complet", "léger", "complet", "léger"]:
		Game.opt.fx = 1 if mode == "complet" else 0
		main.apply_fx()
		await get_tree().create_timer(0.4).timeout
		var c := 0.0
		var g := 0.0
		var pr := 0.0
		var n := 0
		var t0 := Time.get_ticks_usec()
		while Time.get_ticks_usec() - t0 < 2500000:
			await get_tree().process_frame
			c += RenderingServer.viewport_get_measured_render_time_cpu(vp)
			g += RenderingServer.viewport_get_measured_render_time_gpu(vp)
			pr += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
			n += 1
		print("%-11s %5.0f images/s  script+attente %.2f ms  rendu cpu %.2f ms  gpu %.2f ms" % [mode, n / 2.5, pr / n, c / n, g / n])
	get_tree().quit()
