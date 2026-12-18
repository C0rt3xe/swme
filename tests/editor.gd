extends SceneTree
const Files=preload("res://studio/files.gd")
var app
var passed=[]
var errors=[]
var name=""
func _initialize():
	call_deferred("test")

func check(v,label):
	if v: passed.append(name+" · "+label)
	else:
		errors.append(name+" · "+label)
		push_error(errors.back())

func frames(n=3):
	for i in n: await process_frame

func region(id,v=null):
	for t in app.targets:
		if t.id==id and (v==null or t.value==v): return t.r
	print("missing: ",id," ",v)
	return Rect2()

func mouse(p,down,which=1,ctrl=false):
	var e=InputEventMouseButton.new()
	e.position=p
	e.global_position=p
	e.button_index=which
	e.ctrl_pressed=ctrl
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if down and which==1 else 0
	e.pressed=down
	root.push_input(e,true)

func tap_at(p,touch=true):
	if touch:
		for down in [true,false]:
			var e=InputEventScreenTouch.new()
			e.position=p
			e.pressed=down
			root.push_input(e,true)
	else:
		mouse(p,true)
		mouse(p,false)
	await frames()

func tap(id,touch=true):
	var r=region(id)
	await tap_at(r.get_center(),touch)

func drag(a,b,precise=true):
	mouse(a,true)
	for i in range(1,6):
		var e=InputEventMouseMotion.new()
		e.position=a.lerp(b,i*0.2)
		e.global_position=e.position
		e.button_mask=MOUSE_BUTTON_MASK_LEFT
		e.relative=(b-a)/5
		e.ctrl_pressed=precise
		root.push_input(e,true)
	mouse(b,false,1,precise)
	await frames()

func button(node):
	if not is_instance_valid(node):
		check(false,"Нет кнопки")
		return
	await tap_at(node.get_global_rect().get_center(),false)

func submit():
	await button(app.open_sheet.find_child("Confirm",true,false))

func test():
	app=load("res://studio/main.tscn").instantiate()
	app.classic=false # Regression suite for the persistent preview layout.
	root.add_child(app)
	await frames(15)
	name="Рабочий стол"
	check(app.doc.data.notes.size()==69,"Пример")
	check(app.game_panel.visible and app.game.get_viewport().size==Vector2i(1080,1920),"Портретное игровое поле")
	check(app.wave.size()>500,"Огибающая аудио")
	await tap("play",false)
	await create_timer(0.32).timeout
	check(app.playing and app.time>0.01,"Старт по кнопке")
	await tap("play",false)
	check(not app.playing,"Пауза")
	await tap("start",false)
	check(app.time==0,"В начало")
	await tap("grid",false)
	check(not app.doc.snapping,"Отключение сетки")
	await tap("grid",false)
	await tap("fx",false)
	check(app.tab_fx,"Палитра эффектов")
	await tap("pickFX_GLITCH",false)
	check(app.brush=="FX_GLITCH","Выбор кисти")
	var a=app.xy(0.5*app.zoom,app.plot.size.y*11.5/12)
	await tap_at(a,false)
	check(app.doc.data.events.size()==13 and app.doc.chosen[0].type=="FX_GLITCH","Создание эффекта")
	if not app.doc.chosen:
		print("INPUT FAILED")
		quit(1)
		return
	var obj=app.doc.chosen[0]
	var end=region("object",obj).end.x
	await drag(Vector2(end-6,a.y),Vector2(end+34,a.y))
	print("FX duration ",obj.duration," time ",obj.time)
	check(absf(obj.duration-(0.5+40.0/app.zoom))<0.00001 and obj.time==0.5,"Растянуть правый край")
	var until=obj.time+obj.duration
	await drag(a+Vector2(4,0),a-Vector2(23,0))
	check(obj.time<0.5 and absf(obj.time+obj.duration-until)<0.000001,"Растянуть левый край")
	var mid=region("object",obj).get_center()
	var prev=obj.time
	await drag(mid,mid+Vector2(40,0))
	check(obj.time>prev,"Перенос за центр")
	await tap("undo",false)
	check(absf(app.doc.data.events[0].time-prev)<0.00001,"Отмена переноса")
	await tap("redo",false)
	check(app.doc.data.events[0].time>prev,"Повтор переноса")
	var pos=region("object",app.doc.data.events[0]).get_center()
	mouse(pos,true,2)
	mouse(pos,false,2)
	await frames()
	check(app.doc.data.events.size()==12,"Удаление правой кнопкой")
	await tap("tempo",false)
	check(app.sheet_type=="tempo","Редактор BPM")
	await button(app.form_stack.get_child(-1))
	check(app.fields.has("b1"),"Вставка секции")
	if app.fields.has("b1"):
		app.fields.t1.text="0"
		await submit()
		check(app.open_sheet!=null and app.sheet_error.visible,"Некорректная позиция не принята")
		app.fields.t1.text="3.50"
		app.fields.b1.text="176"
		await submit()
		check(app.doc.segment(4).bpm==176,"Новый темп применён")
	app.dismiss()
	await frames()
	if app.doc.segments.size()==2:
		var flag=region("marker").get_center()
		await drag(flag,flag+Vector2(55,0))
		check(app.doc.segments[1].time>3.5,"Перетащить маркер темпа")
	app.seek_to(1.0)
	await frames()
	check(absf(app.game.snapshot().time-1.0)<0.005,"Перемотка внутри превью")
	await tap("preview",false)
	check(app.preview_large and app.game_panel.visible,"Большое превью")
	await tap("backPreview",false)
	check(not app.preview_large,"Вернуться из превью")
	await tap("project",false)
	check(app.fields.has("title"),"Метаданные")
	if app.fields.has("title"):
		app.fields.title.text="Лёд"
		await submit()
		check(app.doc.data.title=="Лёд","Переименование")
	app.dismiss()
	await frames()
	await tap("assembly",false)
	app.load_path("res://examples/Orbit.swassembly")
	await frames()
	check(app.page=="assembly" and app.assembly.parts.size()==3,"Загрузка сборки")
	await tap("merge",false)
	await button(app.form_stack.get_child(1))
	check(app.page=="editor" and app.doc.data.notes.size()==6,"Сборка с подтверждением")
	await tap("undo",false)
	check(app.doc.data.notes.size()==69,"Отмена сборки")
	app.example()
	await frames(8)
	name="Края и привязка"
	for vert in [false,true]:
		if app.vertical!=vert: await tap("turn",false)
		app.pan_to(0)
		await frames()
		var fx=app.doc.data.events[1]
		var rv=region("object",fx)
		var dir=Vector2.DOWN if vert else Vector2.RIGHT
		var right=rv.get_center()+dir*(app.axis(rv.size)*0.5-6)
		await drag(right,right+dir*19,false)
		check(fx.duration==1.75,"Край с привязкой "+str(vert))
		var flash=app.doc.data.events[0]
		var point=region("object",flash).get_center()+dir*10
		await drag(point,point+dir*37.0,false)
		check(flash.get("duration")==0.25,"Вспышка без исходной длительности "+str(vert))
		await tap("undo",false)
		await tap("undo",false)
		check(not "duration" in app.doc.data.events[0] and app.doc.data.events[1].duration==1.5,"Отмена обоих изменений "+str(vert))
	await tap("turn",false)
	name="Модули"
	app.ask_module("res://examples/mirror.swmodule")
	await frames()
	check(app.sheet_type=="grant1" and app.doc.rules.is_empty(),"До согласия права закрыты")
	check(app.open_sheet.find_child("ModuleID",true,false).text=="demo.mirror","Видимый ID пакета")
	await submit()
	check(app.sheet_type=="grant2" and app.doc.rules.is_empty(),"Первое подтверждение")
	await submit()
	check(app.sheet_type=="grant2" and app.doc.rules.is_empty(),"Запрет без отметки")
	await button(app.fields.check)
	await submit()
	check(app.sheet_type=="grant3" and app.doc.rules.is_empty(),"Второе подтверждение")
	app.fields.id.text="wrong"
	await submit()
	check(app.sheet_type=="grant3" and app.doc.rules.is_empty(),"Неверный ID")
	app.fields.id.text="demo.mirror"
	await submit()
	check(app.doc.rules.has("note.add") and not app.open_sheet,"Третье подтверждение")
	await tap("revoke",false)
	check(app.doc.rules.is_empty(),"Системный отзыв")
	for step in 3:
		app.ask_module("res://examples/mirror.swmodule")
		await frames()
		if step>0: await submit()
		if step>1:
			await button(app.fields.check)
			await submit()
		await button(app.open_sheet.find_child("Close",true,false))
		check(app.doc.rules.is_empty() and not app.open_sheet,"Отмена этапа "+str(step+1))
	var vecs=[Vector2i(390,844),Vector2i(844,390),Vector2i(320,568),Vector2i(640,360),Vector2i(360,740),Vector2i(740,360),Vector2i(768,1024),Vector2i(1024,768)]
	for dims in vecs:
		root.size=dims
		name=str(dims)
		print(name)
		await frames(5)
		check(app.size==Vector2(dims),"Размер окна")
		var seen=true
		for id in ["play","tempo","export","editor","assembly","builder","modules","more" if app.compact else "settings","turn","grid","division","plot"]:
			var r=region(id)
			var t=app.target(r.get_center())
			if not r.has_area() or r.end.x>dims.x+0.5 or r.end.y>dims.y+0.5 or (t.get("id")!=id and id!="plot"):
				print("Blocked: ",id," ",r," ",t)
				seen=false
		check(seen,"Попадание в кнопки")
		await tap("play")
		check(app.playing,"Касание пуска")
		await tap("play")
		check(not app.playing,"Касание паузы")
		await tap("tempo")
		check(app.sheet_type=="tempo","Касание BPM")
		app.dismiss()
		await frames()
		app.pan_to(0)
		await frames()
		var trial=app.xy(app.zoom*0.25,app.cross(app.plot.size)*0.5/12.0)
		await tap_at(trial)
		check(app.doc.data.notes.size()==70,"Нота касанием")
		await tap("undo")
		check(app.doc.data.notes.size()==69,"Отмена пальцем")
		await tap("redo")
		check(app.doc.data.notes.size()==70,"Повтор пальцем")
		await tap("undo")
		var old=app.vertical
		await tap("turn")
		check(app.vertical!=old,"Поворот таймлайна")
		app.pan_to(0)
		await frames()
		await tap_at(app.xy(app.zoom*0.25,app.cross(app.plot.size)*0.5/12.0))
		check(app.doc.data.notes.size()==70,"Вертикальная постановка")
		await tap("undo")
		await tap("turn")
		await tap("builder")
		check(app.page=="builder","Открытие конструктора")
		await tap("layers")
		check(app.open_sheet!=null,"Слои")
		app.dismiss()
		await frames()
		await tap("position")
		check(app.open_sheet!=null,"Позиция")
		app.dismiss()
		await frames()
		await tap("props")
		check(app.fields.has("left"),"Свойства")
		app.dismiss()
		await frames()
		await tap("layout")
		check(app.open_sheet!=null,"Файлы макета")
		app.dismiss()
		await frames()
		await tap("assembly")
		check(app.page=="assembly" and region("merge").has_area(),"Перейти в сборку")
		await tap("editor")
		check(app.page=="editor" and app.plot.end.y<=dims.y,"Таймлайн в окне")
	name="Интерфейс"
	root.size=Vector2i(390,844)
	await frames(4)
	await tap("builder")
	await tap("layers")
	await button(app.form_stack.get_child(1))
	await tap("editor")
	check(app.game_panel.visible and app.preview_rect.end.y<=app.plot.position.y,"Превью над мобильной шкалой")
	await tap("builder")
	await tap("position")
	await button(app.form_stack.get_child(0))
	await tap("editor")
	check(app.game_panel.visible and app.preview_rect.position.y>=app.plot.end.y,"Превью под мобильной шкалой")
	var count=app.doc.data.notes.size()
	await tap("quick")
	check(app.doc.data.notes.size()==count+1,"Быстрая стрелка в позиции курсора")
	await tap("undo")
	await tap("builder")
	await tap("uiUndo")
	check(not app.prefs.compact.mirror,"Отмена переноса панелей")
	await tap("uiRedo")
	check(app.prefs.compact.mirror,"Повтор переноса панелей")
	await tap("editor")
	var u=app.layout_file()
	check(app.apply_layout(u),"Чтение собственного макета")
	check(app.apply_layout(Files.parse_json(Files.read_bytes("res://examples/Orbit.swui"))),"Чтение Orbit")
	check(app.prefs.wide.vertical,"Вертикальная дорожка из модуля Orbit")
	check(not app.apply_layout({"format":"SWME.UI","version":2}),"Отказ неполному макету")
	print("GUI ",passed.size()," passed, ",errors.size()," failed")
	var out="user://gui-"+str(Time.get_ticks_usec())+".json"
	Files.save_text(out,JSON.stringify({"pass":passed,"fail":errors},"  "))
	print("RESULT ",ProjectSettings.globalize_path(out))
	quit(1 if errors else 0)
