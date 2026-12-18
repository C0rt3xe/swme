extends SceneTree
var errors := 0
var total := 0
func check(value: bool, message: String) -> void:
	total+=1
	if not value:
		errors += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	# Exercise the identical 1080 x 1920 viewport used in Studio, independent of desktop window dimensions.
	var host = preload("res://panel.tscn").instantiate()
	root.add_child(host)
	var game=host.get_node("Screen/Game")
	var example: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://example.json"))
	game.load_chart(example)
	var first = game.live_notes()[0]
	var start_x: float = first.position.x
	game.sync_time(0.25)
	print("Travel X: ",start_x," -> ",first.position.x)
	check(first.position.x < start_x - 10.0, "Flight must advance with the transport")
	game.seek(2.46)
	var early = game.snapshot()
	check(early.combo == 6 and early.misses == 0 and early.events == 3, "Hits and FX")
	game.seek(19.0)
	var late = game.snapshot()
	game.seek(2.46)
	check(game.snapshot() == early, "Rewind")
	for i in range(247,1901):
		game.sync_time(float(i) / 100.0)
	check(game.snapshot() == late, "Skipped history must match linear playback")
	game.seek(24)
	check(game.snapshot().combo == 69 and game.snapshot().misses == 0, "Whole map")
	var data = {"bpm":120.0,"noteTravelTime":1000,"notes":[{"time":1.0,"type":"DOWN"},{"time":1.5,"type":"UP"},{"time":2.0,"type":"LEFT"}],"events":[
		{"time":0.01,"type":"HUD_HIDE"},{"time":0.1,"type":"TEXT","text":"Тест","duration":0.5},
		{"time":1.1,"type":"HUD_SHOW"},{"time":1.0,"type":"NOTES_WAVE_ON"},
		{"time":1.5,"type":"NOTES_WAVE_OFF"},{"time":1.5,"type":"NOTES_SPIN_ON"},
		{"time":2.0,"type":"NOTES_SPIN_OFF"}]}
	var image := Image.create_empty(8,8,false,Image.FORMAT_RGBA8)
	image.fill(Color.GREEN)
	var bg := ImageTexture.create_from_image(image)
	game.load_chart(data,0.3,bg)
	check(game.manager._bg_texture_rect.texture == bg, "Background")
	check(game.manager._hud_hidden and game.manager._event_text_active, "HUD and text")
	var n = game.live_notes()[0]
	check(n.is_wave and not n.is_spin and absf(n.position.y - n.spawn_pos.y) > 1, "Wave position")
	game.seek(0.85)
	n = game.live_notes()[1]
	check(not n.is_wave and n.is_spin and absf(n.sprite.rotation_degrees) > 1, "Spin and OFF boundary")
	game.seek(1.2)
	check(not game.manager._hud_hidden, "Show HUD")
	game.seek(1.7)
	n = game.live_notes()[0]
	check(not n.is_wave and not n.is_spin, "End of spin")
	game.seek(2.5)
	check(game.snapshot().combo == 3, "Motion does not affect scoring")
	game.load_chart({"bpm":120,"notes":[],"events":[]})
	check(game.snapshot().combo == 0 and game.live_notes().is_empty(), "Empty map")
	var panel = preload("res://panel.tscn").instantiate()
	root.add_child(panel)
	var other = panel.get_node("Screen/Game")
	other.load_chart(example, 2.46)
	check(other.snapshot() == early and game.snapshot().combo == 0, "Isolated editor viewport")
	check(other.get_viewport() != game.get_viewport() and panel.texture.get_width() == 1080, "Native panel")
	panel.free()
	host.free()
	print("PREVIEW ",total-errors," passed, ",errors," failed")
	quit(1 if errors else 0)
