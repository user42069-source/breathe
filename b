<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>Fractal Breath — iOS Lite</title>
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">
<!-- iOS PWA-ish -->
<meta name="apple-mobile-web-app-capable" content="yes">
<meta name="apple-mobile-web-app-title" content="Fractal Breath">
<meta name="apple-mobile-web-app-status-bar-style" content="black-translucent">
<style>
  :root{ --bg:#0b0f14; --ink:#e9f3ff; --mut:#a8bed8; --accent:#7efcff; --accent2:#ff6dfb; }
  html,body{margin:0;height:100%;background:#0b0f14;color:var(--ink);font:400 15px/1.4 -apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,Helvetica,Arial;}
  #app{display:grid;grid-template-rows:auto 1fr auto; height:100%;}
  header,footer{padding:8px 12px;border-bottom:1px solid #101826;}
  footer{border-top:1px solid #101826;border-bottom:none;font-size:11px;color:var(--mut);text-align:center}
  header h1{margin:0;font-size:15px;letter-spacing:.4px;color:#cfe9ff}
  #wrap{position:relative;overflow:hidden}
  canvas{display:block;width:100%;height:100%;background:black;touch-action:none}
  /* minimal control strip (large tap targets) */
  #ctrl{position:absolute;left:0;right:0;bottom:10px;display:flex;gap:8px;justify-content:center;flex-wrap:wrap;pointer-events:auto}
  .btn,.seg{border:1px solid rgba(255,255,255,.1);background:#101826;color:#e7f0ff;border-radius:12px;padding:8px 10px;font-size:13px}
  .seg{display:flex}
  .seg button{all:unset;padding:8px 10px;cursor:pointer}
  .seg button.active{background:linear-gradient(90deg,rgba(126,252,255,.18),rgba(255,109,251,.18));border-radius:10px}
  .switch{display:flex;align-items:center;gap:6px}
  .phase{position:absolute;top:10px;left:50%;transform:translateX(-50%);background:rgba(0,0,0,.35);border:1px solid rgba(255,255,255,.12);padding:6px 10px;border-radius:999px;font-variant:tabular-nums}
  .ring{pointer-events:none;position:absolute;inset:0;display:grid;place-items:center}
  .ring .dot{width:12px;height:12px;border-radius:50%;background:var(--accent);box-shadow:0 0 24px 8px rgba(126,252,255,.45),0 0 36px 12px rgba(255,109,251,.25)}
  .hint{position:absolute;right:8px;bottom:8px;color:var(--mut);font-size:11px;background:rgba(0,0,0,.3);padding:4px 6px;border-radius:8px}
</style>
</head>
<body>
<div id="app">
  <header><h1>Fractal Breath — iOS Lite</h1></header>
  <div id="wrap">
    <canvas id="gl" aria-label="Psychedelic fractal"></canvas>
    <div class="ring"><div class="dot" id="dot"></div></div>
    <div class="phase" id="phase">Ready • 00:00</div>
    <div id="ctrl" aria-label="Controls">
      <div class="seg" role="tablist" aria-label="Fractal">
        <button data-mode="mandel" class="active">Mandelbrot</button>
        <button data-mode="tunnel">Tunnel</button>
      </div>
      <div class="seg" role="tablist" aria-label="Palette">
        <button data-p="neon" class="active">Neon</button>
        <button data-p="sunset">Sunset</button>
        <button data-p="ice">Ice</button>
      </div>
      <div class="seg" role="tablist" aria-label="Breath">
        <button data-b="res">Resonant</button>
        <button data-b="box" class="active">Box</button>
        <button data-b="478">4-7-8</button>
      </div>
      <button id="start" class="btn">Start</button>
      <button id="stop" class="btn">Stop</button>
      <label class="switch"><input id="audio" type="checkbox"> audio</label>
      <label class="switch"><input id="can" type="checkbox"> cannabis mode</label>
      <button id="rng" class="btn">Randomize</button>
    </div>
    <div class="hint">Pinch to zoom • drag to pan</div>
  </div>
  <footer>No medical or legal advice. Use where legal; stop if dizzy.</footer>
</div>

<script>
/* ===== Performance-first defaults for iOS ===== */
const isiOS = /iPad|iPhone|iPod/.test(navigator.userAgent);
const DPR = isiOS ? Math.min(1.25, window.devicePixelRatio || 1) : Math.min(1.75, window.devicePixelRatio || 1);
const canvas = document.getElementById('gl');
const gl = canvas.getContext('webgl', {antialias:false, preserveDrawingBuffer:false, powerPreference:'high-performance'});
if(!gl){ alert('WebGL not available'); }

/* ===== Minimal shaders (fast math, adaptive iterations) ===== */
const vs = `attribute vec2 a; void main(){gl_Position=vec4(a,0.,1.);}`;
const fs = `
precision mediump float;
uniform vec2 r, c;    // resolution, center
uniform float z, t, pal, slices, breath, amp;
uniform int it;
uniform int mode;     // 0 mandel, 1 tunnel
// 3 quick palettes
vec3 palN(float x){
  if(pal<0.33){
    return 0.5+0.5*cos(6.2831*(x+vec3(0.,.33,.67)));   // neon
  } else if(pal<0.66){
    return 0.5+0.5*cos(6.2831*(x*0.9+vec3(.05,.25,.85))) * vec3(1.,.8,.6); // sunset
  } else {
    vec3 q = 0.5+0.5*cos(6.2831*(x*1.4+vec3(.2,.6,.9)));
    return mix(vec3(q.b,q.g,1.0), q, 0.5); // ice
  }
}
void main(){
  vec2 uv = (gl_FragCoord.xy/r)*2.0-1.0;
  uv.x *= r.x/r.y;
  float pulse = (sin(6.2831*(breath-0.25))*0.5+0.5)*amp*0.22;
  float zoom = z*(1.0 - pulse);
  vec2 p = uv/zoom + c;
  float v=0.0;
  if(mode==0){
    // Mandelbrot, smooth escape
    vec2 z0 = vec2(0.), z1;
    float i, m2=0.;
    for(i=0.; i<1500.; i++){
      if(i>=float(it)) break;
      z1 = vec2(z0.x*z0.x - z0.y*z0.y, 2.0*z0.x*z0.y) + p;
      z0 = z1;
      m2 = dot(z0,z0);
      if(m2>4.0) break;
    }
    float nu = i - log2(log2(m2)+1.0) + 2.0;
    v = nu/max(1.0,float(it));
  } else {
    // Tunnel (polar + slices) — uses Mandelbrot color field
    float ang = atan(uv.y, uv.x);
    float sl = max(slices, 3.0);
    ang = mod(abs(ang), 6.2831/sl);
    vec2 q = vec2(cos(ang), sin(ang))*length(uv);
    q *= 1.0 + 0.28*sin(t*0.35) + 0.12*sin(t*1.5 + length(uv)*9.0);
    vec2 z0 = vec2(0.), z1;
    float i, m2=0.;
    vec2 pp = q/zoom + c;
    for(i=0.; i<1200.; i++){
      if(i>=float(it)) break;
      z1 = vec2(z0.x*z0.x - z0.y*z0.y, 2.0*z0.x*z0.y) + pp;
      z0 = z1; m2=dot(z0,z0); if(m2>4.0) break;
    }
    float nu = i - log2(log2(m2)+1.0) + 2.0;
    v = nu/max(1.0,float(it)) + length(uv)*0.6;
  }
  vec3 col = palN(v + t*0.25);
  gl_FragColor = vec4(clamp(col,0.0,1.0),1.0);
}`;
function sh(type, src){ const s=gl.createShader(type); gl.shaderSource(s,src); gl.compileShader(s); if(!gl.getShaderParameter(s,gl.COMPILE_STATUS)) console.error(gl.getShaderInfoLog(s)); return s; }
const pg = gl.createProgram();
gl.attachShader(pg, sh(gl.VERTEX_SHADER,vs));
gl.attachShader(pg, sh(gl.FRAGMENT_SHADER,fs));
gl.linkProgram(pg);
gl.useProgram(pg);
const vb = gl.createBuffer();
gl.bindBuffer(gl.ARRAY_BUFFER, vb);
gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1,-1, 1,-1, -1,1, 1,1]), gl.STATIC_DRAW);
const a = gl.getAttribLocation(pg,'a'); gl.enableVertexAttribArray(a); gl.vertexAttribPointer(a,2,gl.FLOAT,false,0,0);
const U = k => gl.getUniformLocation(pg,k);

/* ===== State ===== */
const S = {
  mode:0, // 0 mandel, 1 tunnel
  it: 280, itMin:120, itMax:700,
  cx:-0.5, cy:0.0, z:1.0,
  pal:0.0, slices:8.0,
  breath:0.0, amp:0.55,
  autoplay:true
};
let lastRAF=0, fpsAcc=0, fpsN=0;

/* ===== Resize ===== */
function size(){
  const w = canvas.clientWidth || window.innerWidth;
  const h = canvas.clientHeight || (window.innerHeight - 88);
  canvas.width = Math.floor(w*DPR);
  canvas.height = Math.floor(h*DPR);
  gl.viewport(0,0,canvas.width,canvas.height);
}
new ResizeObserver(size).observe(canvas);
size();

/* ===== Uniform setters ===== */
function sync(t){
  gl.uniform2f(U('r'), canvas.width, canvas.height);
  gl.uniform1f(U('t'), t);
  gl.uniform2f(U('c'), S.cx, S.cy);
  gl.uniform1f(U('z'), S.z);
  gl.uniform1f(U('pal'), S.pal);
  gl.uniform1f(U('slices'), S.slices);
  gl.uniform1f(U('breath'), S.breath);
  gl.uniform1f(U('amp'), S.amp);
  gl.uniform1i(U('it'), S.it|0);
  gl.uniform1i(U('mode'), S.mode|0);
}

/* ===== Input: pan + pinch ===== */
let dragging=false, last={x:0,y:0}, startDist=0, startZ=1;
canvas.addEventListener('touchstart', e=>{
  if(e.touches.length===1){ dragging=true; last.x=e.touches[0].clientX; last.y=e.touches[0].clientY; }
  else if(e.touches.length===2){
    const dx=e.touches[0].clientX-e.touches[1].clientX;
    const dy=e.touches[0].clientY-e.touches[1].clientY;
    startDist=Math.hypot(dx,dy); startZ=S.z;
  }
},{passive:true});
canvas.addEventListener('touchmove', e=>{
  if(e.touches.length===1 && dragging){
    const dpr = DPR, h=canvas.height;
    const dx=(e.touches[0].clientX-last.x)*2/h;
    const dy=(e.touches[0].clientY-last.y)*2/h;
    S.cx -= dx/S.z; S.cy += dy/S.z;
    last.x=e.touches[0].clientX; last.y=e.touches[0].clientY;
  } else if(e.touches.length===2 && startDist>0){
    const dx=e.touches[0].clientX-e.touches[1].clientX;
    const dy=e.touches[0].clientY-e.touches[1].clientY;
    const dist=Math.hypot(dx,dy);
    const factor=Math.pow(1.02,(dist-startDist)/2);
    S.z = Math.max(0.5, Math.min(300, startZ*factor));
  }
},{passive:true});
window.addEventListener('touchend', ()=>{ dragging=false; startDist=0; }, {passive:true});

/* ===== Mouse wheel (iPad trackpad / desktop) ===== */
canvas.addEventListener('wheel', e=>{
  e.preventDefault();
  const f = Math.pow(1.1, -e.deltaY/100);
  S.z = Math.max(0.5, Math.min(300, S.z*f));
},{passive:false});

/* ===== Breathing coach (minimal, adaptive) ===== */
const phaseEl = document.getElementById('phase');
const dot = document.getElementById('dot');
let phIdx=3, phDur=[4,4,4,4], phName=['Inhale','Hold','Exhale','Hold'];
let tStart=0, endAt=0, running=false, cannabis=false, audio=false, audioCtx=null;
function setPreset(name){
  if(name==='res') phDur=[5,0,5,0];
  else if(name==='478') phDur=[4,7,8,0];
  else phDur=[4,4,4,4];
}
function play(freq=432,ms=120){
  if(!audio) return;
  audioCtx = audioCtx || new (window.AudioContext||window.webkitAudioContext)();
  const o=audioCtx.createOscillator(), g=audioCtx.createGain();
  o.type='sine'; o.frequency.value=freq; g.gain.value=0.0001;
  o.connect(g).connect(audioCtx.destination); o.start();
  g.gain.exponentialRampToValueAtTime(0.12,audioCtx.currentTime+0.02);
  g.gain.exponentialRampToValueAtTime(0.0001,audioCtx.currentTime + ms/1000);
  o.stop(audioCtx.currentTime + ms/1000 + 0.02);
}
function nextPhase(now){
  phIdx=(phIdx+1)%4;
  let d=phDur[phIdx];
  if(cannabis && phIdx===0){ d = Math.min(20, Math.round(d*1.25)); }   // longer inhale
  if(cannabis && phIdx===2){ d = Math.min(24, Math.round(d*1.10)); }   // gentler exhale
  tStart=now; step(d);
  if(phIdx===0) play(528,140); else if(phIdx===1) play(440,110); else if(phIdx===2) play(396,140); else play(392,90);
}
function step(dur){
  const total = phDur.reduce((a,b)=>a+b,0)||1;
  const before = phDur.slice(0,phIdx).reduce((a,b)=>a+b,0);
  function tick(now){
    if(!running) return;
    if(endAt && now>=endAt){ running=false; phaseEl.textContent='Done'; return; }
    const p = Math.min(1,(now - tStart)/1000/dur);
    S.breath = (before + p*dur)/total;
    // dot & phase text
    let scale = 1;
    if(phIdx===0) scale = 1 + S.amp*0.24*p;
    else if(phIdx===1) scale = 1 + S.amp*0.24;
    else if(phIdx===2) scale = 1 + S.amp*0.24*(1-p);
    dot.parentElement.style.transform = `scale(${scale})`;
    const left = endAt ? Math.max(0, Math.round((endAt-now)/1000)) : 0;
    const mm = String(Math.floor(left/60)).padStart(2,'0'), ss = String(left%60).padStart(2,'0');
    phaseEl.textContent = phName[phIdx] + ' • ' + (endAt?`${mm}:${ss}`:'∞');
    if(p>=1){ nextPhase(now); return; }
    requestAnimationFrame(tick);
  }
  requestAnimationFrame(tick);
}
document.getElementById('start').onclick = ()=>{
  running=true; phIdx=3; endAt = 10*60*1000 + performance.now(); // default 10m
  nextPhase(performance.now());
};
document.getElementById('stop').onclick = ()=>{ running=false; phaseEl.textContent='Paused'; dot.parentElement.style.transform='scale(1)'; };

/* ===== Control strip ===== */
document.querySelectorAll('[data-mode]').forEach(b=>b.onclick=()=>{ 
  document.querySelectorAll('[data-mode]').forEach(x=>x.classList.toggle('active',x===b));
  S.mode = b.dataset.mode==='tunnel'?1:0; 
});
document.querySelectorAll('[data-p]').forEach(b=>b.onclick=()=>{
  document.querySelectorAll('[data-p]').forEach(x=>x.classList.toggle('active',x===b));
  S.pal = b.dataset.p==='sunset'?0.5 : b.dataset.p==='ice'?0.9 : 0.0;
});
document.querySelectorAll('[data-b]').forEach(b=>b.onclick=()=>{
  document.querySelectorAll('[data-b]').forEach(x=>x.classList.toggle('active',x===b));
  setPreset(b.dataset.b);
});
document.getElementById('rng').onclick=()=>{
  // quick color/slice shuffle
  S.pal = Math.random();
  S.slices = Math.floor(4 + Math.random()*12);
  document.querySelectorAll('[data-p]').forEach(x=>x.classList.remove('active'));
};
document.getElementById('audio').onchange = e=> audio=e.target.checked;
document.getElementById('can').onchange = e=> cannabis=e.target.checked;

/* ===== Render (adaptive iterations to hold ~60fps) ===== */
let lastT=performance.now();
function loop(now){
  const dt=now-lastT; lastT=now;
  const t=now/1000;
  // fps estimator + auto-throttle iterations
  const fps = 1000/dt;
  fpsAcc+=fps; fpsN++;
  if(fpsN>20){
    const avg=fpsAcc/fpsN;
    if(avg<52) S.it = Math.max(S.itMin, Math.round(S.it*0.88));
    else if(avg>62) S.it = Math.min(S.itMax, S.it+10);
    fpsAcc=0; fpsN=0;
  }
  sync(t);
  gl.drawArrays(gl.TRIANGLE_STRIP,0,4);
  requestAnimationFrame(loop);
}
requestAnimationFrame(loop);

/* ===== Keyboard (Bluetooth) ===== */
window.addEventListener('keydown', e=>{
  if(e.key===' '){ e.preventDefault(); if(running) document.getElementById('stop').click(); else document.getElementById('start').click(); }
  if(e.key==='Escape'){ document.getElementById('stop').click(); }
});
</script>
</body>
</html>
