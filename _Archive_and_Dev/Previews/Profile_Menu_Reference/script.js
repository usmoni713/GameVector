// 3. каждая буква — отдельный слой
document.querySelectorAll("[data-split]").forEach(function(el){
 var out=document.createDocumentFragment();
 el.childNodes.forEach(function(n){
  if(n.nodeType===3){n.textContent.split("").forEach(function(c){
   if(c===" "){out.appendChild(document.createTextNode(" "))}
   else{var s=document.createElement("span");s.className="mv";s.textContent=c;out.appendChild(s)}})}
  else out.appendChild(n.cloneNode(true))});
 el.innerHTML="";el.appendChild(out);
 el.querySelectorAll(".big").forEach(function(b){b.classList.add("mv")});
});
// 4. перетаскивание
var all=[].slice.call(document.querySelectorAll(".mv,.blk"));
var edit=false,cur=null,sx,sy,ox,oy;
function pos(e){return e.dataset.x?[+e.dataset.x,+e.dataset.y]:[0,0]}
function put(e,x,y){e.dataset.x=x;e.dataset.y=y;e.style.transform="translate("+x+"px,"+y+"px)"}
document.addEventListener("pointerdown",function(ev){
 if(!edit||ev.target.closest(".tools"))return;
 var t=ev.target.closest(".mv,.blk");if(!t||t.id==="stage")return;
 if(ev.shiftKey){t=ev.target.closest(".blk")||t;if(t.classList.contains("mv")&&t.closest(".blk"))t=t.closest(".blk")}
 cur=t;var p=pos(t);ox=p[0];oy=p[1];sx=ev.clientX;sy=ev.clientY;t.classList.add("drag");ev.preventDefault()});
document.addEventListener("pointermove",function(ev){if(cur)put(cur,ox+ev.clientX-sx,oy+ev.clientY-sy)});
document.addEventListener("pointerup",function(){if(cur){cur.classList.remove("drag");cur=null}});
document.getElementById("tEdit").onclick=function(){edit=!edit;document.body.classList.toggle("edit",edit);this.classList.toggle("on",edit)};
document.getElementById("tReset").onclick=function(){all.forEach(function(e){delete e.dataset.x;delete e.dataset.y;e.style.transform=""});try{localStorage.removeItem("pxmenu")}catch(e){}};
document.getElementById("tSave").onclick=function(){try{localStorage.setItem("pxmenu",JSON.stringify(all.map(pos)));this.textContent="СОХРАНЕНО ✓";var b=this;setTimeout(function(){b.textContent="СОХРАНИТЬ"},1200)}catch(e){}};
try{var sv=JSON.parse(localStorage.getItem("pxmenu")||"null");if(sv&&sv.length===all.length)sv.forEach(function(p,i){if(p[0]||p[1])put(all[i],p[0],p[1])})}catch(e){}
