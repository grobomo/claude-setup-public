// #563: swipe deck. One card at a time; the same component serves the
// gsu review and (later) the Verify review (#574). Gestures only pick;
// every gesture also has a 44 px button (wiki/ux-principles.md).
//   up = approve + next, down = back (no change),
//   left = deny (asks why), right = question (asks what).
// Deck.open({cards:[{id,title,line,detail}], answers:{id:{d}},
//   ask(card,d,text)->Promise, show(card,setLine), finish()->Promise,
//   blockers()->[ids], finalText, onClose}).
var Deck=(function(){
 var MIN=40;
 // dir(dx,dy): which way a drag went; "" if too short to count.
 function dir(dx,dy,min){var ax=Math.abs(dx),ay=Math.abs(dy);if(Math.max(ax,ay)<(min||MIN))return"";
  if(ay>=ax)return dy<0?"up":"down";return dx<0?"left":"right"}
 function h(t,c,x){var e=document.createElement(t);if(c)e.className=c;if(x!=null)e.textContent=x;return e}
 var NAME={approve:"Approved",deny:"Denied",question:"Question sent"};
 function open(o){
  var A=o.answers||{},i=0,V=h("div","deckv"),C=h("div","deckc"),B=h("div","deckb"),M=h("p","deckm"),F=null;
  V.setAttribute("role","dialog");V.setAttribute("aria-label","Review");V.id="deckv";
  var X=h("button","deckx","Close");X.type="button";X.onclick=close;
  V.appendChild(X);V.appendChild(C);V.appendChild(M);V.appendChild(B);document.body.appendChild(V);
  document.body.classList.add("deckon");
  function close(){if(V.parentNode)V.parentNode.removeChild(V);document.body.classList.remove("deckon");if(o.onClose)o.onClose()}
  function msg(t){M.textContent=t||""}
  function btn(t,c,f){var b=h("button","deckbtn "+c,t);b.type="button";b.onclick=f;return b}
  function go(n){i=Math.max(0,Math.min(o.cards.length,n));F=null;draw()}
  function save(c,d,text){msg("Saving...");return o.ask(c,d,text).then(function(){A[c.id]={d:d};msg("");go(i+1)},
   function(e){msg("Not saved: "+(e&&e.message||e)+". Try again.")})}
  function act(d){var c=o.cards[i];if(!c||F)return;
   if(d=="approve")save(c,d,"");else form(c,d)}
  function form(c,d){F=d;var q=d=="deny"?"Why did you deny?":"What is your question?",
   t=h("textarea","decktx"),s=btn("Send","deckyes",function(){var v=t.value.trim();if(!v){msg("Write something first.");return}F=null;save(c,d,v)}),
   k=btn("Cancel","decknot",function(){F=null;draw()});
   t.setAttribute("aria-label",q);t.placeholder=q;t.rows=4;
   B.textContent="";C.appendChild(h("p","deckq",q));C.appendChild(t);B.appendChild(s);B.appendChild(k);t.focus()}
  function fin(){var bl=o.blockers?o.blockers():[];
   if(bl.length){msg(bl.length+" step"+(bl.length>1?"s":"")+" not approved: go back and fix, or close.");return}
   msg("Saving...");o.finish().then(function(){msg("");C.textContent="";C.appendChild(h("p","deckq","Plan approved. Now run gsu in the terminal and type yes."));B.textContent="";B.appendChild(btn("Close","deckyes",close))},
    function(e){msg("Not saved: "+(e&&e.message||e))})}
  function draw(){C.textContent="";B.textContent="";msg("");var n=o.cards.length;
   var tag=h("small","deckn",i<n?"Step "+(i+1)+" of "+n:"Last card");C.appendChild(tag);
   if(i>=n){C.appendChild(h("b","","Approve all steps in the gsu plan?"));C.appendChild(h("p","",o.finalText||""));
    B.appendChild(btn("Back","decknot",function(){go(i-1)}));B.appendChild(btn("Approve plan","deckyes",fin));return}
   var c=o.cards[i];C.appendChild(h("b","","#"+c.n+" "+c.title));
   var L=h("p","decksum",c.line||"Summary loading...");C.appendChild(L);
   if(!c.line&&o.show)o.show(c,function(t){c.line=t;if(o.cards[i]===c)L.textContent=t});
   var D=h("details","deckcmd"),S=h("summary","","Exact command");D.appendChild(S);D.appendChild(h("code","",c.cmd));C.appendChild(D);
   if(A[c.id])C.appendChild(h("small","decka","Your answer: "+NAME[A[c.id].d]));
   B.appendChild(btn("Back","decknot",function(){go(i-1)}));
   B.appendChild(btn("Deny","deckdeny",function(){act("deny")}));
   B.appendChild(btn("Question","deckask",function(){act("question")}));
   B.appendChild(btn("Approve","deckyes",function(){act("approve")}))}
  // one finger on the card; touch-action:none in CSS keeps the page still
  var x0=null,y0=0,dx=0,dy=0;
  V.addEventListener("touchstart",function(e){if(e.target.closest("textarea,button,summary,details"))return;x0=e.touches[0].clientX;y0=e.touches[0].clientY;dx=dy=0},{passive:true});
  V.addEventListener("touchmove",function(e){if(x0==null)return;dx=e.touches[0].clientX-x0;dy=e.touches[0].clientY-y0;C.style.transform="translate("+dx/3+"px,"+dy/3+"px)"},{passive:true});
  V.addEventListener("touchend",function(){if(x0==null)return;x0=null;C.style.transform="";var d=dir(dx,dy);if(!d||F)return;
   if(i>=o.cards.length){if(d=="up")fin();else if(d=="down")go(i-1);return}
   if(d=="up")act("approve");else if(d=="down")go(i-1);else act(d=="left"?"deny":"question")});
  draw();
  return{go:go,close:close,index:function(){return i}}}
 return{open:open,dir:dir}})();
