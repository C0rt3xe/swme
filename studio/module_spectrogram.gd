extends RefCounted
## One lazy, read-only spectrogram shared by authorized panels. Only the main
## thread handles textures. The worker reads its own playback of the stream.
const N=256
const MAX_COLUMNS=8192
var source:AudioStream
var texture:ImageTexture
var seconds:=0.0
var worker:Thread
var cancel=Semaphore.new()

func clear():
	if worker:
		cancel.post()
		worker.wait_to_finish()
		worker=null
		cancel=Semaphore.new()
	source=null
	texture=null

func poll(stream):
	if source!=null and source!=stream:
		clear()
		return true
	if not worker or worker.is_alive(): return false
	var image=worker.wait_to_finish()
	worker=null
	if image: texture=ImageTexture.create_from_image(image)
	return true

func paint(canvas,stream,b,clip,tint):
	if not stream: return
	if stream!=source:
		clear()
		source=stream
		seconds=minf(900.0,stream.get_length())
		if seconds<=0: return
		worker=Thread.new()
		if worker.start(analyze.bind(stream,AudioServer.get_mix_rate(),seconds),Thread.PRIORITY_LOW)!=OK:
			worker=null
	if not texture: return
	var box=Rect2(b[0],b[1],b[2],b[3])
	var dst=box.intersection(clip)
	if not dst.has_area(): return
	var scale=(b[5]-b[4])/box.size.x
	var lo=maxf(b[4]+(dst.position.x-b[0])*scale,0)
	var hi=minf(b[4]+(dst.end.x-b[0])*scale,seconds)
	if hi<=lo: return
	dst.position.x=b[0]+(lo-b[4])/scale
	dst.size.x=(hi-lo)/scale
	var uv=Rect2(lo/seconds,(dst.position.y-b[1])/b[3],(hi-lo)/seconds,dst.size.y/b[3])
	canvas.draw_texture_rect_region(texture,dst,Rect2(uv.position*texture.get_size(),uv.size*texture.get_size()),tint)

func analyze(stream:AudioStream,rate:float,duration:float):
	var play=stream.instantiate_playback()
	if not play: return null
	# Average adjacent samples at standard mix rates. The visible band ends at 9 kHz.
	var stride:=maxi(1,floori(rate/20000.0))
	var bins:=mini(N/2,ceili(9000*N*stride/rate))
	var width:=clampi(ceili(duration/0.008),1,MAX_COLUMNS)
	var hop:=rate*duration/width
	var image:=Image.create_empty(width,bins,false,Image.FORMAT_RGB8)
	var window:=PackedFloat32Array()
	var reverse:=PackedInt32Array()
	var twiddle:=PackedVector2Array()
	var buffer:=PackedVector2Array()
	buffer.resize(N)
	for i in N:
		window.append((0.5-0.5*cos(TAU*i/(N-1)))/(2*stride))
		reverse.append(0 if i==0 else (reverse[i>>1]>>1)|((i&1)*(N>>1)))
		twiddle.append(Vector2.from_angle(-TAU*i/N))
	var ramp:=Gradient.new()
	ramp.offsets=PackedFloat32Array([0.0,0.22,0.44,0.66,0.82,1.0])
	ramp.colors=PackedColorArray([Color("09121f"),Color("192d56"),Color("3657a7"),Color("348fca"),Color("63e2e2"),Color("ffdea0")])
	var colors:=PackedColorArray()
	for i in 256: colors.append(ramp.sample(i/255.0))
	play.start()
	# Keep just enough overlap for the Hann window between consecutive blocks.
	var frames:=PackedVector2Array()
	var cursor:=0
	for x in width:
		var start:=roundi(x*hop)
		if start+N*stride>cursor+frames.size():
			if cancel.try_wait():
				play.stop()
				return null
			# For long songs the hop can skip past the end of the decoded block.
			# Keep the playback cursor and the requested sample index in sync.
			while start+N*stride>cursor+frames.size() and play.is_playing():
				var chunk:=play.mix_audio(1.0,16384)
				if chunk.is_empty(): break
				frames.append_array(chunk)
			if start+N*stride>cursor+frames.size(): frames.resize(start+N*stride-cursor)
			frames=frames.slice(start-cursor)
			cursor=start
		for i in N:
			var pos:=start-cursor+i*stride
			var mono:=0.0
			for j in stride:
				var v:=frames[pos+j]
				mono+=v.x+v.y
			buffer[reverse[i]]=Vector2(mono*window[i],0)
		var half:=1
		while half<N:
			var step:=(N>>1)/half
			for base in range(0,N,half*2):
				for j in half:
					var a:=buffer[base+j]
					var b:=buffer[base+j+half]
					var z:=twiddle[j*step]
					var product:=Vector2(b.x*z.x-b.y*z.y,b.x*z.y+b.y*z.x)
					buffer[base+j]=a+product
					buffer[base+j+half]=a-product
			half*=2
		for k in bins:
			var db:=10.0*log(buffer[k].length_squared()+1e-12)/log(10.0)
			image.set_pixel(x,bins-1-k,colors[clampi(roundi((db+56.0)*255.0/82.0),0,255)])
	play.stop()
	return image
