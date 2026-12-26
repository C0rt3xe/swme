// Swipetava timeline for SWME. Data and undo live in the editor. A gesture
// produces a local preview and at most one document change on release.
const send = swme.command
const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, v))
const rowGroup = type => type.startsWith('FX_') ? 'fx' : 'event'
const colors = {
  bg:'#0c121e', surface:'#151e2c', raised:'#222f42', line:'#303e53',
  text:'#eff6ff', muted:'#a8bad1', note:'#72d7ff', event:'#ffc47d',
  fx:'#c4a0ff', cursor:'#ff6998', selected:'#fff8bd'
}
const names = {
  UP_LEFT:'Вверх-влево', UP:'Вверх', UP_RIGHT:'Вверх-вправо', LEFT:'Влево',
  RIGHT:'Вправо', DOWN_LEFT:'Вниз-влево', DOWN:'Вниз', DOWN_RIGHT:'Вниз-вправо',
  REVERSE:'Реверс', REVERSE_BACK:'Возврат',
  FLASH:'Вспышка', SHAKE:'Тряска', TEXT:'Текст', BLACKOUT:'Затемнение',
  NOTE_SPEED:'Скорость', BG_COLOR:'Цвет фона', DISCO:'Диско',
  HUD_HIDE:'Скрыть HUD', HUD_SHOW:'Показать HUD',
  NOTES_FLOW_LEFT:'Поток влево', NOTES_FLOW_RIGHT:'Поток вправо',
  NOTES_WAVE_ON:'Волна вкл', NOTES_WAVE_OFF:'Волна выкл',
  NOTES_SPIN_ON:'Вращение вкл', NOTES_SPIN_OFF:'Вращение выкл',
  NOTES_BOUNCE_ON:'Прыжки вкл', NOTES_BOUNCE_OFF:'Прыжки выкл',
  CAMERA_BOB_ON:'Камера вкл', CAMERA_BOB_OFF:'Камера выкл',
  NOTE_PUSH_ON:'Толчок вкл', NOTE_PUSH_OFF:'Толчок выкл',
  FX_WAVE:'Волна', FX_GLITCH:'Глитч', FX_RGB_SPLIT:'Хроматика', FX_DUOTONE:'Дуотон',
  FX_POSTERIZE:'Постер', FX_ZOOM_BLUR:'Зум-блюр', FX_INVERT:'Негатив',
  FX_OLD_TV:'Старый ТВ', FX_HALFTONE:'Растр', FX_BW:'Чёрно-белый',
  FX_PIXELATE:'Пиксели', FX_ENDING:'Титры', FX_ASH_WIND:'Пепел',
  FX_AQUA:'Аква', FX_DREAD:'Виньетка'
}
const angles = {UP_LEFT:-1, UP:0, UP_RIGHT:1, LEFT:-2, RIGHT:2, DOWN_LEFT:-3, DOWN:4, DOWN_RIGHT:3}
const arrowInk = {
  UP:'#63e3e4', DOWN:'#ff8dba', LEFT:'#ffcd76', RIGHT:'#87e892',
  UP_LEFT:'#a6b4ff', UP_RIGHT:'#68beff', DOWN_LEFT:'#e397ff', DOWN_RIGHT:'#ff9d78',
  REVERSE:'#ffba61', REVERSE_BACK:'#7adaff'
}
const groups = {note:'Стрелки', event:'События', fx:'Эффекты'}
const brush = {note:'UP', event:'CAMERA_BOB_ON', fx:'FX_WAVE'}
const clock = (t, ms=false) => {
  const n = Math.round(t*1000)
  return String(Math.floor(n/60000)).padStart(2,'0')+':'+String(Math.floor(n/1000)%60).padStart(2,'0')+
    (ms ? '.'+String(n%1000).padStart(3,'0') : '')
}
function lengthOf(n) {
  if (Number.isFinite(n.duration)) return n.duration
  if (n.type==='TEXT') return 2
  if (n.type==='BLACKOUT') return 1
  if (n.type==='DISCO' || n.type.startsWith('FX_')) return .5
  if (n.type==='FLASH' || n.type==='BG_COLOR') return 0
  return null
}
function markerColor(type) {
  if(type.startsWith('CAMERA_')) return '#77e5b2'
  if(type.startsWith('NOTE_PUSH')) return '#ff9ac0'
  if(type.startsWith('HUD_')) return '#7bdbff'
  if(type.startsWith('NOTES_SPIN')) return '#dfafff'
  if(type.startsWith('NOTES_WAVE')) return '#91adff'
  if(type.startsWith('NOTES_BOUNCE')) return '#f4a2ff'
  return colors.event
}

let state, chart, g, w, h, L
let start=0, pps=120, scroll=0, spectrum=true, initialized=false
let pointer=null, drag=null, menu=null, notice='', buttons=[], hits=[]
let notes=[], events=[], tempo=[], selected=new Set(), choices={}, overview=null
const xAt = t => L.left + (t-start)*pps
const timeAt = x => clamp(start+(x-L.left)/pps,0,86400)
const span = () => L.width/pps
const duration = () => Math.max(.001,state.playback.duration)
const inBox = (p,b) => p && p.x>=b.x && p.x<b.x+b.w && p.y>=b.y && p.y<b.y+b.h
function lowerBound(items,key,value) {
  let a=0,b=items.length
  while(a<b) {
    const m=(a+b)>>>1
    if(items[m][key]<value) a=m+1
    else b=m
  }
  return a
}
function indexChart(next) {
  if(!chart || next.generation!==chart.generation) {
    start=scroll=0
    menu=null
  }
  chart=next
  notes=[]
  events=[]
  overview=null
  choices={note:chart.directions, event:[], fx:[]}
  for(const k of chart.events) choices[rowGroup(k)].push(k)
  // Both arrays in the document are sorted. Prefix maxima also find regions
  // whose left handle lies before the visible range.
  let lastEnd=0
  for(const obj of chart.items) {
    const n=obj.data, t=n.time
    if(obj.kind==='note') {
      if(!notes.length || notes.at(-1).time!==t) notes.push({time:t,items:[]})
      notes.at(-1).items.push(obj)
    } else {
      lastEnd=Math.max(lastEnd,t+(lengthOf(n)||0))
      events.push({obj, time:t, lastEnd})
    }
  }
}
function indexTempo(grid) {
  tempo=[]
  for(const point of grid.timing) {
    const prev=tempo.at(-1)
    const beat=prev ? prev.beat+(point.time-prev.time)/prev.step : 0
    tempo.push({time:point.time, beat, step:60/point.bpm, bpm:point.bpm})
  }
}
function segment(key,v) {
  return tempo[Math.max(0,lowerBound(tempo,key,v+1e-10)-1)]
}
function beatAt(t) {
  const s=segment('time',t)
  return s.beat+(t-s.time)/s.step
}
function atBeat(b) {
  const s=segment('beat',b)
  return s.time+(b-s.beat)*s.step
}
function snapped(t,free) {
  if(free || !state.grid.enabled) return clamp(t,0,86400)
  const d=state.grid.division, i=Math.floor(beatAt(t)*d)
  const a=atBeat(i/d), b=atBeat((i+1)/d)
  return clamp(t-a<b-t ? a:b,0,86400)
}

function layout() {
  const short=h<430, tiny=h<310, narrow=w<730
  const left=w<500 && !short ? 82 : narrow ? 108 : 148
  const top=short?40:58, over=short?30:54, ruler=short?22:32
  const spec=top+over+ruler, foot=short?0:30
  const bottom=h-foot-(short?44:66)
  const nh=tiny?48:short?76:clamp(Math.floor(h*.18),94,152)
  const rh=tiny?32:short?40:clamp(Math.floor(h*.08),48,66)
  const counts=chart.rows || [1,1], rows=[]
  const full=nh+rh*(counts[0]+counts[1])
  const laneTop=Math.max(Math.min(bottom-36,spec+(tiny?10:short?38:86)),bottom-full)
  const maxScroll=Math.max(0,full-(bottom-laneTop))
  scroll=clamp(scroll,0,maxScroll)
  let y=laneTop-scroll
  rows.push({y,h:nh,kind:'note',row:0})
  y+=nh
  for(const [k,kind] of ['event','fx'].entries()) {
    for(let j=0;j<counts[k];j++) {
      rows.push({y,h:rh,kind,row:j,count:counts[k]})
      y+=rh
    }
  }
  L={short,narrow,left,width:w-left-12,top,over,spec,bottom,foot,rows,rh,laneTop,maxScroll}
  contain()
}
function contain() {
  start=clamp(start,0,Math.max(0,duration()-span()*.15))
}
function zoom(factor,x) {
  const anchor=timeAt(x)
  pps=clamp(pps*factor,8,4000)
  start=anchor-(x-L.left)/pps
  contain()
}
function follow(t) {
  if(t<start || t>start+span()*.9) {
    start=t-span()*.1
    contain()
  }
}
function rowAt(y) {
  return y>=L.laneTop && y<L.bottom && L.rows.find(r=>y>=r.y && y<r.y+r.h)
}

function rect(x,y,a,b,color,r=0,stroke=0) {
  if(a<=0||b<=0) return
  if(stroke) {g.strokeStyle=color; g.lineWidth=stroke}
  else g.fillStyle=color
  if(r) {
    g.beginPath()
    g.roundRect(x,y,a,b,r)
    if(stroke) g.stroke()
    else g.fill()
  } else if(stroke) g.strokeRect(x,y,a,b)
  else g.fillRect(x,y,a,b)
}
function label(t,x,y,size=12,color=colors.text,align='left',bold=false,max=2000,mono=false) {
  if(max<4) return
  g.fillStyle=color
  g.textBaseline='middle'
  g.textAlign=align
  g.font=(bold?'bold ':'')+size+'px '+(mono?'mono':'sans')
  g.fillText(t,x,y,max)
}
function shape(points,color,line=0) {
  g.beginPath()
  g.moveTo(...points[0])
  for(let i=1;i<points.length;i++) g.lineTo(...points[i])
  if(line) {
    g.strokeStyle=color
    g.lineWidth=line
    g.stroke()
  } else {
    g.closePath()
    g.fillStyle=color
    g.fill()
  }
}
function arrow(type,x,y,size,color) {
  const r=size/2
  g.save()
  g.translate(x,y)
  if(type in angles) {
    g.rotate(angles[type]*Math.PI/4)
    g.scale(r,r)
    shape([[-.27,1],[-.27,.04],[-.94,.04],[0,-1],[.94,.04],[.27,.04],[.27,1]],color)
  } else {
    if(type==='REVERSE_BACK') g.scale(-1,1)
    g.strokeStyle=color
    g.lineWidth=r*.32
    g.beginPath()
    g.arc(0,0,r*.73,0,Math.PI*1.55)
    g.stroke()
    shape([[r*.10,-r*1.18],[r*.98,-r*.54],[r*.04,-r*.22]],color)
  }
  g.restore()
}
function button(x,y,a,b,title,action,opts={}) {
  const box={x,y,w:a,h:b,action,tip:opts.tip||title}
  const hover=(!menu||opts.popup) && inBox(pointer,box)
  if(!opts.disabled) buttons.push(box)
  const on=opts.on, ink=on ? colors.bg : opts.disabled ? '#64738a' : (opts.ink||colors.text)
  const bg=on ? (opts.ink||colors.note) : hover&&!opts.disabled ? '#364961' : colors.raised
  rect(x,y,a,b,bg,6)
  if(opts.paint) opts.paint(x+a/2,y+b/2,ink)
  else label(title,x+a/2,y+b/2,opts.size||13,ink,'center',true,a-6)
}
const buttonAt = p => buttons.findLast(b=>inBox(p,b))
function transport() {
  const cy=L.top/2, compact=w<580, size=L.short?30:36
  const p=state.playback, grid=state.grid
  rect(0,0,w,L.top,colors.surface)
  const at=drag?.seek ?? p.time
  let x=compact?6:12
  const tile=(a,title,action,opts)=>{ button(x,cy-size/2,a,size,title,action,opts); x+=a+6 }
  if(w>=430) tile(32,'В начало',()=>{start=0; send({op:'seek',time:0})},{paint:(x,y,c)=>{
    rect(x-7,y-7,2,14,c)
    shape([[x-4,y],[x+6,y-7],[x+6,y+7]],c)
  }})
  tile(size+5,p.playing?'Пауза':'Пуск',()=>send({op:'play'}),{on:true,paint:(x,y,c)=>{
    if(p.playing) {rect(x-6,y-7,4,14,c); rect(x+2,y-7,4,14,c)}
    else shape([[x-5,y-8],[x+8,y],[x-5,y+8]],c)
  }})
  label(clock(at,true),x+5,cy,compact?13:16,colors.text,'left',true,120,true)
  x+=compact?84:110
  if(w>=690) {
    label('/ '+clock(duration()),x,cy,13,colors.muted,'left',false,78,true)
    x+=78
    rect(x,cy-11,1,22,colors.line)
    label(+segment('time',at).bpm.toFixed(2)+' BPM',x+14,cy,13,colors.muted,'left',true,92)
    x+=106
  }
  if(w>=800) {
    const rates=[.5,.75,1,1.25,1.5,2]
    tile(64,p.speed+'×',()=>send({op:'speed',value:rates.find(r=>r>p.speed)||rates[0]}),{tip:'Скорость воспроизведения'})
    if(w>=960) label(chart.title,x+14,cy,14,colors.text,'left',true,w-x-356)
  }
  x=w-(compact?114:320)
  tile(compact?58:76,'Сетка',()=>send({op:'grid',enabled:!grid.enabled}),{on:grid.enabled, tip:'Включить или отключить привязку'})
  tile(compact?42:58,'1/'+grid.division,()=>send({op:'grid',division:({1:2,2:3,3:4,4:6,6:8,8:1})[grid.division]}),{tip:'Изменить деление сетки'})
  if(!compact) {
    x+=10
    tile(34,'−',()=>zoom(1/1.25,L.left+L.width/2),{size:19,tip:'Отдалить'})
    label(Math.round(pps)+' px/с',x+37,cy,12,colors.muted,'center',true)
    x+=80
    tile(34,'+',()=>zoom(1.25,L.left+L.width/2),{size:18,tip:'Приблизить'})
  }
}

function waveform(y,height,from,to,ink) {
  const wave=state.waveform
  if(!wave?.values.length || !wave.duration) return
  const count=Math.min(540,Math.ceil(L.width/2))
  const dx=L.width/count, dt=(to-from)/count, k=wave.values.length/wave.duration
  for(let i=0;i<count;i++) {
    const a=Math.floor((from+i*dt)*k)
    if(a>=wave.values.length) break
    const end=Math.min(wave.values.length,Math.ceil((from+(i+1)*dt)*k))
    let peak=0
    for(let j=a;j<end;j++) peak=Math.max(peak,wave.values[j])
    const v=Math.max(1,peak*height*.48)
    rect(L.left+i*dx,y+height/2-v,Math.max(1,dx-.7),v*2,ink)
  }
}
function navigation() {
  const {left,width,top,over,spec,laneTop}=L
  const right=left+width, y=top+over
  const total=duration(), p=drag?.seek ?? state.playback.time
  const project=t=>left+width*t/total
  rect(left,top,width,over,'#0d1929')
  waveform(top+3,over-12,0,total,'#477593')
  if(!overview||overview.width!==width||overview.total!==total) {
    const ticks=new Map()
    for(const n of notes) {
      if(n.time>total) break
      ticks.set(Math.floor(n.time/total*Math.min(width,600)),arrowInk[n.items[0].data.type])
    }
    overview={width,total,ticks}
  }
  for(const [index,ink] of overview.ticks)
    rect(left+index*width/Math.min(width,600),y-8,2,5,ink||colors.note)
  const vx=project(start), vw=Math.min(right-vx,Math.max(3,span()/total*width))
  rect(vx,top+2,vw,over-4,colors.note+'20',3)
  rect(vx,top+2,vw,over-4,colors.note,3,1.5)
  rect(project(p)-1,top,2,over,colors.cursor)
  label('Обзор',14,top+over/2,L.narrow?12:14,colors.muted,'left',true)
  rect(0,y,w,spec-y,colors.surface)
  label('Время',14,(y+spec)/2,12,colors.muted)
  const step=[.025,.05,.1,.25,.5,1,2,5,10,15,30,60].find(s=>s*pps>=76)||60
  for(let i=Math.ceil(start/step); i*step<=start+span(); i++) {
    const t=i*step, x=xAt(t)
    rect(x,spec-7,1,7,colors.muted)
    if(right-x>48) label(step<1 ? t.toFixed(step<.05?3:2) : clock(t),x+4,(y+spec)/2-2,12,colors.muted,'left',false,right-x-4,true)
  }
  const sh=laneTop-spec
  if(sh>0) {
    rect(left,spec,width,sh,'#0a1422')
    waveform(spec,sh,start,start+span(),'#56b9cb')
    if(spectrum && g.spectrogram) g.spectrogram(left,spec,width,sh,start,start+span())
    if(!state.waveform?.values.length && sh>=48) label('Нет звуковой волны',left+width/2,spec+sh/2,13,colors.muted,'center')
    if(sh>=34 && g.spectrogram) {
      button(8,spec+sh/2-15,left-16,30,spectrum?'Спектр':'Волна',()=>{spectrum=!spectrum},
        {size:12,ink:colors.note,tip:'Переключить спектрограмму и волну'})
      if(sh>160 && spectrum) {
        label('9 кГц',left-12,spec+16,12,colors.muted,'right')
        label('0 Гц',left-12,laneTop-16,12,colors.muted,'right')
      }
    } else if(sh>=34) label('Волна',14,spec+sh/2,12,colors.muted)
  }
}
function gridLines() {
  const {spec,bottom}=L
  const d=state.grid.division, meter=(d===3||d===6)?3:4, end=start+span()
  let last=-Infinity, marker=-Infinity, lines=0
  for(let i=0;i<tempo.length && lines<700;i++) {
    const pt=tempo[i], until=tempo[i+1]?.time ?? Infinity
    if(until<start) continue
    if(i && pt.time>end) break
    const px=pps*pt.step
    const step=px/d>=7?1:d*Math.max(1,Math.ceil(7/px))
    const first=pt.beat+(Math.max(start,i?pt.time:start)-pt.time)/pt.step
    for(let j=Math.ceil((first*d-1e-7)/step)*step; lines<700; j+=step) {
      const t=pt.time+(j/d-pt.beat)*pt.step
      if(t>end || t>=until) break
      const x=xAt(t)
      if(x-last<4) continue
      last=x
      lines++
      const bar=j%(meter*d)===0
      rect(x,spec,bar?1.5:1,bottom-spec,bar?'#95cbff58':j%d===0?'#a5caff37':'#9cb8e11c')
    }
    if(i && pt.time>=start && xAt(pt.time)>marker+76) {
      marker=xAt(pt.time)
      rect(marker,spec,2,bottom-spec,colors.event+'ae')
      rect(marker,spec,74,21,'#402b1e',3)
      label(+pt.bpm.toFixed(1)+' BPM',marker+5,spec+11,12,colors.event,'left',true,67)
    }
  }
  let right=-Infinity
  for(const mark of chart.marks||[]) {
    if(mark.time<start||mark.time>end) continue
    const x=xAt(mark.time)
    if(x<=right) continue
    rect(x,spec,1,bottom-spec,colors.selected)
    const width=Math.min(w-x-8,150,mark.name.length*8+16)
    rect(x,spec+24,width,22,colors.selected,4)
    label(mark.name,x+6,spec+35,12,colors.bg,'left',true,width-10)
    right=x+width+3
  }
}
function lanes() {
  const {laneTop,bottom,left,width}=L
  for(const r of L.rows) {
    if(r.y+r.h<=laneTop||r.y>=bottom) continue
    const y=r.y+r.h/2, group=r.kind, ink=colors[group]
    const top=Math.max(laneTop,r.y), height=Math.min(r.y+r.h,bottom)-top
    rect(0,top,w,height,ink+'0b')
    rect(0,top,left-1,height,colors.surface)
    rect(0,top,w,1,colors.line)
    if(y<laneTop+10 || y>bottom-10) continue
    const num=r.count>1?' '+(r.row+1):''
    const brief=L.narrow && r.h<=45
    const stacked=group!=='note' && L.narrow && !brief
    const title=(brief||w<500?{note:'Ноты',event:'EV',fx:'FX'}[group]:groups[group])+num
    label(title,brief?7:12,y-(stacked?13:0),L.narrow||num?12:14,ink,'left',true)
    if(group==='note') rect(left,y,width,1,colors.note+'29')
    if(!r.row && group!=='note' && chart.rows) {
      const cy=stacked?y+10:y
      const a=L.narrow?23:26
      if(cy-a/2<laneTop||cy+a/2>bottom) continue
      const base=stacked ? 10 : left-2*a-10
      for(const [k,add] of [false,true].entries()) {
        const disabled=add?r.count>=8:r.count<=1
        button(base+k*(a+3),cy-a/2,a,a,add?'+':'−',()=>{
          if(!add && events.some(e=>rowGroup(e.obj.data.type)===group && e.obj.row===r.count-1)) {
            notice='Сначала освободите последний ряд'
            return
          }
          send({op:add?'addRow':'deleteRow',group})
        },{size:16,ink,disabled,tip:add?'Добавить ряд':'Убрать последний пустой ряд'})
      }
    }
  }
  rect(left-1,laneTop,1,bottom-laneTop,colors.line)
  if(L.maxScroll>0) {
    const size=bottom-laneTop
    rect(w-8,laneTop,6,size,colors.raised,3)
    rect(w-8,laneTop+scroll*size/(size+L.maxScroll),6,size*size/(size+L.maxScroll),colors.muted,3)
  }
}
function geometry() {
  const items=[], track=L.rows[0], moving=drag?.kind==='move' && drag.moved
  const dx=moving?drag.dt:0, first=start-22/pps, until=start+span()+22/pps
  const shifts=dx ? [0,dx] : [0]
  // Use separate source intervals during a drag, even on a long track.
  for(const shift of shifts) {
    if(track.y+track.h>L.laneTop) {
      const from=lowerBound(notes,'time',first-shift)
      for(let i=from;i<notes.length && notes[i].time<=until-shift && items.length<1050;i++) {
        const group=notes[i], x=xAt(group.time+shift)
        const count=group.items.length, step=Math.min(32,(track.h-10)/count)
        const size=clamp(step-5,7,25)
        for(let j=0;j<count && items.length<1050;j++) {
          const obj=group.items[j]
          if(dx && drag.ids.has(obj.id)!==(shift!==0)) continue
          const y=track.y+track.h/2+step*(j-(count-1)/2)
          if(y<L.laneTop||y>L.bottom) continue
          items.push({obj,x,y,a:x-size/2,b:x+size/2,size,kind:'note',hit:Math.min(step/2,size/2+3)})
        }
      }
    }
    const from=lowerBound(events,'lastEnd',first-shift)
    for(let i=from;i<events.length && events[i].time<=until-shift && items.length<1450;i++) {
      const obj=events[i].obj, n=obj.data
      if(dx && drag.ids.has(obj.id)!==(shift!==0)) continue
      const kind=rowGroup(n.type)
      const row=moving&&drag.id===obj.id ? drag.row : obj.row||0
      const r=L.rows.find(r=>r.kind===kind && r.row===row)
      if(!r||r.y+r.h<=L.laneTop||r.y>=L.bottom) continue
      const change=drag?.kind==='resize'&&drag.id===obj.id&&drag.fields
      const t=change?change.time:n.time+shift, len=change?change.duration:lengthOf(n)
      const x=xAt(t), y=r.y+r.h/2
      const bar=len>0, width=bar?Math.max(20,len*pps):0, half=bar?0:10
      items.push({obj,x,y,a:x-half,b:x+width+half,kind,hit:Math.min(19,r.h/2-4),bar,stretch:len!==null})
    }
  }
  return items
}
function hitAt(p) {
  if(!p||p.x<L.left-5||p.x>w-10||!rowAt(p.y)) return null
  let best=null, dist=Infinity
  for(const o of hits) {
    if(p.x<o.a-3||p.x>o.b+3||Math.abs(p.y-o.y)>o.hit) continue
    const score=o.kind==='note'?Math.hypot(p.x-o.x,p.y-o.y):selected.has(o.obj.id)?0:1
    if(score<=dist) {dist=score; best=o}
  }
  return best
}
function objectsForBox(d) {
  d.ids=new Set(d.base)
  for(const o of hits) {
    if(o.y>=d.top && o.y<=d.bottom && o.b>=d.left && o.a<=d.right) d.ids.add(o.obj.id)
  }
}
function objects() {
  hits=geometry()
  // Keep short event names in the free space before the next marker.
  const next=new Map()
  for(let i=hits.length-1;i>=0;i--) {
    const o=hits[i]
    if(o.kind!=='event') continue
    o.room=(next.get(o.y)??w-10)-o.b-12
    next.set(o.y,o.a)
  }
  if(drag?.kind==='box' && drag.moved) objectsForBox(drag)
  const ids=drag?.ids||selected, hover=!drag&&!menu&&hitAt(pointer)
  g.save()
  g.beginPath()
  g.rect(L.left-5,L.laneTop,L.width+6,L.bottom-L.laneTop)
  g.clip()
  // The selected effect is on top of overlapping regions and owns the handles.
  for(const active of [false,true]) for(const o of hits) {
    const {obj,x,y,a,b,kind,hit}=o, n=obj.data
    if(ids.has(obj.id)!==active) continue
    const lit=active||o===hover, edge=active?colors.selected:colors.text
    if(kind==='note') {
      if(lit) {
        g.beginPath()
        g.arc(x,y,o.size/2+3,0,Math.PI*2)
        g.strokeStyle=edge
        g.lineWidth=active?2:1
        g.stroke()
      }
      arrow(n.type,x,y,o.size,arrowInk[n.type]||colors.note)
      continue
    }
    const ink=kind==='event'?markerColor(n.type):colors[kind]
    if(o.bar) {
      const left=Math.max(a,L.left-4), right=Math.min(b,w-10)
      rect(left,y-hit,right-left,hit*2,active?'#424654':kind==='fx'?'#473364':'#513a29',5)
      rect(left,y-hit,right-left,hit*2,lit?edge:ink,5,lit?2:1)
      for(const pos of [a+4,b-6]) if(pos>=left && pos<right) rect(pos,y-8,2,16,ink)
      const title=String(n.type==='TEXT'?n.text||'Текст':names[n.type]||n.type).replace(/[\n\r]/g,' ')
      const letters=Math.min(40,Math.floor((right-left-22)/7))
      if(letters>=4 && y>L.laneTop+8 && y<L.bottom-8)
        label(title.length>letters?title.slice(0,letters-1)+'…':title,left+11,y,12,colors.text,'left',true,right-left-20)
    } else {
      if(lit) rect(x-12,y-14,24,28,edge,5,2)
      if(n.type.endsWith('_ON')||n.type.endsWith('_OFF')) {
        const dir=n.type.endsWith('_ON')?1:-1
        shape([[x-dir*7,y-10],[x+dir*9,y],[x-dir*7,y+10]],ink)
      } else {
        shape([[x,y-11],[x+9,y],[x,y+11],[x-9,y]],ink)
      }
      const title=names[n.type]
      if(!drag && typeof title==='string' && title.length*7<=o.room && y>L.laneTop+8 && y<L.bottom-8)
        label(title,b+6,y,12,ink,'left',false,o.room)
    }
  }
  g.restore()
}

function palette() {
  const small=w<720, gap=L.short?4:8
  const height=h-L.foot-L.bottom, cy=L.bottom+height/2, bh=Math.min(40,height-8)
  rect(0,L.bottom,w,height,colors.surface)
  rect(0,L.bottom,w,1,colors.line)
  let x=gap
  if(!small) {
    const step=Math.min(47,(w-2*gap-290)/10)
    for(const type of choices.note) {
      const ink=arrowInk[type]
      button(x,cy-bh/2,step-4,bh,names[type],()=>{brush.note=type},
        {paint:(cx,cy,c)=>arrow(type,cx,cy,21,c),on:type===brush.note,ink})
      x+=step
    }
    x+=gap
  }
  const kinds=small?['note','event','fx']:['event','fx']
  const width=(w-gap-x)/kinds.length
  for(const kind of kinds) {
    const type=brush[kind], ink=colors[kind], bw=width-5
    button(x,cy-bh/2,bw,bh,groups[kind],()=>{menu={kind,page:0}},{paint:(cx,cy)=>{
      const left=cx-bw/2
      if(bw>200) label(groups[kind],left+12,cy,12,ink,'left',true)
      const tx=left+(bw>200?94:8)
      if(kind==='note' && bw<=156) arrow(type,cx-8,cy,20,arrowInk[type])
      else label(names[type],tx,cy,12,bw>200?colors.text:ink,'left',true,left+bw-tx-22)
      const u=left+bw-13
      shape([[u-4,cy+2],[u,cy-2],[u+4,cy+2]],ink,1.5)
    },tip:'Выбрать тип · '+names[type]})
    x+=width
  }
}
function chooser() {
  buttons=[]
  const {kind,page}=menu, list=choices[kind]
  const cols=clamp(Math.floor((w-22)/142),1,4)
  const rows=clamp(Math.floor((h-72)/36),1,Math.ceil(list.length/cols))
  const per=cols*rows, pages=Math.ceil(list.length/per)
  const width=Math.min(w-8,cols*160+14), cw=(width-14)/cols
  const x=clamp(w-width-5,4,w), y=Math.max(3,L.bottom-rows*36-50)
  rect(0,0,w,h,'#03091595')
  rect(x,y,width,rows*36+50,colors.surface,9)
  rect(x,y,width,rows*36+50,colors.line,9,1)
  label(groups[kind],x+12,y+22,14,colors[kind],'left',true)
  const right=x+width-38
  button(right,y+6,30,30,'×',()=>{menu=null},{popup:true,size:18})
  if(pages>1) {
    button(right-75,y+6,32,30,'‹',()=>{menu.page=(page+pages-1)%pages},{popup:true,size:18})
    button(right-38,y+6,32,30,'›',()=>{menu.page=(page+1)%pages},{popup:true,size:18})
  }
  list.slice(page*per,(page+1)*per).forEach((type,i)=>{
    button(x+9+(i%cols)*cw,y+44+Math.floor(i/cols)*36,cw-4,32,names[type]||type,
      ()=>{brush[kind]=type;menu=null},{on:brush[kind]===type,ink:colors[kind],size:12,popup:true})
  })
}
function guides() {
  const {left,spec,bottom,laneTop,foot}=L, d=drag
  const px=xAt(d?.seek??state.playback.time)
  const right=w-12
  if(px>=left && px<=right) {
    rect(px-1,spec-7,2,bottom-spec+7,colors.cursor)
    shape([[px-6,spec-10],[px+6,spec-10],[px,spec-2]],colors.cursor)
  }
  const focus=!menu&&pointer && pointer.x>=left && pointer.x<=right &&
    pointer.y>=L.top+L.over && pointer.y<bottom
  const over=focus&&hitAt(pointer)
  const row=focus&&rowAt(pointer.y)
  let hint=notice||buttonAt(pointer)?.tip||''
  let t
  if(d?.kind==='box'&&d.moved) {
    rect(d.left,d.top,d.right-d.left,d.bottom-d.top,colors.note+'28')
    rect(d.left,d.top,d.right-d.left,d.bottom-d.top,colors.note,0,1)
    hint='Выбрано   '+d.ids.size
  } else if(d?.kind==='create' && d.moved) {
    t=d.end
    const x=xAt(d.time)
    rect(x,d.r.y+5,Math.max(2,xAt(t)-x),d.r.h-10,colors[d.r.kind]+'57',5)
    hint=names[d.type]+'   '+(t-d.time).toFixed(3)+' с'
  } else if(d?.kind==='resize' && d.fields) {
    t=d.fields.time+(d.side>0?d.fields.duration:0)
    hint='Длина   '+d.fields.duration.toFixed(3)+' с'
  } else if(d?.kind==='move' && d.moved) {
    t=d.anchor+d.dt
    hint='Сдвиг   '+d.dt.toFixed(3)+' с'
  } else if(focus && !d) {
    t=row?snapped(timeAt(pointer.x),pointer.alt):timeAt(pointer.x)
    if(over) {
      const n=over.obj.data
      t=n.time
      hint=(names[n.type]||n.type)+(lengthOf(n)>0?'   '+lengthOf(n).toFixed(3)+' с':'')+'     ·     Enter   Свойства'
    } else if(row) {
      hint=names[brush[row.kind]]+(row.kind==='fx'?'     ·     Потяните, чтобы задать длину':'     ·     Клик ставит объект, протяжка выделяет')
    } else hint='Перемотка'
  }
  if(t!=null && xAt(t)>=left && xAt(t)<=right) {
    const x=xAt(t)
    rect(x,spec,1,bottom-spec,'#e0efffaa')
    const bx=clamp(x-45,left,right-90)
    rect(bx,spec,90,24,colors.text,4)
    label(clock(t,true),bx+45,spec+12,12,colors.bg,'center',true,90,true)
  }
  if(!foot) {
    if(notice) {
      rect(0,0,w,34,colors.raised)
      label(notice,10,17,12,colors.event)
    }
    return
  }
  rect(0,h-foot,w,foot,colors.bg)
  if(!hint) hint=w>=660?'Колесо   Масштаб     ·     Shift   Прокрутка     ·     Alt   Без сетки     ·     ПКМ   Удалить':'Колесо   Масштаб'
  label(hint,12,h-foot/2,12,notice?colors.event:colors.muted,'left',false,w-144)
  label('Выбрано   '+selected.size,w-16,h-foot/2,12,colors.note,'right',true)
}
function draw() {
  const canvas=swme.canvas()
  g=canvas.ctx; w=canvas.width; h=canvas.height
  if(!state||!chart||!w||!h) return
  buttons=[]
  rect(0,0,w,h,colors.bg)
  if(w<275||h<175) {
    label('Расширьте таймлайн',w/2,h/2,12,colors.text,'center')
    L=null
  } else {
    layout()
    transport()
    navigation()
    lanes()
    gridLines()
    objects()
    palette()
    guides()
    if(menu) chooser()
  }
  swme.present()
}

function select(ids) {
  if(ids.length>5000) {notice='Выберите до 5000 объектов'; return false}
  send({op:'select',ids})
  return true
}
function seek(e) {
  if(drag.kind==='overview') {
    drag.seek=clamp((e.x-L.left)/L.width,0,1)*duration()
    start=drag.seek-span()/2
    contain()
  } else drag.seek=clamp(timeAt(e.x),0,duration())
}
function down(e) {
  notice=''
  const button=buttonAt(e)
  if(menu||button) {
    if(button && e.button===0) button.action()
    else menu=null
    return
  }
  if(e.button===1) {drag={kind:'pan',x:e.x,start}; return}
  if(e.y<L.top||e.y>=L.bottom) return
  if(e.x>=w-10 && e.y>=L.laneTop && L.maxScroll>0 && e.button===0) {
    drag={kind:'scroll'}
    move(e)
    return
  }
  if(e.x<L.left-5||e.x>w-10) return
  if(e.y<L.laneTop) {
    if(e.button!==0) return
    drag={kind:e.y<L.top+L.over?'overview':'scrub'}
    seek(e)
    send({op:'seek',time:drag.seek})
    drag.initial=drag.seek
    return
  }
  const r=rowAt(e.y), hit=hitAt(e), additive=e.ctrl||e.shift
  if(!r) return
  if(hit) {
    const {id,data}=hit.obj
    if(e.button===2) {
      if(selected.has(id)||select([id])) send({op:'remove'})
      return
    }
    if(additive) {
      const ids=new Set(selected)
      if(!ids.delete(id)) ids.add(id)
      select([...ids])
      return
    }
    if(e.doubleClick && chart.rows) {
      select([id])
      drag={kind:'properties'}
      return
    }
    const grip=Math.min(8,(hit.b-hit.a)*.28)
    const side=hit.stretch?(e.x<hit.a+grip?-1:e.x>hit.b-grip?1:0):0
    const ids=side||!selected.has(id)?new Set([id]):new Set(selected)
    if(!selected.has(id)||ids.size!==selected.size) select([id])
    const d={kind:side?'resize':'move',x:e.x,y:e.y,id,anchor:data.time,r,ids,side,
      length:lengthOf(data),row:r.row,dt:0,low:Infinity,high:0}
    for(const item of chart.items) if(ids.has(item.id)) {
      d.low=Math.min(d.low,item.data.time)
      d.high=Math.max(d.high,item.data.time)
    }
    drag=d
    return
  }
  if(e.button!==0||e.x<L.left) return
  const type=brush[r.kind], time=snapped(timeAt(e.x),e.alt)
  const create=r.kind==='fx'&&!additive
  drag={kind:create?'create':'box',x:e.x,y:e.y,r,type,time,raw:timeAt(e.x),end:time,
    free:e.alt,base:additive?[...selected]:[],additive}
}
function move(e) {
  const d=drag
  if(!d) return
  if(d.kind==='properties') return
  if(d.kind==='pan') {start=d.start+(d.x-e.x)/pps; contain(); return}
  if(d.kind==='scroll') {
    const range=L.bottom-L.laneTop
    scroll=clamp((e.y-L.laneTop)*(range+L.maxScroll)/range-range/2,0,L.maxScroll)
    return
  }
  if(d.kind==='scrub'||d.kind==='overview') {seek(e); return}
  if(!d.moved && Math.hypot(e.x-d.x,e.y-d.y)<4) return
  d.moved=true
  const dt=(e.x-d.x)/pps
  if(d.kind==='box') {
    d.left=Math.min(e.x,d.x)
    d.right=Math.max(e.x,d.x)
    d.top=clamp(Math.min(e.y,d.y),L.laneTop,L.bottom)
    d.bottom=clamp(Math.max(e.y,d.y),L.laneTop,L.bottom)
  } else if(d.kind==='move') {
    d.dt=clamp(snapped(d.anchor+dt,e.alt)-d.anchor,-d.low,86400-d.high)
    const row=rowAt(e.y)
    if(d.ids.size===1 && row && row.kind===d.r.kind) d.row=row.row
  } else if(d.kind==='resize') {
    const end=d.anchor+d.length
    const time=d.side<0?Math.min(snapped(d.anchor+dt,e.alt),Math.max(0,end-.001)):d.anchor
    const len=d.side>0?Math.max(.001,snapped(end+dt,e.alt)-time):end-time
    d.fields={time,duration:+len.toFixed(9)}
  } else if(d.kind==='create') d.end=Math.max(d.time,snapped(timeAt(e.x),e.alt))
}
function release(e) {
  move(e)
  const d=drag
  if(!d) return
  if(d.kind==='properties') send({op:'properties'})
  else if(d.kind==='box' && d.moved) {
    objectsForBox(d)
    select([...d.ids])
  } else if(d.kind==='create'||(d.kind==='box'&&!d.additive)) {
    const command={op:'add',type:d.type,time:d.raw,snap:state.grid.enabled&&!d.free}
    if(chart.rows) {
      if(d.r.kind==='note') command.stack=true
      else command.row=d.r.row
      if(d.kind==='create' && d.end>d.time) command.duration=+(d.end-d.time).toFixed(9)
    }
    send(command)
  } else if(d.kind==='move' && d.moved && (d.dt!==0||d.row!==d.r.row)) {
    // Snap the grabbed item once, preserving offsets throughout the selection.
    const snap=state.grid.enabled&&!e.alt && d.ids.size<=5000
    if(snap && d.ids.size>1) select([d.id,...[...d.ids].filter(id=>id!==d.id)])
    const command={op:'move',delta:snap?(e.x-d.x)/pps:d.dt,snap}
    if(d.ids.size===1 && d.r.kind!=='note' && chart.rows) command.row=d.row
    send(command)
  } else if(d.kind==='resize' && d.fields) send({op:'update',fields:d.fields})
  else if(d.seek!=null && d.seek!==d.initial) send({op:'seek',time:d.seek})
  drag=null
}
function wheel(e) {
  if(drag) return
  if(menu) {menu=null; return}
  if(e.alt) scroll=clamp(scroll+Math.sign(e.delta)*L.rh,0,L.maxScroll)
  else if(e.shift) {start+=e.delta*.5/pps; contain()}
  else zoom(Math.pow(1.15,-e.delta/100),clamp(e.x,L.left,w-12))
}
swme.on((kind,e)=>{
  if(kind==='state') {
    const last=state?.playback.time
    state=swme.state()
    if(!state.chart) return
    if(!initialized) {
      pps=state.settings.density
      spectrum=state.settings.spectrum
      initialized=true
    }
    if(state.chart!==chart) {
      if(!chart || state.chart.generation!==chart.generation) {
        drag=null
        const canvas=swme.canvas()
        start=Math.max(0,state.playback.time-(canvas.width-160)/pps/2)
      }
      indexChart(state.chart)
    }
    if(e.grid) indexTempo(state.grid)
    if(e.selection) selected=new Set(state.selection)
    if(L && !drag && state.playback.time!==last &&
      (!state.playback.playing||state.settings.follow)) follow(state.playback.time)
  } else if(kind==='resize') {
    drag=menu=pointer=null
  } else if(kind==='result') {
    if(e.ok) return
    notice='Действие недоступно. Проверьте позицию и блокировки.'
  } else if(kind==='pointercancel') {
    drag=menu=pointer=null
  } else {
    if(!L) return
    pointer=e
    if(kind==='wheel') wheel(e)
    else if(kind==='pointerdown') down(e)
    else if(kind==='pointermove') move(e)
    else if(kind==='pointerup') release(e)
    else return
  }
  draw()
})
