extends SceneTree
var app
func _initialize():
	call_deferred("run")
func shot(tag,w,h):
	root.size=Vector2i(w,h)
	for i in 40: await process_frame
	await RenderingServer.frame_post_draw
	print(tag," ",app.modules.workers.size()," ",app.modules.error)
	for key in app.modules.workers:
		var p=app.modules.workers[key]
		print(key," ",p.received," · ",p.canvas.ops.size()," ",p.failure)
	root.get_texture().get_image().save_png(OS.get_environment("SWME_CAPTURE_DIR").path_join(tag+".png"))
func run():
	app=load("res://studio/main.tscn").instantiate()
	root.add_child(app)
	for i in 8: await process_frame
	app.modules_menu()
	await shot("plugins",1366,820)
	app.dismiss()
	var path=app.modules.ROOT+"PHASE.swmodule"
	var pkg=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not app.modules.validate(pkg):
		print(app.modules.error)
		quit(1)
		return
	app.modules.register(pkg,path,FileAccess.get_sha256(path))
	app.modules.open(pkg.id)
	app.seek_to(1.6)
	await shot("native-phase",1440,900)
	await shot("native-phone",390,844)
	await shot("native-land",844,390)
	app.action("builder")
	await shot("native-bld",1440,900)
	app.action("editor")
	app.modules.leave()
	await shot("native-classic",1440,900)
	quit()
