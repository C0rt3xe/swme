extends "res://tests/editor.gd"

func shot(tag):
	var folder=OS.get_environment("SWME_CAPTURE_DIR")
	if not folder or DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(tag+".png"))

func has(id):
	return app.targets.any(func(t):return t.id==id)

func resize(w,h):
	root.size=Vector2i(w,h)
	await frames(6)

func finger(p,down,index=0,cancel=false):
	var e=InputEventScreenTouch.new()
	e.position=p
	e.pressed=down
	e.index=index
	e.canceled=cancel
	root.push_input(e,true)

func slide(p,index=0):
	var e=InputEventScreenDrag.new()
	e.position=p
	e.index=index
	root.push_input(e,true)

func swipe(a,b,cancel=false):
	finger(a,true)
	for i in range(1,7):
		slide(a.lerp(b,i/6.0))
		await process_frame
	finger(b,false,0,cancel)
	await frames()

func test():
	root.size=Vector2i(390,844)
	app=load("res://mobile.tscn").instantiate()
	root.add_child(app)
	await frames(24)
	var d=app.doc
	name="Мобильная сцена"
	check(app.fixed_layout and not has("builder"),"Фиксированный вид")
	check(d.data.notes.size()==69 and app.wave.size()>500,"Пример с музыкой")
	app.seek_to(1.36)
	await frames()
	for dims in [Vector2i(390,844),Vector2i(320,568),Vector2i(768,1024),Vector2i(1024,768),Vector2i(844,390),Vector2i(740,360),Vector2i(568,320)]:
		await resize(dims.x,dims.y)
		name=str(dims)
		var wide=dims.x>dims.y
		check(app.preview_large==wide and app.game_panel.visible==wide,"Ориентация и превью")
		check(is_equal_approx(app.time,1.36),"Позиция аудио")
		check(d.data.notes.size()==69 and d.chosen.size()==1,"Карта и выделение")
		check(not has("builder"),"Конструктор скрыт")
		check(not has("inspect"),"Нет постоянной панели свойств")
		for id in ["play","start","backPreview" if wide else "more"]:
			check(has(id) and app.target(region(id).get_center()).get("id")==id,"Кнопка "+id)
		await shot("screen-%dx%d"%[dims.x,dims.y])
		if wide:
			await tap("backPreview")
			check(not app.preview_large and not app.game_panel.visible,"Вернуться к монтажу")
			await shot("edit-%dx%d"%[dims.x,dims.y])
		for id in ["addFX","trayItem","plot","more","ruler"]:
			check(has(id) and Rect2(Vector2.ZERO,app.size).encloses(region(id)),"В границах "+id)
		if wide: await tap("preview")
	await resize(390,844)
	await tap("more")
	await shot("mobile-menu")
	app.dismiss()
	await frames()
	name="Жесты на телефоне"
	check(app.editing_tracks(),"Портрет после серии поворотов")
	app.action("builder")
	app.action("advanced")
	app.load_path("res://examples/Orbit.swui")
	check(not app.board.working and app.page=="editor","Нет обхода запрета конструктора")
	app.notice_text=""
	app.more_menu()
	await frames()
	for key in ["files","export","assembly","modules","settings","inspect","palette","project","report","rhythm","generate"]:
		check(app.form_stack.find_child("Mobile_"+key,true,false)!=null,"Меню "+key)
	await button(app.form_stack.find_child("Mobile_assembly",true,false))
	check(app.page=="assembly" and has("editor"),"Открыть сборку")
	await tap("editor")
	await swipe(region("more").get_center(),region("more").get_center()-Vector2(0,70))
	check(app.sheet_type=="mobileMenu","Меню свайпом")
	app.dismiss()
	await frames()
	await tap("start")
	check(app.time==0,"В начало")
	await tap("play")
	await frames(6)
	check(app.playing,"Пуск")
	await swipe(app.ruler.get_center(),app.ruler.get_center()+Vector2(24,0),true)
	check(app.playing and not app.dragging,"Прерванная перемотка не ставит трек на паузу")
	await tap("play")
	check(not app.playing,"Пауза")
	await tap("start")
	d.load_map({"notes":[],"events":[],"bpm":120})
	app.zoom=100
	app.offset=0
	await frames()
	var pan=app.notes_view.get_center()
	await swipe(pan,pan-Vector2(80,60))
	check(app.note_scroll>0 and abs(app.offset-0.8)<0.01 and not d.data.notes,"Сдвиг сетки по двум осям")
	await swipe(pan,pan+Vector2(90,80))
	check(app.note_scroll==0 and app.offset==0 and not d.data.notes,"Обратный сдвиг")
	finger(pan-Vector2(40,0),true)
	finger(pan+Vector2(40,0),true,1)
	slide(pan+Vector2(100,0),1)
	finger(pan+Vector2(100,0),false,1)
	finger(pan-Vector2(40,0),false)
	await frames()
	check(app.zoom>150 and not d.data.notes,"Масштаб двумя пальцами без лишней ноты")
	app.zoom=100
	app.pan_to(0)
	await frames()
	await tap_at(Vector2(148,app.row_region(1,44).get_center().y))
	check(d.chosen.size()==1 and d.chosen[0].type=="UP" and is_equal_approx(d.chosen[0].time,1.0),"Касание на 1 с")
	await tap("undo")
	check(not d.data.notes,"Отмена касания")
	await tap("redo")
	check(d.data.notes.size()==1,"Повтор касания")
	var note=region("object",d.data.notes[0]).get_center()
	await tap_at(note)
	await tap_at(note)
	check(app.open_sheet!=null and app.fields.has("time"),"Правка двойным касанием")
	app.dismiss()
	await frames()
	var fx=region("trayItem","FX_WAVE").get_center()
	var dest=Vector2(323,app.row_region(11,44).get_center().y)
	await swipe(fx,dest,true)
	check(not d.data.events and not app.dragging,"Отмена пальцем")
	await swipe(fx,Vector2(128,app.row_region(10,44).get_center().y))
	check(not d.data.events,"Эффект не попадает в события")
	await swipe(fx,dest)
	check(d.data.events.size()==1 and d.chosen[0].type=="FX_WAVE" and abs(d.chosen[0].time-2.75)<0.001,"Диагональный перенос эффекта")
	check(app.tray_scroll==0,"Лента не сдвинулась от диагонального переноса")
	await tap("addFX")
	check(d.rows==[1,2] and has("undo"),"Создать FX 2")
	var p=Vector2(323,app.row_region(11,44).get_center().y)
	if d.data.events:
		var fxobj=d.data.events[0]
		p=region("object",fxobj).get_center()
		await swipe(p,Vector2(173,app.row_region(12,44).get_center().y))
		check(app.Core.row_of(fxobj)==1 and abs(fxobj.time-1.0)<0.01,"Между рядами за центр")
		var r=region("object",fxobj)
		var edge=Vector2(r.end.x-7,r.get_center().y)
		await swipe(edge,edge+Vector2(100,0))
		check(abs(fxobj.duration-1.5)<0.01,"За правый край")
		r=region("object",fxobj)
		edge=Vector2(r.position.x+7,r.get_center().y)
		await swipe(edge,edge+Vector2(25,0))
		check(abs(fxobj.duration-1.25)<0.01 and abs(fxobj.time-1.25)<0.01,"За левый край")
		await swipe(region("object",fxobj).get_center(),app.tray.get_center())
		check(abs(fxobj.time-1.25)<0.01,"Отпускание вне дорожки")
		await tap("undo")
		check(abs(d.data.events[0].duration-1.5)<0.01,"Отмена растягивания")
		await tap("redo")
		check(abs(d.data.events[0].duration-1.25)<0.01,"Возврат длины")
		await shot("mobile-fx")
	var scroll_start=region("trayItem","FX_RGB_SPLIT").get_center()
	await swipe(scroll_start,scroll_start-Vector2(185,0))
	check(app.tray_scroll>=180 and d.data.events.size()==1,"Листание без вставки")
	await tap("events")
	check(not app.tab_fx and app.tray_scroll==0,"Переключить ленту на события")
	await swipe(region("trayItem","SHAKE").get_center(),Vector2(148,app.row_region(10,44).get_center().y))
	check(d.data.events.size()==2 and d.chosen[0].type=="SHAKE","Событие на EV")
	for i in range(3,9):
		await tap("addFX")
		check(d.rows[1]==i and app.row_region(10+i,44).has_area(),"Показывать новый FX "+str(i))
	check(not has("addFX"),"Восемь рядов")
	var row_scroll=app.fx_scroll
	await swipe(app.fx_view.get_center(),app.fx_view.get_center()+Vector2(0,67))
	check(app.fx_scroll<row_scroll,"Листание рядов независимо от нот")
	check(app.store_slot(3),"Сохранить карту")
	app.load_path(app.local_slot(3))
	check(d.rows==[1,8] and d.data.events.size()==2 and d.data.notes.size()==1,"Открыть карту со слоями")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(app.local_slot(3)))
	app.example()
	await frames(18)
	name="Планшет"
	await resize(768,1024)
	check(has("grid") and has("rate") and has("division"),"Дополнительные кнопки планшета")
	await tap("grid")
	check(not d.snapping,"Привязка")
	await tap("grid")
	await tap("rate")
	check(app.rate>1,"Смена скорости")
	await tap("play")
	await resize(1024,768)
	check(app.playing and app.game_panel.visible,"Превью без паузы при повороте")
	await tap("play")
	check(not app.playing,"Пауза в превью")
	await tap_at(app.overview.get_center())
	check(abs(app.time-app.duration/2)<0.001,"Перемотать в середину")
	await tap("start")
	check(app.time==0,"Вернуться к началу")
	await resize(390,844)
	check(not app.game_panel.visible and not app.playing,"Вернуться в редактор")
	await test_phase()
	print("MOBILE ",passed.size()," passed, ",errors.size()," failed")
	var out="user://mobile-"+str(Time.get_ticks_usec())+".json"
	Files.save_text(out,JSON.stringify({"pass":passed,"fail":errors},"  "))
	print("RESULT ",ProjectSettings.globalize_path(out))
	quit(1 if errors else 0)

func test_phase():
	name="Мобильный PHASE"
	var m=app.modules
	var path=m.ROOT+"PHASE.swmodule"
	var pkg=JSON.parse_string(FileAccess.get_file_as_string(path))
	check(m.validate(pkg),"Проверка манифеста")
	m.register(pkg,path,FileAccess.get_sha256(path))
	m.open(pkg.id)
	await frames(25)
	check(m.active==pkg.id and not has("builder") and has("leaveUI"),"Открытие без конструктора")
	check(m.workers.size()==2 and m.workers.has("score") and m.workers.has("deck"),"Только транспорт и секвенсор")
	check(not app.board.parts.has("scope") and not app.board.parts.has("edit"),"Радар и инспектор исключены")
	check(app.board.boxes.score.size.y>app.size.y*0.7,"Секвенсор занимает освободившуюся высоту")
	check(pkg.layout.compact.children.size()==4,"Оригинал пакета не изменён")
	await tap("more")
	check(app.sheet_type=="phaseTools","Инструменты PHASE")
	var fx_buttons=app.form_stack.get_children().filter(func(n):return n is Button and n.text=="Эффекты")
	check(fx_buttons.size()==1,"Доступ к палитре")
	if fx_buttons:
		await button(fx_buttons[0])
		var buttons=app.form_stack.get_children().filter(func(n):return n is Button)
		check(buttons.size()>=15,"Список эффектов")
		await button(buttons[0])
		check(m.options[pkg.id].get("fxbrush")=="FX_DUOTONE","Смена кисти")
	await tap("restoreUI")
	await frames(12)
	check(not m.workers.has("scope") and not m.workers.has("edit"),"Откат сохраняет мобильную раскладку")
	for id in ["modules","restoreUI","undo","settings"]:
		check(has(id) and app.target(region(id).get_center()).get("id")==id,"Доступ к "+id)
	check(m.workers.size()>=2 and m.workers.values().all(func(p):return p.received>0 and p.failure.is_empty()),"Живые панели")
	await shot("phase-phone")
	await resize(844,390)
	check(app.preview_large and app.game_panel.visible and m.workers.values().all(func(p):return not p.visible),"Превью закрывает ввод модуля")
	await resize(390,844)
	check(m.active==pkg.id and has("mod_surface") and not has("builder"),"Возврат в модуль")
	await resize(768,1024)
	await shot("phase-tablet")
	check(not has("builder") and has("restoreUI") and has("leaveUI"),"Планшет с PHASE")
	await resize(1120,780)
	await tap("backPreview")
	await frames(12)
	check(not m.workers.has("scope") and not m.workers.has("edit") and app.board.boxes.score.size.x>app.size.x*0.95,"Широкая раскладка планшета без боковых панелей")
	await shot("phase-wide-tablet")
	await tap("leaveUI")
	check(not m.active and app.editing_tracks() and has("trayItem"),"Выход из модуля")
