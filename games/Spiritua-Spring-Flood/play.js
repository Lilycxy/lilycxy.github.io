(async function () {
    const canvas=document.getElementById("map");
    const status=document.getElementById("status");
    const paths=["p0_shale.jpg","p0_meadow.jpg","p0_heart.png","p0_stele.png","p0_grove.png","p1_ecosystem.png","p2_waterworks.png"];
    let context,master,muted=false;
    function unlock() {
        if (!context) {
            const Audio=window.AudioContext || window.webkitAudioContext;
            if (!Audio) return;
            context=new Audio(); master=context.createGain(); master.connect(context.destination);
            master.gain.value=muted?0:.7;
        }
        if (context.state==="suspended") context.resume().catch(()=>{});
    }
    function tone(startHz,endHz,seconds,offset,volume,noise) {
        if (!context || muted || context.state!=="running") return;
        const at=context.currentTime+offset, end=at+seconds;
        const gain=context.createGain();
        gain.gain.setValueAtTime(.00001,at);
        gain.gain.exponentialRampToValueAtTime(volume,at+.008);
        gain.gain.exponentialRampToValueAtTime(.0001,end);
        gain.connect(master);
        let voice,filter;
        if (noise) {
            const frames=Math.ceil(context.sampleRate*seconds);
            const buffer=context.createBuffer(1,frames,context.sampleRate);
            const data=buffer.getChannelData(0);
            for(let i=0;i<frames;i++) data[i]=Math.random()*2-1;
            voice=context.createBufferSource();voice.buffer=buffer;
            filter=context.createBiquadFilter();filter.type="lowpass";filter.frequency.value=720;
            voice.connect(filter);filter.connect(gain);
        } else {
            voice=context.createOscillator();voice.type="sine";
            voice.frequency.setValueAtTime(startHz,at);voice.frequency.linearRampToValueAtTime(endHz,end);
            voice.connect(gain);
        }
        voice.onended=()=>{voice.disconnect();gain.disconnect();if(filter) filter.disconnect();};
        voice.start(at);voice.stop(end);
    }
    try {
        const images=await Promise.all(paths.map(async name=>{
            const img=new Image();img.src="./assets/image/"+name;await img.decode();return ["image/"+name,img];
        }));
        const factory=new wasmoon.LuaFactory(window.springLuaBinary);
        const lua=await factory.createEngine();
        const host=springRenderer(canvas,images);
        const api={
            ...host,
            springRead(key) { try { return localStorage.getItem(key)??undefined; } catch { return undefined; } },
            springWrite(key,raw) { try { localStorage.setItem(key,raw); return true; } catch { return false; } },
            springRemove(key) { try { localStorage.removeItem(key); } catch {} },
            springMute(flag) { muted=flag; if (master) master.gain.setTargetAtTime(flag?0:.7,context.currentTime,.012); },
            springTone:tone
        };
        for(const [k,fn] of Object.entries(api)) lua.global.set(k,fn);
        await lua.doString(window.springLuaSource);
        const step=lua.global.get("waterFrame"), pointer=lua.global.get("waterPointer");
        const wheel=lua.global.get("waterWheel"), save=lua.global.get("waterSave"), insets=lua.global.get("waterInsets");
        const c=canvas.getContext("2d");let w=0,h=0,dpr=0,last=performance.now();
        function resize() {
            const ww=canvas.clientWidth, hh=canvas.clientHeight, ratio=Math.min(devicePixelRatio||1,2);
            if(ww===w && hh===h && ratio===dpr) return;
            w=ww;h=hh;dpr=ratio;canvas.width=Math.round(w*dpr);canvas.height=Math.round(h*dpr);
            const s=getComputedStyle(document.getElementById("insets"));
            insets(parseFloat(s.paddingLeft),parseFloat(s.paddingRight),parseFloat(s.paddingTop),parseFloat(s.paddingBottom));
        }
        function draw(now) {
            try {
                resize();c.setTransform(dpr,0,0,dpr,0,0);c.clearRect(0,0,w,h);
                step(Math.max(0,(now-last)/1000),w,h);last=now;
                status.hidden=true;requestAnimationFrame(draw);
            } catch(error) { status.hidden=false;status.textContent="游戏绘制中断，请刷新续玩。";console.error(error); }
        }
        for(const type of ["down","move","up","cancel"]) {
            canvas.addEventListener("pointer"+type,event=>{
                if(type==="down") { unlock();canvas.setPointerCapture(event.pointerId); }
                pointer(type,event.pointerId,event.clientX,event.clientY,event.pointerType,event.button);
                if(type==="up" && canvas.hasPointerCapture(event.pointerId)) canvas.releasePointerCapture(event.pointerId);
            });
        }
        canvas.addEventListener("pointerleave",e=>{if(!e.buttons) pointer("move",e.pointerId,-1,-1,e.pointerType,0);});
        canvas.addEventListener("wheel",e=>{ e.preventDefault();wheel(e.clientX,e.clientY,Math.max(-4,Math.min(4,-e.deltaY/75))); },{passive:false});
        canvas.addEventListener("contextmenu",e=>e.preventDefault());
        window.addEventListener("pagehide",save);
        document.addEventListener("visibilitychange",()=>{if(document.hidden) save();});
        requestAnimationFrame(draw);
    } catch(error) { status.textContent="灵泉未能载入，请刷新重试。";console.error(error); }
})();
