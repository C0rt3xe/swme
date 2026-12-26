extends "res://tests/editor.gd"

func capture_theme(index):
	var folder=OS.get_environment("SWME_CAPTURE_DIR")
	if not folder: return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join("desktop-theme-"+str(index)+".png"))

func test():
	name="Цвета редактора"
	root.size=Vector2i(1366,820)
	app=load("res://studio/main.tscn").instantiate()
	root.add_child(app)
	await frames(18)
	check(app.BG==Color("111318") and app.accent==Color("b5c9ee") and app.lane_color(0)==Color("88deff"),"Лёд при первом запуске")
	check(app.theme_from_accent("#a1d5c6")==1 and app.theme_from_accent("#ffb785")==2 and app.theme_from_accent("#f2b8d2")==3,"Старые значения SWME.UI")
	var panels={}
	for i in [0,1,2,3,0]:
		app.settings()
		await frames(6)
		var panel=app.open_sheet
		var volume=app.fields.volume
		volume.text="73"
		for child in app.form_stack.get_children():
			if child.get_meta("theme_index",-1)==i:
				child.pressed.emit()
				break
		await frames()
		var s=app.spectrum
		check(app.prefs.theme==i and app.accent==app.ACCENTS[i],"Выбор темы "+str(i))
		check(app.open_sheet==panel and app.fields.volume==volume and volume.text=="73","Настройки остались открыты")
		check(panel.get_theme_stylebox("panel").bg_color==app.SURFACE and s.SURF==app.SURFACE,"Фон окна и редактора")
		check(volume.get_theme_stylebox("normal").bg_color==s.FIELD,"Цвет поля ввода")
		check(app.accent!=s.NOTE and s.NOTE!=s.REV,"Различимы акцент, ноты и реверс")
		panels[app.SURFACE]=true
		for lane in [0,8,10,11]:
			var color=app.lane_color(lane)
			check(color=={0:s.NOTE,8:s.REV,10:s.EV,11:s.FX}[lane],"Цвет легенды совпадает с дорожкой")
			check((color.srgb_to_linear().get_luminance()+0.05)/(app.SURFACE.srgb_to_linear().get_luminance()+0.05)>=4.5,"Контраст дорожки")
		app.dismiss()
		await frames(5)
		await capture_theme(i)
	check(panels.size()==4,"Четыре разных фона")
	print("DESKTOP THEMES ",passed.size()," passed, ",errors.size()," failed")
	app.queue_free()
	await frames()
	quit(1 if errors else 0)
