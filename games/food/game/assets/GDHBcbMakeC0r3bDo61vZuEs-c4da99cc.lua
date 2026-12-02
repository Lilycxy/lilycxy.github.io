local C = require("Game.Config")
local Levels = require("Game.Levels")
local Simulation = require("Game.Simulation")
local Snapshot = {}

-- 只存运行中的数值和标识。地块、护送目标、连击目标等共享对象须在读档后重新关联。
local function schema(groups)
    local fields = {}
    for kind, names in pairs(groups) do
        for name, optional in names:gmatch("([%w_]+)(%??)") do
            fields[#fields + 1] = { name = name, kind = kind, optional = optional == "?" }
        end
    end
    return fields
end

local gameFields = schema {
    text = "state selectedKind notice cooldownNoticeKind?",
    count = "energy hp wave nextId kills spawned resolved speed",
    time = "time combatTime deployTime noticeTime",
    number = "_spawnTimer",
    flag = "paused deploying pending",
}
local enemyFields = schema {
    text = "kind stride?",
    time = "x y d hp maxHp slow hit phase pace? emerged? strideLeft? clawReady? feedReady? fedUntil? stingReady? windUntil? rootUntil? rootSafeUntil? markUntil? suppressedUntil?",
    count = "branches? grains? layers?",
    number = "facing",
    flag = "dead folded? droppedNut? straightBlocked?",
}
local towerFields = schema {
    text = "kind",
    count = "id level spent webAt? streak?",
    time = "cd pulse webReady? flipReady?",
    number = "facing?",
    flag = "stingPending? stingApplied?",
}
local followFields = schema { time = "at x? y?", count = "left" }
local towerTargets = { "caught", "lockTarget", "lastHit" }

---@return table<string, any>
local function record(source, fields)
    ---@type table<string, any>
    local out = {}
    for _, field in ipairs(fields) do
        local key, kind = field.name, field.kind
        local value = source[key]
        if value ~= nil or not field.optional then
            if kind == "text" then
                assert(type(value) == "string", key)
            elseif kind == "flag" then
                assert(type(value) == "boolean", key)
            else
                assert(type(value) == "number" and math.abs(value) < math.huge, key)
                if kind == "count" then
                    value = assert(math.tointeger(value), key)
                    assert(value >= 0, key)
                elseif kind == "time" then
                    assert(value >= 0, key)
                end
            end
            out[key] = value
        end
    end
    return out
end

local function cellIndex(level, cell)
    if cell then return (cell.row - 1) * level.cols + cell.col end
end

-- 工坊允许用相同 ID 替换地图或波次。地形和规则变化后，旧的行进距离和刷怪序号不再通用。
local function levelSignature(level)
    local parts = { level.cols, level.rows, level.coreHp, level.initialEnergy, level.maxGuardians }
    for _, row in ipairs(level.cells) do
        for _, cell in ipairs(row) do
            parts[#parts + 1] = cell.ground .. cell.route .. (cell.brush and "b" or ".") .. (cell.quicksand and "q" or ".")
        end
    end
    local immune = {}
    for kind in pairs(level.brushImmune) do immune[#immune + 1] = kind end
    table.sort(immune)
    parts[#parts + 1] = table.concat(immune, ",")
    for _, wave in ipairs(level.waves) do
        parts[#parts + 1] = string.format("%d/%.17g/%s", wave.count, wave.gap, table.concat(wave.kinds, ","))
    end
    local bytes, hash = table.concat(parts, "|"), 2166136261
    for i = 1, #bytes do hash = ((hash ~ bytes:byte(i)) * 16777619) & 0xffffffff end
    return string.format("%08x", hash)
end

---@param g GameSimulationState
function Snapshot.capture(g)
    local data = record(g, gameFields)
    data.version, data.levelId, data.map = 1, g.level.id, levelSignature(g.level)
    data.lineup = { table.unpack(g.lineup) }
    if g.unlockedGuardians then data.unlockedGuardians = { table.unpack(g.unlockedGuardians) } end
    data.deployReadyAt = {}
    for kind, when in pairs(g.deployReadyAt) do data.deployReadyAt[kind] = when end
    data.preview = cellIndex(g.level, g.preview)
    local enemyIndices, towerIndices = {}, {}
    data.enemies, data.towers, data.webs = {}, {}, {}
    for i, enemy in ipairs(g.enemies) do enemyIndices[enemy] = i end
    for i, enemy in ipairs(g.enemies) do
        local copy = record(enemy, enemyFields)
        copy.escort = enemyIndices[enemy.escort]
        data.enemies[i] = copy
    end
    for i, tower in ipairs(g.towers) do
        towerIndices[tower] = i
        local copy = record(tower, towerFields)
        copy.cell = cellIndex(g.level, tower.cell)
        for _, key in ipairs(towerTargets) do copy[key] = enemyIndices[tower[key]] end
        local follow = tower.follow
        if follow then
            copy.follow = record(follow, followFields)
            copy.follow.target = enemyIndices[follow.target]
        end
        data.towers[i] = copy
    end
    data.selectedTower = towerIndices[g.selectedTower]
    for i, spider in ipairs(g.webs) do data.webs[i] = towerIndices[spider] end
    return data
end

local function list(value, limit)
    assert(type(value) == "table" and #value <= limit)
    local count = 0
    for index in pairs(value) do
        assert(type(index) == "number" and math.tointeger(index) and index >= 1 and index <= #value)
        count = count + 1
    end
    assert(count == #value)
    return value
end

local function reference(items, index)
    if index == nil then return nil end
    assert(type(index) == "number" and math.tointeger(index))
    return assert(items[index])
end

local function cellAtIndex(level, index)
    assert(type(index) == "number" and math.tointeger(index) and index >= 1 and index <= level.rows * level.cols)
    return level.cells[(index - 1) // level.cols + 1][(index - 1) % level.cols + 1]
end

local function restoreEnemies(g, records)
    local wave = g.level.waves[g.wave]
    for i, item in ipairs(list(records, wave and wave.count or 0)) do
        local enemy = record(item, enemyFields)
        assert(C.enemies[enemy.kind] and not enemy.dead and enemy.hp > 0 and enemy.hp <= enemy.maxHp)
        assert(enemy.d <= g.level.length and enemy.x <= g.level.width and enemy.y <= g.level.height)
        assert(enemy.facing == 1 or enemy.facing == -1)
        assert((enemy.branches or 0) <= 2 and (enemy.grains or 0) <= 2 and (enemy.layers or 0) <= 4)
        if enemy.kind == "cricket" then
            assert(enemy.stride == "walk" or enemy.stride == "coil" or enemy.stride == "jump" or enemy.stride == "land")
            assert(enemy.strideLeft)
        elseif enemy.kind == "moth" then assert(enemy.emerged)
        elseif enemy.kind == "spotted_dove" then assert(enemy.grains) end
        g.enemies[i] = enemy
    end
    for i, item in ipairs(records) do
        g.enemies[i].escort = reference(g.enemies, item.escort)
    end
    assert(#g.enemies == g.spawned - g.resolved)
end

local function restoreTowers(g, data, lineup)
    local occupied, ids, webCount = {}, {}, 0
    for i, item in ipairs(list(data.towers, g.level.maxGuardians)) do
        local tower = record(item, towerFields)
        assert(lineup[tower.kind] and tower.level >= 1 and tower.level <= C.specializationLevel)
        assert(tower.id >= 1 and tower.id < g.nextId and not ids[tower.id])
        ids[tower.id] = true
        local cell = cellAtIndex(g.level, item.cell)
        tower.habitat = assert(Levels.groundAt(g.level, cell.x, cell.y, C.towers[tower.kind].canDeployOnRoad))
        assert(not occupied[cell])
        occupied[cell] = true
        tower.cell, tower.x, tower.y = cell, cell.x, cell.y
        if tower.webAt then
            assert(tower.kind == "funnel_spider" and tower.webAt % C.cellSize == 0)
            tower.webCell = assert(g.level.routeCells[tower.webAt // C.cellSize + 1])
            assert(tower.webCell.route == "#")
            webCount = webCount + 1
        end
        for _, key in ipairs(towerTargets) do tower[key] = reference(g.enemies, item[key]) end
        if item.follow then
            local follow = record(item.follow, followFields)
            assert(follow.left > 0)
            if tower.kind == "ladybug" then assert(follow.x and follow.y) end
            follow.target = reference(g.enemies, item.follow.target)
            tower.follow = follow
        end
        g.towers[i] = tower
    end
    local seen = {}
    for i, index in ipairs(list(data.webs, webCount)) do
        local spider = reference(g.towers, index)
        assert(spider and spider.webCell and not seen[spider])
        seen[spider], g.webs[i] = true, spider
    end
    assert(#g.webs == webCount)
    g.selectedTower = reference(g.towers, data.selectedTower)
end

-- 这些官方版本沿用原路线和每波数量。续玩保留实际余额、在场敌人以及下一只的剩余等待；
-- 此后的敌人按新版序列与间隔生成。同 ID 的工坊地图仍需匹配完整签名。
local compatibleMaps = {
    meadow = { current = "f9a4da72", previous = { ["70447da1"] = true } },
    sand_bend = { current = "04ddfbf2", previous = { ["668c6794"] = true, ["537cc2ac"] = true } },
    chirping_grove = { current = "993fa45e", previous = { cfe791b1 = true } },
    reed_marsh = { current = "c4eaeeaa", previous = { ["5ba35992"] = true, ["4e7965f7"] = true, ["5ce27658"] = true } },
    clover_wood = { current = "9dea67a0", previous = { ["893da6d8"] = true, ["e62f1fa6"] = true, ["be6e4652"] = true, ["bc00b88b"] = true, ["83e05b39"] = true, ["090dd10c"] = true, ["b8a9340c"] = true, a304c495 = true, bf8a27ca = true } },
    echo_grotto = { current = "7a66617f", previous = { ["ce83d552"] = true, ["53ede01c"] = true, ["8f8cdc6c"] = true } },
    reed_causeway = { current = "399b022c", previous = { ["3530a631"] = true, ["6577f82f"] = true, ["2f73ae81"] = true } },
    acorn_ridge = { current = "e88577fc", previous = { ["28765f18"] = true, ["79a58499"] = true } },
    herd_crossing = { current = "20ed2bc8", previous = { ["cf602a7b"] = true, ["3182dc0d"] = true, b9e69d7a = true } },
}

---@return GameSimulationState
local function read(data, campaign, defaultSpeed)
    assert(data.version == 1, "存档版本不兼容")
    local level = campaign.levels[campaign.indices[data.levelId]]
    assert(level and campaign:canPlay(level.id), "存档关卡未开放或已移除")
    local signature = levelSignature(level)
    local compatible = compatibleMaps[level.id]
    assert(data.map == signature or (compatible and signature == compatible.current
        and compatible.previous[data.map]), "关卡配置已变更")
    local g = Simulation.new(defaultSpeed, level, campaign)
    for k, v in pairs(record(data, gameFields)) do g[k] = v end
    local states = { choosing = true, ready = true, wave = true, won = true, lost = true }
    assert(states[g.state] and (g.speed == 1 or g.speed == 2) and g.nextId >= 1)
    assert(g.wave <= #level.waves and g.hp <= level.coreHp and (g.state == "lost") == (g.hp == 0))
    local wave = level.waves[g.wave]
    assert(g.spawned <= (wave and wave.count or 0) and g.resolved <= g.spawned)
    if g.state == "choosing" then assert(g.wave == 0)
    elseif g.state == "ready" then assert(g.wave < #level.waves and g.resolved == g.spawned)
    elseif g.state == "won" then assert(g.wave == #level.waves and g.resolved == wave.count)
    else assert(wave) end
    if wave and g.spawned < wave.count then assert(g._spawnTimer >= 0) end
    local lineup = {}
    for i, kind in ipairs(list(data.lineup, C.lineupSlots)) do
        assert(campaign:canPick(kind) and not lineup[kind])
        lineup[kind], g.lineup[i] = true, kind
    end
    assert(g.state == "choosing" and g.selectedKind == "" or lineup[g.selectedKind])
    assert(not g.cooldownNoticeKind or lineup[g.cooldownNoticeKind])
    for kind, when in pairs(data.deployReadyAt) do
        assert(lineup[kind] and type(when) == "number" and when >= 0 and when < math.huge)
        g.deployReadyAt[kind] = when
    end
    restoreEnemies(g, data.enemies)
    restoreTowers(g, data, lineup)
    if data.preview ~= nil then
        assert(g.deploying)
        g.preview = cellAtIndex(level, data.preview)
    end
    if data.unlockedGuardians ~= nil then
        assert(g.state == "won")
        g.unlockedGuardians = {}
        for i, kind in ipairs(list(data.unlockedGuardians, #C.order)) do
            assert(C.towers[kind])
            g.unlockedGuardians[i] = kind
        end
    end
    return g
end

---@param campaign FoodChainCampaign
---@param defaultSpeed? integer
---@return GameSimulationState?, string?
function Snapshot.restore(data, campaign, defaultSpeed)
    local ok, result = pcall(read, data, campaign, defaultSpeed)
    if ok then return result --[[@as GameSimulationState]] end
    local message = tostring(result)
    for _, reason in ipairs({ "存档版本不兼容", "存档关卡未开放或已移除", "关卡配置已变更" }) do
        if message:find(reason, 1, true) then return nil, reason end
    end
    return nil, "战局存档数据损坏"
end

return Snapshot
