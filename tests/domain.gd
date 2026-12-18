extends SceneTree
const Core=preload("res://studio/core.gd")
const Files=preload("res://studio/files.gd")
const Assembly=preload("res://studio/assembly.gd")
var passed=[]
var failed=[]
var dir="user://swme-tests-"+str(Time.get_ticks_usec())+"/"

func check(value,label):
	if value: passed.append(label)
	else:
		failed.append(label)
		push_error(label)

func _initialize():
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var d=Core.new()
	var f=Files.new()
	check(d.load_map(Core.blank()),"Пустой документ")
	for v in [null,"",12,false,[],{},{"events":false},{"notes":null},{"notes":["x"]},{"events":[{"time":1}]},{"bpm":0,"notes":[]},{"notes":[],"timing":[{"bpm":0,"time":0}]},{"notes":[{"type":"UP","time":-1}]},{"events":[{"type":"TEXT","time":0,"text":12}]}]:
		check(not d.load_map(v),"Отказ без изменения документа · "+str(v))
	d.snapping=false
	for type in Core.DIRECTIONS+Core.EVENTS+Core.FX:
		var t=0.05+float(d.data.notes.size()+d.data.events.size())*0.11
		var ok=d.add(type,t)
		check(ok and d.chosen.size()==1 and d.chosen[0].type==type and d.chosen[0].time==t,"Добавить "+type)
		check(not d.add(type,t),"Предотвратить дубликат "+type)
		if Core.held(type): check(d.chosen[0].duration>0,"Длительность "+type)
	check(d.data.notes.size()==10 and d.data.events.size()==36,"Сохранение каталога")
	check(d.load_map(Core.blank()),"Сброс")
	d.snapping=true
	d.add("LEFT",1.126)
	check(d.chosen[0].time==1.25,"Округление к сетке")
	var prev=d.chosen[0]
	d.add("UP",2.11)
	d.select(prev,true)
	check(d.chosen.size()==2,"Множественное выделение")
	d.shift(-9)
	check(d.data.notes[0].time==0 and d.data.notes[1].time==0.75,"Сдвиг группы до нуля")
	d.copy_selection()
	d.paste(4.0)
	check(d.data.notes[3].time==4.75,"Буфер сохраняет интервалы")
	d.remove()
	check(d.data.notes.size()==2,"Удалить группу")
	check(d.undo() and d.data.notes.size()==4,"Отменить удаление")
	check(d.undo(true) and d.data.notes.size()==2,"Вернуть удаление")
	d.undo()
	d.add("REVERSE",0.26)
	check(not d.future and d.issues.size()==1,"Новая ветка и непарный реверс")
	d.add("REVERSE_BACK",6)
	check(not d.issues,"Связь реверса")
	var raw=d.data.notes.duplicate(true)
	check(d.tempo([{"time":0,"bpm":120},{"time":1.25,"bpm":180},{"time":3.8,"bpm":85}]),"Несколько секций BPM")
	check(d.data.notes==raw,"BPM сохраняет позиции")
	check(d.segment(1.25).bpm==180 and d.segment(1.249).bpm==120,"Граница темпа")
	check(d.beat_at(1.25)==2.5,"Дробная доля")
	for division in Core.DIVISIONS:
		d.division=division
		var good=true
		for j in 600:
			var t=j*0.014
			good=good and absf(d.time_at(d.beat_at(t))-t)<1e-10 and absf(d.snap(d.snap(t))-d.snap(t))<1e-9
		check(good,"Обратимость и привязка 1/"+str(division))
	for bad in [[],[{"bpm":0,"time":0}],[{"bpm":-1,"time":1}],[{"bpm":120,"time":1},{"bpm":100,"time":1}],[{"bpm":120,"time":1},{"bpm":100,"time":0}]]:
		check(not d.tempo(bad),"Запрет неправильного темпа "+str(bad))
	check(d.undo() and d.segments.size()==1,"Отмена карты темпа")
	check(d.undo(true) and d.segments.size()==3,"Повтор карты темпа")
	d.rules={"note.add":"mirrorX","fx.duration":3.25}
	d.add("DOWN_LEFT",7)
	check(d.chosen[0].type=="DOWN_RIGHT","Отражение по X")
	d.rules["note.add"]="mirrorY"
	d.add("UP_RIGHT",8)
	check(d.chosen[0].type=="DOWN_RIGHT","Отражение по Y")
	d.add("FX_GLITCH",9)
	check(d.chosen[0].duration==3.25,"Длительность из правила")
	d.rules={}
	d.add("LEFT",10)
	check(d.chosen[0].type=="LEFT","Отзыв правила")
	d.data["custom"]={"language":"Україна","list":[1,2,3]}
	f.entries["folder/asset.bin"]=PackedByteArray([0,1,255,8])
	var orig=d.data.duplicate(true)
	check(f.save(dir+"тест.swmap",d),"ZIP и Unicode")
	check(f.open(dir+"тест.swmap",d),"Чтение ZIP")
	check(d.segments.size()==3 and d.data.custom.language=="Україна","Темп и дополнительные поля")
	check(f.entries.get("folder/asset.bin")==PackedByteArray([0,1,255,8]),"Бинарный ресурс")
	check(f.save(dir+"тест.swmap",d),"Повторная запись существующего файла")
	check(f.save(dir+"карта.json",d) and f.open(dir+"карта.json",d),"Обмен chart.json")
	check(not Files.safe_name("../escape") and not Files.safe_name("D:/file.txt") and Files.safe_name("music/test.mp3"),"Проверка имён архива")
	var p2=Assembly.extract(d,0,14,0,"Тест","SWME","Native")
	check(Assembly.good_part(p2) and p2.payload.version==2,"Экспорт части с динамическим BPM")
	Files.save_text(dir+"Native.swpart",Assembly.canonical(p2))
	check(f.open("res://examples/Orbit.swmap",d),"Импорт пакета из HTML")
	check(f.stream and f.stream.get_length()>23,"Звук импортирован")
	check(absf(d.data.notes[0].time-0.123456789012345)<1e-14,"Точность меток")
	var hash=f.entries["orbit.mp3"]
	check(f.save(dir+"result.swmap",d) and f.open(dir+"result.swmap",d),"Повторное открытие .swmap")
	check(f.entries["orbit.mp3"]==hash,"Побайтовое сохранение MP3")
	var before=d.data.duplicate(true)
	Files.save_text(dir+"bad.swmap","error")
	check(not f.open(dir+"bad.swmap",d) and d.data==before,"Повреждённый архив не меняет документ")
	var a=Assembly.new()
	for k in ["A","B","C"]:
		var part=Files.parse_json(Files.read_bytes("res://examples/"+k+".swpart"))
		check(a.include(part),"Совместимость части "+k)
		check(not a.include(part),"Запрет дубликата "+k)
		part.payload.author="другой"
		check(not Assembly.verified(part),"Изменён SHA-256 "+k)
	check(a.merge(d) and d.data.notes.size()==6,"Сборка трёх частей")
	check(a.include(Files.parse_json(Files.read_bytes("res://examples/Orbit.swassembly"))),"Чтение проекта сборки")
	check(a.merge(d) and d.issues.is_empty(),"Межчастевой реверс")
	check(a.include(a.package()),"Повторное открытие сохранённой сборки")
	Files.save_text(dir+"Native.swassembly",Assembly.canonical(a.package()))
	check(a.include(p2) and not a.merge(d),"Отказ при разном темпе")
	var big=Core.blank()
	for i in 50000: big.notes.append({"time":i*0.02,"type":Core.DIRECTIONS[i%8]})
	var ticks=Time.get_ticks_msec()
	check(d.load_map(big) and d.data.notes.size()==50000,"Загрузка 50 000 нот")
	print("50k load ms ",Time.get_ticks_msec()-ticks)
	print("OUTPUT ",ProjectSettings.globalize_path(dir))
	print("CORE ",passed.size()," passed, ",failed.size()," failed")
	Files.save_text(dir+"domain.json",JSON.stringify({"pass":passed,"fail":failed},"  "))
	quit(1 if failed else 0)
