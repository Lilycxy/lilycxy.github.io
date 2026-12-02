local UI = require("urhox-libs/UI")
local GameAudio = require("Game.Audio")
---@class FoodChainLevelSelectPage
local LevelSelect = {}

local art = "ui/level-cards/"
local woodland = art .. "woodland_vista.jpg"
local forest, pine = {27, 54, 46, 255}, {48, 76, 63, 255}
local cream, muted = {251, 241, 208, 255}, {191, 206, 182, 255}
local gold, paper = {243, 193, 91, 255}, {248, 241, 220, 255}
local ink, softInk = {40, 59, 46, 255}, {78, 94, 75, 255}
local charcoal = {27, 39, 33, 255}

local function coverPath(id)
    local path = art .. id .. ".jpg"
    -- Look up the installed pack's manifest before the on-demand texture has downloaded.
    return (cache:GetResInfo(path) or cache:Exists(path)) and path or woodland
end

-- Workshop names can be up to 60 characters. Fit ordinary names first, then
-- truncate unusually long names on a UTF-8 character boundary at a readable size.
local function titleText(name, width, scale)
    local limit = width * scale
    local size = 28
    local measured = UI.MeasureTextWidth(name, size * scale, "title-pixel", 0)
    if measured <= limit then return name, size end
    size = math.max(18, math.floor(size * limit / measured))
    if UI.MeasureTextWidth(name, size * scale, "title-pixel", 0) <= limit then return name, size end
    local prefix = ""
    for character in name:gmatch(utf8.charpattern) do
        local nextPrefix = prefix .. character
        if UI.MeasureTextWidth(nextPrefix .. "…", size * scale, "title-pixel", 0) > limit then break end
        prefix = nextPrefix
    end
    return prefix .. "…", size
end

---@param menu FoodChainTitleMenu
---@param hasErrors boolean
---@return Panel
function LevelSelect.create(menu, hasErrors)
    local campaign = menu.game.campaign
    local levels = campaign.levels
    local sx, sy, sw, sh = UI.GetSafeContentArea()
    local scale = math.min(sh / 600, sw / 340, 1.75)
    local w, h = sw / scale, sh / scale
    local gap = 20
    local contentW = math.min(w - 42, 1280)
    local columns = math.min(4, math.max(1, math.floor((contentW + gap) / (276 + gap))))
    local cardW = math.min(354, (contentW - (columns - 1) * gap) / columns)
    local cardH = math.min(386, cardW + 110)
    local artH = cardH - 119
    local index = math.max(1, math.min(menu.state.levelIndex or campaign.frontier, #levels))
    local page = math.floor((index - 1) / columns) + 1
    local pages = math.ceil(#levels / columns)
    local first = (page - 1) * columns + 1
    local last = math.min(first + columns - 1, #levels)
    local count = last - first + 1
    local deckW = cardW * count + gap * (count - 1)
    local deckX, deckY = (w - deckW) / 2, (h - cardH) / 2 + 7

    -- Labels, image panels and their input bounds use the same safe-area coordinates.
    local function at(props, x, y, width, height)
        props.position, props.left, props.top = "absolute", x * scale, y * scale
        props.width, props.height = width * scale, height * scale
        return props
    end
    local function label(value, pixels, color, x, y, width, height, align, pixelFont, id)
        return UI.Label(at({ id = id, text = value, fontSize = pixels * .75 * scale, fontColor = color,
            fontFamily = pixelFont and "title-pixel" or "sans", pointerEvents = "none",
            maxLines = 1, verticalAlign = "middle", textAlign = align or "left" }, x, y, width, height))
    end
    local function panel(color, x, y, width, height, id)
        return UI.Panel(at({ id = id, backgroundColor = color, borderRadius = 0, pointerEvents = "none" },
            x, y, width, height))
    end
    local function control(id, value, x, y, width, callback, disabled)
        return UI.Button(at({ id = id, text = value, fontSize = 12 * scale, onClick = GameAudio.button(callback),
            borderRadius = 0, borderWidth = scale, borderColor = {102, 127, 103, 255},
            textColor = cream, backgroundColor = pine, hoverBackgroundColor = {66, 98, 76, 255},
            disabled = disabled, disabledBackgroundColor = {41, 63, 54, 255},
            disabledTextColor = {148, 166, 148, 255}, boxShadow = false, padding = 0,
            paddingHorizontal = 0, minWidth = 0 }, x, y, width, 36))
    end

    local root = UI.Panel { id = "level_select", position = "absolute", left = 0, right = 0,
        top = 0, bottom = 0, borderRadius = 0, backgroundColor = forest,
        backgroundImage = woodland, backgroundFit = "cover" }
    root:AddChild(UI.Panel { position = "absolute", left = 0, right = 0, top = 0, bottom = 0,
        backgroundColor = {21, 43, 36, 231}, borderRadius = 0, pointerEvents = "none" })
    local area = UI.Panel { position = "absolute", left = sx, top = sy, width = sw,
        height = sh, pointerEvents = "box-none" }
    root:AddChild(area)
    local margin = (w - contentW) / 2
    local headerY = math.max(12, deckY - 82)
    area:AddChild(label("选择关卡", 34, cream, margin, headerY, 185, 42, nil, true))
    local completed = 0
    for _, level in ipairs(levels) do
        if campaign.completed[level.id] then completed = completed + 1 end
    end
    area:AddChild(label(string.format("已通关  %02d / %02d", completed, #levels), 15, muted,
        margin, headerY + 41, 180, 20))
    area:AddChild(control("menu_back", "返回主菜单", w - margin - 104, headerY + 9, 104,
        function() menu:ShowPage("home") end))
    area:AddChild(panel({112, 133, 104, 180}, margin, deckY - 13, contentW, 1))

    for stage = first, last do
        local level = assert(levels[stage])
        local open = campaign:canPlay(level.id)
        local won = campaign.completed[level.id]
        local frame = open and (won and muted or gold) or {133, 144, 132, 255}
        local card = UI.Button(at({ id = "level_card_" .. level.id, disabled = not open,
            backgroundColor = frame, disabledBackgroundColor = frame,
            hoverBackgroundColor = {255, 224, 142, 255}, pressedBackgroundColor = {220, 156, 65, 255},
            borderRadius = 0, borderWidth = 0, padding = 0, paddingHorizontal = 0, boxShadow = false,
            onClick = GameAudio.button(function()
                if campaign:canPlay(level.id) then menu.onStart(level) end
            end) }, deckX + (stage - first) * (cardW + gap), deckY, cardW, cardH))
        area:AddChild(card)
        card:AddChild(UI.Panel(at({ id = "level_art_" .. level.id, backgroundImage = coverPath(level.id),
            backgroundFit = "cover", backgroundColor = {0, 0, 0, 255}, backgroundImageOpacity = 1,
            imageTint = {255, 255, 255, 255}, borderRadius = 0, pointerEvents = "none" }, 4, 4, cardW - 8, artH)))
        card:AddChild(panel(paper, 4, artH + 4, cardW - 8, cardH - artH - 8))
        card:AddChild(panel(open and (won and pine or gold) or {91, 102, 94, 255},
            4, cardH - 37, cardW - 8, 33))
        if not open then
            -- The translucent veil spans the backing, illustration and caption area.
            local veil = panel({65, 69, 68, 148}, 0, 0, cardW, cardH, "level_lock_" .. level.id)
            veil:AddChild(UI.Panel(at({ id = "level_lock_icon_" .. level.id, borderRadius = 0,
                backgroundImage = art .. "lock.png", backgroundFit = "contain", pointerEvents = "none" },
                (cardW - 78) / 2, 4 + (artH - 78) / 2, 78, 78)))
            card:AddChild(veil)
        end
        local stageTag = panel(open and forest or {56, 65, 62, 255}, 13, 14, 75, 26)
        stageTag:AddChild(label(string.format("第 %02d 关", stage), 15, cream, 0, 0, 75, 26, "center", true))
        card:AddChild(stageTag)
        local name, size = titleText(level.name, cardW - 36, scale)
        card:AddChild(label(name, size, open and ink or charcoal, 18, artH + 10, cardW - 36, 36,
            nil, true, "level_name_" .. level.id))
        card:AddChild(label(string.format("%d 波敌人   ·   %d × %d 地块", #level.waves, level.cols, level.rows),
            15, open and softInk or charcoal, 18, artH + 47, cardW - 36, 22))
        local action = open and (won and "已通关  ·  再次挑战" or "选择守卫") or
            string.format("通关第 %02d 关后解锁", stage - 1)
        card:AddChild(label(action, 16, open and not won and ink or cream, 8, cardH - 37,
            cardW - 16, 33, "center", open))
    end

    local footerY = deckY + cardH + 23
    if pages > 1 then
        local function browse(target)
            if target < 1 or target > pages then return end
            menu.state.levelIndex = (target - 1) * columns + 1
            menu:ShowPage("levels")
        end
        area:AddChild(control("level_prev", "上一页", w / 2 - 132, footerY, 85,
            function() browse(page - 1) end, page == 1))
        area:AddChild(label(page .. " / " .. pages, 17, cream,
            w / 2 - 44, footerY, 88, 36, "center", true, "level_page_number"))
        area:AddChild(control("level_next", "下一页", w / 2 + 47, footerY, 85,
            function() browse(page + 1) end, page == pages))
    end
    if hasErrors then
        local narrow = contentW < 500 and pages > 1
        area:AddChild(control("level_issues", "查看加载提示", narrow and (w - 116) / 2 or margin,
            narrow and footerY + 40 or footerY, 116, function() menu:ShowPage("level_errors") end))
    end
    return root
end

return LevelSelect
