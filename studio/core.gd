extends RefCounted
## Pure document operations. External coordinates are always song seconds.
signal changed
const DIRECTIONS = ["UP_LEFT","UP","UP_RIGHT","LEFT","RIGHT","DOWN_LEFT","DOWN","DOWN_RIGHT","REVERSE","REVERSE_BACK"]
const EVENTS = ["FLASH","SHAKE","TEXT","BLACKOUT","NOTE_SPEED","BG_COLOR","DISCO","HUD_HIDE","HUD_SHOW","NOTES_FLOW_LEFT","NOTES_FLOW_RIGHT","NOTES_WAVE_ON","NOTES_WAVE_OFF","NOTES_SPIN_ON","NOTES_SPIN_OFF","NOTES_BOUNCE_ON","NOTES_BOUNCE_OFF","CAMERA_BOB_ON","CAMERA_BOB_OFF","NOTE_PUSH_ON","NOTE_PUSH_OFF"]
const FX = ["FX_WAVE","FX_GLITCH","FX_RGB_SPLIT","FX_DUOTONE","FX_POSTERIZE","FX_ZOOM_BLUR","FX_INVERT","FX_OLD_TV","FX_HALFTONE","FX_BW","FX_PIXELATE","FX_ENDING","FX_ASH_WIND","FX_AQUA","FX_DREAD"]
const DIVISIONS = [1,2,3,4,6,8]
var data:Dictionary = {}
var meta:Dictionary = {}
var history:Array = []
var future:Array = []
var chosen:Array = []
var clipboard:Array = []
var segments:Array = []
var division := 2
var snapping := true
var snap_mode="grid"
var transients=PackedFloat32Array()
var revision := 0
var dirty := false
var rules := {}
var message := ""
var issues:Array = []
var last_time := 0.0

static func blank() -> Dictionary:
	return {"title":"Новая карта","artist":"","bpm":120.0,"gridOffset":0.0,"noteTravelTime":1000.0,"notes":[],"events":[]}

static func number(x) -> bool:
	return (x is int or x is float) and is_finite(float(x))

static func earlier(a,b) -> bool:
	return a.time < b.time

static func valid_timing(points) -> bool:
	if not points is Array or points.is_empty() or points.size()>8192: return false
	var prev := -INF
	for pt in points:
		if not pt is Dictionary or not number(pt.get("time")) or not number(pt.get("bpm")): return false
		if pt.time<=prev or pt.time<0 or pt.bpm<=0 or pt.bpm>100000: return false
		prev=pt.time
	return true

static func validate(chart) -> String:
	if not chart is Dictionary: return "Нужен объект chart.json"
	if not chart.has("notes") and not chart.has("events"): return "В файле нет дорожек"
	for k in ["title","artist","audioFile","audioFormat"]:
		if k in chart and not chart[k] is String: return "Ожидается текст в "+k
	for k in ["bpm","gridOffset","noteTravelTime"]:
		if k in chart and (not number(chart[k]) or absf(chart[k])>100000 or (k!="gridOffset" and chart[k]<=0)): return "Проверьте "+k
	if chart.has("timing") and chart.timing!=[] and not valid_timing(chart.timing): return "Проверьте время и BPM каждой точки"
	for key in ["notes","events"]:
		var lane=chart.get(key,[])
		if not lane is Array or lane.size()>250000: return "Повреждена дорожка "+key
		for item in lane:
			if not item is Dictionary or not item.get("type") is String or item.type.is_empty(): return "Не указан тип объекта"
			if not number(item.get("time")) or item.time<0 or item.time>86400: return "Некорректное время"
			for k in ["duration","speed","strength","value","intensity","amount"]:
				if k in item and (not number(item[k]) or (k=="duration" and item[k]<0)): return "Некорректный параметр "+k
			for k in ["text","color"]:
				if k in item and not item[k] is String: return "Проверьте "+k
	return ""

func load_map(chart,metadata={}) -> bool:
	message=validate(chart)
	if message!="" or not metadata is Dictionary: return false
	data=chart.duplicate(true)
	data.merge(blank())
	meta=metadata.duplicate(true)
	meta.merge({"difficulty":5,"menu_color":"#2a0a5e"})
	for k in ["title","artist"]:
		if not chart.has(k) and meta.get(k) is String: data[k]=meta[k]
	if data.get("timing",[]).size()>1:
		data.bpm=data.timing[0].bpm
		data.gridOffset=data.timing[0].time
	history.clear()
	future.clear()
	chosen.clear()
	clipboard.clear()
	_sync(false)
	return true

func points() -> Array:
	if data.get("timing",[]).size()>1: return data.timing.duplicate(true)
	return [{"time":data.gridOffset,"bpm":data.bpm}]

func _sync(modified=true):
	data.notes.sort_custom(earlier)
	data.events.sort_custom(earlier)
	segments=[]
	var phase:=0.0
	for pt in points():
		if segments:
			var last=segments.back()
			phase+=(pt.time-last.time)*last.bpm/60.0
		segments.append({"time":pt.time,"bpm":pt.bpm,"beat":phase})
	issues.clear()
	last_time=0
	var backs:Array=[]
	for note in data.notes:
		if note.type=="REVERSE_BACK": backs.append(note.time)
	for key in ["notes","events"]:
		var seen={}
		for x in data[key]:
			last_time=maxf(last_time,x.time+x.get("duration",0))
			var tag=x.type+"@"+str(roundi(x.time*1000000))
			if seen.has(tag): issues.append("Повтор "+tag.get_slice("@",0)+" · "+str(x.time)+" с")
			seen[tag]=true
			if x.type=="REVERSE":
				var i=backs.bsearch(x.time,false)
				if i==backs.size() or backs[i]>time_at(beat_at(x.time)+128.0): issues.append("Нет REVERSE_BACK после "+str(x.time)+" с")
			if x.type not in DIRECTIONS and x.type not in EVENTS and x.type not in FX: issues.append("Неизвестный тип "+x.type)
	revision+=1
	dirty=modified
	changed.emit()

func segment(v:float,key="time") -> Dictionary:
	var low:=0
	var high:=segments.size()
	while low+1<high:
		var mid:=(low+high)>>1
		if segments[mid][key]<=v: low=mid
		else: high=mid
	return segments[low]

func beat_at(t:float) -> float:
	var s=segment(t)
	return s.beat+(t-s.time)*s.bpm/60.0

func time_at(b:float) -> float:
	var s=segment(b,"beat")
	return s.time+(b-s.beat)*60.0/s.bpm

func snap(t:float,exact=false) -> float:
	if exact or not snapping: return maxf(t,0.0)
	var b:=floorf(beat_at(t)*division)/division
	var prev:=time_at(b)
	var nxt:=time_at(b+1.0/division)
	var grid=maxf(0.0,prev if t-prev<nxt-t else nxt)
	if snap_mode=="grid" or not transients: return grid
	var center=t if snap_mode=="onset" else grid
	var radius=0.04 if snap_mode=="onset" else minf(0.075,(nxt-prev)*0.32)
	var index=transients.bsearch(center)
	var best=grid
	for i in [index-1,index]:
		if i<0 or i>=transients.size(): continue
		var dt=absf(transients[i]-center)
		if dt<=radius:
			best=transients[i]
			radius=dt
	return best

func _state() -> Array:
	return [data.duplicate(true),meta.duplicate(true)]

func checkpoint():
	history.append(_state())
	while history.size()>min(64,maxi(2,roundi(240000.0/(1+data.notes.size()+data.events.size())))):
		history.pop_front()
	future.clear()

func undo(redo=false) -> bool:
	var source=future if redo else history
	var other=history if redo else future
	if source.is_empty(): return false
	other.append(_state())
	var old=source.pop_back()
	data=old[0]
	meta=old[1]
	chosen.clear()
	_sync()
	return true

func tempo(pts:Array) -> bool:
	if not valid_timing(pts): return false
	checkpoint()
	data.bpm=pts[0].bpm
	data.gridOffset=pts[0].time
	data.timing=pts.duplicate(true)
	_sync()
	return true

func project(title:String,artist:String,travel:float,difficulty:float):
	checkpoint()
	data.title=title
	data.artist=artist
	meta.title=title
	meta.artist=artist
	meta.difficulty=difficulty
	data.noteTravelTime=travel
	_sync()

static func held(type:String) -> bool:
	return type in FX or type in ["TEXT","DISCO","BLACKOUT"]

static func can_stretch(obj:Dictionary) -> bool:
	return obj.has("duration") or held(obj.type) or obj.type in ["FLASH","BG_COLOR"]

static func length_of(obj:Dictionary) -> float:
	if obj.has("duration"): return obj.duration
	if obj.type=="TEXT": return 2.0
	if obj.type=="BLACKOUT": return 1.0
	return 0.5 if held(obj.type) else 0.0

static func reflected(type:String,axis:String) -> String:
	var a="LEFT" if axis=="mirrorX" else "UP"
	var b="RIGHT" if axis=="mirrorX" else "DOWN"
	if type.contains(a): return type.replace(a,b)
	return type.replace(b,a)

func add(type:String,t:float,exact=false) -> bool:
	message=""
	if type not in DIRECTIONS and type not in EVENTS and type not in FX: return false
	t=snap(t,exact)
	if t>86400: return false
	var lane=data.notes if type in DIRECTIONS else data.events
	if type in DIRECTIONS and rules.has("note.add"): type=reflected(type,rules["note.add"])
	for x in lane:
		if x.type==type and absf(x.time-t)<0.000001:
			chosen=[x]
			message="Такой объект уже есть"
			return false
	var obj={"time":t,"type":type}
	if held(type):
		obj.duration=maxf(0.01,time_at(beat_at(t)+1)-t)
		if type in FX and rules.has("fx.duration"): obj.duration=rules["fx.duration"]
	if type=="TEXT": obj.merge({"text":"Текст","color":"#ffffff"})
	if type=="BG_COLOR": obj.color="#a993ff"
	if type=="NOTE_SPEED": obj.speed=1.0
	checkpoint()
	lane.append(obj)
	chosen=[obj]
	_sync()
	return true

func index_of(item) -> int:
	for i in chosen.size():
		if is_same(chosen[i],item): return i
	return -1

func select(item,extend=false):
	var i=index_of(item)
	if not extend: chosen=[item]
	elif i>=0: chosen.remove_at(i)
	else: chosen.append(item)

func remove():
	if chosen.is_empty(): return
	checkpoint()
	if chosen.size()==data.notes.size()+data.events.size():
		data.notes.clear()
		data.events.clear()
	else:
		for key in ["notes","events"]:
			data[key]=data[key].filter(func(v): return index_of(v)<0)
	chosen.clear()
	_sync()

func copy_selection():
	if chosen: clipboard=chosen.duplicate(true)

func paste(t:float) -> bool:
	if clipboard.is_empty(): return false
	var start:float=INF
	for x in clipboard: start=minf(x.time,start)
	var batch=clipboard.duplicate(true)
	for x in batch:
		x.time=snap(t)+x.time-start
		if x.time>86400: return false
	checkpoint()
	for x in batch:
		var lane=data.notes if x.type in DIRECTIONS else data.events
		lane.append(x)
	chosen=batch
	_sync()
	return true

func shift(dt:float):
	if chosen.is_empty() or not is_finite(dt): return
	for n in chosen: dt=clampf(dt,-n.time,86400.0-n.time)
	if absf(dt)<0.00000001: return
	checkpoint()
	for n in chosen: n.time+=dt
	_sync()

func edit(item:Dictionary,patch:Dictionary) -> bool:
	if index_of(item)<0: return false
	var candidate=item.merged(patch,true)
	if validate({"events":[candidate]})!="": return false
	if candidate.type in DIRECTIONS and item.type not in DIRECTIONS: return false
	if item.type in DIRECTIONS and candidate.type not in DIRECTIONS: return false
	checkpoint()
	item.merge(patch,true)
	_sync()
	return true

func replace_tracks(notes:Array,events:Array):
	if validate({"notes":notes,"events":events})!="": return false
	checkpoint()
	data.notes=notes.duplicate(true)
	data.events=events.duplicate(true)
	chosen.clear()
	_sync()
	return true
