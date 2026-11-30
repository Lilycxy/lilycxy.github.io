local UI = require("urhox-libs/UI")
local GameAudio = require("Game.Audio")
---@type table<string, any>
local C = require("Game.Config")
---@type FoodChainJournalPage
local Journal = require("Game.Journal")
---@type FoodChainLevelSelectPage
local LevelSelect = require("Game.LevelSelect")
local Pixel = require("Game.Art.Pixel")

---@class FoodChainMenuState
---@field open boolean
---@field page string
---@field index integer
---@field levelIndex? integer
---@field startSlot? integer 新开或延续当前战役时，选关后才写入此槽。
---@field unreadableSlot? integer 本次选择的存档无法恢复。
---@field errorIndex? integer
---@field enemies boolean
---@field journalGuard? string
---@field journalEnemy? string

---@class FoodChainTitleMenu
---@field game GameSimulationState
---@field state FoodChainMenuState
---@field root Panel
---@field buttons Panel
---@field overlay? Panel
---@field onStart fun(level:table)
---@field onResume? fun(slot:integer):boolean
---@field enemyIds string[]
local Menu = {}
Menu.__index = Menu

local ink = { 39, 66, 40, 255 }
local paper = { 255, 244, 210, 255 }
local green = { 53, 105, 76, 255 }
local actions = {
    { id = "start", text = "开始游戏" },
    { id = "continue", text = "继续游戏" },
    { id = "journal", text = "游戏图鉴" },
    { id = "settings", text = "游戏设置" },
    { id = "exit", text = "退出游戏" },
}
local iconRows = {
    start = { ".xx........",".x.xx......",".x...x.....",".x....xx...",".x......xx.",".x........x",
        ".x......xx.",".x....xx...",".x...x.....",".x.xx......",".xx........" },
    continue = { ".xxxxxxx...",".x.....xx..",".x.xxx..xx.",".x.....x.x.",".xxxxxxx.x.",".x.......x.",
        ".x.xxxxx.x.",".x.x...x.x.",".x.x...x.x.",".x.xxxxx.x.",".xxxxxxxxx." },
    journal = { ".xxx...xxx.","x...x.x...x","x....x....x","x.x..x..x.x","x..x.x.x..x","x.x..x..x.x",
        "x..x.x.x..x","x....x....x","xxx..x..xxx","...xxxxx...",".....x....." },
    settings = { "....xxx....",".xx.x.x.xx.",".x.xx.xx.x.","..x.....x..","xxx.xxx.xxx","x...x.x...x",
        "xxx.xxx.xxx","..x.....x..",".x.xx.xx.x.",".xx.x.x.xx.","....xxx...." },
    exit = { "xxxxxxx....","x.....x....","x.....x....","x.....x.x..","x........x.","x..xxxxxxxx",
        "x........x.","x.....x.x..","x.....x....","x.....x....","xxxxxxx...." },
}
local icons = {}
for id, rows in pairs(iconRows) do icons[id] = Pixel.stamp(rows, { x = ink }) end

local skins = {
    gold = { top = {255,225,115}, face = {249,185,43}, hover = {255,202,66}, bevel = {186,120,33} },
    cream = { top = {255,251,230}, face = {249,225,157}, hover = {255,238,185}, bevel = {183,137,79} },
}

-- Each layer has two steps at the corners, on the same design grid as the icons.
local function plate(v, x, y, w, h, corner, color, bottomColor)
    local step = corner / 2
    nvgBeginPath(v)
    nvgRect(v, x + corner, y, w - 2*corner, h)
    nvgRect(v, x + step, y + step, w - 2*step, h - 2*step)
    nvgRect(v, x, y + corner, w, h - 2*corner)
    if bottomColor then
        nvgFillPaint(v, nvgLinearGradient(v, x, y, x, y+h,
            nvgRGBA(color[1],color[2],color[3],255), nvgRGBA(bottomColor[1],bottomColor[2],bottomColor[3],255)))
        nvgFill(v)
    else
        Pixel.paint(v, color)
    end
end

local MenuButton = UI.Button:Extend("FoodChainMenuButton")
function MenuButton:Render(v)
    local l = self:GetAbsoluteLayout()
    local s = l.w / 344
    local skin = self.props.action == "start" and skins.gold or skins.cream
    local y = l.y + (self.state.pressed and 3*s or 0)
    local h = l.h - (y - l.y)
    nvgSave(v)
    nvgShapeAntiAlias(v, 0)
    plate(v, l.x, y, l.w, h, 15*s, ink)
    plate(v, l.x+4*s, y+4*s, l.w-8*s, h-10*s, 12*s, skin.bevel)
    plate(v, l.x+5*s, y+4*s, l.w-10*s, h-19*s, 11*s, skin.top)
    plate(v, l.x+8*s, y+10*s, l.w-16*s, h-23*s, 8*s, self.state.hovered and skin.top or skin.hover, skin.face)
    local cy = y + h/2 - 2*s
    Pixel.blit(v, icons[self.props.action], l.x+87*s, cy, 3*s)
    nvgFontFace(v, "title-pixel")
    nvgFontSize(v, 36*s)
    nvgTextLetterSpacing(v, 3*s)
    nvgTextAlign(v, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
    nvgFillColor(v, nvgRGBA(ink[1], ink[2], ink[3], 255))
    nvgText(v, l.x+121*s, cy, self.props.text, nil)
    nvgText(v, l.x+122*s, cy, self.props.text, nil)
    nvgRestore(v)
end

local function caption(text, size)
    return UI.Label { text = text, fontSize = size, fontColor = ink, textAlign = "center", width = "100%" }
end

local function control(id, text, callback)
    return UI.Button { id = id, text = text, height = 36, flexGrow = 1, flexBasis = 0, minWidth = 0,
        fontSize = 13, borderRadius = 2, backgroundColor = green, textColor = paper, onClick = GameAudio.button(callback) }
end

local function row(children)
    return UI.Panel { width = "100%", flexDirection = "row", gap = 8, children = children }
end

local function volumeRow(channel, title)
    local level = GameAudio.getVolume(channel)
    local value = UI.Label { id = "volume_value_" .. channel, text = level .. "%", fontSize = 13,
        width = 44, fontColor = ink, textAlign = "right" }
    return UI.Panel { width = "100%", flexDirection = "row", gap = 10, alignItems = "center", children = {
        UI.Label { text = title, fontSize = 14, fontColor = ink },
        UI.Slider { id = "volume_" .. channel, min = 0, max = 100, step = 1, value = level,
            flexGrow = 1, flexBasis = 0, height = 34, trackHeight = 5, thumbSize = 17,
            onChange = function(_, newLevel)
                GameAudio.setVolume(channel, newLevel)
                value:SetText(GameAudio.getVolume(channel) .. "%")
            end,
            onChangeEnd = function()
                GameAudio.saveVolume()
                if channel == "effects" then GameAudio.play("click") end
            end },
        value,
    } }
end

local runStates = { choosing = "选择守卫", ready = "准备布防", wave = "防守中", won = "已通关", lost = "防守失败" }

local function slotButton(self, slot, replacing)
    local slots = self.game.runSlots
    local record = slots and slots:read(slot)
    local index = type(record) == "table" and self.game.campaign.indices[record.levelId]
    local level = index and self.game.campaign.levels[index]
    local phase = level and runStates[record.state]
    local readable = phase and self.state.unreadableSlot ~= slot
    local name = readable and level.name or (slots and slots:isOccupied(slot) and "无法读取的存档" or "空槽位")
    local status = ""
    if readable then
        local wave = math.tointeger(record.wave)
        if wave and wave > 0 and (record.state == "wave" or record.state == "ready") then
            status = string.format("第 %d 波%s", wave, record.state == "ready" and "已守住" or "")
        else
            status = phase
        end
    end
    local disabled = not replacing and not readable
    local tint = disabled and {91, 101, 82, 255} or paper
    return UI.Button { id = (replacing and "replace_slot_" or "resume_slot_") .. slot,
        width = "100%", height = 46, disabled = disabled, backgroundColor = green,
        disabledBackgroundColor = {219, 221, 195, 255}, borderRadius = 0, paddingHorizontal = 12,
        flexDirection = "row", alignItems = "center", gap = 10,
        children = {
            UI.Label { text = string.format("存档 %02d", slot), fontFamily = "title-pixel", fontSize = 13,
                fontColor = tint, pointerEvents = "none" },
            UI.Label { text = name, fontSize = 15, fontColor = tint, flexGrow = 1, flexBasis = 0,
                minWidth = 0, maxLines = 1, pointerEvents = "none" },
            UI.Label { text = status, fontSize = 12, fontColor = tint, pointerEvents = "none" },
        },
        onClick = GameAudio.button(function()
            if replacing then
                self.state.startSlot = slot
                self:ShowPage("confirm_replace")
            elseif self.onResume and not self.onResume(slot) then
                self.state.unreadableSlot = slot
                self:ShowPage("continue")
            end
        end) }
end

local settingsFile = "food-chain-speed.txt"
function Menu.loadSpeed()
    if fileSystem:FileExists(settingsFile) then
        local file = File(settingsFile, FILE_READ)
        if file and file:IsOpen() then
            local speed = tonumber(file:ReadLine())
            file:Close()
            if speed == 2 then return 2 end
        end
    end
    return 1
end

function Menu:SetSpeed(speed)
    self.game.defaultSpeed, self.game.speed = speed, speed
    local file = File(settingsFile, FILE_WRITE)
    if file and file:IsOpen() then
        file:WriteLine(tostring(speed))
        file:Close()
    end
    self:ShowPage("settings")
end

function Menu:ShowPage(page)
    if self.overlay then self.overlay:Destroy(); self.overlay = nil end
    self.state.page = page
    self.buttons:SetStyle({ pointerEvents = page == "home" and "auto" or "none" })
    if page == "home" then
        self.state.startSlot, self.state.unreadableSlot = nil, nil
        return
    end
    if page == "journal" then
        self.overlay = Journal.create(self.state, self.enemyIds, function() self:ShowPage("home") end)
        self.root:AddChild(self.overlay)
        return
    end
    if page == "levels" then
        self.overlay = LevelSelect.create(self, #C.levelErrors > 0)
        self.root:AddChild(self.overlay)
        return
    end
    local children
    if page == "continue" or page == "replace_slots" then
        local replacing = page == "replace_slots"
        children = { caption(replacing and "选择覆盖的存档" or "继续游戏", 22) }
        if replacing then table.insert(children, caption("三个槽位已满，选择要替换的进度。", 14)) end
        for slot = 1, 3 do table.insert(children, slotButton(self, slot, replacing)) end
    elseif page == "confirm_replace" then
        children = { caption("覆盖存档 " .. tostring(self.state.startSlot) .. "？", 22),
            caption("开始所选关卡时，原进度将被替换。", 14),
            row({ control("cancel_replace", "重新选槽", function() self:ShowPage("replace_slots") end),
                control("confirm_replace", "确认，去选关", function() self:ShowPage("levels") end) }) }
    elseif page == "save_error" then
        children = { caption("存档写入失败", 22), caption("请重试，原有进度会保留。", 14),
            row({ control("retry_levels", "返回选关", function() self:ShowPage("levels") end) }) }
    elseif page == "level_errors" then
        local i=self.state.errorIndex or 1
        children={caption("关卡加载提示　"..i.." / "..#C.levelErrors,18),caption(C.levelErrors[i],14),
            row({control("issue_next","下一条",function()
                self.state.errorIndex=i % #C.levelErrors + 1
                self:ShowPage("level_errors")
            end),control("back_levels","返回选关",function() self:ShowPage("levels") end)})}
    elseif page == "settings" then
        children = { caption("游戏设置", 22), volumeRow("music", "音乐音量"), volumeRow("effects", "音效音量"),
            caption("默认战斗速度　" .. self.game.defaultSpeed .. "×", 16),
            row({ control("speed_1", "1× 常速", function() self:SetSpeed(1) end),
                control("speed_2", "2× 快速", function() self:SetSpeed(2) end) }) }
    else
        children = { caption("退出游戏", 22) }
        if sdk and sdk.GetNativeExitMenuRect and sdk:GetNativeExitMenuRect() then
            table.insert(children, caption("点击屏幕上的平台退出按钮离开游戏。", 14))
        else
            table.insert(children, caption("要离开草甸吗？", 15))
            table.insert(children, row({ control("confirm_exit", "确认退出", function() engine:Exit() end) }))
        end
    end
    table.insert(children, row({ control("menu_back", "返回主菜单", function() self:ShowPage("home") end) }))
    self.overlay = UI.Panel { position = "absolute", left = 0, right = 0, top = 0, bottom = 0,
        backgroundColor = {28,48,34,175}, justifyContent = "center", alignItems = "center", children = {
            UI.Panel { width = 410, maxWidth = "90%", padding = 15, gap = 7, backgroundColor = paper,
                borderColor = ink, borderWidth = 3, borderRadius = 3, alignItems = "center", children = children }
        } }
    self.root:AddChild(self.overlay)
end

---@param game GameSimulationState
---@param state FoodChainMenuState
---@param onStart fun(level:table,slot:integer?):boolean?
---@param onResume? fun(slot:integer):boolean
---@return FoodChainTitleMenu
function Menu.new(game, state, onStart, onResume)
    local self = setmetatable({ game = game, state = state, enemyIds = {}, onResume = onResume }, Menu)
    self.onStart = function(level)
        if onStart(level, state.startSlot) == false then self:ShowPage("save_error") end
    end
    for id in pairs(C.enemies) do table.insert(self.enemyIds, id) end
    table.sort(self.enemyIds)
    local w,h = UI.GetWidth(), UI.GetHeight()
    local scale = math.min(w/1920, h/1080)
    local sx,sy,sw,sh = UI.GetSafeContentArea()
    local bw,bh,gap = 344*scale, 86*scale, 5*scale
    local x = math.max(sx, math.min((w-bw)/2, sx+sw-bw))
    local groupHeight = #actions * bh + (#actions - 1) * gap
    local y = math.max(sy, math.min((h-1080*scale)/2 + 1022*scale, sy+sh) - groupHeight)
    self.buttons = UI.Panel { position = "absolute", left = x, top = y, width = bw, gap = gap }
    for _, action in ipairs(actions) do
        self.buttons:AddChild(MenuButton { id = "menu_" .. action.id, action = action.id, text = action.text,
            width = bw, height = bh, onClick = GameAudio.button(function()
                if action.id == "start" then
                    state.startSlot = game.runSlots and game.runSlots:firstEmpty()
                    self:ShowPage(game.runSlots and not state.startSlot and "replace_slots" or "levels")
                else
                    self:ShowPage(action.id)
                end
            end) })
    end
    local artWidth, artHeight = 1920*scale, 1080*scale
    local backdrop = UI.Panel { position = "absolute", left = (w-artWidth)/2, top = (h-artHeight)/2,
        width = artWidth, height = artHeight, pointerEvents = "none", borderRadius = 0,
        backgroundImage = "ui/title/meadow.png" }
    self.root = UI.Panel { id = "title_screen", visible = state.open, position = "absolute",
        left = 0, right = 0, top = 0, bottom = 0, backgroundColor = ink, borderRadius = 0,
        children = { backdrop, self.buttons } }
    self:ShowPage(state.page)
    return self
end

return Menu
