// Rebuild the installable, self-contained package with node examples/swipetava/build.mjs
import {readFileSync, writeFileSync} from 'node:fs'
const file = name => new URL(name, import.meta.url)
const id = 'swme.swipetava'
const panel = {type:'module', id:'timeline', module:id, label:'Таймлайн', size:78, hideTitle:true}
const action = (action, icon) => ({type:'action', id:action, action, icon, size:1})
const wide = {
  type:'group', id:'workspace', axis:'row', size:1, style:{gap:10, radius:8}, children:[
    panel,
    {type:'group', id:'side', axis:'col', size:22, children:[
      {type:'preview', id:'game', size:86},
      {type:'action', id:'fullscreen', action:'preview', label:'Превью    F6', icon:'screen', size:7},
      {type:'group', id:'actions', axis:'row', size:7, children:[action('files','folder'), action('export','export')]}
    ]}
  ]
}
const layout = {
  format:'SWME.UI', version:2, breakpoint:980, minimalChrome:true,
  dependencies:[id], wide, compact:panel
}
const pkg = {
  format:'SWME.Module', api:1, apiMinor:3, swme:'2.0',
  name:'Swipetava', id, version:'1.0.0', author:'SWME Studio', category:'timeline',
  description:'Одна дорожка для всех стрелок, отдельные ряды событий и FX. Колесо меняет масштаб, Shift + колесо листает время, Alt отключает привязку на один жест. Выбор рамкой, правый клик удаляет. Двойной клик открывает свойства.\n\nспасибо @Waxai и @B_jopy_nik',
  entry:'timeline.js', dependencies:[],
  capabilities:['chart.read','chart.write','selection','playback','grid','audio.waveform','ui.layout'],
  settings:{
    follow:{label:'Следовать за воспроизведением', type:'boolean', default:true},
    spectrum:{label:'Показывать спектрограмму при открытии', type:'boolean', default:true},
    density:{label:'Начальный масштаб, пикселей в секунду', type:'number', min:8, max:4000, default:120}
  },
  layout, presets:[{name:'На всю ширину', layout:{...layout, wide:panel}}],
  files:{'timeline.js':readFileSync(file('timeline.js'),'utf8').replaceAll('\r\n','\n')}
}
writeFileSync(file('../modules/swipetava.swmodule'), JSON.stringify(pkg, null, 2)+'\n')
