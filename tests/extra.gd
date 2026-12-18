extends SceneTree
const IO=preload("res://studio/files.gd")
var app
var passed=[]
var failed=[]
var scratch="user://access-"+str(Time.get_ticks_usec())+"/"

func _initialize():
	call_deferred("test")
func check(condition,title):
	if condition: passed.append(title)
	else:
		failed.append(title)
		push_error(title)
func frames(n=4):
	for i in n: await process_frame
func press_native(pos):
	for down in [true,false]:
		var ev=InputEventScreenTouch.new()
		ev.index=0
		ev.pressed=down
		ev.position=pos
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(2)
	await frames()
func test():
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(scratch))
	root.size=Vector2i(390,844)
	app=load("res://studio/main.tscn").instantiate()
	app.classic=false # Regression suite for the persistent preview layout.
	root.add_child(app)
	await frames(8)
	var pkg=IO.parse_json(IO.read_bytes("res://examples/mirror.swmodule"))
	var f=scratch+"temp.swmodule"
	for patch in [{"api":2},{"apiMinor":4},{"capabilities":["chart.read"]},{"capabilities":["core.extend","network.get"]},{"capabilities":["core.extend","apps.dos"]},{"extensions":[]},{"extensions":[{"hook":"core.delete"}]},{"extensions":[{"hook":"note.add","effect":"none"}]},{"extensions":[{"hook":"fx.duration","seconds":67}]},{"extensions":[{"hook":"fx.duration","seconds":-9}]},{"dependencies":[{"id":"a","version":"1.0.0"}]},{"id":"../name"},{"version":"bad"}]:
		IO.save_text(f,JSON.stringify(pkg.merged(patch,true)))
		app.ask_module(f)
		check(not app.open_sheet and app.doc.rules.is_empty(),"Не выданы права · "+JSON.stringify(patch))
		app.dismiss()
	IO.save_text(f,JSON.stringify(pkg))
	app.ask_module(f)
	await frames()
	app.consent.expires=1
	app.open_sheet.find_child("Confirm",true,false).pressed.emit()
	check(app.sheet_error.visible and not app.doc.rules,"Устаревший запрос")
	app.dismiss()
	app.ask_module(f)
	await frames()
	IO.save_text(f,JSON.stringify(pkg)+" ")
	app.open_sheet.find_child("Confirm",true,false).pressed.emit()
	check(app.sheet_error.visible and not app.doc.rules,"Изменение файла после показа отпечатка")
	app.dismiss()
	app.ask_module(f)
	await frames(6)
	for i in 2:
		var b=app.open_sheet.find_child("Confirm",true,false)
		check(b.get_global_rect().end.y<=app.size.y,"Кнопка доступа в пределах экрана · "+str(i+1))
		await press_native(b.get_global_rect().get_center())
		if i==0: check(app.sheet_type=="grant2","Переход пальцем к правам")
		else: check(app.sheet_type=="grant2" and app.sheet_error.visible,"Второй шаг требует отметки")
	app.dismiss()
	app.load_path("res://examples/Orbit.swmap")
	app.doc.select(app.doc.data.notes[0])
	var t=app.doc.chosen[0].time
	app.inspect_form()
	await frames()
	await press_native(app.open_sheet.find_child("Confirm",true,false).get_global_rect().get_center())
	check(not app.open_sheet and app.doc.data.notes[0].time==t,"Подтверждение без округления времени")
	app.dismiss()
	app._on_drop(PackedStringArray(["res://examples/A.swpart","res://examples/B.swpart","res://examples/C.swpart"]))
	check(app.page=="assembly" and app.assembly.parts.size()==3,"Одновременная загрузка частей")
	app.action("editor")
	await frames()
	app.doc.add("SHAKE",7.55,true)
	app.save_path(scratch+"roundtrip.swmap","export")
	check(not app.doc.dirty,"Сброс флага после записи")
	app.doc.undo()
	app.load_path(scratch+"roundtrip.swmap")
	check(app.doc.data.events.any(func(o):return o.type=="SHAKE" and o.time==7.55),"Событие после повторной загрузки")
	app.files.save(scratch+"copy.swmap",app.doc)
	check(IO.zip_safe(scratch+"copy.swmap"),"Повторное сохранение архива")
	for dims in [Vector2i(320,568),Vector2i(640,360),Vector2i(390,844),Vector2i(844,390)]:
		root.size=dims
		await frames()
		app.tempo_form()
		await frames()
		app.fields.b0.text="0"
		var ok=app.open_sheet.find_child("Confirm",true,false)
		ok.pressed.emit()
		await frames(6)
		check(app.sheet_error.visible and ok.get_global_rect().end.y<=dims.y,"Кнопка после ошибки BPM "+str(dims))
		app.fields.b0.text="133"
		ok.pressed.emit()
		check(not app.open_sheet and app.doc.data.bpm==133,"Исправление BPM "+str(dims))
		app.dismiss()
		app.action("undo")
		await frames()
	print("EXTRA ",passed.size()," passed, ",failed.size()," failed")
	IO.save_text(scratch+"extra.json",JSON.stringify({"pass":passed,"fail":failed},"  "))
	print("RESULT ",ProjectSettings.globalize_path(scratch+"extra.json"))
	quit(1 if failed else 0)
