-- 每个逻辑槽交替写两份记录。中途退出或写满磁盘时，仍可读取上一次完整记录。
---@class FoodChainRunSlots
---@field prefix? string
---@field memory table<number,string>
local Slots = { COUNT = 3 }
Slots.__index = Slots

---@param prefix? string 传入相对文件名前缀以持久化，省略时仅保存在内存。
---@return FoodChainRunSlots
function Slots.new(prefix)
    return setmetatable({ prefix = prefix, memory = {} }, Slots)
end

local function validSlot(i)
    return type(i) == "number" and i >= 1 and i <= Slots.COUNT and i % 1 == 0
end

local function path(prefix, i, bank)
    return string.format("%s-slot%d-%s.json", prefix, i, bank)
end

local function readText(name)
    if not fileSystem:FileExists(name) then return nil end
    local file = File(name, FILE_READ)
    if not file or not file:IsOpen() then return nil end
    local text = file:ReadString()
    file:Close()
    return text
end

local function decode(text)
    if not text then return nil end
    local ok, record = pcall(cjson.decode, text)
    if ok and type(record) == "table" and type(record.snapshot) == "table"
        and type(record.revision) == "number" and record.revision >= 1
        and record.revision % 1 == 0 then
        return record
    end
end

local function latest(prefix, i)
    local a = decode(readText(path(prefix, i, "a")))
    local b = decode(readText(path(prefix, i, "b")))
    if a and (not b or a.revision >= b.revision) then return a, "a" end
    if b then return b, "b" end
end

function Slots:isOccupied(i)
    if not validSlot(i) then return false end
    if not self.prefix then return self.memory[i] ~= nil end
    return fileSystem:FileExists(path(self.prefix, i, "a")) or fileSystem:FileExists(path(self.prefix, i, "b"))
end

---@return integer?
function Slots:firstEmpty()
    for i = 1, Slots.COUNT do
        if not self:isOccupied(i) then return i end
    end
end

---@return table? snapshot
---@return string? reason
function Slots:read(i)
    if not validSlot(i) then return nil, "invalid" end
    local record
    if self.prefix then record = latest(self.prefix, i) else record = decode(self.memory[i]) end
    if record then return record.snapshot end
    if self:isOccupied(i) then return nil, "corrupt" end
    return nil
end

---@return boolean
function Slots:write(i, snapshot)
    if not validSlot(i) or type(snapshot) ~= "table" then return false end
    local previous, bank
    if self.prefix then previous, bank = latest(self.prefix, i) end
    local ok, text = pcall(cjson.encode, { revision = previous and previous.revision + 1 or 1, snapshot = snapshot })
    if not ok then return false end
    if not self.prefix then
        self.memory[i] = text
        return true
    end
    local name = path(self.prefix, i, bank == "a" and "b" or "a")
    local file = File(name, FILE_WRITE)
    if not file or not file:IsOpen() then return false end
    local written = file:WriteString(text)
    file:Close()
    return written and readText(name) == text
end

return Slots
