local C = require("Game.Config")

---@class FoodChainCampaign
---@field levels BattlefieldLevel[]
---@field indices table<string,integer>
---@field completed table<string,boolean>
---@field pending table<string,boolean>
---@field frontier integer 首个未通关的关卡序号，全部完成时为关卡数加一。
---@field savePrefix? string 为空时仅保存在内存。
local Campaign = { playerSavePrefix = "food-chain-campaign" }
Campaign.__index = Campaign

-- 每关一个空标记文件。成功创建即为首通，写不同关卡也不会覆盖其他记录。
local function marker(prefix, id)
    -- 工坊 ID 大小写敏感，Windows 文件名需要区分大小写不同的 ID。
    return prefix .. "-" .. id:gsub("%u", "~%0") .. ".won"
end

local function advance(self)
    while self.levels[self.frontier] and self.completed[self.levels[self.frontier].id] do
        self.frontier = self.frontier + 1
    end
end

---@param levels BattlefieldLevel[]
---@param savePrefix? string
---@return FoodChainCampaign
function Campaign.new(levels, savePrefix)
    local self = setmetatable({ levels = levels, indices = {}, completed = {}, pending = {},
        frontier = 1, savePrefix = savePrefix }, Campaign)
    for index, level in ipairs(levels) do
        self.indices[level.id] = index
        if savePrefix and fileSystem:FileExists(marker(savePrefix, level.id)) then
            self.completed[level.id] = true
        end
    end
    advance(self)
    return self
end

function Campaign:canPlay(id)
    local index = self.indices[id]
    return index ~= nil and index <= self.frontier
end

function Campaign:canPick(kind)
    local tower = C.towers[kind]
    return tower ~= nil and tower.unlockStage <= self.frontier
end

function Campaign:nextLevel(id)
    local index = self.indices[id]
    if index and index < self.frontier then return self.levels[index + 1] end
end

function Campaign:flush()
    for id in pairs(self.pending) do
        local file = File(marker(self.savePrefix, id), FILE_WRITE)
        if file and file:IsOpen() then
            file:Close()
            self.pending[id] = nil
        else
            print("[关卡存档] 未能保存首通 " .. id)
        end
    end
end

-- 仅在战斗胜利的状态切换时调用。返回本次新解锁的守卫 ID，重玩返回 nil。
function Campaign:complete(id)
    if self.completed[id] or self.indices[id] ~= self.frontier then return nil end
    local previous = self.frontier
    self.completed[id] = true
    advance(self)
    if self.savePrefix then
        self.pending[id] = true
        self:flush()
    end
    local unlocked = {}
    for _, kind in ipairs(C.order) do
        local stage = C.towers[kind].unlockStage
        if stage > previous and stage <= self.frontier then unlocked[#unlocked + 1] = kind end
    end
    return unlocked
end

return Campaign
