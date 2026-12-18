const $=s=>document.querySelector(s)
const examples=[
 {color:'#b1ecda',app:'WhatsApp · Chats',steps:[
  ['Nova, message Alex.', 'Nova asks what to say. Dictate your message, then check the preview.', 'Alex','What should I say?','Waiting for dictation','Listening'],
  ['I’ll be there in ten.', 'Say “Confirm send” to send to the verified chat, or “Change message” to edit.', 'Alex · Draft','I’ll be there in ten.','Confirm send or cancel','Review draft']]},
 {color:'#d4c6ff',app:'WhatsApp · Calls',steps:[
  ['Nova, call Sam.', 'Check the name on screen. You can also say “Video call Sam.”','Voice call','Sam','Confirm call or cancel','Check contact'],
  ['Confirm call.', 'Nova looks for Sam’s chat and the voice call button. WhatsApp may show one more prompt.', 'Sam','Voice call','Check WhatsApp','Starting call']]},
 {color:'#ffb69f',app:'WhatsApp · Status',steps:[
  ['Nova, show me today’s status updates.', 'Nova looks for visible updates from today. Choose which stories to watch in WhatsApp.', 'Recent updates','Alex · 9:40 AM','Sam · Yesterday','Status list'],
  ['Nova, show chats.', 'Return to your conversations without opening a story.', 'Chats','Alex','I’ll be there in ten.','Back to chats']]},
 {color:'#c9dcff',app:'Screen Copilot',steps:[
 ['Nova, what error is on my screen?', 'Point at the display you want Nova to inspect. A single snapshot goes to your local vision model.', 'Terminal','Build failed: Error 582','Sample screen','Looking at your screen…'],
 ['What error number do you see?', 'Nova shows its answer next to the orb. Check technical advice before acting.', 'Nova','Error 582','One snapshot per request','Answered locally']]},
 {color:'#ffd39f',app:'Nova Writer',steps:[
 ['Nova, write a script for my next reel.', 'Give Nova a topic and a length. Watch the words appear while the local model writes.', 'Reel script','What if you could just talk?','Shot 1 · 0–3 seconds','Writing…'],
 ['Keep the finished script.', 'Completed drafts save automatically. Choose Open in TextEdit to edit the file.', 'Nova Drafts','Reel Script.txt','Show in Finder · Copy','Saved locally']]}
]
let current=0
function preview(i,step=0){
 current=i
 const {color,app,steps}=examples[i]
 const [phrase,result,label,title,note,status]=steps[step]
 $('#needs').textContent=['Use a visible chat or dictate a phone number.','Voice and video calls require an available call button.','WhatsApp controls which updates are available.','Requires Ollama, qwen3-vl:2b and Screen Recording.','Requires Ollama and gpt-oss:20b.'][i]
 $('#quote').textContent='“'+phrase+'”'
 $('#result').textContent=result
 $('#next').textContent=step?'Replay example ↺':'Next step →'
 $('#next').onclick=()=>preview(current,1-step)
 $('#appname').textContent=app
 $('#status').textContent=status
 $('#content').replaceChildren(...[label,title,note].map((text,j)=>{
   const el=document.createElement(['small','strong','span'][j])
   el.textContent=text
   return el
 }))
 $('article').style.background=color
 document.querySelectorAll('.tabs button').forEach((el,j)=>el.setAttribute('aria-pressed',i===j))
 if(!reduced.matches) for(const el of [$('#quote'),$('#content'),$('.assistant')]) el.animate([{opacity:0,transform:'translateY(12px)'},{opacity:1,transform:'none'}],350)
}
const reduced=matchMedia('(prefers-reduced-motion: reduce)')
for(let j=0;j<17;j++){
 const bar=document.createElement('i')
 bar.style.height=(12+32*Math.sin(j*1.9)**2)+'px'
 bar.style.animationDelay=-j*.17+'s'
 $('#wave').append(bar)
}
document.querySelectorAll('.tabs button').forEach((el,i)=>el.onclick=()=>preview(i))
preview(0)
document.querySelectorAll('.get').forEach(el=>el.onclick=()=>$('dialog').showModal())
function menu(open){
 $('#links').hidden=!open
 $('#menu').setAttribute('aria-expanded',open)
}
document.onclick=e=>menu(!!e.target.closest('#menu') && $('#links').hidden)
document.onkeydown=e=>{if(e.key==='Escape')menu(false)}
document.onpointermove=e=>{
 if(reduced.matches || e.pointerType!=='mouse')return
 const x=e.clientX/innerWidth-.5,y=e.clientY/innerHeight-.5
 $('h1 .bot').style.setProperty('--x',x*18+'%')
 $('h1 .bot').style.setProperty('--y',y*35+'%')

}

function checkMac(){
 const chip=$('#chip').value, os=$('#os').value
 const error=chip==='no'?'This build needs Apple Silicon. Intel Macs aren’t supported.':
 os==='no'?'Update to macOS 15 or later to use this build.':
 !chip || !os?'Select your chip and macOS version to continue.':
 !$('#mic').checked?'Confirm microphone availability to continue.':
 ''
 $('#verdict').textContent=error || 'Your Mac meets the basic requirements.'
 $('#verdict').classList.toggle('ready',!error)
 $('#zip').setAttribute('aria-disabled',String(!!error))
 if(error) $('#zip').removeAttribute('href')
 else $('#zip').href='Nova-preview.zip'
}
$('dialog').addEventListener('change',checkMac)
checkMac()


const movie=$('video')
const chapters=[0, 16, 22, 38, 54, 70, 96]
const sound=$('#sound')
const captions=$('#captions')
function playTour(){
 movie.play().catch(()=>{
  // Some browsers require a user gesture before muted autoplay.
  document.addEventListener('pointerdown',()=>movie.play().catch(()=>{}),{once:true})
 })
}
function playFrom(chapter){
 movie.currentTime=chapters[chapter]
 playTour()
}
sound.onclick=()=>{
 movie.muted=!movie.muted
 playTour()
}
movie.onvolumechange=()=>{
 sound.setAttribute('aria-pressed',String(!movie.muted))
 sound.querySelector('span').textContent=movie.muted?'Sound off':'Sound on'
 $('#speaker').setAttribute('d',movie.muted?'m16 10 5 5m0-5-5 5':'M16 9q3 3 0 6M19 6q6 6 0 12')
}
captions.onclick=()=>{
 const track=movie.textTracks[0]
 track.mode=track.mode==='showing'?'hidden':'showing'
 captions.setAttribute('aria-pressed',String(track.mode==='showing'))
}
playTour()
document.querySelectorAll('[data-part]').forEach(button=>button.onclick=()=>{
 playFrom(Number(button.dataset.part))
 movie.scrollIntoView({block:'center',behavior:reduced.matches?'instant':'smooth'})
})
const progress=$('.timeline')
const clock=$('#elapsed')
const parts=[...document.querySelectorAll('[data-part]')]
let lastSecond=-1, currentPart
function updateProgress(time){
 const duration=movie.duration
 if(!Number.isFinite(duration) || !duration)return
 progress.style.transform='scaleX('+time/duration+')'
 const seconds=Math.floor(time)
 if(lastSecond===seconds)return
 lastSecond=seconds
 const format=s=>Math.floor(s/60)+':'+String(s%60).padStart(2,'0')
 clock.textContent=format(seconds)+' / '+format(Math.round(duration))
 const active=parts.filter(b=>chapters[b.dataset.part]<=time).pop()
 if(active!==currentPart){
  currentPart=active
  parts.forEach(b=>b.setAttribute('aria-pressed',String(b===active)))
 }
}
if(movie.requestVideoFrameCallback){
 const frame=(_,info)=>{
  updateProgress(info.mediaTime)
  movie.requestVideoFrameCallback(frame)
 }
 movie.requestVideoFrameCallback(frame)
}else{
 movie.addEventListener('timeupdate',()=>updateProgress(movie.currentTime))
}
document.querySelectorAll('.chips a').forEach((link,i)=>link.onclick=()=>preview([0,3,4][i]))
