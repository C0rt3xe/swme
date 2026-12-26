extends "res://tests/editor.gd"
## Exercise the installed package through the real desktop QuickJS worker.
const ID="swme.swipetava"
const Doc=preload("res://studio/core.gd")
var host
var panel
var doc

func settle():
	for i in 32:
		await frames(1)
		if i>=4 and not panel.busy and panel.inbox.is_empty(): return

func point(t,y):
	return panel.position+Vector2(148+120*t,y)

func text_point(title,after=0):
	for item in panel.canvas.ops:
		if item[0]=="t" and item[5]==title and item[4][1]>after:
			return panel.position+Vector2(item[4][0],item[4][1])
	check(false,"На панели нет надписи "+title)
	return panel.position

func click(p,button_index=1,ctrl=false):
	mouse(p,true,button_index,ctrl)
	mouse(p,false,button_index,ctrl)
	await settle()

func pointer_event(p,index,down,alt=false,shift=false,twice=false):
	var e=InputEventMouseButton.new()
	e.position=p
	e.global_position=p
	e.button_index=index
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if index==1 and down else 0
	e.alt_pressed=alt
	e.shift_pressed=shift
	e.double_click=twice
	e.pressed=down
	root.push_input(e,true)

func slide(a,b,precise=false,index=1):
	pointer_event(a,index,true,precise)
	var move=InputEventMouseMotion.new()
	move.position=b
	move.global_position=b
	move.relative=b-a
	move.button_mask=MOUSE_BUTTON_MASK_LEFT if index==1 else MOUSE_BUTTON_MASK_MIDDLE
	move.alt_pressed=precise
	root.push_input(move,true)
	await frames(3)
	pointer_event(b,index,false,precise)
	await settle()

func shot(tag):
	var folder=OS.get_environment("SWME_CAPTURE_DIR")
	if not folder or DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join("swipetava-"+tag+".png"))

func test():
	root.size=Vector2i(1366,820)
	app=load("res://studio/main.tscn").instantiate()
	root.add_child(app)
	await frames(18)
	doc=app.doc
	host=app.modules
	var path=host.ROOT+"swipetava.swmodule"
	var pkg=JSON.parse_string(FileAccess.get_file_as_string(path))
	name="Установка"
	check(host.validate(pkg),"Манифест "+host.error)
	check(pkg.files[pkg.entry]==FileAccess.get_file_as_string("res://examples/swipetava/timeline.js").replace("\r\n","\n"),"Пакет соответствует исходнику")
	var before=doc.data.duplicate(true)
	app.seek_to(1.68)
	await tap("modules",false)
	for child in app.form_stack.get_children():
		if child is Button and child.text.begins_with("Swipetava"):
			await button(child)
			break
	check(app.sheet_type=="install" and not host.workers,"Запрос прав перед запуском")
	if app.sheet_type!="install":
		quit(1)
		return
	await submit()
	await frames(14)
	check(host.active==ID and host.workers.has("timeline"),"Открытие из библиотеки")
	if not host.workers.has("timeline"):
		quit(1)
		return
	panel=host.workers.timeline
	check(panel.failure=="" and panel.received>0 and panel.canvas.ops.size()>100,"Кадр QuickJS")
	check(doc.data==before and is_equal_approx(app.time,1.68),"Карта и позиция сохранены")
	for i in 400:
		if host.spectrogram.texture: break
		await frames(1)
	check(host.spectrogram.texture!=null and panel.canvas.ops.any(func(op):return op[0]=="s"),"Спектрограмма Polar Orbit")
	await settle()
	await shot("desktop")
	await click(text_point("Спектр"))
	check(not panel.canvas.ops.any(func(op):return op[0]=="s"),"Переключение на волну")
	await click(text_point("Волна"))
	name="Навигация"
	var base=panel.position
	var width=panel.size.x-160
	await click(base+Vector2(148+width/2,80))
	check(abs(app.time-app.duration/2)<0.04,"Переход по обзору")
	await click(base+Vector2(26,28))
	await click(base+Vector2(70,28))
	check(app.playing,"Воспроизведение")
	await click(base+Vector2(70,28))
	check(not app.playing,"Пауза")
	await slide(point(1,130),point(3,204))
	check(abs(app.time-3)<0.01,"Перемотка по линейке и спектру")
	pointer_event(point(3,157),4,true)
	await settle()
	await click(point(3,157))
	check(abs(app.time-3)<0.01,"Колесо сохраняет время под указателем")
	pointer_event(point(3,157),5,true)
	await settle()
	pointer_event(point(3,157),5,true,false,true)
	await settle()
	await click(point(3,157))
	check(abs(app.time-(3+50.0/120))<0.01,"Shift и колесо листают время")
	await slide(point(3,157),point(3,157)+Vector2(50,0),false,3)
	await click(point(3,157))
	check(abs(app.time-3)<0.01,"Панорама средней кнопкой")
	await click(base+Vector2(26,28))
	await click(text_point("Сетка"))
	check(not doc.snapping,"Выключение сетки")
	await click(text_point("Сетка"))
	await click(text_point("1/2"))
	check(doc.snapping and doc.division==3,"Изменение деления")
	doc.division=2
	doc.load_map(Doc.blank())
	await settle()
	name="Дорожки"
	var note=text_point("Стрелки").y-base.y
	var event=text_point("События").y-base.y
	var fx=text_point("Эффекты").y-base.y
	var rh=fx-event
	await click(point(1.04,note))
	check(doc.chosen.size()==1 and doc.chosen[0].type=="UP" and doc.chosen[0].time==1,"Стрелка с привязкой")
	await click(point(1,note-37))
	check(doc.arrows_at(1).size()==2 and doc.arrow_count_at(1,"UP")==2,"Одинаковые стрелки в стопке")
	check(doc.chosen.size()==1 and is_same(doc.chosen[0],doc.data.notes[1]),"Выделена добавленная стрелка")
	await click(point(1,note-16))
	check(doc.chosen.size()==1 and is_same(doc.chosen[0],doc.data.notes[0]),"Независимый выбор первой стрелки")
	await click(point(1,note+16))
	check(doc.chosen.size()==1 and is_same(doc.chosen[0],doc.data.notes[1]),"Независимый выбор второй стрелки")
	await click(point(1,note+16),2)
	check(doc.data.notes.size()==1,"Удаление правой кнопкой")
	await tap("undo",false)
	await settle()
	check(doc.data.notes.size()==2,"Системная отмена")
	await click(base+Vector2(8+47*4+21,panel.size.y-63))
	await click(point(2,note))
	check(doc.chosen.size()==1 and doc.chosen[0].type=="RIGHT","Выбор направления в палитре")
	await click(point(2,event))
	check(doc.chosen.size()==1 and doc.chosen[0].type=="CAMERA_BOB_ON","Независимая кисть событий")
	await click(text_point("Камера вкл",fx))
	await shot("palette")
	await click(text_point("Вспышка"))
	await click(point(4,event))
	check(doc.chosen.size()==1 and doc.chosen[0].type=="FLASH","Выбор другого события")
	var history=doc.history.size()
	await slide(point(2,fx),point(3.5,fx))
	check(doc.history.size()==history+1 and doc.chosen.size()==1 and doc.chosen[0].type=="FX_WAVE" and doc.chosen[0].get("duration")==1.5,"Рисование FX одним действием")
	await slide(point(3.5,fx)-Vector2(3,0),point(3.75,fx)-Vector2(3,0))
	check(doc.chosen.size()==1 and doc.chosen[0].get("duration")==1.75,"Правый край")
	await slide(point(2,fx)+Vector2(3,0),point(2.25,fx)+Vector2(3,0))
	check(doc.chosen.size()==1 and doc.chosen[0].time==2.25 and doc.chosen[0].get("duration")==1.5,"Левый край сохраняет конец")
	pointer_event(point(3,fx),1,true,false,false,true)
	pointer_event(point(3,fx),1,false)
	await settle()
	check(app.open_sheet!=null and app.fields.has("duration"),"Двойной клик открывает свойства")
	if app.open_sheet: app.dismiss()
	await settle()
	name="Выделение и ряды"
	await slide(point(1.75,note-28),point(2.75,fx+5))
	check(doc.chosen.size()==3,"Общая рамка через три дорожки")
	await slide(point(2,note),point(2.5,note))
	check(doc.chosen.size()==3 and doc.chosen.map(func(n):return n.time)==[2.5,2.5,2.75],"Сдвиг группы с сохранением интервалов")
	await click(point(2.5,event),1,true)
	check(doc.chosen.size()==2,"Ctrl переключает один объект")
	await click(point(2.5,event))
	await slide(point(2.5,event),point(2.5,event)+Vector2(13,0),true)
	check(doc.chosen.size()==1 and abs(doc.chosen[0].time-2.5-13.0/120)<0.001,"Alt обходит сетку")
	await click(base+Vector2(128,fx))
	check(doc.rows==[1,2],"Добавить ряд FX")
	await slide(point(3,fx-rh),point(3,fx))
	check(doc.chosen.size()==1 and doc.chosen[0].type=="FX_WAVE" and Doc.row_of(doc.chosen[0])==1,"Перенос во второй ряд")
	await click(base+Vector2(99,fx-rh))
	check(doc.rows==[1,2],"Защита занятого ряда")
	await click(base+Vector2(128,event-rh))
	check(doc.rows==[2,2],"Добавить ряд событий")
	await click(point(5,event-rh))
	check(doc.chosen.size()==1 and doc.chosen[0].type=="FLASH" and Doc.row_of(doc.chosen[0])==1,"Постановка события во второй ряд")
	await shot("rows")
	var out="user://test-swipetava-"+str(Time.get_ticks_usec())+".swmap"
	var copy=Doc.new()
	check(app.files.save(out,doc) and Files.new().open(out,copy) and copy.rows==[2,2] and copy.data.events==doc.data.events,"Сохранение рядов в .swmap")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(out))
	check(doc.game_chart().events.all(func(n):return not n.has("_l")),"Без служебных рядов в игровом JSON")
	name="Ограничения API"
	var revision=doc.revision
	for command in [{"op":"addRow","group":"bad"},{"op":"add","type":"FLASH","time":3,"row":0.7},{"op":"add","type":"FX_WAVE","time":1,"row":8},{"op":"move","delta":1,"row":-1},{"op":"add","type":"UP","time":3,"duration":1},{"op":"add","type":"FX_WAVE","time":1,"duration":-1}]:
		check(not host.command(command,pkg.capabilities,revision),"Отказ "+str(command))
	for command in [{"op":"addRow","group":"fx"},{"op":"deleteRow","group":"event"},{"op":"properties"}]:
		check(not host.command(command,[],revision) and not host.command(command,pkg.capabilities,revision-1),"Права и ревизия "+command.op)
	check(revision==doc.revision,"Отклонённые команды не меняют документ")
	var drawing=preload("res://studio/display_list.gd").new()
	var op=["s","#ffffff",1,null,[0,0,100,100,0,2],0]
	check(not drawing.accept_frame([op]),"Спектр требует разрешения на огибающую")
	drawing.spectrogram=host.spectrogram
	check(drawing.accept_frame([op]) and not drawing.accept_frame([op,op,op]),"Лимит отрисовки спектра")
	drawing.free()
	name="Ширина окна ПК и выход"
	before=doc.data.duplicate(true)
	history=doc.history.size()
	for dim in [Vector2i(390,844),Vector2i(740,360),Vector2i(320,300),Vector2i(1366,820)]:
		root.size=dim
		await frames(10)
		check(not panel.failure and panel.canvas.ops.any(func(op):return op[0]=="t" and op[5]=="Сетка"),"Управление сеткой "+str(dim))
		await shot(str(dim.x))
	await tap("leaveUI",false)
	check(host.workers.is_empty() and not host.spectrogram.source and not app.board.working,"Остановить модуль и вернуться к редактору")
	check(doc.data==before and doc.history.size()==history,"Правки и история сохранены")
	name="Повторный запуск и смена карты"
	host.open(ID,pkg.presets[0].layout)
	await frames(12)
	panel=host.workers.timeline
	check(panel.size.x>1300 and panel.received>0,"Пресет на всю ширину")
	app.files=Files.new()
	doc.load_map({"timing":[{"time":0.1,"bpm":120},{"time":2.35,"bpm":150}],"notes":[],"events":[]},{"swmeMarks":[{"time":1.0,"name":"Куплет"}]})
	app.loaded("")
	await settle()
	check(not host.spectrogram.source and not host.spectrogram.worker and not app.has_sound,"Сброс анализа при замене трека")
	check(text_point("Куплет").x>base.x and text_point("150 BPM").x>base.x,"Закладка и маркер темпа")
	note=text_point("Стрелки").y-panel.position.y
	var expected=doc.snap(3.09)
	await click(point(3.09,note))
	check(doc.chosen.size()==1 and is_equal_approx(doc.chosen[0].time,expected),"Сетка с переменным темпом")
	revision=doc.revision
	pointer_event(point(4,note),1,true)
	await frames(3)
	var escape=InputEventKey.new()
	escape.pressed=true
	escape.keycode=KEY_ESCAPE
	root.push_input(escape,true)
	pointer_event(point(4,note),1,false)
	await settle()
	check(doc.revision==revision and not host.capture,"Отмена незавершённого жеста по Esc")
	for i in 7: doc.add_row(1)
	await settle()
	for i in 9:
		pointer_event(point(4,note),5,true,true)
		await frames(2)
	await settle()
	var last_fx=text_point("Эффекты 8").y-panel.position.y
	await click(point(4,last_fx))
	check(doc.chosen.size()==1 and Doc.row_of(doc.chosen[0])==7,"Alt и колесо открывают последний ряд")
	check(not panel.failure,"Панель работает после смены карты")
	host.leave()
	print("SWIPETAVA ",passed.size()," passed, ",errors.size()," failed")
	quit(1 if errors else 0)
