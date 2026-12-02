local UI = require("urhox-libs/UI")
local GameAudio = require("Game.Audio")
local C = require("Game.Config")
local A = require("Game.Art")
local S = require("Game.Simulation")
local Snapshot = require("Game.RunSnapshot")
local TitleMenu = require("Game.TitleMenu")
---@class FoodChainView
---@field game GameSimulationState
---@field content SafeAreaView
---@field menu FoodChainTitleMenu
---@field labels table<string, Label>
---@field cards table<string, Panel>
---@field candidates table<string, Panel>
---@field showCandidatePage? fun(page:integer)
---@field marks table<string, Label>
---@field locks table<string, Panel>
---@field slots {panel:Panel, contents:Panel, portrait:Panel, name:Label, cost:Label, empty:Label, number:Label, cooldownLabel:Label, cooldownFraction:number}[]
---@field slotNameSizes table<string, number>
---@field shortSidebar boolean
---@field selectionMeter Panel[]
---@field selection Panel
---@field battleBody Panel
---@field battleHud Panel
---@field returnTitleButton Button
---@field lineupKey? string
---@field pips Panel[]
---@field pipRow Panel
---@field levelSelectButton Button
---@field nextLevelButton Button
---@field lastKey string
---@field lastWaveAnimals? integer
---@field helpOpen boolean
---@field wasPaused boolean
---@field root Panel
---@field pauseButton Button
---@field speedButton Button
---@field helpButton Button
---@field startButton Button
---@field upgradeButton Button
---@field sellButton Button
---@field pauseOverlay Panel
---@field waveAnimals Panel
---@field modal Panel
---@field modalTitle Label
---@field modalLines Label[]
---@field modalAction Button
local View = {}

local P = {
    paper = { 228, 224, 195, 255 }, white = { 255, 247, 218, 255 },
    ink = { 42, 68, 53, 255 }, muted = { 84, 102, 81, 255 },
    green = { 53, 105, 76, 255 }, line = { 151, 162, 124, 255 },
    soft = { 212, 223, 184, 255 }, gold = { 220, 172, 78, 255 },
    cooldownShade = { 80, 80, 80, 133 }, cooldownBadge = { 72, 82, 75, 255 },
}

local Draw = UI.Widget:Extend("FoodChainDrawing")
function Draw:Render(v)
    local l = self:GetAbsoluteLayout()
    if self.props.draw then self.props.draw(v, l) end
end

local function label(text, size, tint, extra)
    local p = { text = text, fontSize = size, fontColor = tint or P.ink, lineHeight = 1.25 }
    for k, value in pairs(extra or {}) do p[k] = value end
    return UI.Label(p)
end

local function fittedSize(text, size, width, weight)
    local measured = UI.MeasureTextWidth(text, UI.Theme.FontSize(size), UI.Theme.FontFace(nil, weight), 0)
    return size * math.min(1, math.max(1, width - 2) / math.max(1, measured))
end

local function icon(kind, tint, size)
    size = size or 30
    return Draw {
        width = size, height = size, pointerEvents = "none",
        draw = function(v, l) A.icon(v, kind, l.x + l.w / 2, l.y + l.h / 2, l.w / 40, tint) end,
    }
end

local function incomingAnimal(kind)
    return Draw {
        id = "incoming_" .. kind, width = 21, height = "100%", flexShrink = 1, pointerEvents = "none",
        draw = function(v, l)
            A.animal(v, kind, l.x + l.w / 2, l.y + l.h / 2, math.min(l.w / 88, l.h / 64), 1, 0)
        end,
    }
end

local function button(text, callback, extra)
    local p = {
        text = text, height = 38, fontSize = 12, borderRadius = 0, borderWidth = 0,
        backgroundColor = P.green, hoverBackgroundColor = { 65, 122, 87, 255 },
        pressedBackgroundColor = { 40, 85, 60, 255 }, textColor = P.white,
        onClick = GameAudio.button(callback), paddingHorizontal = 12,
    }
    for k, value in pairs(extra or {}) do p[k] = value end
    return UI.Button(p)
end

local function quietButton(text, callback, extra)
    local p = {
        backgroundColor = P.soft, hoverBackgroundColor = { 221, 231, 204, 255 },
        pressedBackgroundColor = { 210, 222, 195, 255 }, textColor = P.green,
    }
    for k, value in pairs(extra or {}) do p[k] = value end
    return button(text, callback, p)
end

-- Both screens show the same eight numbered positions. Only their contents change.
local function lineupSlot(self, i, compact)
    local g = self.game
    local portrait = UI.Panel { height = compact and 37 or 51, width = "100%", borderRadius = 0, pointerEvents = "none",
        children = { Draw { width = "100%", height = "100%", pointerEvents = "none", draw = function(v, l)
            local kind = g.lineup[i]
            if kind then A.animal(v, kind, l.x+l.w/2, l.y+l.h/2, math.min(l.w/90, l.h/70), 1, 0) end
        end } } }
    local name = label("", compact and 12 or 15, P.ink, { width = "100%", height = compact and 20 or 25,
        textAlign = "center", fontWeight = "bold" })
    local cost = label("", 11, P.green, { width = 29, height = 19, fontWeight = "bold" })
    local contents = UI.Panel { width = "100%", alignItems = "center", justifyContent = "center", pointerEvents = "none",
        children = { portrait, name, UI.Panel { flexDirection = "row", alignItems = "center", gap = 3,
            children = { icon("leaf", P.green, 14), cost } } } }
    local empty = label("+", 20, P.line, { pointerEvents = "none" })
    local number = label(tostring(i), 10, P.muted, { position = "absolute", top = 4, left = 5,
        width = 16, textAlign = "center", fontWeight = "bold", pointerEvents = "none" })
    local cooldownLabel = label("", compact and 9 or 10, P.white, {
        position = "absolute", right = 4, top = 4, minWidth = compact and 23 or 27, paddingHorizontal = 2, maxLines = 1,
        textAlign = "center", fontWeight = "bold", backgroundColor = P.cooldownBadge,
        visible = false, pointerEvents = "none",
    })
    local slot = { contents = contents, portrait = portrait, name = name, cost = cost,
        empty = empty, number = number, cooldownLabel = cooldownLabel, cooldownFraction = 0.0 }
    local shade = Draw {
        position = "absolute", left = 0, right = 0, top = 0, bottom = 0, pointerEvents = "none",
        draw = function(v, l)
            local h = l.h * slot.cooldownFraction
            if h > 0 then A.box(v, l.x, l.y + l.h - h, l.w, h, P.cooldownShade) end
        end,
    }
    local panel = UI.Panel { id = "lineup_slot_" .. i, flexGrow = 1, flexBasis = 0, flexShrink = 1,
        height = "100%", padding = 4, borderRadius = 0, borderWidth = 1, borderColor = P.line,
        alignItems = "center", justifyContent = "center",
        onClick = function()
            local kind = g.lineup[i]
            if not kind then return end
            if g.state == "choosing" then S.toggleLineup(g, kind) else S.select(g, kind) end
        end, children = { contents, empty, number, shade, cooldownLabel } }
    slot.panel = panel
    self.slots[i] = slot
    return panel
end

local function selectionPanel(self, compact, contentWidth)
    local g = self.game
    local pageSize = C.lineupSlots
    local pageCount = math.max(1, math.ceil(#C.order/pageSize))
    local page = 1
    local rowPadding, rowGap = compact and 8 or 20, compact and 5 or 12
    local cardPadding = compact and 4 or 7
    local textWidth = (contentWidth - 2 * rowPadding - (pageSize - 1) * rowGap) / pageSize - 2 * cardPadding
    local costHeight = compact and 20 or 25
    local row = UI.Panel { id = "candidate_row", flexGrow = 1, flexBasis = 0, flexShrink = 1,
        padding = rowPadding, flexDirection = "row", gap = rowGap }
    local function addPosition(content)
        row:AddChild(UI.Panel { flexGrow = 1, flexBasis = 0, flexShrink = 1,
            pointerEvents = "box-none", children = { content } })
    end
    local function showPage(n)
        page = math.max(1, math.min(pageCount, n))
        for i, position in ipairs(row:GetChildren()) do
            position:SetVisible(math.ceil(i/pageSize) == page)
        end
        if self.labels.page then self.labels.page:SetText(page .. " / " .. pageCount) end
    end
    local meter = UI.Panel { flexDirection = "row", gap = 3 }
    for i = 1, C.lineupSlots do
        local segment = UI.Panel { width = compact and 8 or 12, height = 4 }
        self.selectionMeter[i] = segment
        meter:AddChild(segment)
    end
    self.labels.chosen = label("", compact and 18 or 24, P.white, { fontWeight = "bold" })
    local banner = UI.Panel { backgroundColor = P.green, paddingHorizontal = compact and 12 or 22, borderRadius = 0,
        height = compact and 63 or 95, flexDirection = "row", alignItems = "center", gap = 8, children = {
            UI.Panel { flexGrow = 1, flexBasis = 0, gap = 3, children = {
                label("选择出战守卫", compact and 20 or 28, P.white, { width = "100%", fontWeight = "bold" }),
                label("点选已解锁的守卫，再点一次即可移出阵容。", compact and 10 or 13, P.soft, { width = "100%" }),
            } },
            UI.Panel { alignItems = "flex-end", gap = 5, children = { self.labels.chosen, meter } },
        } }
    for _, kind in ipairs(C.order) do
        local def = C.towers[kind]
        local mark = label("", compact and 12 or 16, P.white, { position = "absolute", top = 4, right = 4,
            width = compact and 16 or 22, height = compact and 16 or 22, textAlign = "center",
            borderWidth = 1, borderColor = P.line, fontWeight = "bold", pointerEvents = "none" })
        self.marks[kind] = mark
        local lockSize = compact and 36 or 50
        local lock = UI.Panel { id = "lock_" .. kind, position = "absolute", left = 0, right = 0, top = 0, bottom = 0,
            pointerEvents = "none", borderRadius = 0, backgroundColor = { 87, 91, 94, 150 },
            justifyContent = "center", alignItems = "center", children = {
                UI.Panel { width = lockSize, height = lockSize, maxWidth = "100%", maxHeight = "100%",
                    pointerEvents = "none", borderRadius = 0,
                    backgroundImage = "ui/guardian-lock.png", backgroundFit = "contain" },
            } }
        self.locks[kind] = lock
        local card = UI.Panel { id = "candidate_" .. kind, flexGrow = 1, flexShrink = 1, flexBasis = 0,
            padding = cardPadding, gap = compact and 2 or 6, borderRadius = 0,
            backgroundColor = P.white, borderColor = P.line, borderWidth = 1,
            onClick = function() S.toggleLineup(g, kind) end,
            children = {
                UI.Panel { backgroundColor = def.pale, borderRadius = 0, flexGrow = 1, flexBasis = 0,
                    alignItems = "center", justifyContent = "center", pointerEvents = "none",
                    children = { Draw { width = "85%", height = "85%", pointerEvents = "none", draw = function(v, l)
                        A.animal(v, kind, l.x+l.w/2, l.y+l.h/2, math.min(l.w/90, l.h/70, 2.2), 1, 0)
                    end }, mark, lock } },
                -- Explicit line boxes keep Web font measurement from resizing the portrait.
                label(def.name, fittedSize(def.name, compact and 15 or 21, textWidth, "bold"), P.ink,
                    { width = "100%", height = compact and 25 or 35, fontWeight = "bold", pointerEvents = "none" }),
                label(def.role, fittedSize(def.role, compact and 10 or 13, textWidth), P.muted,
                    { width = "100%", height = compact and 17 or 22, pointerEvents = "none" }),
                UI.Panel { height = 1, backgroundColor = P.line, pointerEvents = "none" },
                UI.Panel { height = costHeight, flexDirection = "row", alignItems = "center", gap = 3, pointerEvents = "none", children = {
                    icon("leaf", P.green, compact and 13 or 17),
                    label(tostring(def.cost), compact and 12 or 15, P.green, { width = 0, flexGrow = 1,
                        height = costHeight, fontWeight = "bold" }),
                    label("能量", compact and 9 or 11, P.muted, { width = compact and 26 or 32,
                        height = costHeight, textAlign = "right", visible = textWidth >= (compact and 76 or 96) }),
                } },
            } }
        addPosition(card)
        self.candidates[kind] = card
    end
    local boxSize = compact and 32 or 44
    for i = #C.order + 1, pageCount * pageSize do
        addPosition(UI.Panel { id = "candidate_placeholder_" .. i, flexGrow = 1, borderRadius = 0,
            backgroundColor = { 231, 231, 207, 255 }, alignItems = "center", justifyContent = "center",
            pointerEvents = "none", children = {
                UI.Panel { width = boxSize, height = boxSize, borderWidth = 2, borderRadius = 0,
                    borderColor = P.line, pointerEvents = "none" },
            } })
    end
    local panel = UI.Panel { flexGrow = 1, flexShrink = 1, flexBasis = 0, borderRadius = 0, backgroundColor = P.white,
        borderWidth = 1, borderColor = P.line, children = { banner, row } }
    if pageCount > 1 then
        self.labels.page = label("", 12, P.ink)
        panel:AddChild(UI.Panel { flexDirection = "row", justifyContent = "center", alignItems = "center", gap = 12,
            children = { quietButton("上一页", function() showPage(page-1) end, { id = "candidates_prev", height = 28 }), self.labels.page,
                quietButton("下一页", function() showPage(page+1) end, { id = "candidates_next", height = 28 }) } })
        self.showCandidatePage = showPage
    end
    return panel
end

---@param g GameSimulationState
---@param menuState? FoodChainMenuState
---@return FoodChainView
function View.new(g, menuState)
    local self = setmetatable({}, { __index = View })
    self:Init(g, menuState or { open = false, page = "home", index = 1, enemies = false })
    return self
end

---@param g GameSimulationState
function View:Init(g, menuState)
    self.game = g
    self.labels, self.cards, self.pips = {}, {}, {}
    self.candidates, self.marks, self.locks, self.slots, self.selectionMeter = {}, {}, {}, {}, {}
    self.lastKey, self.helpOpen, self.wasPaused = "", false, false
    local _, _, safeWidth, safeHeight = UI.GetSafeContentArea()
    local compact = safeHeight < 660 or safeWidth < 1100
    local outerPadding = compact and 12 or 22
    local contentWidth = safeWidth - 2 * outerPadding
    local sideWidth = compact and 212 or 244
    -- The full-height roster and header leave less vertical room for the sidebar in landscape.
    local shortSidebar = safeHeight < (compact and 600 or 720)
    self.shortSidebar = shortSidebar
    local function field(key, text, size, tint, extra)
        local w = label(text, size, tint, extra)
        self.labels[key] = w
        return w
    end
    local function act(fn)
        return function() fn() self.lastKey = "" end
    end

    self.pauseButton = quietButton("暂停", act(function() S.togglePause(g) end), { width = 58, height = 40, fontSize = 11 })
    self.speedButton = quietButton("1×", act(function() S.toggleSpeed(g) end), { width = 48, height = 40, fontSize = 13 })
    self.helpButton = quietButton("?", function() self:Help(true) end, { width = 40, height = 40, fontSize = 16 })

    local function stat(kind, caption, key, value)
        return UI.Panel {
            flexDirection = "row", alignItems = "center", gap = compact and 6 or 8, width = compact and 106 or 128,
            children = { icon(kind, P.green, compact and 24 or 30), UI.Panel { flexGrow = 1, flexBasis = 0, gap = 1, children = {
                label(caption, 9, P.muted, { width = "100%", height = 16 }),
                field(key, value, compact and 14.5 or 19, P.ink,
                    { width = "100%", height = compact and 24 or 30, fontWeight = "bold" }),
            } } },
        }
    end

    self.battleHud = UI.Panel { flexDirection = "row", alignItems = "center", gap = compact and 9 or 14,
        children = {
            stat("leaf", "生态能量", "energy", tostring(g.level.initialEnergy)),
            stat("shield", "核心活力", "hp", g.maxHp .. " / " .. g.maxHp),
            stat("flag", "守护进度", "wave", string.format("01 / %02d", #g.level.waves)),
            UI.Panel { width = 1, height = 32, backgroundColor = P.line, marginRight = 4 },
            self.speedButton, self.pauseButton, self.helpButton,
        } }
    self.returnTitleButton = quietButton("主菜单", function() self:SetTitleOpen(true) end,
        { id = "return_title", width = 68, height = 34 })
    local header = UI.Panel {
        height = compact and 52 or 66, flexDirection = "row", alignItems = "center", gap = compact and 9 or 14,
        children = {
            UI.Panel { width = 48, height = 48, borderRadius = 0, backgroundColor = P.green,
                justifyContent = "center", alignItems = "center", children = { icon("leaf", { 232, 239, 191, 255 }, 34) } },
            UI.Panel { gap = 2, children = {
                label("食物链防线", compact and 19 or 23, P.ink, { fontWeight = "bold", letterSpacing = 1 }),
                label(compact and "FOOD CHAIN" or "FOOD CHAIN  /  守护每一份生机", 8.5, P.muted, { letterSpacing = 1.1 }),
            } },
            UI.Spacer(),
            self.battleHud, self.returnTitleButton,
        },
    }

    self.board = Draw {
        id = "battlefield", position = "absolute", left = 0, right = 0, top = 0, bottom = 0,
        draw = function(v, l)
            nvgSave(v)
            nvgIntersectScissor(v, l.x, l.y, l.w, l.h)
            local left, top, scale = self:BoardTransform()
            A.backdrop(v, l)
            nvgTranslate(v, left, top)
            nvgScale(v, scale, scale)
            A.map(v, g)
            nvgRestore(v)
        end,
        onPointerMove = function(event)
            if event.pointerType == "mouse" and not self.helpOpen then
                S.hover(g, self:BoardPoint(event.x, event.y))
            end
        end,
        onPointerLeave = function(event)
            if event.pointerType == "mouse" then S.hover(g, nil) end
        end,
        onClick = function(_, event)
            if event and not self.helpOpen then
                local x, y = self:BoardPoint(event.x, event.y)
                S.clickAt(g, x, y, event.pointerType == "touch")
            end
        end,
    }

    self.pauseOverlay = UI.Panel {
        position = "absolute", left = 0, right = 0, top = 0, bottom = 0, visible = false,
        backgroundColor = { 241, 245, 224, 155 }, justifyContent = "center", alignItems = "center",
        children = { UI.Panel { backgroundColor = P.white, borderRadius = 0, padding = 24, gap = 12, alignItems = "center", children = {
            label("林间小憩", 25, P.green, { fontWeight = "bold" }),
            label("战斗已暂停，让自然歇一会儿。", 12, P.muted),
            button("继续守护", act(function() S.togglePause(g) end), { width = 160 }),
            quietButton("保存并返回主菜单", function() self:SetTitleOpen(true) end,
                { id = "pause_save_exit", width = 160, height = 34 }),
        } } },
    }

    local map = UI.Panel {
        flexGrow = 1, flexBasis = 0, flexShrink = 1, borderRadius = 0,
        backgroundColor = { 222, 233, 196, 255 }, overflow = "hidden", pointerEvents = "box-none",
        children = {
            UI.Panel { height = 28, flexDirection = "row", alignItems = "center", paddingHorizontal = 12, gap = 10,
                backgroundColor = P.green, children = {
                    field("levelName", g.level.name, 13, P.white, { fontWeight = "bold" }),
                    UI.Spacer(), field("guardians", "", 11, P.white),
                } },
            UI.Panel { flexGrow = 1, flexBasis = 0, children = { self.board } },
            UI.Panel { height = 24, alignItems = "center", justifyContent = "center", backgroundColor = P.soft,
                children = { field("notice", "选择守卫，点击地图部署", 10, P.ink) } },
            self.pauseOverlay,
        },
    }

    local pipRow = UI.Panel { flexDirection = "row", gap = 5, height = 6 }
    self.pipRow = pipRow
    self.waveAnimals = UI.Panel { flexDirection = "row", gap = 2, height = shortSidebar and 19 or 30, alignItems = "center" }
    local wavePanel = UI.Panel {
        padding = shortSidebar and 8 or (compact and 12 or 16), gap = shortSidebar and 3 or (compact and 4 or 8),
        borderRadius = 0, backgroundColor = P.white,
        children = {
            UI.Panel { height = 17, flexDirection = "row", alignItems = "center", children = {
                field("phase", "准备阶段", 10, P.green, { fontWeight = "bold" }), UI.Spacer(),
                field("waveNumber", "WAVE 01", 9, P.muted, { width = 64, textAlign = "right", letterSpacing = 1 }),
            } },
            UI.Panel { height = shortSidebar and 24 or 27, flexDirection = "row", gap = 4, alignItems = "center", children = {
                field("waveName", "草丛的动静", shortSidebar and 14 or 16, P.ink,
                    { flexGrow = 1, flexBasis = 0, maxLines = 1, fontWeight = "bold" }),
                field("incoming", "", 10, P.muted),
            } },
            pipRow, self.waveAnimals,
        },
    }

    local portraitHeight = shortSidebar and 36 or 60
    self.focusAnimal = Draw { width = portraitHeight + 10, height = portraitHeight, pointerEvents = "none", draw = function(v, l)
        local side = l.h - 2
        A.box(v, l.x + (l.w-side)/2, l.y + 1, side, side, C.towers[g.selectedKind].pale)
        A.animal(v, g.selectedKind, l.x + l.w / 2, l.y + l.h / 2 + 1, 0.62 * l.h / 60, 1, g.time * 1.5)
    end }
    self.upgradeButton = button("点击地图部署", act(function()
        S.upgrade(g)
    end), { width = shortSidebar and 0 or "100%", flexGrow = shortSidebar and 3 or 0,
        height = shortSidebar and 30 or 36, fontSize = shortSidebar and 9 or 11, paddingHorizontal = shortSidebar and 3 or 12 })
    self.sellButton = quietButton("取消选择", act(function()
        if g.selectedTower then S.sell(g) else S.cancel(g) end
    end), { width = shortSidebar and 0 or "100%", flexGrow = shortSidebar and 2 or 0,
        height = shortSidebar and 30 or 29, fontSize = 9, paddingHorizontal = shortSidebar and 3 or 12 })
    local focus = UI.Panel {
        flexGrow = 1, flexShrink = 1, flexBasis = 0, padding = shortSidebar and 8 or (compact and 12 or 14), gap = shortSidebar and 2 or 4,
        borderRadius = 0, backgroundColor = P.white,
        children = {
            field("focusCaption", "守卫档案  /  GUARDIAN", 8, P.muted, { letterSpacing = 1, visible = not compact and not shortSidebar }),
            UI.Panel { flexDirection = "row", alignItems = "center", gap = 8, height = portraitHeight, children = {
                self.focusAnimal,
                UI.Panel { flexGrow = 1, flexBasis = 0, height = portraitHeight, flexDirection = shortSidebar and "row" or "column",
                    alignItems = shortSidebar and "center" or "stretch", justifyContent = "center", gap = shortSidebar and 4 or 2, children = {
                    field("focusName", "赤狐", compact and 15 or 17, P.ink, { width = shortSidebar and 0 or "100%",
                        flexGrow = shortSidebar and 1 or 0, height = compact and 26 or 30, fontWeight = "bold" }),
                    field("focusLevel", "", 10, P.muted, { width = shortSidebar and 32 or "100%", height = 18, visible = false }),
                } },
            } },
            UI.Panel { height = 1, backgroundColor = P.line },
            UI.Panel { gap = 3, children = {
                field("description", "", 9, P.muted),
                field("description2", "", 9, P.muted),
            } },
            UI.Panel { flexDirection = "row", gap = compact and 6 or 10, children = {
                UI.Panel { flexGrow = 1, flexBasis = 0, gap = 3, children = { label("捕获力", 8, P.muted), field("power", "32", compact and 13 or 15, P.ink, { width = "100%", fontWeight = "bold" }) } },
                UI.Panel { flexGrow = 1, flexBasis = 0, gap = 3, children = { label("守护范围", 8, P.muted), field("range", "175", compact and 13 or 15, P.ink, { width = "100%", fontWeight = "bold" }) } },
                UI.Panel { width = 66, gap = 3, children = { label("克制", 8, P.muted), field("prey", "野兔", 12, P.green, { width = "100%", fontWeight = "bold" }) } },
            } },
            UI.Spacer(), UI.Panel { flexDirection = shortSidebar and "row" or "column", gap = 4,
                children = { self.upgradeButton, self.sellButton } },
        },
    }

    self.battleBody = UI.Panel {
        flexDirection = "row", flexGrow = 1, flexBasis = 0, flexShrink = 1, gap = 16,
        children = { map, UI.Panel { width = sideWidth, gap = shortSidebar and 6 or 12, children = { wavePanel, focus } } },
    }

    self.selection = selectionPanel(self, compact, contentWidth)
    local rosterGap, actionGap = compact and 4 or 8, compact and 8 or 16
    local actionWidth = compact and 136 or sideWidth
    local slotWidth = (contentWidth - actionWidth - actionGap - (C.lineupSlots - 1) * rosterGap) / C.lineupSlots
    self.slotNameSizes = {}
    for _, kind in ipairs(C.order) do
        self.slotNameSizes[kind] = fittedSize(C.towers[kind].name, compact and 12 or 15, slotWidth - 8, "bold")
    end
    local roster = UI.Panel { flexDirection = "row", gap = rosterGap, flexGrow = 1, flexBasis = 0 }
    for i = 1, C.lineupSlots do roster:AddChild(lineupSlot(self, i, compact)) end
    self.startButton = button("", act(function()
        if g.state == "choosing" then S.confirmLineup(g) else S.startWave(g) end
    end), { height = compact and 40 or 52, width = "100%", fontSize = 14 })
    local slotHeight = compact and 84 or 105
    local footer = UI.Panel {
        height = slotHeight + 37, gap = 8,
        children = {
            UI.Panel { flexDirection = "row", alignItems = "center", height = compact and 23 or 27, children = {
                field("footerTitle", "", compact and 13 or 16, P.ink, { fontWeight = "bold" }),
                field("footerHint", "", 10, P.muted, { marginLeft = 8 }), UI.Spacer(),
                field("caught", "已驱离  0", 10, P.green),
            } },
            UI.Panel { height = slotHeight, flexDirection = "row", gap = actionGap, children = {
                roster,
                UI.Panel { width = actionWidth, justifyContent = "center", gap = 10, children = {
                    self.startButton, field("bonus", "每波结束恢复生态能量", 9, P.muted, { textAlign = "center" }),
                } },
            } },
        },
    }

    self.modalTitle = label("守住食物链", 25, P.ink, { fontWeight = "bold", textAlign = "center" })
    self.modalLines = {}
    local modalText = UI.Panel { width = "100%", gap = 6 }
    for i = 1, 5 do
        local line = label("", 11, P.muted, { textAlign = "center", width = "100%", whiteSpace = "normal" })
        self.modalLines[i] = line
        modalText:AddChild(line)
    end
    self.levelSelectButton = quietButton("返回选关", function()
        if self:SetTitleOpen(true) then
            self.menu.state.startSlot = g.runSlot
            self.menu:ShowPage("levels")
        end
    end, { id = "result_levels", flexGrow = 1, flexBasis = 0, height = 40, visible = false })
    self.nextLevelButton = button("进入下一关", function()
        local level = g.campaign:nextLevel(g.level.id)
        if level then self:StartLevel(level) end
    end, { id = "result_next", width = "100%", height = 40, visible = false })
    self.modalAction = button("返回草甸", function() self:Help(false) end, { flexGrow = 1, flexBasis = 0, height = 40, fontSize = 13 })
    self.modal = UI.Panel {
        visible = false, position = "absolute", left = 0, right = 0, top = 0, bottom = 0,
        backgroundColor = { 31, 59, 43, 125 }, alignItems = "center", justifyContent = "center", zIndex = 20,
        children = { UI.Panel { width = 430, maxWidth = "90%", borderRadius = 0, backgroundColor = P.white, padding = compact and 16 or 26, gap = compact and 8 or 12, alignItems = "center", children = {
            icon("leaf", P.green, compact and 34 or 46), self.modalTitle, modalText, self.nextLevelButton,
            UI.Panel { width = "100%", flexDirection = "row", gap = 8, children = { self.modalAction, self.levelSelectButton } },
        } } },
    }

    self.content = UI.SafeAreaView { width = "100%", height = "100%", padding = outerPadding,
        gap = compact and 8 or 13, visible = not menuState.open,
        children = { header, UI.Panel { height = 1, backgroundColor = P.line }, self.selection, self.battleBody, footer } }
    self.menu = TitleMenu.new(g, menuState, function(level, slot)
        return self:StartLevel(level, slot)
    end, function(slot)
        return self:ResumeSlot(slot)
    end)
    self:SyncLevel()
    self.root = UI.Panel {
        width = "100%", height = "100%", backgroundColor = P.paper, pointerEvents = "box-none",
        children = {
            self.content, self.modal, self.menu.root,
        },
    }
    UI.SetRoot(self.root)
    self:Update()
end

function View:EnterRun(fresh, slot)
    local g = self.game
    S.replace(g, fresh)
    g.runSlot = slot
    self.menu.state.levelIndex = g.campaign.indices[g.level.id]
    self.helpOpen = false
    self.modal:SetVisible(false)
    self:SyncLevel()
    self:SetTitleOpen(false)
end

function View:StartLevel(level, slot)
    local g = self.game
    if not g.campaign:canPlay(level.id) then return false end
    local fresh = S.new(g.defaultSpeed, level, g.campaign)
    if g.runSlots then
        slot = slot or g.runSlot or g.runSlots:firstEmpty()
        if not slot or not g.runSlots:write(slot, Snapshot.capture(fresh)) then
            if not self.menu.state.open then UI.Toast.Show("存档失败，请重试。", { type = "error" }) end
            return false
        end
    end
    self:EnterRun(fresh, slot)
    return true
end

function View:ResumeSlot(slot)
    local g = self.game
    local saved = g.runSlots and g.runSlots:read(slot)
    if not saved then return false end
    local fresh, reason = Snapshot.restore(saved, g.campaign, g.defaultSpeed)
    if not fresh then return false, reason end
    self:EnterRun(fresh, slot)
    return true
end

function View:SaveRun()
    local g = self.game
    if self.menu.state.open or not g.runSlot or not g.runSlots then return true end
    ---@type boolean, table<string, any>|string
    local ok, saved = pcall(Snapshot.capture, g)
    if not ok or type(saved) ~= "table" then
        print("[战局存档] 无法记录当前战局：" .. tostring(saved))
        return false
    end
    if self.helpOpen then saved.paused = self.wasPaused end
    return g.runSlots:write(g.runSlot, saved)
end

function View:SyncLevel()
    local g = self.game
    if self.showCandidatePage then
        local page = 1
        for i, kind in ipairs(C.order) do
            if C.towers[kind].unlockStage == g.campaign.indices[g.level.id] then
                page = math.ceil(i/C.lineupSlots)
                break
            end
        end
        self.showCandidatePage(page)
    end
    self.labels.levelName:SetText(g.level.name)
    self.pipRow:ClearChildren()
    self.pips = {}
    self.lastWaveAnimals, self.lineupKey, self.lastKey = nil, "", ""
    for i = 1, #g.level.waves do
        local pip = UI.Panel { flexGrow = 1, flexBasis = 0, height = 5, borderRadius = 0, backgroundColor = P.line }
        self.pipRow:AddChild(pip)
        self.pips[i] = pip
    end
end

function View:SetTitleOpen(open)
    if open then
        if not self:SaveRun() then
            UI.Toast.Show("存档失败，请重试。", { type = "error" })
            return false
        end
        self.modal:SetVisible(false)
    end
    self.menu.state.open = open
    self.menu.root:SetVisible(open)
    self.content:SetVisible(not open)
    if open then self.menu:ShowPage("home") else self:Update() end
    return true
end

function View:BoardTransform()
    local l = self.board:GetAbsoluteLayout()
    local scale = math.max(0.001, math.min((l.w - 8) / self.game.level.width, (l.h - 8) / self.game.level.height))
    return l.x + (l.w - self.game.level.width * scale) / 2, l.y + (l.h - self.game.level.height * scale) / 2, scale
end

function View:BoardPoint(x, y)
    local left, top, scale = self:BoardTransform()
    local bx, by = (x-left)/scale, (y-top)/scale
    if bx >= 0 and by >= 0 and bx < self.game.level.width and by < self.game.level.height then return bx, by end
    return nil, nil
end

function View:SetModalLines(lines)
    for i, line in ipairs(self.modalLines) do
        local text = lines[i] or ""
        line:SetText(text)
        line:SetVisible(text ~= "")
    end
end

function View:Help(open)
    local g = self.game
    if g.state == "won" or g.state == "lost" then return end
    if open then
        S.hover(g, nil)
        self.wasPaused = g.paused
        g.paused = true
        self.helpOpen = true
        self.levelSelectButton:SetVisible(false)
        self.nextLevelButton:SetVisible(false)
        self.modalTitle:SetText("田野守护指南")
        self:SetModalLines({
            "1  选卡点格部署，触屏点同格两次。灰层退尽后可再部署同种守卫。",
            "2  每格一名，上限 " .. g.level.maxGuardians .. " 名。点守卫升级或回收。首波前全额退还，开波后退还 65%。",
            "3  绿色 ↑ 提升特色能力 20%，红色 ↓ 降低 20%。",
            "4  满员且全员至少 3 级可逐只专精。捕获力再增 4%，克制从 1.8 倍升至 2.15 倍。",
            "5  动物沿土路从红旗前往古树，守住全部 " .. #g.level.waves .. " 波。",
        })
        self.modalAction:SetText("明白了，开始守护")
        self.modalAction.props.onClick = GameAudio.button(function() self:Help(false) end)
    else
        g.paused = self.wasPaused
        self.helpOpen = false
    end
    self.modal:SetVisible(open)
    self.lastKey = ""
end

local affinityLabels = { rate = "攻速", damage = "伤害", range = "射程", splash = "群攻半径" }
local function displayNumber(n)
    return (string.format("%.1f", n):gsub("%.0$", ""))
end

function View:UpdateLineup(choosing)
    local g = self.game
    -- Once confirmed, membership and order are fixed until the next game.
    local key = choosing and ("choose:" .. g.campaign.frontier .. ":" .. table.concat(g.lineup, "|")) or "battle"
    if self.lineupKey == key then return end
    self.lineupKey, self.lastKey = key, ""
    self.selection:SetVisible(choosing)
    self.returnTitleButton:SetVisible(choosing)
    self.battleBody:SetVisible(not choosing)
    self.battleHud:SetVisible(not choosing)
    self.labels.caught:SetVisible(not choosing)
    self.labels.footerTitle:SetText(choosing and "出战阵容" or "部署守卫")
    self.labels.footerHint:SetText(choosing and (g.level.name .. " · 按点选顺序出战") or "点击守卫或按对应数字键，再点击地图部署")
    self.cards = {}
    for i, slot in ipairs(self.slots) do
        local kind = g.lineup[i]
        slot.contents:SetVisible(kind ~= nil)
        slot.empty:SetVisible(kind == nil)
        slot.empty:SetText(choosing and "+" or "−")
        slot.panel:SetStyle({ borderWidth = 1, borderColor = P.line,
            backgroundColor = kind and P.white or { 221, 223, 197, 255 } })
        slot.number:SetStyle({ backgroundColor = P.soft, fontColor = P.muted })
        if kind then
            self.cards[kind] = slot.panel
            local def = C.towers[kind]
            slot.portrait:SetStyle({ backgroundColor = def.pale })
            slot.name:SetText(def.name)
            slot.name:SetFontSize(self.slotNameSizes[kind])
            slot.cost:SetText(tostring(def.cost))
        end
    end
    if choosing then
        local count = #g.lineup
        local available = 0
        for _, kind in ipairs(C.order) do
            if g.campaign:canPick(kind) then available = available + 1 end
        end
        local counter = count .. " / " .. math.min(available, C.lineupSlots)
        self.labels.chosen:SetText("已选   " .. counter)
        self.labels.bonus:SetText("已选 " .. counter .. " 种守卫")
        self.startButton:SetText("确认出战  →")
        self.startButton:SetDisabled(count == 0)
        for i, segment in ipairs(self.selectionMeter) do
            segment:SetStyle({ backgroundColor = i <= count and P.soft or { 99, 131, 104, 255 } })
        end
        for kind, card in pairs(self.candidates) do
            local chosen = self.cards[kind] ~= nil
            local open = g.campaign:canPick(kind)
            self.locks[kind]:SetVisible(not open)
            card:SetStyle({ borderWidth = chosen and 3 or 1, borderColor = chosen and P.green or P.line,
                backgroundColor = open and P.white or { 156, 155, 145, 255 },
                pointerEvents = open and "auto" or "none" })
            self.marks[kind]:SetText(chosen and "✓" or "")
            self.marks[kind]:SetStyle({ backgroundColor = chosen and P.green or P.white })
        end
    end
end

function View:Update()
    if self.menu.state.open then return end
    local g = self.game
    self:UpdateLineup(g.state == "choosing")
    -- 卡面每帧读取对局进度，独立于下方其余 HUD 的内容缓存。
    for i, slot in ipairs(self.slots) do
        local kind = g.lineup[i]
        local remaining = kind and S.deployRemaining(g, kind) or 0
        slot.cooldownFraction = remaining > 0 and remaining / C.towers[kind].deployCooldown or 0
        slot.cooldownLabel:SetVisible(remaining > 0)
        if remaining > 0 then slot.cooldownLabel:SetText(math.ceil(remaining) .. "秒") end
    end
    if g.state == "choosing" then return end
    local tower = g.selectedTower
    local cell = tower and tower.cell or g.preview
    local habitat = tower and tower.habitat
    local status = ""
    if g.preview then
        local state, reason, ground = S.placement(g, g.preview.x, g.preview.y)
        habitat = ground
        status = g.pending and state == "ready" and "再点此格部署" or reason
    end
    local key = table.concat({ g.energy, g.hp, g.wave, g.state, tostring(g.paused), g.speed,
        g.selectedKind, tostring(g.deploying), tower and tower.id or 0, tower and tower.level or 0,
        #g.towers, habitat or "", cell and cell.ground or "", status, g.kills, g.spawned, g.resolved, g.notice }, "|")
    if key == self.lastKey then return end
    self.lastKey = key
    local function set(id, text) self.labels[id]:SetText(text) end
    local number = math.min(#g.level.waves, g.state == "ready" and g.wave + 1 or math.max(1, g.wave))
    local wave = g.level.waves[number]
    set("energy", tostring(g.energy))
    set("guardians", string.format("守卫 %d/%d", #g.towers, g.level.maxGuardians))
    set("hp", tostring(g.hp) .. " / " .. tostring(g.maxHp))
    set("wave", string.format("%02d / %02d", number, #g.level.waves))
    set("waveNumber", string.format("WAVE %02d", number))
    set("waveName", wave.name)
    set("phase", g.state == "wave" and "迁徙进行中" or "准备阶段")
    set("incoming", g.state == "wave" and string.format("%d/%d 只", g.spawned, wave.count) or string.format("共 %d 只", wave.count))
    set("caught", "已驱离  " .. tostring(g.kills))
    set("notice", g.notice)
    for i, pip in ipairs(self.pips) do
        pip:SetStyle({ backgroundColor = i <= g.wave and P.green or (i == number and P.gold or P.line) })
    end
    local def = C.towers[g.selectedKind]
    local stats = S.stats(tower or { kind = g.selectedKind, level = 1, habitat = habitat, cell = cell }, g.wave)
    set("focusCaption", tower and "驻地守卫  /  GUARDIAN" or "守卫档案  /  GUARDIAN")
    set("focusName", def.name)
    self.labels.focusLevel:SetVisible(tower ~= nil)
    if tower then set("focusLevel", "Lv." .. tower.level) end
    local effect, detail = "", ""
    if habitat then
        local modifier = affinityLabels[def.affinityStat] .. (stats.affinity > 1 and " +20%" or " −20%")
        if def.affinityStat == "splash" then
            local bonus = stats.echoSplashBonus > 0 and ("（草坡+" .. displayNumber(stats.echoSplashBonus) .. "）")
                or (stats.affinity > 1 and "（适宜+20%）" or "（−20%）")
            modifier = "群攻半径 " .. displayNumber(stats.splashRadius) .. bonus
        end
        local terrainName = cell and cell.ground == "H" and "回声草坡" or C.habitats[habitat].name
        effect = terrainName .. " · " .. def.name .. modifier
        detail = terrainName .. " · " .. modifier
        if def.affinityStat == "rate" then
            detail = detail .. string.format(" · %.2f秒/次", stats.interval)
        end
    end
    set("description", def.role .. " · 适宜" .. def.habitatNames)
    if detail == "" then
        detail = status ~= "" and status or (affinityLabels[def.affinityStat] .. "：适宜+20%，其他−20%")
    end
    local upgradeCost = tower and S.upgradeCost(g, tower)
    set("description2", detail)
    if g.preview then
        local prefix = habitat and (effect .. "  ·  " .. def.cost .. " 生态能量  ·  ") or ""
        set("notice", prefix .. status)
    end
    set("power", displayNumber(stats.damage))
    set("range", displayNumber(stats.range))
    set("prey", def.preyName)
    if tower then
        local upgrade = self.shortSidebar and "升级 · %d 能量" or "升级守卫  ·  %d 能量"
        local sell = self.shortSidebar and "回收 +%d" or "回收守卫  +%d 能量"
        if g.wave == 0 then sell = self.shortSidebar and "全退 +%d" or "全额回收  +%d 能量" end
        if tower.level >= C.specializationLevel then
            self.upgradeButton:SetText("已完成专精")
        elseif not upgradeCost then
            self.upgradeButton:SetText(self.shortSidebar and "满编3级可专精" or "满员且全员3级可专精")
        else
            if tower.level == C.specializationLevel - 1 then upgrade = self.shortSidebar and "专精 · %d" or "守卫专精  ·  %d 能量" end
            self.upgradeButton:SetText(string.format(upgrade, upgradeCost))
        end
        self.sellButton:SetText(string.format(sell, stats.sellValue))
    elseif g.deploying then
        self.upgradeButton:SetText((self.shortSidebar and "点格部署 · " or "点击地图部署  ·  ") .. def.cost)
        self.sellButton:SetText("取消选择")
    else
        self.upgradeButton:SetText("选择守卫后部署")
        self.sellButton:SetText(self.shortSidebar and "请先选卡" or "选择下方动物卡")
    end
    self.upgradeButton:SetDisabled(not upgradeCost or g.energy < upgradeCost)
    self.sellButton:SetDisabled(not tower and not g.deploying)
    for i, kind in ipairs(g.lineup) do
        local active = (g.deploying or tower ~= nil) and kind == g.selectedKind
        self.slots[i].panel:SetStyle({ borderWidth = active and 3 or 1, borderColor = active and P.green or P.line })
        self.slots[i].number:SetStyle({ backgroundColor = active and P.green or P.soft, fontColor = active and P.white or P.muted })
    end
    self.pauseButton:SetText(g.paused and "继续" or "暂停")
    self.speedButton:SetText(tostring(g.speed) .. "×")
    self.pauseOverlay:SetVisible(g.paused and not self.helpOpen and (g.state == "ready" or g.state == "wave"))
    self.startButton:SetDisabled(g.state ~= "ready" or g.paused)
    self.startButton:SetText(g.state == "wave" and "守卫正在行动…" or ("开始第 " .. number .. " 波  →"))
    set("bonus", g.state == "wave" and "捕获或驱离可获得能量" or ("守住本波 +" .. (45 + number * 10) .. " 能量"))
    if self.lastWaveAnimals ~= number then
        self.lastWaveAnimals = number
        self.waveAnimals:ClearChildren()
        local seen = {}
        for i = 1, math.min(#wave.kinds, wave.count) do
            local kind = wave.kinds[i]
            if not seen[kind] then
                self.waveAnimals:AddChild(incomingAnimal(kind))
                seen[kind] = true
            end
        end
    end
    if g.state == "won" or g.state == "lost" then
        self.modal:SetVisible(true)
        self.levelSelectButton:SetVisible(true)
        local nextLevel = g.campaign:nextLevel(g.level.id)
        local won = g.state == "won"
        self.nextLevelButton:SetVisible(won and nextLevel ~= nil)
        local reward = ""
        if g.unlockedGuardians then
            local names = {}
            for _, kind in ipairs(g.unlockedGuardians) do names[#names + 1] = C.towers[kind].name end
            if #names > 0 then reward = "新守卫　" .. table.concat(names, "、") end
        end
        if next(g.campaign.pending) then reward = reward .. "　进度暂存，稍后重试" end
        self.modalTitle:SetText(g.state == "won" and "生态平衡，守护成功" or "草甸需要新的防线")
        self:SetModalLines({
            string.format("守护进度  %d / %d 波", g.wave, #g.level.waves),
            string.format("成功驱离  %d 只动物", g.kills),
            string.format("核心活力  %d / %d", g.hp, g.maxHp),
            won and (g.unlockedGuardians and nextLevel and ("新关卡　" .. nextLevel.name)
                or (not nextLevel and "已守住全部关卡" or "")) or "试试在转角布防，搭配不同的守卫。",
            won and reward or "及时升级，发挥食物链的克制效果。",
        })
        self.modalAction:SetText("再守护一次")
        self.modalAction.props.onClick = GameAudio.button(function()
            self:StartLevel(g.level)
        end)
    end
end

return View
