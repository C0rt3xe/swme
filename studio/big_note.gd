extends VBoxContainer
## Every filled slot is a swipe at the same time. Directions may repeat.
const Core=preload("res://studio/core.gd")
var h
var at_time:float
var original_count:int
var revision:int
var slots:Array
var active:=0
var counts:HBoxContainer
var cells:HBoxContainer
var directions=[]
var clear_button:Button
var confirm:Button
var prompt:Label

func open(host,t:float):
	h=host
	at_time=t
	revision=h.doc.revision
	slots=h.doc.arrows_at(t).map(func(n): return n.type)
	original_count=slots.size()
	if original_count>Core.ARROWS.size():
		h.notify("В этой позиции больше 8 стрелок")
		queue_free()
		return
	h.pause()
	h.sheet("Большая нота",commit,"Сохранить" if original_count else "Поставить","bigNote")
	h.form_stack.add_child(self)
	size_flags_horizontal=SIZE_EXPAND_FILL
	add_theme_constant_override("separation",9)
	confirm=h.open_sheet.find_child("Confirm",true,false)
	confirm.add_theme_stylebox_override("disabled",h.style(h.RAISED,h.BORDER,18))
	confirm.add_theme_color_override("font_disabled_color",h.DIM)
	var header=h.stack(self,true)
	header.add_child(h.text_node("Количество стрелок",14,h.TXT))
	var time_label=h.text_node(h.stamp(t),14,h.accent)
	time_label.add_theme_font_override("font",h.spectrum.mono_bold)
	time_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	time_label.size_flags_horizontal=SIZE_SHRINK_END
	time_label.autowrap_mode=TextServer.AUTOWRAP_OFF
	header.add_child(time_label)
	counts=h.stack(self,true)
	counts.add_theme_constant_override("separation",5)
	for count in range(2,Core.ARROWS.size()+1):
		var b=h.native_button(counts,str(count),set_count.bind(count))
		b.name="Count"+str(count)
		b.custom_minimum_size.y=34
	prompt=h.text_node("",14,h.TXT)
	add_child(prompt)
	cells=h.stack(self,true)
	cells.name="Cells"
	cells.add_theme_constant_override("separation",5)
	add_child(h.text_node("Направления можно повторять",14,h.DIM))
	var row
	for i in 9:
		if i%3==0: row=h.stack(self,true)
		if i==4:
			clear_button=h.native_button(row,"Очистить",assign_direction.bind(""))
			clear_button.name="Clear"
			clear_button.add_theme_font_size_override("font_size",12)
			clear_button.add_theme_stylebox_override("disabled",h.style(h.INSET))
			continue
		var k=Core.ARROWS[directions.size()]
		var b=h.native_button(row,"",choose.bind(k))
		b.name=k
		b.tooltip_text=h.note_name(k)
		b.accessibility_name=b.tooltip_text
		b.custom_minimum_size.y=46
		b.add_theme_stylebox_override("hover",h.style(h.BORDER))
		b.add_theme_stylebox_override("pressed",h.style(h.INSET,h.accent))
		b.draw.connect(draw_arrow.bind(b,k))
		directions.append(b)
	set_count(maxi(2,original_count))

func set_count(count:int):
	slots.resize(count)
	while cells.get_child_count()>count:
		var old=cells.get_child(-1)
		cells.remove_child(old)
		old.queue_free()
	while cells.get_child_count()<count:
		var i=cells.get_child_count()
		var b=h.native_button(cells,"",activate.bind(i))
		b.name="Cell"+str(i+1)
		b.custom_minimum_size.y=54
		b.draw.connect(draw_cell.bind(b,i))
	for b in counts.get_children(): h.style_button(b,b.get_index()+2==count)
	activate(maxi(0,slots.find(null)))

func activate(index:int):
	active=index
	prompt.text="Ячейка %d из %d"%[active+1,slots.size()]
	for b in cells.get_children():
		var i=b.get_index()
		var k=slots[i]
		b.text="" if k else str(i+1)
		b.tooltip_text="Ячейка %d · %s"%[i+1,h.note_name(k) if k else "Пусто"]
		b.accessibility_name=b.tooltip_text
		var edge=h.accent if i==active else h.BORDER
		var bg=h.INSET.lerp(h.accent,0.14) if i==active else h.INSET
		b.add_theme_stylebox_override("normal",h.style(bg,edge))
		b.add_theme_stylebox_override("hover",h.style(h.RAISED,edge))
		b.add_theme_color_override("font_color",h.accent if i==active else h.DIM)
		b.queue_redraw()
	for b in directions:
		var k=effective_direction(str(b.name))
		b.add_theme_stylebox_override("normal",h.style(h.RAISED,h.accent if slots[active]==k else Color.TRANSPARENT))
		b.queue_redraw()
	clear_button.disabled=not slots[active]
	confirm.disabled=slots.has(null)

func effective_direction(k:String) -> String:
	return h.doc.added_direction(k) if active>=original_count else k

func choose(k:String):
	assign_direction(effective_direction(k))

func assign_direction(k:String):
	slots[active]=k if k else null
	if k and slots.has(null): active=slots.find(null)
	activate(active)

func draw_cell(b:Button,i:int):
	if slots[i]: draw_arrow(b,slots[i])

func draw_arrow(b:Button,k:String):
	var idx=Core.ARROWS.find(k)
	var col=h.lane_color(idx)
	h.arrow(b.size*0.5,idx,col,minf(26,b.size.x-6),b)

func commit() -> bool:
	if h.doc.revision!=revision: return h.warn("Карта изменилась. Откройте ноту заново.")
	if not h.doc.set_big_note(at_time,slots): return h.warn(h.doc.message)
	h.hand=false
	h.multi=false
	h.seek_to(at_time)
	return true
