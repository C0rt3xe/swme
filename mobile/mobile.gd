extends "res://studio/studio.gd"
## Phone and tablet entry point. Only the editor surface changes. The document,
## clock, preview, undo history and module host live in the shared studio.
var notes_view:=Rect2()
var fx_view:=Rect2()
var tray:=Rect2()
var row_height:=44.0
var note_scroll:=0.0
var fx_scroll:=0.0
var tray_scroll:=0.0
var tray_max:=0.0
var landscape:=false
var first_size:=true
var small_height:=false
var fx_header:=Rect2()
var fx_count:=0
var slots_seen:=[]
var reveal_row:=-1

func _ready():
	fixed_layout=true
	tab_fx=true
	super._ready()

func load_prefs():
	super.load_prefs()
	classic=true
	for key in ["wide","compact"]: prefs[key].vertical=false

func note_name(k:String) -> String:
	if spectrum and (k in Core.FX or k in Core.EVENTS): return spectrum.short_name(k)
	return super.note_name(k)

func loaded(path:String):
	super.loaded(path)
	note_scroll=0.0
	fx_scroll=0.0
	slots_seen.clear()
	reveal_row=-1
	preview_large=landscape

func _resize():
	var resume_playing=dragging.get("was_playing",false)
	super._resize()
	if resume_playing and not playing: playback()
	vertical=false
	small_height=size.y<512
	var wide=size.x>size.y
	if wide!=landscape or first_size:
		first_size=false
		landscape=wide
		if page=="editor": preview_large=wide
		if modules:
			if modules.capture in modules.workers:
				modules.workers[modules.capture].event("pointercancel",{"x":0,"y":0,"buttons":0,"pointerId":1})
			modules.capture=""
			modules.touch=-1
	targets.clear()

func editing_tracks():
	return page=="editor" and not preview_large and not board.working

# Only adapt the host's copy of the validated layout. The installed package,
# its hash and the desktop preset stay intact. Removed panels never start.
func mobile_layout(layout):
	for key in ["compact","wide"]:
		var root=layout[key]
		if not keep_panel(root):
			layout[key]={"id":"timeline","type":"timeline","size":1,"style":root.get("style",{})}
	return layout

func keep_panel(node):
	if node.type=="inspector": return false
	if node.type=="module" and node.module=="studio.phase":
		return node.get("part","") not in ["scope","edit"]
	if node.type!="group": return true
	node.children=node.children.filter(keep_panel)
	if node.children.is_empty(): return false
	# Return the former side column's height to the sequencer in portrait.
	for item in node.children:
		if item.type=="module" and item.module=="studio.phase" and item.get("part")=="score" and node.axis=="col":
			item.size=86
	return true

func _draw():
	if board.working and page=="editor" and not preview_large:
		super._draw()
		return
	targets.clear()
	spectrum.nodes.visible=false
	modules.finish()
	draw_rect(Rect2(Vector2.ZERO,size),BG)
	if doc.data.is_empty(): return
	preview_rect=Rect2()
	sidebar=Rect2()
	if preview_large:
		draw_player()
	elif page=="assembly":
		spectrum.chip(Rect2(8,4,116,44),"editor","Редактор","back",3)
		draw_assembly(Rect2(8,52,size.x-16,size.y-60))
	else:
		draw_tracks()
	update_preview()
	if notice_text!="": draw_notice(0,size.y-8)

func icon_hit(rect,id,icon,caption,highlight=false,enabled=true):
	var c=DIM if enabled else Color(DIM,0.36)
	if enabled:
		hit(rect,id,null,caption)
		if highlight or dragging.get("id")==id:
			box(rect.grow(-2),spectrum.SEL,12)
			c=accent
	symbol(rect.get_center(),icon,c,22)

func play_button(rect):
	var mid=rect.get_center()
	draw_circle(mid,minf(24,rect.size.y*0.5-2),accent,true,-1,true)
	symbol(mid,"pause" if playing else "play",DARK,24)
	hit(rect,"play",null,"Пауза" if playing else "Пуск")

func header():
	var w=size.x
	var top=0.0
	if not small_height:
		draw_rect(Rect2(0,0,w,48),SURFACE)
		draw_texture_rect(art.texture("swme"),Rect2(12,10,28,28),false)
		label(Rect2(48,0,w-220,48),doc.data.get("title","Карта"),16,TXT,true)
		var title_w=font_bold.get_string_size(str(doc.data.get("title","Карта")).left(150),HORIZONTAL_ALIGNMENT_LEFT,-1,16).x
		symbol(Vector2(minf(60+title_w,w-160),24),"down",DIM,16)
		hit(Rect2(0,0,w-150,48),"files",null,"Файлы")
		icon_hit(Rect2(w-148,0,48,48),"undo","undo","Отменить",false,not doc.history.is_empty())
		icon_hit(Rect2(w-100,0,48,48),"redo","redo","Повторить",false,not doc.future.is_empty())
		icon_hit(Rect2(w-52,0,48,48),"export","export","Экспорт")
		top=48
	var ht=52 if small_height else 60
	var cy=top+ht*0.5
	draw_rect(Rect2(0,top,w,ht),SURFACE)
	icon_hit(Rect2(4,cy-24,44,48),"start","start","В начало")
	play_button(Rect2(48,cy-24,48,48))
	var timer=100 if w<350 else 108
	spectrum.draw_text(Rect2(timer,cy-21,102,23),stamp(time),14 if w<350 or time>=6000 else 16,TXT,true,false,spectrum.mono_bold)
	spectrum.draw_text(Rect2(timer,cy+2,102,18),stamp(duration),12,DIM,false,false,spectrum.mono)
	var bpm=str(doc.segment(time).bpm).trim_suffix(".0")
	var bw=minf(104,w-246)
	var bx=w-56-bw
	box(Rect2(bx,cy-18,bw,36),RAISED,10)
	center(Rect2(bx+3,cy-22,bw-6,44),bpm+(" BPM" if bpm.length()<=4 or bw>=92 else ""),13,TXT,true)
	hit(Rect2(bx,cy-22,bw,44),"tempo",null,"Карта темпа")
	icon_hit(Rect2(w-52,cy-24,48,48),"preview","screen","Превью")
	if small_height and bx>=342:
		for i in 3:
			var key=["files","undo","redo"][i]
			icon_hit(Rect2(bx-136+i*44,cy-22,44,44),key,"folder" if i==0 else key,["Файлы","Отменить","Повторить"][i])
	elif not small_height and w>=560:
		spectrum.chip(Rect2(bx-232,cy-22,92,44),"grid","Сетка","grid",2 if doc.snapping else 3)
		spectrum.chip(Rect2(bx-136,cy-22,56,44),"division","1/"+str(doc.division),"",3)
		spectrum.chip(Rect2(bx-76,cy-22,68,44),"rate",str(rate)+"×","",3)
	top+=ht
	if module_name:
		draw_rect(Rect2(0,top,w,40),Color("332332"))
		label(Rect2(12,top,w-134,40),"Core · "+module_name,13,PINK,true)
		spectrum.chip(Rect2(w-118,top,114,40),"revoke","Отозвать","x",5)
		top+=40
	return top

func draw_player():
	var w=size.x
	var height=size.y
	var side=(w-height*9.0/16.0)*0.5
	var wide=landscape and side>=120
	var top=0.0 if wide else 52.0
	var bottom=height if wide else height-48
	var ph=minf(bottom-top,w*16.0/9.0)
	var pw=ph*9.0/16.0
	preview_rect=Rect2((w-pw)/2,top+(bottom-top-ph)/2,pw,ph)
	hit(preview_rect,"play",null,"Пуск / пауза")
	spectrum.chip(Rect2(6,4,108,44),"backPreview","Назад","back",3)
	if wide:
		var left=(side-108)*0.5
		var right=w-side*0.5
		label(Rect2(left,height*0.5-49,108,24),doc.data.get("title","Карта"),14,DIM,true)
		spectrum.draw_text(Rect2(left,height*0.5-21,108,30),stamp(time),18,TXT,true,false,spectrum.mono_bold)
		spectrum.draw_text(Rect2(left,height*0.5+8,108,22),stamp(duration),13,DIM,false,false,spectrum.mono)
		play_button(Rect2(right-28,height*0.5-58,56,56))
		icon_hit(Rect2(right-24,height*0.5+6,48,48),"start","start","В начало")
		spectrum.chip(Rect2(right-42,height-60,84,44),"rate",str(rate)+"×","",0)
		overview=Rect2(12,height-58,side-24,48)
	else:
		icon_hit(Rect2(w-100,2,44,48),"start","start","В начало")
		play_button(Rect2(w-52,2,48,48))
		spectrum.draw_text(Rect2(114,0,w-216,52),stamp(time),15,TXT,true,true,spectrum.mono_bold)
		overview=Rect2(16,height-48,w-32,48)
	var a=overview.position.x
	var b=overview.end.x
	var mid=overview.get_center().y
	var play_x=lerpf(a,b,clampf(time/duration,0,1))
	box(Rect2(a,mid-3,b-a,6),Color("667385"),3)
	box(Rect2(a,mid-3,play_x-a,6),accent,3)
	draw_circle(Vector2(play_x,mid),7,accent,true,-1,true)
	hit(overview,"overview",null,"Перемотка")

func row_region(index,lane):
	if not editing_tracks(): return super.row_region(index,lane)
	var notes=index<10
	var view=notes_view if notes else fx_view
	var y=view.position.y+(index if notes else index-10)*row_height-(note_scroll if notes else fx_scroll)
	var r=Rect2(view.position.x,y,view.size.x,row_height).intersection(view)
	if r.size.y<12: return Rect2()
	return r

func row_at(p):
	if not editing_tracks(): return super.row_at(p)
	var index=-1
	if notes_view.has_point(p): index=floori((p.y-notes_view.position.y+note_scroll)/row_height)
	elif fx_view.has_point(p): index=10+floori((p.y-fx_view.position.y+fx_scroll)/row_height)
	if index<0 or index>=row_count() or not row_region(index,row_height).has_point(p): return -1
	return index

func draw_tracks():
	var top=header()
	var w=size.x
	var tiny=size.y-top<336
	var left=48.0 if w<600 else 64.0
	var ruler_h=44.0 if small_height else (56.0 if size.y<700 else 72.0)
	var shelf_h=56.0 if small_height else 104.0
	var strip_h=32.0 if tiny else 44.0
	var overview_h=40 if size.y>=728 else 0
	var room=size.y-top-ruler_h-shelf_h-strip_h-overview_h
	fx_count=doc.rows[0]+doc.rows[1]
	row_height=clampf(floorf(room/(10+mini(fx_count,3))),36 if tiny else 44,76)
	var count=mini(fx_count,clampi(floori(room*0.34/row_height),2,4))
	var fx_h=minf(row_height*count,maxf(row_height,room-row_height))
	var note_h=room-fx_h
	if note_h>10*row_height:
		row_height=note_h/10.0
		if fx_count<=count:
			row_height=room/(10+count)
			fx_h=row_height*count
			note_h=room-fx_h
	ruler=Rect2(left,top,w-left,ruler_h)
	plot=Rect2(left,ruler.end.y,w-left,room+strip_h)
	notes_view=Rect2(plot.position,Vector2(plot.size.x,note_h))
	fx_header=Rect2(0,notes_view.end.y,w,strip_h)
	fx_view=Rect2(left,fx_header.end.y,plot.size.x,fx_h)
	overview=Rect2(0,plot.end.y,w,overview_h)
	tray=Rect2(0,overview.end.y,w,shelf_h)
	if slots_seen!=doc.rows:
		if slots_seen and doc.rows[1]>slots_seen[1]: fx_scroll=fx_count*row_height
		elif slots_seen and doc.rows[0]>slots_seen[0]: fx_scroll=(doc.rows[0]-1)*row_height
		slots_seen=doc.rows.duplicate()
	if reveal_row>=0:
		if reveal_row<10: note_scroll=(reveal_row+0.5)*row_height-note_h*0.5
		else: fx_scroll=(reveal_row-9.5)*row_height-fx_h*0.5
		reveal_row=-1
	note_scroll=clampf(note_scroll,0,maxf(0,10*row_height-note_h))
	fx_scroll=clampf(fx_scroll,0,maxf(0,fx_count*row_height-fx_h))
	offset=clampf(offset,0,maxf(0,duration-span()*0.8))
	draw_rect(Rect2(0,top,w,plot.end.y-top),INSET)
	hit(ruler,"ruler",null,"Перемотка по волне")
	hit(Rect2(0,top,left,ruler_h),"addBpm",null,"Смена BPM")
	center(Rect2(0,top,left,ruler_h),"+ BPM",11,spectrum.EV,true)
	for index in row_count():
		var r=row_region(index,row_height)
		if not r.has_area(): continue
		var kind=row_kind(index)
		var col=spectrum.lane_color(kind)
		if index%2: draw_rect(r,Color(TXT,0.022))
		if kind>=8: draw_rect(r,Color(col,0.035))
		if r.size.y>=22:
			var mark=Rect2(0,r.position.y,left,r.size.y)
			if kind<10: arrow(mark.get_center(),kind,col,19)
			else: center(mark,("FX " if kind==11 else "EV ")+str(index-lane_base(kind)+1),12,col,true)
			hit(mark,"lane",kind,note_name(lane_name(kind)))
		stroke(0,r.position.y,w,r.position.y,spectrum.LINE)
		hit(r,"plot")
	spectrum.timeline_grid(top,ruler_h,left,w,plot.end.y,note_h)
	spectrum.timeline_objects(row_height)
	scroll_mark(notes_view,note_scroll,10*row_height)
	scroll_mark(fx_view,fx_scroll,fx_count*row_height)
	draw_rect(fx_header,SURFACE)
	var y=fx_header.position.y
	stroke(0,y,w,y,BORDER)
	stroke(0,fx_header.end.y,w,fx_header.end.y,BORDER)
	var add=Rect2(0,y,104,strip_h)
	var can_add=doc.rows[1]<Core.MAX_ROWS
	symbol(Vector2(24,add.get_center().y),"down",accent if can_add else DIM,22)
	label(Rect2(44,y,60,strip_h),"+ FX" if can_add else "8 FX",14,accent if can_add else DIM,true)
	if can_add: hit(add,"addFX",null,"Добавить ряд эффектов")
	spectrum.chip(Rect2(w-116,y,112,strip_h),"rows","Дорожки","stack",3)
	if overview_h: spectrum.overview(overview)
	draw_tray()
	if dragging.get("id")=="trayItem" and dragging.get("mode")=="drop": draw_drop()

func scroll_mark(r,off,total):
	if total<=r.size.y+0.5: return
	var hh=maxf(12,r.size.y*r.size.y/total)
	box(Rect2(size.x-4,r.position.y+off*(r.size.y-hh)/(total-r.size.y),3,hh),Color(DIM,0.65),2)

func draw_tray():
	var y=tray.position.y
	var w=size.x
	var compact_tray=tray.size.y<80
	draw_rect(tray,SURFACE)
	stroke(0,y,w,y,BORDER)
	if not compact_tray:
		for i in 2:
			var active=tab_fx==(i==0)
			var r=Rect2(8+i*96,y,96,48)
			center(r,"Эффекты" if i==0 else "События",14,accent if active else DIM,active)
			if active: box(Rect2(r.position.x+12,y+44,72,3),accent,2)
			hit(r,"fx" if i==0 else "events")
	else:
		spectrum.chip(Rect2(4,y+6,56,44),"events" if tab_fx else "fx","FX" if tab_fx else "EV","",2)
	var menu_w=52 if compact_tray else 100
	var menu_rect=Rect2(w-menu_w,y,menu_w,48)
	if not compact_tray: label(Rect2(w-86,y,56,48),"Меню",14,TXT,true)
	var mid=Vector2(w-24,y+24)
	draw_polyline(PackedVector2Array([mid+Vector2(-6,3),mid+Vector2(0,-3),mid+Vector2(6,3)]),TXT,2.0,true)
	hit(menu_rect,"more",null,"Все инструменты")
	var x=64.0 if compact_tray else 8.0
	var end=w-56 if compact_tray else w-8
	y+=6 if compact_tray else 52
	var pool=Core.FX if tab_fx else spectrum.EVENTS
	var tint=spectrum.FX if tab_fx else spectrum.EV
	var width=0.0
	var lengths=[]
	for key in pool:
		var length=clampf(ceilf(font_bold.get_string_size(spectrum.short_name(key),HORIZONTAL_ALIGNMENT_LEFT,-1,13).x)+46,94,204)
		lengths.append(length)
		width+=length+8
	tray_max=maxf(0,width-8-(end-x))
	tray_scroll=clampf(tray_scroll,0,tray_max)
	var clip=Rect2(x,y,end-x,44)
	var px=x-tray_scroll
	for i in pool.size():
		var key=pool[i]
		var full=Rect2(px,y,lengths[i],44)
		px+=lengths[i]+8
		var r=full.intersection(clip)
		if r.size.x<36: continue
		var selected=key==(fx_tool if tab_fx else event_tool)
		box(r,RAISED.lerp(tint,0.14) if selected else RAISED,12,Color(tint,0.62) if selected else Color.TRANSPARENT)
		symbol(Vector2(r.position.x+18,y+22),"fx" if tab_fx else "event",tint,18)
		if r.size.x>=80:
			label(Rect2(r.position.x+32,y,r.size.x-38,44),spectrum.short_name(key),13,TXT,selected)
		hit(r,"trayItem",key,spectrum.short_name(key))
	if tray_max>0:
		var thumb=maxf(28,clip.size.x*clip.size.x/width)
		box(Rect2(x+tray_scroll/tray_max*(clip.size.x-thumb),y+47,thumb,2),Color(DIM,0.47),1)

func draw_drop():
	var key=dragging.value
	var kind=track_index({"type":key})
	var col=spectrum.FX if kind==11 else spectrum.EV
	var row=drop_row(pointer,kind)
	var text="На дорожку FX" if kind==11 else "На дорожку EV"
	if row>=0:
		var t=doc.snap(at(pointer),false)
		var tr=row_region(lane_base(kind)+row,row_height)
		var x=clampf(plot.position.x+(t-offset)*zoom,plot.position.x,plot.end.x)
		draw_rect(tr,Color(col,0.13))
		stroke(x,tr.position.y,x,tr.end.y,col,2)
		draw_circle(Vector2(x,tr.get_center().y),5,col,true,-1,true)
		text=stamp(t)+"   ·   "+("FX " if kind==11 else "EV ")+str(row+1)
	var tip=Rect2(clampf(pointer.x-76,8,size.x-160),maxf(8,pointer.y-64),152,36)
	box(tip,RAISED,10,col)
	center(tip,text,13,TXT,true)

func press(p,ctrl=false,shift=false,middle=false):
	super.press(p,ctrl,shift,middle)
	if not editing_tracks() or not dragging: return
	match dragging.id:
		"plot","pan","lane":
			dragging.top=gesture_start.y<fx_header.position.y
			dragging.scroll=note_scroll if dragging.top else fx_scroll
		"trayItem":
			dragging.scroll=tray_scroll
			dragging.mode=""

func _gui_input(e:InputEvent):
	# A cancelled scrub or a second finger must not leave playback paused.
	var resume_playing=dragging.get("was_playing",false)
	var cancel=e is InputEventScreenTouch and (e.canceled or (e.pressed and not touch_points.is_empty()))
	super._gui_input(e)
	if cancel:
		if resume_playing and not playing: playback()
		queue_redraw()

func move_at(p,ctrl=false):
	if editing_tracks() and dragging:
		var diff=p-gesture_start
		pointer=p
		if diff.length()>7: drag_ready=true
		if drag_ready:
			match dragging.id:
				"plot","pan","lane":
					if dragging.top: note_scroll=clampf(dragging.scroll-diff.y,0,maxf(0,10*row_height-notes_view.size.y))
					else: fx_scroll=clampf(dragging.scroll-diff.y,0,maxf(0,fx_count*row_height-fx_view.size.y))
					if dragging.id!="lane": pan_to(before_drag-diff.x/zoom)
					queue_redraw()
					return
				"trayItem":
					if dragging.mode=="": dragging.mode="scroll" if absf(diff.x)>absf(diff.y) else "drop"
					if dragging.mode=="scroll" and p.y<tray.position.y-4:
						dragging.mode="drop"
						tray_scroll=dragging.scroll
					if dragging.mode=="scroll": tray_scroll=clampf(dragging.scroll-diff.x,0,tray_max)
					queue_redraw()
					return
	super.move_at(p,ctrl)

func release_at(p,ctrl=false):
	if editing_tracks() and dragging:
		var g=dragging
		if g.id=="object" and g.get("grip","")=="" and (p-gesture_start).length()>7:
			var kind=track_index(g.value)
			if not plot.has_point(p) or (kind>=10 and drop_row(p,kind)<0):
				dragging={}
				queue_redraw()
				return
		if g.id in ["trayItem","more","fx","events"] or (g.id=="plot" and row_at(p)<0):
			move_at(p,ctrl)
			dragging={}
			if g.id=="trayItem":
				var kind=track_index({"type":g.value})
				if not drag_ready and g.r.has_point(p):
					pick(g.value)
					reveal_row=lane_base(kind)
				elif g.mode=="drop" and drop_row(p,kind)>=0:
					pick(g.value)
					place_on_row(g.value,p,ctrl)
			elif g.id!="plot":
				if p.y<gesture_start.y-28: more_menu()
				elif not drag_ready and g.r.has_point(p): action(g.id,g.value)
			queue_redraw()
			return
	super.release_at(p,ctrl)

func action(id:String,v=null):
	match id:
		"turn","builder","advanced","layout","layoutOpen","layoutSave","layers","props","position","variant","testUI","addNode","editNode","uiUndo","uiRedo":
			return
		"addFX":
			if doc.add_row(1):
				if not tab_fx: tray_scroll=0
				tab_fx=true
				reveal_row=row_count()-1
			else: notify("Уже 8 дорожек FX")
		"fx","events":
			tray_scroll=0.0
			reveal_row=lane_base(11 if id=="fx" else 10)
			super.action(id,v)
		"copySelection": doc.copy_selection()
		"pasteSelection": doc.paste(time)
		"helpMobile": guide()
		_: super.action(id,v)
	queue_redraw()

func more_menu():
	if modules.active=="studio.phase":
		phase_tools()
		return
	sheet("Инструменты",Callable(),"","mobileMenu")
	var items=[
		["files","Файлы"],["export","Экспорт"],["project","Карта"],["assembly","Сборка"],
		["modules","Модули"],["settings","Настройки"],["palette","Палитра"],
		["undo","Отменить"],["redo","Повторить"],["multi","Выделение"],["hand","Панорама"],
		["duplicate","Дубликат"],["remove","Удалить"],["copySelection","Копировать"],["pasteSelection","Вставить"],
		["grid","Привязка "+("вкл" if doc.snapping else "выкл")],["division","Шаг 1/"+str(doc.division)],
		["tempo","Карта темпа"],["addBpm","+ BPM"],["zin","Приблизить"],["zout","Отдалить"],
		["fitAll","Вся карта"],["rate","Скорость "+str(rate)+"×"],["rows","Дорожки"],["rhythm","Ритм"],
		["audio","Музыка"],["generate","Генератор"],["report","Проверка"],["helpMobile","Жесты"]]
	if doc.chosen: items.insert(6,["inspect","Изменить"])
	else: items.insert(6,["sync","Сдвиг"])
	var row
	for i in items.size():
		if i%2==0: row=stack(form_stack,true)
		var id=items[i][0]
		var b=menu(items[i][1],action.bind(id),id=="multi" and multi or id=="hand" and hand,row)
		b.custom_minimum_size.y=48
		b.name="Mobile_"+id

func phase_tools():
	sheet("PHASE",Callable(),"","phaseTools")
	if doc.chosen:
		menu("Изменить выделенное",inspect_form,true)
		var row=stack(form_stack,true)
		menu("Дубликат",duplicate_selected,false,row)
		menu("Удалить",doc.remove,false,row)
	for key in ["fxbrush","eventbrush"]:
		var cfg=modules.registry["studio.phase"].get("settings",{}).get(key,{})
		if cfg.get("type")=="enum":
			menu("Эффекты" if key=="fxbrush" else "События",phase_palette.bind(key))
	menu("Карта темпа",tempo_form)
	menu("Параметры PHASE",modules.config.bind("studio.phase"))

func phase_palette(key):
	var id="studio.phase"
	if modules.active!=id: return
	var cfg=modules.registry[id].settings[key]
	sheet("Эффекты" if key=="fxbrush" else "События")
	for k in cfg.options:
		if k in Core.FX or k in Core.EVENTS:
			menu(note_name(k),phase_brush.bind(key,k),modules.options[id].get(key,cfg.default)==k)

func phase_brush(key,k):
	var id="studio.phase"
	if modules.active!=id or not modules.check_value(modules.registry[id].settings[key],k): return
	modules.options[id][key]=k
	modules.generation+=1
	modules.save()
	notify("Кисть · "+note_name(k))

func jump_to_issue(obj):
	super.jump_to_issue(obj)
	reveal_row=track_row(obj)

func guide():
	sheet("Жесты")
	for pair in [
		["Сетка","Коснитесь пустой клетки, чтобы поставить стрелку. Сдвигайте сетку в любом направлении. Два пальца меняют масштаб."],
		["Эффекты и события","Листайте ленту вбок. Потяните эффект вверх на FX, событие на EV. Кнопка со стрелкой вниз добавляет ряд FX."],
		["Правка","Тяните за середину для переноса, за край для изменения длины. Дважды коснитесь объекта, чтобы открыть свойства."],
		["Превью","Поверните устройство или нажмите значок экрана. Серый ползунок перематывает трек. Нажмите «Назад», чтобы продолжить монтаж."]]:
		info(pair[0],accent)
		info(pair[1])
