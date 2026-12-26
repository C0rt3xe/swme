extends "res://tests/editor.gd"
const Doc=preload("res://studio/core.gd")

func row_buttons(d):
	name="Кнопки рядов на ПК"
	root.size=Vector2i(1102,662)
	await frames(5)
	for axis in [false,true]:
		if axis!=app.vertical:
			await tap("turn",false)
		var data=d.data.duplicate(true)
		var selected=d.data.events[0]
		d.select(selected)
		for group in 2:
			var id="addEventRow" if group==0 else "addFxRow"
			var add=region(id)
			var lane=region("lane",10+group)
			check(add.has_area() and lane.has_area() and not lane.intersects(add) and not app.plot.intersects(add),"Раздельные кнопки "+str(axis)+" · "+id)
			check(app.target(add.get_center()).get("tip","").begins_with("Добавить ряд"),"Подсказка "+id)
			await tap_at(lane.get_center(),false)
			check(app.brush==app.lane_name(10+group) and d.rows[group]==1,"Выбор инструмента без добавления ряда")
			await tap(id,false)
			check(d.rows[group]==2 and d.data==data and is_same(selected,d.chosen[0]) and not app.open_sheet,"Добавление ряда без сдвига объектов "+id)
		await tap("undo",false)
		check(d.rows==[2,1] and d.data==data,"Отмена ряда FX сохраняет порядок")
		await tap("redo",false)
		check(d.rows==[2,2] and d.data==data,"Повтор ряда FX сохраняет порядок")
		await tap("undo",false)
		await tap("undo",false)
		check(d.rows==[1,1] and d.data==data,"Возврат к одному ряду каждой группы")
	await tap("turn",false)
	for i in range(1,Doc.MAX_ROWS): await tap("addFxRow",false)
	check(d.rows==[1,Doc.MAX_ROWS] and not app.targets.any(func(t): return t.id=="addFxRow"),"После восьмого ряда FX кнопка скрывается")
	check(region("addEventRow").has_area(),"Кнопка событий остаётся доступна")
	for i in range(1,Doc.MAX_ROWS): await tap("undo",false)
	check(d.rows==[1,1] and region("addFxRow").has_area(),"После отмены кнопка FX снова доступна")
	name="Узкое окно ПК"
	for dims in [Vector2i(900,650),Vector2i(1102,590),Vector2i(320,568)]:
		root.size=dims
		await frames(6)
		check(app.compact and not app.fixed_layout,"Компактная раскладка ПК "+str(dims))
		for axis in [false,true]:
			if axis!=app.vertical: await tap("turn",false)
			for group in 2:
				var id="addFxRow" if group else "addEventRow"
				var add=region(id)
				var lane=region("lane",10+group)
				check(add.has_area() and lane.has_area() and not lane.intersects(add) and not app.plot.intersects(add),"Отдельная кнопка ПК "+id+" "+str(dims)+" "+str(axis))
				await tap(id,false)
				check(d.rows[group]==2 and not app.open_sheet,"Добавление ряда в узком окне "+id)
				await tap("undo",false)
		await tap("turn",false)
	root.size=Vector2i(1366,820)
	await frames(5)

func test():
	root.size=Vector2i(1366,820)
	app=load("res://studio/main.tscn").instantiate()
	root.add_child(app)
	await frames(20)
	var d=app.doc
	await row_buttons(d)
	name="Ряды"
	check(d.rows==[1,1],"Исходная раскладка")
	check(not d.delete_row(0,0),"Защита последнего ряда")
	await tap("addEventRow",false)
	await tap("addFxRow",false)
	check(d.rows==[2,2],"Добавить ряды")
	check(d.add("FX_INVERT",1.291,true,1),"Вставка в FX 2")
	var n=d.chosen[0]
	check(app.track_row(n)==13,"Позиция в FX 2")
	check(not d.delete_row(1,1),"Запрет удаления занятого ряда")
	d.shift(0.14,0)
	check(app.track_row(n)==12 and abs(n.time-1.431)<0.001,"Сдвиг и ряд")
	check(d.undo() and d.rows==[2,2],"Отмена ряда и времени")
	check(d.undo(true) and d.rows==[2,2],"Повтор ряда и времени")
	check(d.delete_row(1,1) and d.rows==[2,1],"Удалить пустой ряд")
	check(d.undo(),"Восстановить ряд")
	app.seek_to(0.0)
	await frames()
	for axis in [false,true]:
		if app.vertical!=axis: app.action("turn")
		await frames()
		var obj=d.data.events.filter(func(v):return v.type=="FX_WAVE")[0]
		d.select(obj)
		app.queue_redraw()
		await frames()
		var center=region("object",obj).get_center()
		var step=app.cross(app.plot.size)/app.row_count()
		var target=center+(Vector2.RIGHT if axis else Vector2.DOWN)*step
		var before=obj.time
		await drag(center,target)
		check(Doc.row_of(obj)==1 and is_equal_approx(obj.time,before),"Перенос по оси "+str(axis))
		check(app.track_row(obj)==13,"Координаты "+str(axis))
		await drag(target,center)
		check(Doc.row_of(obj)==0,"Обратный перенос "+str(axis))
		var pt=app.xy(3.5*app.zoom,13.5*step)
		if app.plot.has_point(pt):
			app.fx_tool="FX_DREAD" if axis else "FX_GLITCH"
			await tap_at(pt)
			check(d.chosen.size()==1 and Doc.row_of(d.chosen[0])==1,"Касание второго FX "+str(axis))
		else: check(false,"Ряд вне холста")
		if axis:app.action("turn")
		await frames()
	d.add("FX_DUOTONE",1.25,true)
	d.add("FX_ASH_WIND",1.27,true)
	d.pack_rows()
	check(d.rows[1]>=3,"Разнесение пересечений")
	check(d.game_chart().events.all(func(o):return not o.has("_l")),"Чистый JSON игры")
	var part=app.Assembly.extract(d,0.0,23.0,0.0,"test","test","test")
	check(part.payload.items.all(func(o):return not o.data.has("_l")),"Чистая часть")
	app.modules.refresh_chart()
	check(app.modules.chart_cache.items.all(func(o):return not o.data.has("_l")),"Чистые данные модуля")
	var slots=d.data.events.map(func(o):return Doc.row_of(o))
	name="Локальные копии"
	check(app.store_slot(1) and app.store_slot(2) and app.store_slot(3),"Три независимых слота")
	check(not app.store_slot(4),"Нет четвёртого слота")
	check(d.dirty,"Копия не подменяет экспорт")
	var z=ZIPReader.new()
	check(z.open(app.local_slot(1))==OK,"Читаемый архив")
	check(JSON.parse_string(z.read_file("chart.json").get_string_from_utf8()).events.all(func(o):return not o.has("_l")),"Без номера ряда в архиве игры")
	z.close()
	var other=Doc.new()
	check(Files.new().open(app.local_slot(1),other),"Повторное открытие")
	check(other.data.notes==d.data.notes,"Порядок одновременных нот после загрузки")
	check(other.rows==d.rows and slots==other.data.events.map(func(o):return Doc.row_of(o)),"Порядок рядов сохраняется")
	app.slots_menu()
	await frames()
	check(app.open_sheet!=null,"Список копий")
	app.dismiss()
	for index in [1,2,3]:
		app.remove_slot(index)
		check(not FileAccess.file_exists(app.local_slot(index)),"Удаление копии "+str(index))
	name="Метроном"
	var c=app.clicks
	check(not c.metro and not c.notes,"Выключен по умолчанию")
	app.rhythm()
	app.fields.metro.button_pressed=true
	app.fields.ticks.button_pressed=true
	await submit()
	check(c.metro and c.notes,"Два режима одновременно")
	var doc=Doc.new()
	doc.load_map({"timing":[{"time":0.0,"bpm":120},{"time":0.5,"bpm":240}],"notes":[{"type":"UP","time":0.75},{"type":"LEFT","time":0.6}]})
	c.reset()
	check(c.advance(doc,0.0,0.4)==1 and c.players[1].playing,"Акцент в начале")
	check(c.advance(doc,0.0,0.4)==0,"Один сигнал на долю")
	check(c.advance(doc,0.41,0.4)==0,"Пропуск при перемотке")
	check(c.advance(doc,0.51,0.4)==1,"Смена темпа")
	check(c.advance(doc,0.61,0.4)==2,"Звук стрелки")
	check(c.advance(doc,0.76,0.4)==3,"Нота и доля при 240 BPM")
	check(c.advance(doc,0.1,0.4)==0,"Переход назад")
	check(c.advance(doc,0.5,0.0)==0,"Без звука при нулевой громкости")
	app.pause()
	check(c.players.all(func(p):return not p.playing),"Остановка звука")
	name="Проверка"
	d.load_map({"notes":[{"type":"REVERSE","time":1.3},{"type":"LEFT","time":2.0},{"type":"LEFT","time":2.0}],"events":[{"type":"SHAKE","time":2.5},{"type":"SHAKE","time":2.5},{"type":"UNKNOWN","time":3.0}]})
	# Identical playable swipes are legal. The repeated event is a structural issue.
	check(d.arrow_count_at(2.0,"LEFT")==2 and d.issue_items[1].type=="SHAKE","Двойной свайп и повтор события")
	app.work.review.compute()
	check(app.work.review.issues.any(func(issue):return issue.what.contains("двойной свайп")),"Подсказка в анализе ритма")
	check(d.issue_items.size()==3 and d.issues.size()==3,"Объекты отчёта")
	app.show_report()
	await frames()
	var buttons=app.form_stack.get_children().filter(func(b):return b is Button)
	check(buttons.size()>=3,"Навигация по замечаниям")
	if buttons:
		await button(buttons[0])
		check(d.chosen.size()==1 and is_same(d.chosen[0],d.issue_items[0]) and is_equal_approx(app.time,1.3),"Нажатие выбирает проблемную ноту")
	print("ROWS ",passed.size()," passed, ",errors.size()," failed")
	var f="user://row-test-"+str(Time.get_ticks_usec())+".json"
	Files.save_text(f,JSON.stringify({"pass":passed,"fail":errors},"  "))
	print("RESULT ",ProjectSettings.globalize_path(f))
	quit(1 if errors else 0)
