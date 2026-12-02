/* Canvas2D back end for the small NanoVG subset used by the shared game renderer. */
function springRenderer(canvas, images) {
    const targets = new Map();
    const source = new Map();
    const handles = new Map();
    let next = 1;
    function target(element) {
        const id = next++;
        const ctx = element.getContext("2d", {alpha: true});
        targets.set(id, ctx);
        source.set(id, element);
        return id;
    }
    target(canvas);
    for (const [name, image] of images) {
        const id = next++;
        handles.set(name, id);
        source.set(id, image);
    }
    const ctx = (id) => targets.get(id);
    const tintCache = new Map();
    function tinted(id, color) {
        const key = id + color;
        if (tintCache.has(key)) return tintCache.get(key);
        const img = source.get(id);
        const result = document.createElement("canvas");
        result.width = img.width; result.height = img.height;
        const g = result.getContext("2d");
        g.drawImage(img, 0, 0); g.globalCompositeOperation = "multiply";
        g.fillStyle = color; g.fillRect(0, 0, result.width, result.height);
        g.globalCompositeOperation = "destination-in"; g.drawImage(img, 0, 0);
        tintCache.set(key, result);
        return result;
    }
    function pattern(v,x,y,w,h,angle,id,alpha,tint) {
        const c = ctx(v);
        const img = tint ? tinted(id,tint) : source.get(id);
        let patterns = c.springPatterns;
        if (!patterns) c.springPatterns = patterns = new Map();
        const key = tint ? id+tint : id;
        let p = patterns.get(key);
        if (!p) { p = c.createPattern(img,"no-repeat"); patterns.set(key,p); }
        const transform = new DOMMatrix([w/img.width,0,0,h/img.height,x,y]);
        if (angle) transform.rotateSelf(angle*180/Math.PI);
        p.setTransform(transform); c.springPaint = p; c.springOpacity = alpha;
        return 1;
    }
    function gradient(v,g,from,to) {
        g.addColorStop(0,from); g.addColorStop(1,to);
        ctx(v).springPaint = g; ctx(v).springOpacity = 1;
        return 1;
    }
    const api = {
        springCanvas(size) {
            const element = document.createElement("canvas");
            element.width = size; element.height = size;
            return target(element);
        },
        springFreeCanvas(id) { targets.delete(id); source.delete(id); },
        // A CanvasPattern snapshots its source. Sample the live map surface for every composite.
        springDrawCanvas(v,id,x,y,w,h) { ctx(v).drawImage(source.get(id),x,y,w,h); },
        nvgCreateImage: (v,name) => handles.get(name) || -1,
        nvgBeginFrame(v) { ctx(v).setTransform(1,0,0,1,0,0); },
        nvgFillColor(v,color) { const c=ctx(v); c.fillStyle=color; c.fillOpacity=1; },
        nvgStrokeColor(v,color) { ctx(v).strokeStyle=color; },
        nvgStrokeWidth(v,width) { ctx(v).lineWidth=width; },
        nvgLineCap(v) { ctx(v).lineCap="round"; },
        nvgLineJoin(v) { ctx(v).lineJoin="round"; },
        nvgGlobalAlpha(v,alpha) { ctx(v).globalAlpha=alpha; },
        nvgGlobalCompositeOperation(v,op) { ctx(v).globalCompositeOperation=op===1?"copy":"source-over"; },
        nvgCircle(v,x,y,r) { const c=ctx(v); c.moveTo(x+r,y); c.arc(x,y,r,0,Math.PI*2); },
        nvgEllipse(v,x,y,rx,ry) { ctx(v).ellipse(x,y,Math.max(0,rx),Math.max(0,ry),0,0,Math.PI*2); },
        nvgArc(v,x,y,r,a,b) { ctx(v).arc(x,y,r,a,b,false); },
        nvgRoundedRect(v,x,y,w,h,r) { ctx(v).roundRect(x,y,w,h,Math.max(0,r)); },
        nvgIntersectScissor(v,x,y,w,h) { const c=ctx(v); c.beginPath(); c.rect(x,y,w,h); c.clip(); },
        nvgLinearGradient(v,x,y,tx,ty,a,b) { return gradient(v,ctx(v).createLinearGradient(x,y,tx,ty),a,b); },
        nvgRadialGradient(v,x,y,inner,outer,a,b) { return gradient(v,ctx(v).createRadialGradient(x,y,inner,x,y,outer),a,b); },
        nvgImagePattern: (v,x,y,w,h,a,id,opacity) => pattern(v,x,y,w,h,a,id,opacity),
        nvgImagePatternTinted: (v,x,y,w,h,a,id,col) => pattern(v,x,y,w,h,a,id,1,col),
        nvgFillPaint(v) { const c=ctx(v); c.fillStyle=c.springPaint; c.fillOpacity=c.springOpacity; },
        nvgFill(v) {
            const c=ctx(v);const previous=c.globalAlpha;
            if (c.fillOpacity<1) c.globalAlpha=previous*c.fillOpacity;
            c.fill(); c.globalAlpha=previous;
        },
        nvgFontSize(v,size) { ctx(v).font=size+'px "Microsoft YaHei", "PingFang SC", sans-serif'; },
        nvgTextAlign(v,align) {
            const c=ctx(v); c.textAlign=align&4?"right":align&2?"center":"left"; c.textBaseline="middle";
        },
        nvgText(v,x,y,text) { ctx(v).fillText(text,x,y); }
    };
    for (const [name,operation] of Object.entries({
        nvgSave:"save", nvgRestore:"restore", nvgTranslate:"translate", nvgScale:"scale",
        nvgBeginPath:"beginPath", nvgClosePath:"closePath", nvgMoveTo:"moveTo", nvgLineTo:"lineTo",
        nvgQuadTo:"quadraticCurveTo", nvgBezierTo:"bezierCurveTo", nvgRect:"rect", nvgStroke:"stroke"
    })) {
        api[name]=(v,...args)=>{ ctx(v)[operation](...args); };
    }
    return api;
}
