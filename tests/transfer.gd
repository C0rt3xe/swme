extends "res://tests/editor.gd"
const Net=preload("res://studio/net.gd")
var b
var m
var d
func snap_file(tag):
	await RenderingServer.frame_post_draw
	var dir=OS.get_environment("SWME_CAPTURE_DIR")
	if dir:root.get_texture().get_image().save_png(dir.path_join(tag+".png"))
func grant(id):
	m.grant(id)
	await frames()
	check(app.sheet_type=="grant1","Пакет · "+id)
	await submit()
	app.fields.check.button_pressed=true
	await submit()
	check(app.module_name=="","Запрет до последнего шага · "+id)
	app.fields.id.text=id
	await submit()
	await frames(6)
	check(app.module_name==id,"Согласие · "+id)
func test():
	root.size=Vector2i(1366,820)
	app=load("res://studio/main.tscn").instantiate()
	root.add_child(app)
	await frames(24)
	b=app.board
	m=app.modules
	d=app.doc
	name="Запись"
	for i in 240:
		if not app.audio_worker:break
		await frames(1)
	check(app.bands.size()==4,"Четыре полосы анализа")
	for band in app.bands:check(band.size()>1,"Атаки на дорожке · "+str(band.size()))
	app.rhythm()
	app.fields.mode.select(1)
	app.fields.delay.text="10"
	await submit()
	check(d.snap_mode=="onset" and app.delay_ms==10,"Выбор привязки")
	d.transients=PackedFloat32Array([1.023,1.491])
	check(absf(d.snap(1.012)-1.023)<0.001,"Атака")
	check(m.command({"op":"snapMode","value":"grid-onset"},["grid"],d.revision),"Команда гибридной сетки")
	check(absf(d.snap(1.104)-1.023)<0.001,"Сетка и атака")
	check(absf(d.snap(1.104,true)-1.104)<0.001,"Ctrl")
	check(not m.command({"op":"snapMode","value":"onset"},[],d.revision),"Защита привязки")
	d.snap_mode="grid"
	var cnt=d.data.notes.size()
	app.start_take()
	app.time=1.113
	app.take_tap()
	app.take_tap()
	app.time=1.344
	app.take_tap()
	check(app.takes.size()==2,"Защита от повторного ввода")
	await submit()
	check(d.data.notes.size()==cnt+2,"Дубль")
	check(d.undo() and d.data.notes.size()==cnt,"Одна отмена на дубль")
	app.start_take()
	app.dismiss()
	check(not app.playing and d.data.notes.size()==cnt,"Отмена записи")
	app.attack_form()
	await submit()
	check(d.data.notes.size()>cnt,"Рисунок по ударам")
	d.undo()
	app.toggle_favorite("FX_GLITCH")
	check("FX_GLITCH" in app.favorite,"Избранное")
	app.dismiss()
	app.toggle_favorite("FX_GLITCH")
	check(app.favorite.is_empty(),"Снятие звезды")
	app.dismiss()
	app.tap_form()
	app.tap_times=[Time.get_ticks_msec()-500]
	app.tap_beat()
	check(absf(app.num("rate")-120.0)<4,"Темп по двум тапам")
	app.dismiss()
	name="Расширенный макет"
	var items=[]
	for kind in ["volume","seek","speed","zoom","division","bpm"]:
		items.append({"id":kind,"type":"control","bind":kind,"size":1,"style":{}})
	items.append({"id":"caption","type":"text","label":"SWME · Лёд","size":1,"style":{"align":"right","family":"mono","weight":700,"spacing":1,"text":"ice"}})
	var group={"id":"root","type":"group","axis":"col","children":items,"size":1,"style":{"gap":6}}
	b.use({"format":"SWME.UI","version":2,"vars":{"ice":"#42ddff"},"wide":group,"compact":group.duplicate(true)})
	await frames(6)
	for kind in ["volume","seek","speed","zoom","division","bpm"]:
		var r=region("uiSlider",kind)
		check(r.has_area(),"Регулятор · "+kind)
		await drag(r.get_center(),Vector2(r.position.x+12+(r.size.x-24)*0.8,r.get_center().y))
	check(absf(app.volume-0.8)<0.02,"Громкость")
	check(absf(app.time/app.duration-0.8)<0.02,"Позиция")
	check(absf(app.rate-1.65)<0.06,"Скорость")
	check(app.zoom>350,"Масштаб")
	check(d.division==6,"Деление")
	check(absf(d.data.bpm-246)<1,"BPM")
	await tap("builder")
	await frames()
	b.select_layer("volume")
	b.select_layer("seek",true)
	b.wrap("row")
	await frames()
	check(b.parts[b.selection].children.size()==2,"Несколько слоёв в группу")
	b.undo(false)
	await frames()
	check(b.parts.root.children.size()==7,"Отмена группы")
	b.select_layer("caption")
	b.wrap("free")
	await frames()
	var free=b.selection
	b.select_layer("caption")
	app.queue_redraw()
	await frames()
	var r=region("freeSize","caption")
	if not r.has_area():
		b.select_layer("caption")
		app.queue_redraw()
		await frames()
		r=region("freeSize","caption")
	await drag(r.get_center(),r.get_center()-Vector2(94,12))
	check(b.parts.caption.box.w<94,"Изменение размера за угловой маркер")
	b.select_layer("caption")
	b.variable_form()
	app.fields.name.text="ocean"
	app.fields.color.text="#226699"
	app.fields.token.select(2)
	await submit()
	check(b.ui.vars.has("ocean") and b.parts.caption.style.surface=="ocean","Привязка переменной")
	b.command_form()
	app.fields.op.select(4)
	app.fields.time.text="3.25"
	await submit()
	check(b.parts[b.selection].command.time==3.25,"Новая команда")
	b.select_layer("volume")
	b.swap_type("readout")
	check(b.parts.volume.type=="readout","Замена типа")
	var before=b.ui.duplicate(true)
	b.live_test()
	await frames()
	check(app.page=="editor" and b.test_view,"Живой тест")
	await tap("builder")
	check(app.page=="builder" and not b.test_view and b.ui==before,"Возврат к прежнему варианту")
	await snap_file("builder-plus")
	for dim in [Vector2i(390,844),Vector2i(740,360)]:
		root.size=dim
		await frames(6)
		for key in ["layers","position","props","layout"]:
			check(region(key).has_area(),"Тач · "+str(dim)+" · "+key)
		b.choose("speed")
		await tap("position")
		check(app.open_sheet!=null,"Положение · "+str(dim))
		app.dismiss()
	root.size=Vector2i(1366,820)
	b.resume({})
	app.action("editor")
	await frames(6)
	name="Доступ"
	for bad in ["http://example.org/","https://localhost/","https://demo.local/","https://x.example.org/a/../b","https://example.org/#a","https://a@b.org/","https://127.0.0.1/","https://a.example.com:8080/","https://a.example.net/?q=3","https://a.example.net/abc\n","https://[::1]/"]:
		check(not Net.endpoint(bad),"Запрет · "+bad)
	for bad in ["0.0.0.0","127.0.0.1","10.0.1.2","100.64.0.2","169.254.169.254","172.16.1.1","192.168.20.20","::1","224.0.0.1","255.255.255.255"]:
		check(not Net.public_ip(bad),"Непубличный IP · "+bad)
	check(Net.endpoint("https://example.org/data.json") and Net.public_ip("1.1.1.1"),"Синтаксис публичного GET")
	for which in ["youtube","dos"]:
		var path=m.ROOT+which+".swmodule"
		var pkg=JSON.parse_string(FileAccess.get_file_as_string(path))
		check(m.validate(pkg),"Манифест · "+which)
		if which=="dos":check(not m.validate(pkg.merged({"capabilities":["apps.dos","chart.read"]},true)),"DOS отдельно")
		else:
			check(not m.validate(pkg.merged({"links":[]},true)),"Нет адресов")
			check(not m.validate(pkg.merged({"links":["https://example.com/","https://example.com/"]},true)),"Повтор адреса")
		m.register(pkg,path,FileAccess.get_sha256(path))
		m.open(pkg.id)
		await frames(18)
		var point=m.workers.panel.get_global_rect().get_center()
		await tap_at(point)
		await frames(10)
		check(m.requested==pkg.id and not app.module_name,"Модуль только запрашивает · "+which)
		await grant(pkg.id)
		point=m.workers.panel.get_global_rect().get_center()
		await tap_at(point)
		await frames(15)
		if which=="youtube":
			check(app.open_sheet!=null,"Внешний браузер требует системного вопроса")
			check(not m.authorized(m.workers.panel,"browser.open","links","https://example.org/"),"Точное совпадение URL")
			app.dismiss()
		else:
			check(app.sheet_type=="dos","Панель DOS открыла запрос хоста")
			if app.sheet_type=="dos":
				var dos=m.dos
				dos.start([])
				for i in 240:
					if dos.frames:break
					await frames(1)
				check(dos.frames>0,"Видеокадр")
				await frames(30)
				dos.key(257,true)
				dos.key(257,false)
				for i in 180:
					if dos.keyboard_ok:break
					await frames(1)
				check(dos.keyboard_ok,"Ввод в DOSBox")
				await snap_file("dos-native")
				dos.revoke()
				check(not dos.proc and not app.module_name,"Отзыв завершил процесс")
		app.revoke()
		m.leave()
		await frames(4)
	var first=JSON.parse_string(FileAccess.get_file_as_string(m.ROOT+"youtube.swmodule"))
	var second=first.duplicate(true)
	second.id="test.dep"
	var deps=[{"id":first.id,"version":first.version}]
	second.dependencies=deps
	check(m.validate(second),"Точная зависимость")
	m.register(second,"","")
	check(m.available(second.id) and m.depends(second.id,first.id),"Доступность цепочки")
	check(not m.validate(second.merged({"dependencies":deps+deps},true)),"Запрет дубликатов зависимостей")
	check(not m.validate(first.merged({"dependencies":[{"id":second.id,"version":second.version}]},true)),"Запрет циклического обновления")
	m.suspended[first.id]=true
	check(not m.available(second.id),"Блокирование зависимого модуля")
	print("TRANSFER ",passed.size()," passed, ",errors.size()," failed")
	var out="user://transfer-"+str(Time.get_ticks_usec())+".json"
	Files.save_text(out,JSON.stringify({"pass":passed,"fail":errors},"  "))
	print("RESULT ",ProjectSettings.globalize_path(out))
	quit(1 if errors else 0)
