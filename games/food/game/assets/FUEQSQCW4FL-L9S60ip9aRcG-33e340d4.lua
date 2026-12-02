local C = require("Game.Config")
local S = require("Game.Simulation")
local Animals = require("Game.Art.Animals")
local Icons = require("Game.Art.Icons")
local Pixel = require("Game.Art.Pixel")

local Map = {}
local palette = Pixel.palette

local foliage = Pixel.stamp({
    ".....ddd.....", "...ddgggdd...", "..dgghhhggd..", "..dghhhlgggd.",
    ".dghhhhggggd.", "dghhhgggggssd", "dghgggghggssd", ".dgggghggssd.",
    "..ddgssssdd..", "....ddbdd....", ".....bwb.....", "....bbwwb....",
}, { d = palette.deep, g = palette.grass, h = palette.meadow, l = palette.mint, s = palette.moss, b = palette.wood, w = palette.bark })

local rock = Pixel.stamp({
    "....kkk....", "..kkhhskk..", ".khhhhsfsk.", "khhhffsfssk",
    "kfffffssssk", ".kksssssssk", "...kkkkkkk.",
}, { k = palette.ink, h = { 189, 194, 153 }, f = { 143, 156, 135 }, s = { 100, 121, 111 } })
local banner = Pixel.stamp({
    "..kk........", "..kakkkkkk..", "..karrcrrrkk", "..karrccrrk.",
    "..karrcrrk..", "..kakkkkkk..", "..ka........", "..ka........",
    "..ka........", ".kkkk.......",
}, { k = palette.wood, a = palette.bark, r = { 196, 85, 65 }, c = palette.cream })

function Map.backdrop(v, l)
    Pixel.box(v, l.x, l.y, l.w, l.h, palette.deep)
    -- Fallow strips and hedgerows frame the battlefield on wider screens.
    local pitch = math.max(18, math.floor(l.h / 13))
    for row = 0, math.ceil(l.h / pitch) do
        local y = l.y + row * pitch
        Pixel.box(v, l.x, y, l.w, 2, { 66, 110, 76 })
        for col = 0, math.ceil(l.w / pitch) do
            if (row + col * 3) % 5 == 0 then
                local x = l.x + col * pitch
                Pixel.box(v, x, y + 7, 6, 2, { 84, 127, 84 })
                Pixel.box(v, x + 4, y + 4, 2, 3, { 84, 127, 84 })
            end
        end
    end
end

local function water(v, x, y, time)
    Pixel.box(v, x + 4, y + 4, 56, 56, { 78, 132, 133 })
    Pixel.box(v, x + 8, y + 8, 48, 48, { 101, 162, 159 })
    for i = 1, 3 do
        local offset = (math.floor(time * 2) + i) % 3 * 2
        Pixel.box(v, x + 8 + (i * 13) % 22 + offset, y + 8 + i * 11, 16, 3, { 174, 207, 179 })
    end
end

local function road(cell)
    return cell and (cell.terrain == "#" or cell.terrain == "entry" or cell.terrain == "core")
end

local function trackLayer(v, level, inset, tint)
    nvgBeginPath(v)
    for _, r in ipairs(level.roadRects) do
        nvgRect(v, r.x1+inset, r.y1+inset, r.x2-r.x1-2*inset, r.y2-r.y1-2*inset)
    end
    Pixel.paint(v, tint)
end

local function trailMark(v, x, y, dx, dy)
    for i = -1, 1 do
        local back = math.abs(i) * 3
        Pixel.box(v, x - dx * back - dy * i * 3, y - dy * back + dx * i * 3, 3, 3, palette.earth)
    end
end

local mound = Pixel.stamp({
    "....hhh....", "..hhggghh..", ".hgggggggh.", "hggbbbbbggb",
    "ggbbkkkbbgb","gbbkkkkkbgb","bbbkkkkkbbb","..sssssss..",
}, { h = palette.meadow, g = palette.bark, b = palette.wood, k = palette.ink, s = palette.sand })

local echoHill = Pixel.stamp({
    "......hhh......", "....hh...hh....", "...h..hhh..h...", ".....h...h.....",
    "......mmm......", "....mmgggmm....", "..mmgggggggmm..", ".mggggmmgggggm.",
    "mgggmmggggggggm", ".dddgggddddddd.", "...ddddddddd...",
}, { h = palette.light, m = palette.mint, g = palette.moss, d = palette.deep })

local function terrainTile(v, cell, col, row, time)
    local x, y = (col-1)*C.cellSize, (row-1)*C.cellSize
    local odd = (col+row) % 2 == 1
    local tint = odd and palette.meadow or palette.grass
    Pixel.box(v, x+1, y+1, 62, 62, tint)
    Pixel.box(v, x+2, y+2, 60, 2, odd and palette.mint or palette.meadow)
    if cell.ground == "~" then water(v, x, y, time); return end
    for i = 1, 3 do
        local gx = x + 5 + (col*7 + row*17 + i*19) % 50
        local gy = y + 5 + (row*11 + col*7 + i*11) % 50
        Pixel.box(v, gx, gy, 5, 2, palette.moss)
        Pixel.box(v, gx+3, gy-2, 2, 2, palette.moss)
    end
    if cell.ground == "T" then
        Pixel.blit(v, foliage, x+30, y+30, 4)
    elseif cell.ground == "C" then
        Pixel.blit(v, mound, x+32, y+28, 4)
    elseif cell.ground == "R" then
        Pixel.blit(v, rock, x+31, y+35, 4)
    elseif cell.ground == "H" then
        Pixel.blit(v, echoHill, x+32, y+32, 4)
    end
end

local function ring(v, x, y, r, tint, pixel)
    local count = math.max(12, math.floor(r / 2))
    nvgBeginPath(v)
    for i = 1, count do
        local a = i * 2 * math.pi / count
        nvgRect(v, math.floor((x + r*math.cos(a))/2)*2, math.floor((y + r*math.sin(a))/2)*2, pixel, pixel)
    end
    Pixel.paint(v, tint)
end

local function effects(v, g)
    for _, f in ipairs(g.effects) do
        local t = 1 - f.life/f.maxLife
        if f.kind == "shot" and f.towerKind == "egret" then
            local beakX = f.x + (f.tx < f.x and -13 or 13)
            local beakY = f.y - 12
            local dx, dy = f.tx - beakX, f.ty - beakY
            local length = math.max(1, math.sqrt(dx*dx + dy*dy))
            local tip = math.min(t * 1.5, 1) * length
            local tail = math.max(0, tip - 38 * (1-t))
            for d = tail, tip, 2 do
                local x = 2 * math.floor((beakX + dx*d/length)/2)
                local y = 2 * math.floor((beakY + dy*d/length)/2)
                Pixel.box(v, x, y, 3, 3, palette.amber)
                Pixel.box(v, x, y, 2, 2, palette.cream)
            end
        elseif f.kind == "echo" then
            ring(v,f.x,f.y,8+t*(f.splashRadius-8),palette.lilac,3)
        elseif f.kind == "shot" then
            local c = C.towers[f.towerKind].color
            for i = 0, 3 do
                local a = math.max(0, t-i*0.09)
                Pixel.box(v, math.floor((f.x+(f.tx-f.x)*a)/3)*3,
                    math.floor((f.y+(f.ty-f.y)*a)/3)*3, 6-i, 6-i, i == 0 and palette.cream or c)
            end
            if f.towerKind == "wolf" then ring(v,f.tx,f.ty,8+t*(f.splashRadius-8),palette.steel,3) end
        else
            ring(v,f.x,f.y,8+t*23,f.kind == "leak" and palette.coral or palette.light,4)
        end
    end
end

local web = Pixel.stamp({
    "x.....x.....x", ".x....x....x.", "..xx..x..xx..", "..x.xxxxx.x..",
    "..xx.xx..xx..", ".x..x.x.x..x.", "xxxxxxxxxxxxx", ".x..x.x.x..x.",
    "..xx..xx.xx..", "..x.xxxxx.x..", "..xx..x..xx..", ".x....x....x.", "x.....x.....x",
}, { x=palette.cream })

local function enemyStatus(v, e, now)
    local x, y = e.x, e.y-31
    if (e.markUntil or 0) > now then ring(v,x,y,5,palette.lilac,3) end
    if (e.rootUntil or 0) > now then ring(v,x,e.y+7,15,palette.cream,3) end
    for i = 1, e.branches or 0 do
        Pixel.box(v,x+9+i*4,y+4,3,11,palette.wood)
        Pixel.box(v,x+8+i*4,y+6,3,2,palette.bark)
    end
    for i = 1, e.grains or 0 do Pixel.box(v,x+9+i*6,y+4,4,4,palette.amber) end
    if e.escort then
        Pixel.box(v,x-8,y+2,15,3,palette.steel)
        Pixel.box(v,x-8,y-3,3,7,palette.steel)
        Pixel.box(v,x+4,y-3,3,7,palette.steel)
    elseif e.windUntil then
        Pixel.box(v,x-2,y-6,4,8,palette.coral)
        Pixel.box(v,x-2,y+4,4,3,palette.ink)
    elseif (e.fedUntil or 0) > now then
        Pixel.box(v,x-5,y,10,4,palette.deep)
        Pixel.box(v,x-2,y-3,4,10,palette.deep)
    elseif (e.layers or 0)>0 or (e.droppedNut and (e.suppressedUntil or 0)<=now) then
        trailMark(v,x-17*e.facing,e.y+3,e.facing,0)
    end
end

local function drawGuardian(v, tower, time)
    local x,y = tower.x,tower.y
    Animals.draw(v,tower.kind,x,y-tower.pulse*5,0.63,tower.facing or 1,time*2+tower.id)
    for level=1,tower.level do
        local marker = x+(level-(tower.level+1)/2)*8-3
        Pixel.box(v,marker,y+21,6,5,palette.wood)
        Pixel.box(v,marker+1,y+21,4,3,palette.amber)
    end
end

local function drawAffinity(v, position, affinity)
    local arrow = Icons.affinityArrow(affinity)
    if arrow then
        local offset = C.cellSize / 2 - 11
        Pixel.blit(v, arrow, position.x + offset, position.y - offset, 2)
    end
end

local function highlightCell(v, cell, tint)
    local side = C.cellSize - 4
    local left, top = cell.x - side / 2, cell.y - side / 2
    Pixel.box(v, left, top, side, 2, tint)
    Pixel.box(v, left, top + side - 2, side, 2, tint)
    Pixel.box(v, left, top + 2, 2, side - 4, tint)
    Pixel.box(v, left + side - 2, top + 2, 2, side - 4, tint)
end

function Map.draw(v, g)
    nvgShapeAntiAlias(v, 0)
    Pixel.box(v, -3, -3, g.level.width+6, g.level.height+6, palette.ink)
    for row, cells in ipairs(g.level.cells) do
        for col, cell in ipairs(cells) do terrainTile(v,cell,col,row,g.time) end
    end
    trackLayer(v, g.level, 0, palette.earth)
    trackLayer(v, g.level, 4, palette.road)
    -- Short transverse seams keep individual road squares visible during play.
    for row, cells in ipairs(g.level.cells) do
        for col, cell in ipairs(cells) do
            if cell.dx ~= nil then
                local x = (col-0.5 + cell.dx*0.5)*C.cellSize
                local y = (row-0.5 + cell.dy*0.5)*C.cellSize
                if cell.dx ~= 0 then
                    Pixel.box(v,x-1,y-20,2,8,palette.earth)
                    Pixel.box(v,x-1,y+12,2,8,palette.earth)
                else
                    Pixel.box(v,x-20,y-1,8,2,palette.earth)
                    Pixel.box(v,x+12,y-1,8,2,palette.earth)
                end
            end
        end
    end
    for row, cells in ipairs(g.level.cells) do
        for col, cell in ipairs(cells) do
            local x,y = (col-0.5)*C.cellSize, (row-0.5)*C.cellSize
            if cell.quicksand then
                local sy = cell.brush and y+12 or y+3
                Pixel.box(v,x-19,sy-5,37,13,palette.sand)
                Pixel.box(v,x-13,sy-3,23,2,palette.earth)
                Pixel.box(v,x+8,sy,6,2,palette.earth)
                Pixel.box(v,x-6,sy+3,14,2,palette.earth)
            end
            if cell.brush then
                for tuft=0,3 do
                    local bx,by=x-18+tuft*9,y-4+(tuft%2)*3
                    Pixel.box(v,bx,by,8,5,palette.moss)
                    Pixel.box(v,bx+2,by-8,3,10,palette.grass)
                    Pixel.box(v,bx+5,by-5,3,6,palette.mint)
                end
            end
            if cell.terrain == "entry" then
                Pixel.blit(v,banner,x+2,y-3,4)
            elseif cell.terrain == "core" then
                Pixel.box(v,x-24,y+17,48,8,palette.deep)
                Pixel.blit(v,foliage,x,y-3,4.5)
                Pixel.box(v,x-7,y-10,14,9,palette.amber)
                Pixel.box(v,x-4,y-13,8,15,palette.amber)
                Pixel.box(v,x-3,y-9,5,5,palette.cream)
            elseif road(cell) then
                trailMark(v,x-1,y-1,cell.dx,cell.dy)
                Pixel.box(v,x-15,y+12,5,2,palette.sand)
                Pixel.box(v,x+10,y-12,4,2,palette.sand)
            end
        end
    end
    local previewAffinity
    nvgSave(v)
    nvgIntersectScissor(v,0,0,g.level.width,g.level.height)
    if g.selectedTower then
        local tower = g.selectedTower
        highlightCell(v, tower.cell, palette.light)
        ring(v, tower.x, tower.y, S.stats(tower).range, palette.light, 3)
    elseif g.preview then
        local cell = g.preview
        local state, _, habitat = S.placement(g, cell.x, cell.y)
        local tint = state == "ready" and palette.light or palette.coral
        highlightCell(v, cell, state == "occupied" and palette.cream or tint)
        if habitat then
            local stats = S.stats({ kind = g.selectedKind, level = 1, habitat = habitat, cell = cell })
            ring(v, cell.x, cell.y, stats.range, tint, 3)
            nvgSave(v)
            nvgGlobalAlpha(v,0.55)
            Animals.draw(v, g.selectedKind, cell.x, cell.y, 0.63, 1, 0)
            nvgRestore(v)
            previewAffinity = stats.affinity
        end
    end
    for _, spider in ipairs(g.webs) do
        if (spider.webReady or 0) <= g.combatTime then
            Pixel.blit(v,web,spider.webCell.x,spider.webCell.y,3)
        end
    end
    for _, tower in ipairs(g.towers) do drawGuardian(v,tower,g.time) end
    nvgRestore(v)
    for _, e in ipairs(g.enemies) do
        if not e.dead then
            local size = C.enemies[e.kind].size*0.56
            Pixel.box(v,e.x-13,e.y+9,26,5,palette.earth)
            if e.slow>0 then ring(v,e.x,e.y,18,palette.lilac,3) end
            local lift = e.stride == "jump" and 18*math.sin(math.pi*(e.strideLeft or 0)/0.25) or 0
            if e.folded then
                nvgSave(v)
                nvgTranslate(v,e.x,e.y)
                nvgScale(v,0.65,0.85)
                nvgGlobalAlpha(v,(e.markUntil or 0)>g.combatTime and 0.95 or 0.6)
                Animals.draw(v,e.kind,0,-4,size,e.facing,0)
                nvgRestore(v)
            else
                Animals.draw(v,e.kind,e.x,e.y-4-lift,size,e.facing,g.time*13+e.phase)
            end
            enemyStatus(v,e,g.combatTime)
            if e.hp<e.maxHp then
                Pixel.box(v,e.x-14,e.y-25,28,4,palette.ink)
                Pixel.box(v,e.x-13,e.y-24,math.ceil(26*e.hp/e.maxHp),2,palette.mint)
            end
            if e.hit>0 then Pixel.box(v,e.x+8,e.y-12,4,4,palette.cream) end
        end
    end
    effects(v,g)
    -- 角标最后绘制，战斗特效经过地块时仍然可读。
    for _, tower in ipairs(g.towers) do
        drawAffinity(v, tower, S.habitatAffinity(tower.kind, tower.habitat))
    end
    if previewAffinity then drawAffinity(v, g.preview, previewAffinity) end
end

return Map
