local C = require("Game.Config")
local Levels = require("Game.Levels")
local E = require("Game.EnemySkills")
local Combat = {}

local function inRange(e, x, y, range)
    return (e.x-x)^2 + (e.y-y)^2 <= range^2
end

local function visible(g, tower, e)
    return not e.folded or tower.kind == "long_eared_bat" or (e.markUntil or 0) > g.combatTime
        or inRange(e, tower.x, tower.y, 96)
end

-- 各种偏好只改变选择顺序，候选目标仍须经过存活、距离和伪装检查。
local function priority(g, t, e)
    if t.kind == "tiger" then return e.maxHp end
    if t.kind == "meerkat" and e.windUntil then return 2 - (e.windUntil-g.combatTime) end
    if t.kind == "long_eared_bat" and e.folded then return 1 end
    if t.kind == "snapping_turtle" and E.sprinting(e,g.combatTime) then return 1 end
    if t.kind == "otter" and (t.flipReady or 0) <= g.combatTime and e.escort then return 1 end
    if t.kind == "funnel_spider" and t.caught == e and (e.rootUntil or 0) > g.combatTime then return 1 end
    return 0
end

local function targetIn(g, tower, x, y, range, excluded)
    local best, bestRank, bestDistance = nil, -1, -math.huge
    for _, e in ipairs(g.enemies) do
        if E.alive(e) and not (excluded and excluded[e]) and inRange(e,x,y,range) and visible(g,tower,e) then
            local rank = priority(g,tower,e)
            local distance = tower.kind == "sparrowhawk" and -e.d or e.d
            if rank > bestRank or (rank == bestRank and distance > bestDistance) then
                best, bestRank, bestDistance = e, rank, distance
            end
        end
    end
    return best
end

local function hit(g, t, e, damage, effect)
    if t.kind == "owl" then
        e.slow = 1.8
        if g.level.brushImmune[e.kind] then
            local cell = Levels.cellAt(g.level,e.x,e.y)
            if cell and cell.brush then return end
        end
    end
    if C.towers[t.kind].prey == e.kind then
        damage = damage * (t.level == C.specializationLevel and 2.15 or 1.8)
    end
    if damage <= 0 then return end
    e.hit = 0.18
    if (e.branches or 0) > 0 then
        e.branches = e.branches-1
        return
    end
    e.hp = math.max(0, e.hp-damage)
    if g.onSound then g.onSound("hit") end
    if e.kind == "scorpion" then E.interrupt(e, g.combatTime) end
    if e.kind == "chipmunk" and e.hp <= e.maxHp/2 then e.droppedNut = true end
    if e.hp == 0 then
        e.dead = true
        g.kills, g.resolved = g.kills+1, g.resolved+1
        g.energy = g.energy + C.enemies[e.kind].reward
        effect(g,"capture",e.x,e.y,0.55)
    end
end

local function singleHit(g, t, stats, target, effect, originX, originY)
    -- 挡击只结算一次，克制和附加效果都作用于实际承受这一段命中的动物。
    local e = E.interceptor(g,target)
    if e then E.lowerClaws(e,g.combatTime) else e = target end
    local damage = stats.damage
    if t.kind == "otter" and (t.flipReady or 0) <= g.combatTime then
        t.flipReady = g.combatTime + 4.5
        E.root(e, g.combatTime, 0.8)
        if e.escort then E.lowerClaws(e,g.combatTime) end
    elseif t.kind == "snapping_turtle" then
        if e.kind == "water_snake" then e.layers, e.straightBlocked = 0, true end
        if e.kind == "chipmunk" then e.suppressedUntil = g.combatTime+1 end
    elseif t.kind == "tiger" then
        if t.lockTarget ~= target or t.lastHit ~= e then t.streak = 0 end
        t.lockTarget, t.lastHit = target, e
        damage = damage*(1 + 0.25*(t.streak or 0))
        t.streak = math.min(2,(t.streak or 0)+1)
    end
    effect(g,"shot",originX or t.x,originY or t.y,0.18,t.kind,e.x,e.y,stats.splashRadius)
    hit(g,t,e,damage,effect)
    return e
end

local function attack(g, t, stats, target, effect)
    local def = C.towers[t.kind]
    t.pulse = 1
    if g.onSound then g.onSound("attack", t.kind) end
    if t.kind == "egret" or def.unlockStage >= 6 then t.facing = target.x < t.x and -1 or 1 end
    if t.kind == "wolf" then
        effect(g,"shot",t.x,t.y,0.18,t.kind,target.x,target.y,stats.splashRadius)
        for _, other in ipairs(g.enemies) do
            if E.alive(other) and inRange(other,target.x,target.y,stats.splashRadius) then
                hit(g,t,other,stats.damage,effect)
            end
        end
    elseif t.kind == "long_eared_bat" then
        local seen = {}
        effect(g,"echo",t.x,t.y,0.32,t.kind,nil,nil,stats.range)
        for i = 1, 3 do
            if not target then break end
            seen[target], target.markUntil = true, g.combatTime+2.4
            hit(g,t,target,stats.damage,effect)
            if i < 3 then target = targetIn(g,t,t.x,t.y,stats.range,seen) end
        end
    else
        local actual = singleHit(g,t,stats,target,effect)
        if t.kind == "ladybug" and actual.dead then
            t.follow = { at = g.combatTime+0.10, left = 2, x = actual.x, y = actual.y }
        elseif (def.hitsPerAttack or 1) > 1 then
            local delay = t.kind == "weasel" and 0.22 or 0.12
            t.follow = { at = g.combatTime + delay, left = def.hitsPerAttack - 1, target = target }
        end
    end
end

local function followUp(g, t, stats, effect)
    local seq = t.follow
    local target = seq.target
    if t.kind == "ladybug" then
        target = targetIn(g,t,seq.x,seq.y,72)
    elseif not E.alive(target) or not visible(g,t,target)
        or not inRange(target,t.x,t.y,stats.range+(t.kind == "weasel" and 64 or 0)) then
        t.follow = nil
        return
    end
    if not target then t.follow = nil; return end
    if g.onSound then g.onSound("attack", t.kind) end
    local e = singleHit(g,t,stats,target,effect,seq.x,seq.y)
    t.pulse, seq.left = 1, seq.left-1
    if seq.left == 0 or (t.kind == "ladybug" and not e.dead) then
        t.follow = nil
    elseif t.kind == "ladybug" then
        seq.x, seq.y, seq.at = e.x, e.y, seq.at+0.10
    else
        seq.at = seq.at+0.12
    end
end

function Combat.step(g, t, stats, dt, effect)
    if t.lockTarget and (not E.alive(t.lockTarget) or not inRange(t.lockTarget,t.x,t.y,stats.range)
        or not E.alive(t.lastHit) or not inRange(t.lastHit,t.x,t.y,stats.range)) then
        t.lockTarget, t.lastHit, t.streak = nil, nil, 0
    end
    if t.follow and t.follow.at <= g.combatTime+1e-8 then followUp(g,t,stats,effect) end
    t.cd = t.cd-dt
    while t.cd <= 0 do
        local target = targetIn(g,t,t.x,t.y,stats.range)
        if not target then t.cd = 0; break end
        if t.stingPending then
            t.stingPending, t.stingApplied = nil, true
            t.cd = t.cd+0.60
        else
            t.stingApplied = nil
            attack(g,t,stats,target,effect)
            t.cd = t.cd+stats.interval
        end
    end
end

return Combat
