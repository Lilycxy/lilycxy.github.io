---@type table<string, any>
local C = require("Game.Config")

local Levels = require("Game.Levels")
local Campaign = require("Game.Campaign")
local EnemySkills = require("Game.EnemySkills")
local Combat = require("Game.GuardianCombat")
local S = {}

---@class GameSimulationTower
---@field kind string
---@field level integer
---@field cd number
---@field pulse number
---@field facing? integer
---@field spent number
---@field id integer
---@field cell BattlefieldCell
---@field x number
---@field y number
---@field habitat string
---@field webCell? BattlefieldCell
---@field webReady? number
---@field follow? {at:number,left:integer,x?:number,y?:number,target?:GameSimulationEnemy}

---@class GameSimulationEnemy
---@field kind string
---@field x number
---@field y number
---@field d number 沿路径朝生态核心前进的累计路程。
---@field hp number
---@field maxHp number
---@field slow number 猫头鹰减速效果的剩余秒数。
---@field hit number
---@field facing integer
---@field phase number
---@field dead boolean
---@field branches? integer
---@field folded? boolean
---@field markUntil? number
---@field rootUntil? number
---@field escort? GameSimulationEnemy
---@field windUntil? number
---@field grains? integer
---@field fedUntil? number
---@field stride? string
---@field strideLeft? number
---@field layers? integer
---@field droppedNut? boolean
---@field suppressedUntil? number

---@class GameSimulationEffect
---@field kind string
---@field towerKind? string
---@field x number
---@field y number
---@field tx? number
---@field ty? number
---@field life number
---@field maxLife number
---@field splashRadius? number

---@class GameSimulationStats
---@field range number
---@field splashRadius number
---@field echoSplashBonus number
---@field affinity number
---@field damage number
---@field interval number
---@field upgradeCost integer
---@field sellValue integer

---@class GameSimulationState
---@field [string] any
---@field level BattlefieldLevel
---@field campaign FoodChainCampaign
---@field runSlots? FoodChainRunSlots
---@field runSlot? integer 当前战局的存档槽位，标题界面初次启动时为空。
---@field onSound? fun(cue:string, guardian?:string) 仅为当前运行中的对局连接声音。
---@field unlockedGuardians? string[] 仅在首次通关的结算期间存在。
---@field time number
---@field combatTime number
---@field deployTime number 准备与战斗共用的部署时钟。
---@field deployReadyAt table<string, number> 各种守卫下次可部署的时刻。
---@field cooldownNoticeKind? string 当前正在提示的冷却守卫。
---@field webs GameSimulationTower[]
---@field energy number
---@field hp number
---@field maxHp number
---@field wave integer
---@field state 'choosing'|'ready'|'wave'|'won'|'lost'
---@field lineup string[] 本局出战种类，按玩家点选顺序排列。
---@field paused boolean
---@field speed number
---@field defaultSpeed integer
---@field selectedKind string
---@field deploying boolean
---@field preview? BattlefieldCell
---@field pending boolean
---@field selectedTower? GameSimulationTower
---@field nextId integer
---@field kills integer
---@field spawned integer 本波已生成数量。
---@field resolved integer 本波已捕获或到达核心的数量。
---@field enemies GameSimulationEnemy[]
---@field towers GameSimulationTower[] 按部署先后排序。
---@field effects GameSimulationEffect[]
---@field notice string
---@field noticeTime number 提示剩余秒数，初始提示常驻。
---@field _spawnTimer number

-- 细分时间步，避免高速动物跳过射程，同时保留冷却余量。
local MAX_STEP = 1 / 30
local TRAINED_LEVEL = C.specializationLevel - 1

local function cue(g, name)
    if g.onSound then g.onSound(name) end
end
---@param g GameSimulationState
---@param text string
---@param cooldownKind? string
local function notice(g, text, cooldownKind)
    g.notice = text
    g.noticeTime = 3.5
    g.cooldownNoticeKind = cooldownKind
end

---@param g GameSimulationState
---@return boolean
local function canAct(g)
    if g.state == "choosing" then return false end
    if g.state == "won" or g.state == "lost" then
        notice(g, "本局已结束，请重新开始")
        return false
    end
    return true
end

---@param g GameSimulationState
---@param kind string
---@param x number
---@param y number
---@param life number
---@param towerKind? string
---@param tx? number
---@param ty? number
---@param splashRadius? number
local function addEffect(g, kind, x, y, life, towerKind, tx, ty, splashRadius)
    g.effects[#g.effects + 1] = {
        kind = kind, towerKind = towerKind,
        x = x, y = y, tx = tx, ty = ty,
        life = life, maxLife = life, splashRadius = splashRadius,
    }
end

---@param defaultSpeed? integer
---@return GameSimulationState
function S.new(defaultSpeed, level, campaign)
    campaign = campaign or Campaign.new(C.levels)
    level = level or campaign.levels[1]
    if not campaign:canPlay(level.id) then level = campaign.levels[1] end
    ---@type GameSimulationState
    local g = {
        level = level, campaign = campaign, time = 0.0, energy = level.initialEnergy, hp = level.coreHp, maxHp = level.coreHp,
        wave = 0, state = "choosing", lineup = {}, paused = false,
        defaultSpeed = defaultSpeed or 1, speed = defaultSpeed or 1,
        selectedKind = "", deploying = false, nextId = 1, pending = false,
        kills = 0, spawned = 0, resolved = 0,
        enemies = {}, towers = {}, effects = {}, webs = {}, combatTime = 0.0,
        deployTime = 0.0, deployReadyAt = {},
        notice = "选择守卫，再点击地图布防；适宜栖息地可强化守卫",
        noticeTime = 0.0, _spawnTimer = 0.0,
    }
    return g
end

---@param g GameSimulationState
---@param kind string
local function lineupIndex(g, kind)
    for i, member in ipairs(g.lineup) do
        if member == kind then return i end
    end
end

function S.toggleLineup(g, kind)
    if g.state ~= "choosing" or not g.campaign:canPick(kind) then return false end
    local index = lineupIndex(g, kind)
    if index then
        table.remove(g.lineup, index)
    elseif #g.lineup < C.lineupSlots then
        table.insert(g.lineup, kind)
    else
        cue(g, "blocked")
        return false
    end
    cue(g, "click")
    return true
end

function S.confirmLineup(g)
    if g.state ~= "choosing" or #g.lineup == 0 or #g.lineup > C.lineupSlots then return false end
    for _, kind in ipairs(g.lineup) do
        if not g.campaign:canPick(kind) then return false end
    end
    g.state = "ready"
    S.select(g, g.lineup[1])
    return true
end

-- 面板、箭头与战斗共用同一个栖息地倍率。
function S.habitatAffinity(kind, habitat)
    if not habitat then return 1.0 end
    for _, preferred in ipairs(C.towers[kind].habitats) do
        if preferred == habitat then return 1.2 end
    end
    return 0.8
end

local function levelUpPrice(cost, level)
    if level >= TRAINED_LEVEL then return cost * 28 // 10 end
    return math.floor(cost * (0.7 + 0.35 * (level - 1)))
end

---@param tower {kind:string, level:integer, spent?:number, habitat?:string, cell?:BattlefieldCell}
---@param wave? integer 当前已开始的波数，用于计算回收金额。
---@return GameSimulationStats
function S.stats(tower, wave)
    local def = C.towers[tower.kind]
    local level = math.max(1, math.min(TRAINED_LEVEL, tower.level))
    local affinity = S.habitatAffinity(tower.kind, tower.habitat)
    local stat = def.affinityStat
    local echoSplashBonus = tower.cell and tower.cell.ground == "H" and def.echoSplashBonus or 0
    return {
        affinity = affinity,
        range = (def.range + 18 * (level - 1)) * (stat == "range" and affinity or 1),
        damage = def.damage * (1 + 0.55 * (level - 1)) * (stat == "damage" and affinity or 1)
            * (tower.level == C.specializationLevel and 1.04 or 1),
        interval = def.interval * 0.93 ^ (level - 1) / (stat == "rate" and affinity or 1),
        echoSplashBonus = echoSplashBonus,
        splashRadius = (def.splashRadius or 0) * (stat == "splash" and affinity or 1) + echoSplashBonus,
        upgradeCost = levelUpPrice(def.cost, level),
        sellValue = math.floor((tower.spent or def.cost) * (wave == 0 and 1 or 0.65)),
    }
end

-- 返回可进行的下一项升级价格；余额由按钮和交易入口分别核对。
---@param g GameSimulationState
---@param tower GameSimulationTower
---@return integer?
function S.upgradeCost(g, tower)
    if g.state ~= "ready" and g.state ~= "wave" then return nil end
    if tower.level >= C.specializationLevel then return nil end
    if tower.level == TRAINED_LEVEL then
        if #g.towers < g.level.maxGuardians then return nil end
        for _, guardian in ipairs(g.towers) do
            if guardian.level < TRAINED_LEVEL then return nil end
        end
    end
    return levelUpPrice(C.towers[tower.kind].cost, tower.level)
end

---@param g GameSimulationState
---@return boolean
function S.startWave(g)
    if not canAct(g) then return false end
    if g.state ~= "ready" then
        notice(g, "这一波还没有结束，继续守住草甸")
        return false
    end
    if g.wave >= #g.level.waves then
        notice(g, "全部波次均已完成")
        return false
    end
    g.wave = g.wave + 1
    g.spawned, g.resolved = 0, 0
    g._spawnTimer = 0.0
    g.state = "wave"
    cue(g, "wave_start")
    notice(g, "第 " .. g.wave .. " 波：" .. g.level.waves[g.wave].name)
    print("开始第 " .. g.wave .. " 波：" .. g.level.waves[g.wave].name)
    return true
end

local function clearPreview(g)
    g.preview, g.pending = nil, false
end

function S.cancel(g)
    clearPreview(g)
    g.deploying, g.selectedTower = false, nil
    cue(g, "click")
    notice(g, "选择守卫后，点击地图查看落点")
end

---@param g GameSimulationState
---@param kind string
---@return number
function S.deployRemaining(g, kind)
    local readyAt = g.deployReadyAt[kind]
    if not readyAt or readyAt <= g.deployTime then return 0 end
    -- 消除分帧累加在整秒边界产生的浮点尾差，保证提示和放置在同一帧就绪。
    return math.floor((readyAt - g.deployTime) * 1e6 + 0.5) / 1e6
end

local function cooldownMessage(g, kind)
    local remaining = S.deployRemaining(g, kind)
    if remaining > 0 then
        return C.towers[kind].name .. "还需 " .. math.ceil(remaining) .. " 秒"
    end
end

function S.select(g, kind)
    if not canAct(g) or not g.campaign:canPick(kind) or not lineupIndex(g, kind) then return false end
    local wait = cooldownMessage(g, kind)
    if wait then
        clearPreview(g)
        notice(g, wait, kind)
        cue(g, "blocked")
        return false
    end
    if g.deploying and g.selectedKind == kind then S.cancel(g); return true end
    clearPreview(g)
    g.selectedTower, g.selectedKind, g.deploying = nil, kind, true
    local deficit = C.towers[kind].cost - g.energy
    if #g.towers >= g.level.maxGuardians then
        notice(g, "守卫名额已满，可回收已有守卫")
    elseif deficit > 0 then
        notice(g, "还需 " .. deficit .. " 生态能量")
    else
        notice(g, "已选择" .. C.towers[kind].name .. "，请选择落点")
    end
    cue(g, "click")
    return true
end

local function guardianInCell(g, cell)
    for _, tower in ipairs(g.towers) do
        if tower.cell == cell then return tower end
    end
end

function S.towerAt(g, x, y)
    return guardianInCell(g, Levels.cellAt(g.level, x, y))
end

function S.placement(g, x, y)
    if g.state ~= "ready" and g.state ~= "wave" then return "ended", "本局已结束" end
    if not g.deploying then return "idle", "请先选择守卫" end
    local habitat, reason = Levels.groundAt(g.level, x, y, C.towers[g.selectedKind].canDeployOnRoad)
    if not habitat then return "blocked", reason end
    if S.towerAt(g, x, y) then return "occupied", "该格已有守卫，点击选中" end
    local wait = cooldownMessage(g, g.selectedKind)
    if wait then return "cooldown", wait, habitat end
    if #g.towers >= g.level.maxGuardians then return "full", "守卫名额已满", habitat end
    local deficit = C.towers[g.selectedKind].cost - g.energy
    if deficit > 0 then return "funds", "还需 " .. deficit .. " 生态能量", habitat end
    return "ready", "可部署", habitat
end

function S.hover(g, x, y)
    if not g.deploying then return end
    g.pending = false
    g.preview = Levels.cellAt(g.level, x, y)
end

function S.clickAt(g, x, y, touch)
    if not canAct(g) then return false end
    local cell = Levels.cellAt(g.level, x, y)
    if not cell then clearPreview(g); return false end
    local selected = guardianInCell(g, cell)
    if selected then
        clearPreview(g)
        g.selectedTower, g.selectedKind, g.deploying = selected, selected.kind, false
        cue(g, "click")
        local name = C.towers[selected.kind].name
        if selected.level == TRAINED_LEVEL then
            notice(g, S.upgradeCost(g, selected) and (name .. "可专精：捕获力 +4%，克制伤害提升至 2.15 倍")
                or (name .. "已达 3 级，满员且全员达到 3 级后可专精"))
        elseif selected.level == C.specializationLevel then
            notice(g, name .. "已完成专精，可回收")
        else
            notice(g, "已选中" .. name .. "，可升级或回收")
        end
        return true
    end
    if not g.deploying then return false end
    local state, reason, habitat = S.placement(g, x, y)
    local confirmed = g.pending and g.preview == cell
    g.preview, g.pending = cell, false
    if state ~= "ready" then
        notice(g, reason, state == "cooldown" and g.selectedKind or nil)
        cue(g, "blocked")
        return false
    end
    if touch and not confirmed then
        g.pending = true
        return false
    end
    local cost = C.towers[g.selectedKind].cost
    local tower = { id = g.nextId, kind = g.selectedKind, cell = cell,
        x = cell.x, y = cell.y, habitat = habitat,
        level = 1, cd = 0.0, pulse = 1.0, spent = cost }
    g.nextId, g.energy = g.nextId + 1, g.energy - cost
    g.towers[#g.towers + 1] = tower
    g.deployReadyAt[tower.kind] = g.deployTime + C.towers[tower.kind].deployCooldown
    if tower.kind == "funnel_spider" then EnemySkills.placeWeb(g,tower,S.stats(tower).range) end
    g.selectedTower, g.deploying = tower, false
    clearPreview(g)
    addEffect(g, "build", cell.x, cell.y, 0.5, tower.kind)
    cue(g, "deploy")
    notice(g, C.towers[tower.kind].name .. "已就位")
    return true
end

---@param g GameSimulationState
---@return boolean
function S.upgrade(g)
    if not canAct(g) then return false end
    local tower = g.selectedTower
    if not tower then
        notice(g, "请先选中需要升级的守卫")
        return false
    end
    local cost = S.upgradeCost(g, tower)
    if not cost then
        notice(g, tower.level == C.specializationLevel and "这只守卫已完成专精" or "守卫满员且全员达到 3 级后可专精")
        return false
    end
    if g.energy < cost then
        notice(g, "能源不足，升级需要 " .. cost .. " 能源")
        cue(g, "blocked")
        return false
    end
    g.energy = g.energy - cost
    tower.spent = tower.spent + cost
    tower.level = tower.level + 1
    if tower.kind == "funnel_spider" and not tower.webCell then EnemySkills.placeWeb(g,tower,S.stats(tower).range) end
    tower.cd = math.max(0, math.min(tower.cd, S.stats(tower).interval))
    tower.pulse = 1.0
    addEffect(g, "build", tower.x, tower.y, 0.6, tower.kind)
    cue(g, "upgrade")
    local name = C.towers[tower.kind].name
    notice(g, tower.level == C.specializationLevel and (name .. "完成专精，克制伤害提升至 2.15 倍")
        or (name .. "升至 " .. tower.level .. " 级"))
    print("升级" .. name .. "至 " .. tower.level .. " 级，消耗 " .. cost .. " 能源")
    return true
end

---@param g GameSimulationState
---@return boolean
function S.sell(g)
    if not canAct(g) then return false end
    local tower = g.selectedTower
    if not tower then
        notice(g, "请先选中需要出售的守卫")
        return false
    end
    local value = S.stats(tower, g.wave).sellValue
    local name = C.towers[tower.kind].name
    g.energy = g.energy + value
    for i, other in ipairs(g.towers) do
        if other == tower then table.remove(g.towers, i); break end
    end
    if tower.webCell then
        for i, spider in ipairs(g.webs) do
            if spider == tower then table.remove(g.webs,i); break end
        end
    end
    g.selectedTower = nil
    cue(g, "recycle")
    notice(g, "已出售" .. name .. "，回收 " .. value .. " 能源")
    print("出售" .. name .. "，回收 " .. value .. " 能源")
    return true
end

---@param g GameSimulationState
---@return boolean
function S.togglePause(g)
    if not canAct(g) then return false end
    g.paused = not g.paused
    cue(g, "click")
    notice(g, g.paused and "已暂停，可调整守卫部署" or "已继续守护草甸")
    return true
end

---@param g GameSimulationState
---@return boolean
function S.toggleSpeed(g)
    if not canAct(g) then return false end
    g.speed = g.speed == 1 and 2 or 1
    cue(g, "click")
    notice(g, "战斗速度：" .. g.speed .. " 倍")
    return true
end

-- 视图与输入回调持有 g 的引用；重新开始和读档都原地替换其内容。
function S.replace(g, fresh)
    if next(g.campaign.pending) then g.campaign:flush() end
    fresh.runSlots, fresh.runSlot = g.runSlots, g.runSlot
    fresh.onSound = g.onSound
    for key in pairs(g) do g[key] = nil end
    for key, value in pairs(fresh) do g[key] = value end
end

---@param g GameSimulationState
---@return boolean
function S.restart(g, level)
    level = level or g.level
    if not g.campaign:canPlay(level.id) then return false end
    S.replace(g, S.new(g.defaultSpeed, level, g.campaign))
    return true
end


---@param g GameSimulationState
local function spawnEnemy(g)
    local wave = g.level.waves[g.wave]
    local kind = assert(wave.kinds[g.spawned % #wave.kinds + 1], "波次缺少敌人")
    -- 前四波留出补防时间，第五波起随阵容成形加快体力成长。
    local healthScale = 1 + 0.28 * (g.wave - 1) + 0.32 * math.max(0, g.wave - 4)
    local hp = C.enemies[kind].hp * healthScale
    g.spawned = g.spawned + 1
    local enemy = {
        kind = kind, x = g.level.routeCells[1].x, y = g.level.routeCells[1].y, d = 0.0, facing = -1,
        hp = hp, maxHp = hp, slow = 0.0, hit = 0.0,
        phase = (g.spawned * 2.399963229728653 + g.wave) % (math.pi * 2),
        dead = false,
    }
    EnemySkills.spawn(enemy, g.combatTime)
    g.enemies[#g.enemies + 1] = enemy
end


---@param g GameSimulationState
local function removeDead(g)
    for i = #g.enemies, 1, -1 do
        if g.enemies[i].dead then table.remove(g.enemies, i) end
    end
end

---@param g GameSimulationState
---@param step number
local function battleStep(g, step)
    local wave = g.level.waves[g.wave]
    g._spawnTimer = g._spawnTimer - step
    while g.spawned < wave.count and g._spawnTimer <= 0 do
        spawnEnemy(g)
        g._spawnTimer = g._spawnTimer + wave.gap
    end
    g.combatTime = g.combatTime + step

    for _, enemy in ipairs(g.enemies) do
        if not enemy.dead then
            EnemySkills.move(g, enemy, step)
            if enemy.d >= g.level.length then
                enemy.dead = true
                g.resolved = g.resolved + 1
                g.hp = math.max(0, g.hp - C.enemies[enemy.kind].damage)
                cue(g, "core")
                addEffect(g, "leak", enemy.x, enemy.y, 0.55)
                if g.hp <= 0 then
                    clearPreview(g)
                    g.deploying = false
                    g.state = "lost"
                    notice(g, "草甸失守了，重新调整守卫再试一次")
                    print("失败：核心生命耗尽，第 " .. g.wave .. " 波结束")
                    removeDead(g)
                    return
                end
            end
        end
    end

    -- 固定按部署先后攻击，出售后其余守卫的结算顺序也稳定。
    for _, tower in ipairs(g.towers) do
        local stats = S.stats(tower)
        Combat.step(g, tower, stats, step, addEffect)
    end

    removeDead(g)
    if g.spawned >= wave.count and #g.enemies == 0 then
        for _, tower in ipairs(g.towers) do
            tower.follow, tower.caught, tower.lockTarget, tower.lastHit = nil, nil, nil, nil
        end
        local reward = 45 + g.wave * 10
        g.energy = g.energy + reward
        print("第 " .. g.wave .. " 波结束，获得 " .. reward .. " 能源")
        if g.wave == #g.level.waves then
            clearPreview(g)
            g.deploying = false
            g.state = "won"
            g.unlockedGuardians = g.campaign:complete(g.level.id)
            notice(g, g.level.name .. "的全部 " .. #g.level.waves .. " 波已守住")
            print("胜利：成功守住全部 " .. #g.level.waves .. " 波")
        else
            g.state = "ready"
            cue(g, "wave_clear")
            notice(g, "第 " .. g.wave .. " 波已守住，奖励 " .. reward .. " 能源，可调整部署")
        end
    end
end

---@param g GameSimulationState
---@param dt number 未乘倍速的帧时长。
function S.update(g, dt)
    if type(dt) ~= "number" or dt <= 0 or dt ~= dt or dt == math.huge then return end
    g.time = g.time + dt
    g.noticeTime = math.max(0, g.noticeTime - dt)

    -- 暂停与结算界面只继续装饰动画，不推进战斗。
    for i = #g.effects, 1, -1 do
        local effect = g.effects[i]
        effect.life = effect.life - dt
        if effect.life <= 0 then table.remove(g.effects, i) end
    end
    for _, tower in pairs(g.towers) do tower.pulse = math.max(0, tower.pulse - dt * 4) end
    for _, enemy in ipairs(g.enemies) do enemy.hit = math.max(0, enemy.hit - dt) end

    if g.paused then return end
    local remaining = dt * g.speed
    while remaining > 0 and g.state == "wave" do
        local step = math.min(MAX_STEP, remaining)
        battleStep(g, step)
        g.deployTime = g.deployTime + step
        remaining = remaining - step
    end
    if g.state == "ready" then g.deployTime = g.deployTime + remaining end
    local kind = g.cooldownNoticeKind
    if kind then
        local wait = cooldownMessage(g, kind)
        if wait then g.notice = wait else notice(g, C.towers[kind].name .. "已就绪") end
    end
end

return S
