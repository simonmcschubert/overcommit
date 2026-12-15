extends SceneTree

# Run with the graphical renderer and V-Sync disabled. Use the same window,
# rendering driver and frame sequence for comparisons across revisions.
const WARMUP := 60
const SAMPLES := 240
var main := preload("res://main.tscn").instantiate()

func _init() -> void:
	run.call_deferred()

func run() -> void:
	main.ui.settings_path = "user://render-test-%d.cfg" % OS.get_process_id()
	root.add_child(main)
	main.set_process(false)
	main.sounds.enabled = false
	main.ui.bots = 11
	main.ui.warp_mouse(Vector2(350,150))
	for scenario in ["Classic","Area","March","Crowd"]:
		seed(86)
		main.ui.area_control = scenario == "Area"
		main.start()
		var game: Battle = main.game
		var board: Battlefield = main.board
		var center := game.houses[0].home
		if scenario in ["March","Crowd"]:
			center = Field.SIZE/2
			_stage(game,200 if scenario=="Crowd" else 40)
		else:
			game.autopilot = true
		var frames := PackedFloat64Array()
		var calls := 0.0
		var visible := 0.0
		var last := Time.get_ticks_usec()
		for i in WARMUP+SAMPLES:
			if i % 6 == 0:
				game.tick()
			board.ground.view(center + Vector2(1.2*sin(i*0.03),0),58,main.size)
			board.refresh((i%6)/6.0)
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			if i >= WARMUP:
				frames.append((now-last)*0.001)
				calls += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
				visible += board.visible_units.size()
			last = now
		frames.sort()
		print("%s median=%.2fms p95=%.2fms draws=%.0f visible=%.0f" % [
			scenario,frames[SAMPLES/2],frames[floori(SAMPLES*0.95)],calls/SAMPLES,visible/SAMPLES])
	main.free()
	quit()

# Use retreat movement so all twelve armies keep marching through the shot
# without losing troops or breaking ranks to chase an enemy.
func _stage(game: Battle, count: int) -> void:
	var index := 0
	var rows := game.houses.size()*count/60
	for h in game.houses:
		h.think = INF
		h.spawn = -1
		while h.army.size() < count:
			game._spawn(h)
		for u in h.army:
			var cell := Vector2(index%60, floori(index/60.0))
			var grid := (cell-Vector2(29.5,(rows-1)*0.5))*Vector2(0.72,0.83)
			u.pos = Field.SIZE/2 + grid - Vector2(6.25,0)
			u.waypoints = PackedVector2Array([u.pos+Vector2(20,0)])
			u.retreating = true
			index += 1
