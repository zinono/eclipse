extends Node
# Lance chaque morceau importé par le vrai chemin, saute aux drops, vérifie que rien ne casse : -- --parties
var main
func _ready() -> void:
	Game.opt.auto = true
	var n := 0
	for i in range(Game.SONG_IDS.size(), Game.songs.size()):
		main.start_song(i, 0)
		await get_tree().process_frame
		while main.busy:
			await get_tree().process_frame
		var p = main.screen
		p.started = true
		for d in p.drops.slice(0, 3) + [p.song.duration * 0.6]:
			p._jump(maxf(0.0, d - 0.7))
			main.seek(p.t)
			await get_tree().create_timer(1.1).timeout
		n += 1 if p.t > 1.0 and not p.scenes.is_empty() and p.scenes.size() == p.song.sections.size() else 0
		print("%s : %d drops, mondes %s" % [Game.songs[i].title, p.drops.size(), p.scenes])
	print("PARTIES %s" % ("OK" if n == Game.songs.size() - Game.SONG_IDS.size() else "ECHEC"))
	get_tree().quit()
