local Levels = require("Game.Levels")
local C = {}
C.enemies = require("Game.EnemyConfig")
C.cellSize = Levels.cellSize
C.lineupSlots = 8
C.specializationLevel = 4
---@type string[]
C.order = {}
---@type table<string, table>
C.towers = {}
C.habitats = {
    land = { name = "草地" }, pond = { name = "池塘" },
    cave = { name = "洞穴" }, tree = { name = "树木" },
}
for i, tower in ipairs(require("Game.TowerConfig")) do
    assert(not C.towers[tower.id], "duplicate tower id: " .. tower.id)
    tower.canDeployOnRoad = tower.canDeployOnRoad == true
    local baseDps = tower.damage * (tower.hitsPerAttack or 1) / tower.interval
    local cooldown = 3 + (tower.cost - 60) / 30 + (baseDps - 25) / 15
        + (tower.range - 145) / 100 + (tower.deploySkillBonus or 0)
    tower.deployCooldown = math.max(3, math.min(10, math.floor(cooldown + 0.5)))
    C.order[i], C.towers[tower.id] = tower.id, tower
    tower.preyName = assert(C.enemies[tower.prey], "unknown prey: " .. tower.prey).name
    local names = {}
    for _, habitat in ipairs(tower.habitats) do
        names[#names + 1] = assert(C.habitats[habitat], "unknown habitat: " .. habitat).name
    end
    tower.habitatNames = table.concat(names, " / ")
end

local defaultMap = require("Game.DefaultLevel")
C.defaultLevel = Levels.compile(defaultMap)
---@type BattlefieldLevel[]
C.levels = { C.defaultLevel }
---@type string[]
C.levelErrors = {}

function C.loadLevels()
    C.levels, C.levelErrors = Levels.load(C.defaultLevel)
    for _, message in ipairs(C.levelErrors) do print("[关卡包] " .. message) end
end

return C
