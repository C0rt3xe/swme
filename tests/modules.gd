extends "res://tests/editor.gd"
var m
var b
func open_from(example):
	var f=m.ROOT+example+".swmodule"
	var pkg=JSON.parse_string(FileAccess.get_file_as_string(f))
	check(m.validate(pkg),example+" · манифест "+m.error)
	m.register(pkg,f,FileAccess.get_sha256(f))
	m.open(pkg.id)
	await frames(14)
	return pkg
func shot(tag):
	await RenderingServer.frame_post_draw
	var folder=OS.get_environment("SWME_CAPTURE_DIR")
	if folder: root.get_texture().get_image().save_png(folder.path_join(tag+".png"))
func test():
	root.size=Vector2i(1440,900)
	app=load("res://studio/main.tscn").instantiate()
	root.add_child(app)
	await frames(16)
	m=app.modules
	b=app.board
	name="Оформление"
	check(app.art.texture("swme").get_width()==1254 and app.art.texture("swme").get_height()==1254,"Полный размер исходного PNG")
	check(ProjectSettings.get_setting("application/config/icon")=="res://art/app.png","Значок приложения")
	check(app.accent==Color("b5c9ee") and app.BG==Color("111318"),"Тема Лёд по умолчанию")
	check((app.TXT.srgb_to_linear().get_luminance()+0.05)/(app.SURFACE.srgb_to_linear().get_luminance()+0.05)>12.0,"Светлый текст на тёмной панели")
	name="PHASE · установка"
	var d=app.doc
	var path=m.ROOT+"PHASE.swmodule"
	var pkg=JSON.parse_string(FileAccess.get_file_as_string(path))
	check(m.registry.is_empty(),"Чистый профиль")
	await tap("modules",false)
	check(app.open_sheet!=null,"Системный менеджер")
	await button(app.form_stack.get_child(1))
	check(app.sheet_type=="install","Установка через меню")
	check(m.workers.is_empty(),"Код не запущен до согласия")
	app.fields.sha.text="0000"
	await submit()
	check(m.registry.is_empty() and app.sheet_error.visible,"Неверный SHA-256 отклонён")
	app.fields.sha.text=FileAccess.get_sha256(path)
	await submit()
	await frames(22)
	check(m.active==pkg.id,"Активный ID")
	check(m.workers.size()==4,"Четыре изолированных скрипта")
	for key in ["deck","score","scope","edit"]:
		var p=m.workers[key]
		check(p.received>0 and p.canvas.ops.size()>10 and p.failure=="","Кадр · "+key)
		check(p.position.y>=b.top,"Вне системной полосы · "+key)
	var deck=m.workers.deck
	var score=m.workers.score
	var base=score.position
	var w=score.size.x
	var ht=score.size.y
	var left=roundf(clampf(w*0.116,107,154))
	var px=clampf((w-left)/10,65,180)
	var top=55+31+clampf(ht*0.112,56,110)
	var rh=(ht-48-top)/11
	name="PHASE · ввод"
	var center=deck.position+Vector2(deck.size.x*0.49,deck.size.y/2)
	await tap_at(center,false)
	await frames(7)
	check(app.playing,"Пуск из JS")
	await tap_at(center,true)
	await frames(8)
	check(not app.playing,"Пауза касанием")
	var cnt=d.data.notes.size()
	await tap_at(base+Vector2(left+px*1.75,top+rh*0.5),false)
	await frames(9)
	check(d.data.notes.size()==cnt+1 and d.chosen[0].type=="UP_LEFT","Нота с секвенсора")
	await tap("undo",false)
	await frames(6)
	check(d.data.notes.size()==cnt,"Системная отмена")
	var start=base+Vector2(left+px*0.5,top+rh*1.5)
	await drag(start,start+Vector2(px*0.25,0))
	await frames(10)
	check(not d.chosen.is_empty() and absf(d.chosen[0].time-0.75)<0.001,"Перенос существующей ноты")
	await tap("undo")
	await frames(6)
	var fx=base+Vector2(left+px*3.5-3,top+rh*10.5)
	await drag(fx,fx+Vector2(px*0.5,0))
	await frames(10)
	check(d.chosen.size()==1 and d.chosen[0].type=="FX_WAVE" and absf(d.chosen[0].duration-2)<0.001,"Растягивание эффекта PHASE")
	await tap("undo")
	await frames(6)
	await tap_at(base+Vector2(left+px*2.5,top-20))
	await frames(8)
	check(absf(app.time-2.5)<0.01,"Перемотка PHASE")
	await tap_at(base+Vector2(490,26),false)
	await frames(10)
	check(score.canvas.ops.any(func(op):return op[0]=="t" and op[5]=="Дорожки"),"Поток")
	await shot("phase-flow-native")
	await tap_at(base+Vector2(490,26),false)
	await frames(8)
	await tap("builder",false)
	await frames(5)
	name="Конструктор SWME.UI"
	check(app.page=="builder" and b.working,"Полный конструктор")
	check(not score.visible,"Скрытие поверхностей")
	check(b.parts.size()>=10,"Дерево из пакета")
	await shot("builder-advanced")
	var save=app.layout_file()
	check(save==pkg.layout,"Экспорт дерева без потерь")
	await drag(b.boxes.edit.get_center(),Vector2(b.boxes.scope.get_center().x,b.boxes.scope.position.y+3))
	check(b.parts.right.children[0].id=="edit","Вставка над верхней правой панелью")
	await tap("uiUndo")
	check(b.parts.right.children[0].id=="scope","Отмена переноса")
	await tap("uiRedo")
	check(b.parts.right.children[0].id=="edit","Повтор переноса")
	await tap("uiUndo")
	await tap_at(b.boxes.scope.get_center())
	check(b.selection=="scope","Выбор компонента")
	await tap("editNode")
	app.fields.label.text="Орбита"
	await submit()
	check(b.parts.scope.label=="Орбита","Переопределение заголовка")
	await tap("cloneNode")
	check(b.parts.right.children.size()==3,"Копия")
	await tap("deleteNode")
	check(b.parts.right.children.size()==2,"Удаление копии")
	await tap("variant")
	check(b.mode=="compact","Редактирование мобильной раскладки")
	await tap("variant")
	await tap("restoreUI")
	check(app.layout_file()==pkg.layout,"Сброс модуля")
	var split=region("treeSplit")
	var weight=b.parts["btn-files"].size
	await drag(split.get_center(),split.get_center()+Vector2(18,0))
	check(not is_equal_approx(weight,b.parts["btn-files"].size) or b.ui!=pkg.layout,"Разделитель меняет размер")
	b.reset_layout()
	await frames()
	b.selection="score"
	b.relocate("root",2)
	check(b.ui.wide.children[0].id=="score","У верхней границы над всей строкой")
	b.undo(false)
	await frames()
	b.selection="scope"
	b.wrap("free")
	check(b.parts[b.selection].axis=="free","Свободная группа")
	b.ungroup()
	check(b.selection=="scope","Разобрать группу")
	b.insert("text")
	check(b.parts[b.selection].type=="text","Новый элемент")
	b.remove()
	b.copy_mode()
	check(b.ui.wide==b.ui.compact,"Копирование между режимами")
	b.reset_layout()
	await frames()
	await tap("editor")
	await frames(14)
	check(m.workers.size()==4 and m.workers.deck.received>0,"Повторный запуск после правки")
	m.open(pkg.id,pkg.presets[0].layout)
	await frames(18)
	check(m.workers.size()==2 and app.spectrum.fields.title.is_visible_in_tree(),"Пресет проекта и звука")
	await shot("native-audio")
	m.open(pkg.id)
	await frames(12)
	for dim in [Vector2i(390,844),Vector2i(844,390),Vector2i(320,568),Vector2i(740,360)]:
		root.size=dim
		await frames(15)
		check(m.workers.score.canvas.ops.size()>100,"Секвенсор "+str(dim))
		for key in ["leaveUI","modules","restoreUI","undo"]:
			var box=region(key)
			check(box.has_area() and app.target(box.get_center()).get("id")==key,key+" "+str(dim))
		if dim.x>dim.y:
			await tap("switchPanel")
			check(app.open_sheet!=null,"Выбор панели в альбомной ориентации "+str(dim))
			app.dismiss()
			await frames()
	await tap("leaveUI")
	check(m.workers.is_empty() and not b.working,"Выход завершает все процессы")
	root.size=Vector2i(1366,820)
	await frames(6)
	name="Сторонние пакеты"
	for mod in ["tempo","orbit","review","mirror","focus"]:
		var package=await open_from(mod)
		check(m.active==package.id,mod+" активен")
		if mod!="focus":
			check(m.workers.has("panel") and m.workers.panel.received>0 and not m.workers.panel.failure,mod+" создаёт кадр")
		else:
			check(has("ui-play"),"Декларативная кнопка")
			await tap("ui-play")
			check(app.playing,"Пуск командой")
			app.pause()
		if mod=="review" or mod=="mirror":
			await tap_at(m.workers.panel.get_global_rect().get_center()+Vector2(0,8))
			await frames(9)
			check(m.requested==package.id and app.module_name=="","Запрос без эскалации "+mod)
			m.grant(package.id)
			await frames()
			check(app.sheet_type=="grant1","Шаг 1 · "+mod)
			await submit()
			check(app.sheet_type=="grant2","Шаг 2 · "+mod)
			app.fields.check.button_pressed=true
			await submit()
			check(app.sheet_type=="grant3" and app.module_name=="","Шаг 3 · "+mod)
			app.fields.id.text=package.id
			await submit()
			check(app.module_name==package.id,"Согласие · "+mod)
			await frames(5)
			await tap("revoke")
			check(not app.module_name and not d.rules,"Отзыв · "+mod)
		m.leave()
		await frames(4)
	name="Права и валидация"
	for patch in [{"api":3},{"apiMinor":8},{"apiMinor":1.5},{"capabilities":["network"]},{"capabilities":["browser.open"]},{"dependencies":[{"id":"missing","version":"1.0.0"}]},{"entry":"../x.js"}]:
		check(not m.validate(pkg.merged(patch,true)),"Отказ · "+str(patch))
	for cmd in [{"op":"add","time":2,"type":"UP"},{"op":"remove"},{"op":"play"},{"op":"grid","division":2},{"op":"seek","time":1},{"op":"undo"},{"op":"eval"},{"op":"select","ids":[]}]:
		check(not m.command(cmd,[],d.revision),"Без прав · "+cmd.op)
	for bad in [{},{"version":4},{"wide":{"type":"unknown","size":1,"id":"x"}},{"wide":{"type":"timeline","size":-1,"id":"x"}}]:
		check(not b.valid(bad if bad.is_empty() else pkg.layout.merged(bad,true)),"Отказ схемы · "+str(bad))
	var custom=m.registry["example.tempo"].duplicate(true)
	custom.id="local.test"
	var foreign=pkg.duplicate(true)
	foreign.dependencies=[]
	foreign.layout.wide={"type":"module","id":"x","module":"example.tempo","size":1}
	check(not m.validate(foreign),"Панель без объявления зависимости")
	check(not m.project_patch({"title":"test","bpm":-1}),"Отказ неверному BPM до частичной записи")
	app.pause()
	custom.files["main.js"]="swme.on((key)=>{if(key==='state')swme.command({op:'play'});const {ctx}=swme.canvas();if(typeof window!=='undefined'||typeof document!=='undefined'||typeof process!=='undefined'||typeof fetch!=='undefined'||swme.state().chart)throw Error('isolation');ctx.fillRect(1,1,30,30);swme.present()})"
	m.register(custom,path,FileAccess.get_sha256(path))
	m.open(custom.id)
	await frames(16)
	check(m.workers.panel.received>0 and not m.workers.panel.failure,"Нет DOM, сети, Node или невыданного чтения")
	check(not app.playing,"Запрет фоновой команды без ввода")
	m.leave()
	custom.capabilities=["project.write"]
	custom.files["main.js"]="swme.on((key)=>{if(key==='pointerdown'){swme.command({op:'project',fields:{title:'Ice'}});swme.command({op:'project',fields:{title:'Twice'}})}})"
	m.register(custom,path,FileAccess.get_sha256(path))
	m.open(custom.id)
	await frames(12)
	var hit=m.workers.panel.get_global_rect().get_center()
	var initial=d.data.title
	await tap_at(hit,false)
	await frames(6)
	check(d.data.title==initial,"Метаданные закрыты до трёх подтверждений")
	m.grant(custom.id)
	await frames()
	await submit()
	app.fields.check.button_pressed=true
	await submit()
	app.fields.id.text=custom.id
	await submit()
	await frames(6)
	await tap_at(hit,false)
	await frames(8)
	check(d.data.title=="Ice" and d.meta.title=="Ice","Одна правка метаданных на жест")
	app.revoke()
	check(d.undo() and d.data.title==initial,"Отмена правки метаданных")
	await tap_at(hit,false)
	await frames(7)
	check(d.data.title==initial,"Отзыв запрещает следующую правку")
	m.leave()
	custom.files["main.js"]="while(true){}"
	m.register(custom,path,FileAccess.get_sha256(path))
	m.open(custom.id)
	await create_timer(0.6).timeout
	check(m.workers.panel.failure!="","Тайм-аут бесконечного цикла")
	m.leave()
	await frames(5)
	name="Фрагмент карты и фонограммы"
	app.example()
	await frames(8)
	await tap("cut")
	check(app.open_sheet and app.fields.has("a"),"Кнопка обрезки")
	app.dismiss()
	d.tempo([{"time":0,"bpm":120},{"time":2.5,"bpm":150}])
	var src=d.data.duplicate(true)
	var out_path="user://clip-"+str(Time.get_ticks_usec())+".swmap"
	var cut=app.cutter
	cut.begin=1.75
	cut.end=3.25
	check(cut.start(out_path),"Запуск кодировщика")
	for i in 110:
		if not cut.thread: break
		await frames(1)
	var imported=app.Core.new()
	var audio=Files.new()
	var valid=audio.open(out_path,imported)
	check(valid,"Открытие записанного фрагмента "+audio.error)
	if valid:
		check(imported.data.audioFormat=="ogg" and audio.stream!=null,"Звуковая дорожка OGG")
		check(absf(audio.stream.get_length()-1.5)<0.015,"Длина дорожки")
		check(imported.points().size()==2 and absf(imported.points()[1].time-0.75)<0.0001,"Перенос смены BPM")
		check(imported.data.notes.all(func(o):return o.time>=0 and o.time<1.5),"Границы нот")
		check(imported.data.events.any(func(o):return o.type=="FX_WAVE" and absf(o.duration-1.25)<0.001),"Укороченный FX")
		check(imported.data.gridOffset==0.25,"Сохранение фазы первой доли")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(out_path))
	check(d.data==src,"Исходная карта не изменена")
	print("NATIVE MODULES ",passed.size()," passed, ",errors.size()," failed")
	var out="user://modules-"+str(Time.get_ticks_usec())+".json"
	Files.save_text(out,JSON.stringify({"pass":passed,"fail":errors},"  "))
	print("RESULT ",ProjectSettings.globalize_path(out))
	quit(1 if errors else 0)
func has(id):
	return app.targets.any(func(t):return t.id==id)
