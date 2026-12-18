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
  ['Nova, show chats.', 'Return to your conversations without opening a story.', 'Chats','Alex','I’ll be there in ten.','Back to chats']]}
]
let current=0
function preview(i,step=0){
 current=i
 const {color,app,steps}=examples[i]
 const [phrase,result,label,title,note,status]=steps[step]
 $('#needs').textContent=['Use a visible chat or dictate a phone number.','Voice and video calls require an available call button.','WhatsApp controls which updates are available.'][i]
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
for(const selector of ['.chips a','.tabs button']) document.querySelectorAll(selector).forEach((el,i)=>el.onclick=()=>preview(i))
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
 $('.scene img').style.transform='translate('+x*4+'%,'+y*5+'%)'
}

function checkMac(){
 const chip=$('#chip').value, os=$('#os').value
 const error=chip==='no'?'This build needs Apple Silicon. Intel Macs aren’t supported.':
 os==='no'?'Update to macOS 15 or later to use this build.':
 !chip || !os?'Select your chip and macOS version to continue.':
 !$('#mic').checked?'Confirm microphone availability to continue.':
 !$('#wa').checked?'Link WhatsApp for Mac to continue.':''
 $('#verdict').textContent=error || 'Your Mac meets the basic requirements.'
 $('#verdict').classList.toggle('ready',!error)
 $('#zip').setAttribute('aria-disabled',String(!!error))
 if(error) $('#zip').removeAttribute('href')
 else $('#zip').href='Nova-preview.zip'
}
$('dialog').addEventListener('change',checkMac)
checkMac()
