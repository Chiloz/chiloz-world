/* Chiloz World loading screen (classic script, runs before main.js).
   Public API: ChilozLoader.set(0..1), .label(text), .done(), .fail(msg), .options({autoEnter:true|false}).
   In the game it needs no calls at all: main.js already writes its progress to #loadBar (transform: scaleX) and its step name to #loadLabel,
   and hud.ready() adds the class "done" to #loading. This script watches those three things, eases a big progress bar towards the real value,
   and fades itself out once the bar has really reached 100%. Without the game (loader preview) it simulates progress. */
(function(){
  var $=function(i){return document.getElementById(i)};
  var root=$('loading'),fill=$('ldFill'),pct=$('ldPct'),msg=$('ldMsg'),tipEl=$('ldTip'),track=$('ldTrack'),enter=$('ldEnter'),bg=$('ldBg');
  if(!root||!fill)return;
  root.classList.add('ld-live');                       /* tells the stylesheet that this script is in charge of hiding the screen */
  var MSGS=[[0,'Loading World…'],[15,'Loading environments…'],[40,'Building KOPALA City…'],[60,'Waking up the residents…'],[80,'Setting up the sky…'],[92,'Almost ready…']];
  var TIPS=['Make friends, explore together and enjoy the adventure!','Press E near a resident to chat with them.','Visit the JOKACHI Tower and look out over KOPALA City.','Press P to jump to the park and lake.','Follow the river up to the waterfalls on the mountain.','Add Chiloz World to your Home Screen to play offline.','Press F to wave at friends you meet online.','Collect coins and finish errands in the Kopala Journal (Q).'];
  var target=0,shown=0,finished=false,failed=false,lastMsg='',tipI=0,hidden=false,gameLabel='';
  var opts={autoEnter:true};
  var reduce=matchMedia('(prefers-reduced-motion: reduce)').matches;
  var timers=[];

  function loaded(){root.classList.add('ld-loaded')}
  if(bg){ if(bg.complete&&bg.naturalWidth)loaded(); else{bg.addEventListener('load',loaded);bg.addEventListener('error',loaded)} }
  timers.push(setTimeout(loaded,2500));

  function setMsg(t){ if(t===lastMsg)return; lastMsg=t; msg.classList.add('ld-sw'); timers.push(setTimeout(function(){msg.textContent=t;msg.classList.remove('ld-sw')},180)); }
  function msgFor(p){var m=MSGS[0][1];for(var i=0;i<MSGS.length;i++)if(p>=MSGS[i][0])m=MSGS[i][1];return m}
  function render(p){
    var v=Math.floor(p);
    fill.style.width=p+'%'; pct.textContent=v+'%'; track.setAttribute('aria-valuenow',v);
    if(!failed&&!finished)setMsg(gameLabel||msgFor(p));
  }
  /* the shown value eases towards the real one, never passes it, and never reaches 100 before done() */
  function tick(){
    if(hidden)return;
    var cap=finished?100:Math.min(target,99);
    if(shown<cap)shown=Math.min(cap,shown+Math.max(.15,(cap-shown)*.12));
    render(shown);
    if(finished&&shown>=99.95){render(100);ready();return}
    requestAnimationFrame(tick);
  }
  function ready(){
    setMsg('Welcome to Chiloz World!');
    if(opts.autoEnter){timers.push(setTimeout(hide,700));return}
    root.classList.add('ld-ready');enter.hidden=false;
  }
  function hide(){
    hidden=true;root.classList.add('ld-out');
    timers.push(setTimeout(function(){
      root.style.display='none';
      /* free the big picture and the canvas, but keep #loading, #loadBar and #loadLabel in place: other code looks them up */
      [].slice.call(root.children).forEach(function(c){ if(c.id!=='loadBar'&&c.id!=='loadLabel')root.removeChild(c); });
      timers.forEach(clearTimeout);clearInterval(tipTimer);
      document.dispatchEvent(new CustomEvent('chiloz:loader-hidden'));
    },950));
  }
  enter.addEventListener('click',hide);

  var tipTimer=setInterval(function(){
    if(finished||document.hidden||hidden)return;
    var t=document.querySelector('#loading .ld-tip');if(!t)return;t.classList.add('ld-sw');
    setTimeout(function(){tipI=(tipI+1)%TIPS.length;tipEl.textContent='Tip: '+TIPS[tipI];t.classList.remove('ld-sw')},450);
  },5000);
  tipEl.textContent='Tip: '+TIPS[tipI];

  function clean(t){t=String(t||'').replace(/\s+/g,' ').trim();return t&&!/[.…!?]$/.test(t)?t+'…':t}
  window.ChilozLoader={
    set:function(f){ if(failed)return; target=Math.max(target,Math.min(1,f)*100); },
    label:function(t){ if(!failed&&t)gameLabel=clean(t); },
    done:function(){finished=true;target=100},
    fail:function(t){failed=true;setMsg(t||'Something went wrong. Please reload.')},
    options:function(o){for(var k in o)opts[k]=o[k]}
  };

  /* ---- hook the game: its progress bar, its step names and its "done" class ---- */
  var gb=$('loadBar'),gl=$('loadLabel');
  if(gb){
    new MutationObserver(function(){var m=/scaleX\(([\d.]+)\)/.exec(gb.style.transform||'');if(m)ChilozLoader.set(parseFloat(m[1]))}).observe(gb,{attributes:true,attributeFilter:['style']});
  }
  if(gl){
    var readLabel=function(){var t=gl.textContent;if(/could not start|turned off|WebGL/i.test(t)){ChilozLoader.fail(t.trim());return}ChilozLoader.label(t)};
    new MutationObserver(readLabel).observe(gl,{childList:true,characterData:true,subtree:true});
    readLabel();
  }
  new MutationObserver(function(){if(root.classList.contains('done'))ChilozLoader.done()}).observe(root,{attributes:true,attributeFilter:['class']});
  if(root.classList.contains('done'))ChilozLoader.done();

  /* ---- standalone preview only (no game on the page): clearly simulated ---- */
  var q=location.search,demo=/[?&]demo=1/.test(q)||(!gb&&!/[?&]demo=0/.test(q));
  if(demo){
    var start=performance.now();
    var iv=setInterval(function(){
      var t=(performance.now()-start)/1000,p=Math.min(1,t/(reduce?4:11));
      ChilozLoader.set(p<1?Math.min(p,p*(1+Math.sin(t*2)*.02)):1);
      if(p>=1){clearInterval(iv);ChilozLoader.done()}
    },120);
  }
  requestAnimationFrame(tick);

  /* ---- decoration: water sparkles ---- */
  (function(){
    var host=$('ldSparkles'); if(!host||reduce)return;
    for(var i=0;i<14;i++){
      var s=document.createElement('i'),sz=4+Math.random()*9;
      s.style.cssText='left:'+(Math.random()*92).toFixed(1)+'%;top:'+(Math.random()*100).toFixed(1)+'%;--s:'+sz.toFixed(1)+'px;--t:'+(1.6+Math.random()*2.4).toFixed(2)+'s;--dl:'+(-Math.random()*4).toFixed(2)+'s';
      host.appendChild(s);
    }
  })();

  /* ---- decoration: floating golden motes (light on purpose, ~30 fps, stops when hidden) ---- */
  (function(){
    var cv=$('ldMotes'); if(!cv||reduce)return;
    var ctx=cv.getContext('2d'),W=0,H=0,dpr=Math.min(window.devicePixelRatio||1,1.5),M=[],small=Math.min(innerWidth,innerHeight)<500,N=small?18:40;
    function size(){W=cv.clientWidth;H=cv.clientHeight;cv.width=W*dpr;cv.height=H*dpr;ctx.setTransform(dpr,0,0,dpr,0,0)}
    function mote(init){return{x:Math.random()*W,y:init?Math.random()*H:H+10,r:.8+Math.random()*2.2,v:.15+Math.random()*.45,a:Math.random()*6.28,s:.4+Math.random()*1.1,o:.25+Math.random()*.55}}
    size();for(var i=0;i<N;i++)M.push(mote(true));
    addEventListener('resize',size);
    var last=0;
    function frame(t){
      if(hidden){removeEventListener('resize',size);return}
      requestAnimationFrame(frame);
      if(document.hidden||t-last<33)return; last=t;
      ctx.clearRect(0,0,W,H);
      for(var i=0;i<M.length;i++){
        var m=M[i];m.y-=m.v;m.a+=.012*m.s;m.x+=Math.sin(m.a)*.35;
        if(m.y<-10)M[i]=m=mote(false);
        var tw=.6+.4*Math.sin(m.a*3),g=ctx.createRadialGradient(m.x,m.y,0,m.x,m.y,m.r*4);
        g.addColorStop(0,'rgba(255,240,180,'+(m.o*tw)+')');g.addColorStop(1,'rgba(255,220,120,0)');
        ctx.fillStyle=g;ctx.beginPath();ctx.arc(m.x,m.y,m.r*4,0,6.283);ctx.fill();
      }
    }
    requestAnimationFrame(frame);
  })();

  /* ---- decoration: pointer parallax (mouse/trackpad only) ---- */
  if(!reduce&&matchMedia('(hover:hover) and (pointer:fine)').matches){
    var pars=[].slice.call(root.querySelectorAll('.ld-par')),raf=0;
    var onMove=function(e){
      if(hidden){removeEventListener('pointermove',onMove);return}
      var px=e.clientX/innerWidth-.5,py=e.clientY/innerHeight-.5;
      if(raf)return;raf=requestAnimationFrame(function(){raf=0;
        pars.forEach(function(el){var d=+el.dataset.d||0;el.style.transform='translate3d('+(-px*d).toFixed(2)+'px,'+(-py*d*.6).toFixed(2)+'px,0)'});
      });
    };
    addEventListener('pointermove',onMove,{passive:true});
  }
})();
