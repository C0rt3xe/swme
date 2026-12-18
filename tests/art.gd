extends SceneTree
class Page extends Control:
	var art
	var face=SystemFont.new()
	var names=[["folder","Проекты"],["roll","Редактор"],["stack","Сборка"],["layout","Интерфейс"],["modules","Модули"],["settings","Настройки"],["screen","Превью"],["export","Экспорт"],["start","В начало"],["play","Пуск"],["pause","Пауза"],["undo","Отмена"],["redo","Повтор"],["wave","Аудио"],["music","Ноты"],["fx","Эффекты"],["pen","Кисть"],["pointer","Выбор"],["hand","Панорама"],["grid","Сетка"],["zoom","Масштаб"],["inspect","Инспектор"],["radar","Радар"],["save","Сохранить"]]
	func _ready():
		face.font_names=["Segoe UI","Noto Sans"]
		texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		art=preload("res://studio/art.gd").new(self)
		queue_redraw()
	func pill(r,color,radius):
		var s=StyleBoxFlat.new()
		s.bg_color=Color.html(color)
		s.set_corner_radius_all(radius)
		s.corner_detail=14
		draw_style_box(s,r)
	func _draw():
		draw_rect(Rect2(0,0,1120,640),Color("040b1d"))
		for i in 2:
			var x=28+i*542
			pill(Rect2(x,24,522,128),"112a48" if i==0 else "1f2b26",28)
			draw_texture_rect(art.texture("swme" if i==0 else "phase"),Rect2(x+24,48,80,80),false)
			draw_string(face,Vector2(x+128,99),"SWME" if i==0 else "PHASE",0,-1,34,Color("f1edf7"))
			for j in 3:
				var start=x+298+j*68
				pill(Rect2(start,60,60,56),(["1e4764","7bdcff","1e4764"] if i==0 else ["354a35","c2f589","354a35"])[j],28)
				art.draw(["wave","play","music"][j],Vector2(start+30,88),29,Color("05203a" if i==0 else "1c3116") if j==1 else Color("c2efff" if i==0 else "d6f6c3"))
		pill(Rect2(28,172,1064,444),"0c1930",28)
		for i in names.size():
			var cx=105+(i%8)*130
			var cy=235+(i/8)*146
			art.draw(names[i][0],Vector2(cx,cy),37,Color("88deff" if i<8 else "c5eabb" if i<16 else "e5f6ff"))
			draw_string(face,Vector2(cx-64,cy+48),names[i][1],HORIZONTAL_ALIGNMENT_CENTER,128,15,Color("a5bdd5"))
func _initialize():
	call_deferred("render")
func render():
	root.size=Vector2i(1120,640)
	root.add_child(Page.new())
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw
	var screen=root.get_texture().get_image()
	var folder=OS.get_environment("SWME_CAPTURE_DIR")
	if not folder: folder="user://"
	screen.save_png(folder.path_join("material.png"))
	var logo=Image.new()
	logo.load_png_from_buffer(FileAccess.get_file_as_bytes("res://art/app.png"))
	for dim in [16,24,32,48,64,128,256]:
		var target=logo.duplicate()
		target.resize(dim,dim,Image.INTERPOLATE_LANCZOS)
		target.save_png(folder.path_join("win-icon-"+str(dim)+".png"))
	for k in ["phase"]:
		var img=Image.new()
		img.load_svg_from_string(FileAccess.get_file_as_string("res://art/"+k+".svg"),256.0/192)
		img.save_png(folder.path_join(k+"-logo.png"))
	quit()
