local C = require("Game.Config")
local size = C.cellSize
local E = {}

function E.spawn(e, now)
    if e.kind == "bagworm" then e.branches = 2
    elseif e.kind == "moth" then e.emerged = now
    elseif e.kind == "cricket" then e.stride, e.strideLeft = "walk", 3.0
    elseif e.kind == "spotted_dove" then e.grains = 2 end
end

function E.alive(e)
    return e ~= nil and not e.dead and e.hp > 0
end

function E.sprinting(e, now)
    return (e.layers or 0) > 0 or (e.droppedNut and (e.suppressedUntil or 0) <= now)
end

function E.root(e, now, duration)
    if (e.rootUntil or 0) <= now and (e.rootSafeUntil or 0) > now then return false end
    e.rootUntil = math.max(e.rootUntil or 0, now + duration)
    e.rootSafeUntil = e.rootUntil + 1.5
    return true
end

function E.lowerClaws(e, now)
    e.escort, e.clawReady = nil, now + 3.5
end

function E.interceptor(g, target)
    local best, distance = nil, math.huge
    for _, e in ipairs(g.enemies) do
        if e.escort == target and E.alive(e) then
            local gap = target.d - e.d
            if gap > 0 and gap <= 96 and gap < distance then best, distance = e, gap end
        end
    end
    return best
end

local function frontAlly(g, e, wounded)
    local closest, gap = nil, 97
    for _, other in ipairs(g.enemies) do
        local d = other.d - e.d
        if d > 0 and d <= 96 and d < gap and E.alive(other) and (not wounded or other.hp < other.maxHp) then
            closest, gap = other, d
        end
    end
    return closest
end

local function nearestTower(g, e)
    local nearest, squared = nil, 96^2
    for _, tower in ipairs(g.towers) do
        local dist = (tower.x-e.x)^2 + (tower.y-e.y)^2
        if dist <= squared and (not nearest or dist < squared) then nearest, squared = tower, dist end
    end
    return nearest
end

function E.interrupt(e, now)
    if e.windUntil then
        e.windUntil, e.stingReady = nil, now + 5
    end
end

-- 支援距离按路程计算，分隔在折返道路两侧的动物不能隔岸喂食或挡击。
local function support(g, e, now)
    if e.kind == "river_crab" then
        if now >= (e.clawReady or 0) then e.escort = frontAlly(g, e, false) end
    elseif e.kind == "spotted_dove" and e.grains > 0 and now >= (e.feedReady or 0) then
        local ally = frontAlly(g, e, true)
        if ally then
            ally.hp = math.min(ally.maxHp, ally.hp + math.min(30, ally.maxHp*0.1))
            ally.fedUntil = now + 0.4
            e.grains, e.feedReady = e.grains - 1, now + 2.4
        end
    elseif e.kind == "scorpion" and not e.windUntil and now >= (e.stingReady or 0)
        and (e.rootUntil or 0) <= now and nearestTower(g,e) then
        e.windUntil = now + 1
    end
end

function E.placeWeb(g, tower, range)
    local nearest = range^2
    for i, cell in ipairs(g.level.routeCells) do
        local distance = (cell.x-tower.x)^2 + (cell.y-tower.y)^2
        if cell.route == "#" and distance <= nearest and (not tower.webCell or distance < nearest) then
            nearest, tower.webCell, tower.webAt = distance, cell, (i-1)*size
        end
    end
    if tower.webCell then g.webs[#g.webs+1] = tower end
end

-- 扫过整个路程区间；跳跃穿越格边界时也能在进入蛛网的瞬间停下。
local function interceptWeb(g, e, finish, start, speed)
    local nearest, first = math.huge, nil
    for _, tower in ipairs(g.webs) do
        local entry = math.max(e.d, tower.webAt-size/2)
        if entry < nearest and entry < tower.webAt+size/2 and entry <= finish then
            local when = start + (entry-e.d)/speed
            if when >= (tower.webReady or 0) and when >= (e.rootSafeUntil or 0) then
                nearest, first = entry, tower
            end
        end
    end
    if first then
        local when = start + (nearest-e.d)/speed
        E.root(e, when, 1.2)
        first.caught, first.webReady = e, when + 4.5
        e.d = nearest
        if e.stride == "jump" then e.stride, e.strideLeft = "land", 0.4 end
        return when
    end
end

local function walk(g, e, seconds, now, slow, jumping)
    local level = g.level
    while seconds > 0 and e.d < level.length do
        local index = math.floor(e.d/size)+1
        local boundary, speed = level.length, C.enemies[e.kind].speed
        if jumping then
            speed = size/0.25
        elseif e.kind == "water_snake" then
            boundary = index*size
            speed = speed*(1+0.15*(e.layers or 0))
        elseif e.kind == "lizard" then
            local tile = math.floor(e.d/size+0.5)+1
            boundary = math.min(level.length, (tile-0.5)*size)
            if level.routeCells[tile].quicksand then speed = speed*1.2 end
        elseif e.kind == "chipmunk" and E.sprinting(e, now) then
            speed = 123
        elseif e.escort and e.escort.d-e.d <= size/2 then
            speed = e.escort.pace or C.enemies[e.escort.kind].speed
            -- pace 已包含被护送者的移动效果，溪蟹自己的减速仍可以使它掉队。
        end
        if not jumping then speed = speed*slow end
        if speed <= 0 then return end
        local travel = (boundary-e.d)/speed
        local elapsed = math.min(seconds, travel)
        if e.droppedNut and (e.suppressedUntil or 0)>now then
            elapsed = math.min(elapsed,e.suppressedUntil-now)
        end
        local finish = elapsed == travel and boundary or e.d + elapsed*speed
        if #g.webs > 0 then
            local contact = interceptWeb(g,e,finish,now,speed)
            if contact then return contact end
        end
        e.d, seconds, now = finish, seconds-elapsed, now+elapsed
        if e.kind == "water_snake" and finish == boundary and finish < level.length then
            local a, b = level.routeCells[index], level.routeCells[index+1]
            if a.dx ~= b.dx or a.dy ~= b.dy then
                e.layers, e.straightBlocked = 0, false
            elseif not e.straightBlocked then
                e.layers = math.min(4, (e.layers or 0)+1)
            end
        end
    end
end

local nextStride = { walk = "coil", coil = "jump", jump = "land", land = "walk" }
local strideTimes = { walk = 3, coil = 0.30, jump = 0.25, land = 0.40 }
local function travel(g, e, seconds, now, slow)
    if e.kind ~= "cricket" then walk(g, e, seconds, now, slow, false); return end
    while seconds > 0 do
        local phase = e.stride
        local dt = math.min(seconds, e.strideLeft)
        if phase == "walk" or phase == "jump" then
            local contact = walk(g, e, dt, now, slow, phase == "jump")
            if contact then
                if phase == "walk" then e.strideLeft = math.max(0,e.strideLeft-(contact-now)) end
                return
            end
        end
        e.strideLeft = e.strideLeft-dt
        seconds, now = seconds-dt, now+dt
        if e.strideLeft < 1e-9 then
            e.stride = nextStride[phase]
            e.strideLeft = strideTimes[e.stride]
        end
    end
end

function E.move(g, e, step)
    local now, finish = g.combatTime-step, g.combatTime
    if e.kind == "moth" then e.folded = (finish-e.emerged)%4 >= 2.6 end
    support(g, e, now)
    local start = math.max(now, e.rootUntil or 0, e.windUntil or 0)
    if e.windUntil and e.windUntil <= finish+1e-9 then
        local tower = nearestTower(g,e)
        if tower and not tower.stingApplied then tower.stingPending = true end
        E.interrupt(e,e.windUntil)
    end
    local oldD, slowEnd = e.d, now+e.slow
    if start < finish then
        if start < slowEnd then travel(g, e, math.min(slowEnd,finish)-start, start, 0.65) end
        start = math.max(start, slowEnd, e.rootUntil or 0)
        if start < finish then travel(g, e, finish-start, start, 1) end
    end
    e.slow, e.pace = math.max(0,e.slow-step), (e.d-oldD)/step
    local cells = g.level.routeCells
    local index = math.min(#cells-1, math.floor(e.d/size)+1)
    local cell, offset = cells[index], e.d-(index-1)*size
    e.x, e.y = cell.x+cell.dx*offset, cell.y+cell.dy*offset
    if cell.dx ~= 0 then e.facing = cell.dx end
end

return E
