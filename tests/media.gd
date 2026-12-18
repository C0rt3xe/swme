extends "res://tests/editor.gd"
const Video=preload("res://studio/video.gd")
const Net=preload("res://studio/net.gd")
func test():
	root.size=Vector2i(1200,800)
	app=load("res://studio/main.tscn").instantiate()
	root.add_child(app)
	await frames(20)
	var folder=OS.get_environment("SWME_CAPTURE_DIR")
	if not folder:folder=ProjectSettings.globalize_path("res://tests/media")
	name="Видео и карта"
	var raw=Files.read_bytes(folder.path_join("sample.ogv"))
	var v=app.video
	check(v.pages(raw).get("audio",[]).size()>1000,"Демультиплексирование OGG")
	check(v.pages(raw.slice(1)).is_empty(),"Повреждённое начало")
	check(v.pages(raw.slice(0,raw.size()-7)).is_empty(),"Неполная страница")
	check(v.apply(raw,true),"Замена фона и музыки")
	check(abs(app.duration-3)<0.02,"Хронометраж")
	check(app.files.entries.has("bg.ogv") and app.files.entries.has("video-audio.ogg"),"Раздельные дорожки")
	var out="user://ogv-"+str(Time.get_ticks_usec())+".swmap"
	check(app.files.save(out,app.doc),"Сохранение карты")
	app.load_path(out)
	check(v.movie=="bg.ogv","Повторное открытие")
	app.action("preview")
	app.seek_to(0.45)
	await frames(15)
	check(v.player and v.player.stream!=null,"Плеер")
	check(v.texture().get_width()==320,"Размер текстуры")
	app.playback()
	await frames(20)
	check(v.player.stream_position>0.46,"Видео воспроизводится")
	app.pause()
	app.seek_to(1.9)
	await frames(9)
	check(absf(v.player.stream_position-1.9)<0.15,"Переход по времени")
	if OS.get_environment("SWME_CAPTURE_DIR"):
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(folder.path_join("video-test.png"))
	app.action("backPreview")
	if FileAccess.file_exists(v.binary()) and FileAccess.file_exists(folder.path_join("sample.mp4")):
		v.import_media(folder.path_join("sample.mp4"),true)
		check(v.job!=null,"Запуск конвертации")
		for i in 360:
			await frames(1)
			if not v.job:break
		check(not v.job and app.files.entries["bg.ogv"]!=raw,"Перекодирование MP4")
		print("media status ",app.notice_text)
	app.example()
	await frames()
	check(not v.player and not v.movie,"Смена карты убирает видео")
	var a=app.Files.new()
	var d=app.Core.new()
	if FileAccess.file_exists(folder.path_join("export.swmap")):
		check(a.open(folder.path_join("export.swmap"),d) and d.data.notes.size()==69 and a.stream.get_length()>24,"Экспорт Android на Windows")
		check(a.open(folder.path_join("cut.swmap"),d) and d.data.audioFormat=="ogg" and a.stream.get_length()>24,"Фрагмент Android на Windows")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(out))
	if OS.get_environment("SWME_PUBLIC_JSON_TEST")=="yes":
		var req=Net.new()
		var dummy=preload("res://studio/module_surface.gd").new()
		req.start(dummy,"https://api.github.com/")
		for i in 400:
			req.tick()
			if req.done:break
			await frames(1)
		print("NETWORK live ",req.result.ok," ",req.result.error," JSON ",typeof(req.result.get("data")))
		dummy.free()
	print("MEDIA ",passed.size()," passed, ",errors.size()," failed")
	var f="user://media-"+str(Time.get_ticks_usec())+".json"
	Files.save_text(f,JSON.stringify({"pass":passed,"fail":errors},"  "))
	print("RESULT ",ProjectSettings.globalize_path(f))
	quit(1 if errors else 0)
