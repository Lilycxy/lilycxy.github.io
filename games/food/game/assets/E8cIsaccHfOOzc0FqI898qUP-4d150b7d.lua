local UI = require("urhox-libs/UI")
local GameAudio = require("Game.Audio")
local C = require("Game.Config")
local Animals = require("Game.Art.Animals")
local art = require("Game.Art.Journal")

---@class FoodChainJournalPage
local Journal = {}
local PAGE_SIZE = 8
local ink, muted = {43,69,53,255}, {80,100,71,255}
local cream, clear = {248,239,206,255}, {0,0,0,0}
local cardFrame, goldFrame = "ui/journal/card.png", "ui/journal/card-on.png"
local guardTab, guardTabOn = "ui/journal/tab-guards.png", "ui/journal/tab-guards-on.png"
local enemyTab, enemyTabOn = "ui/journal/tab-enemies.png", "ui/journal/tab-enemies-on.png"

local function details(def, enemies)
    if enemies then
        local habitat = def.habitatNote and (def.habitatNote .. "。") or ""
        return def.skill or "敌人", string.format("体力 %d，移速 %d，核心伤害 %d。%s",
            def.hp, def.speed, def.damage, def.detail or ""), habitat .. string.format("驱离可获得 %d 点能量。", def.reward)
    end
    local habitats = {}
    for _, id in ipairs(def.habitats) do habitats[#habitats+1] = C.habitats[id].name end
    return def.role, (def.detail:gsub("\n", "")), "适宜" .. table.concat(habitats, "和") .. "。专精后克制提升至 2.15 倍。"
end

---@param state FoodChainMenuState
---@param enemyIds string[]
---@param onBack fun()
---@return Panel
function Journal.create(state, enemyIds, onBack)
    local sx, sy, sw, sh = UI.GetSafeContentArea()
    local scale = math.min(sw/1920, sh/1080)
    local left = sx + (sw - 1920*scale)/2
    local top = sy + (sh - 1080*scale)/2

    -- The artwork, labels and hit boxes share the approved drawing's 1920 × 1080 grid.
    local function at(props, x, y, w, h)
        props.position, props.left, props.top = "absolute", x*scale, y*scale
        props.width, props.height = w*scale, h*scale
        return props
    end
    local function image(path, x, y, w, h, id)
        return UI.Panel(at({ id = id, backgroundImage = path, backgroundFit = "fill",
            borderRadius = 0, pointerEvents = "none" }, x, y, w, h))
    end
    local function label(text, pixels, props)
        props.text, props.fontSize = text, pixels*scale*0.75
        props.fontColor, props.pointerEvents = props.fontColor or ink, "none"
        props.lineHeight = props.lineHeight or 1.12
        return UI.Label(props)
    end
    local function button(id, skin, x, y, w, h, callback, children)
        return UI.Button(at({ id = id, onClick = GameAudio.button(callback), children = children, backgroundImage = skin,
            backgroundFit = "fill", backgroundColor = clear, hoverBackgroundColor = clear, pressedBackgroundColor = clear,
            pressedBackgroundImageOpacity = 0.83, borderRadius = 0, borderWidth = 0, padding = 0,
            paddingHorizontal = 0, boxShadow = false }, x, y, w, h))
    end

    local root = UI.Panel { id = "journal_page", position = "absolute", left = 0, right = 0, top = 0, bottom = 0,
        borderRadius = 0, pointerEvents = "auto", backgroundColor = {245,239,216,255},
        backgroundImage = "ui/journal/paper.png", backgroundFit = "fill" }
    root:AddChild(UI.Panel { position = "absolute", left = 0, right = 0, top = 0, height = sy+129*scale,
        borderRadius = 0, pointerEvents = "none", backgroundImage = "ui/journal/header.png", backgroundFit = "fill" })
    local header = UI.Panel { position = "absolute", left = sx, top = sy, width = sw, height = 129*scale, pointerEvents = "box-none" }
    local spread = UI.Panel { position = "absolute", left = left, top = top, width = 1920*scale, height = 1080*scale, pointerEvents = "box-none" }
    root:AddChild(spread)
    root:AddChild(header)
    header:AddChild(image("ui/journal/book.png", 54, 31, 72, 65))
    header:AddChild(label("游戏图鉴", 60, at({ fontFamily = "title-pixel", fontColor = cream },145,17,275,85)))
    header:AddChild(UI.Panel(at({ backgroundColor = {83,111,88,255}, pointerEvents = "none" },433,30,3,65)))
    spread:AddChild(UI.Panel(at({ backgroundColor = {201,196,169,255}, pointerEvents = "none" },1133,168,2,835)))

    local selectedName = label("", 60, { id = "journal_name", fontFamily = "title-pixel", height = 91*scale })
    local selectedRole = label("", 36, { id = "journal_role", fontColor = muted, height = 91*scale })
    local portrait = image(nil,17,15,682,520,"journal_portrait")
    local description = label("", 30, at({ id = "journal_description", whiteSpace = "normal", maxLines = 2 },42,666,632,88))
    local footnote = label("", 30, at({ id = "journal_footnote", fontColor = muted, whiteSpace = "normal" },81,759,594,65))
    local dossier = image("ui/journal/dossier.png",1151,162,721,854,"journal_dossier")
    dossier:AddChild(image("ui/journal/meadow.png",17,15,682,520))
    dossier:AddChild(portrait)
    dossier:AddChild(UI.Panel(at({ flexDirection = "row", alignItems = "center", gap = 24*scale, pointerEvents = "none",
        children = { selectedName, selectedRole } },42,554,633,94)))
    dossier:AddChild(description)
    dossier:AddChild(footnote)
    spread:AddChild(dossier)

    local ids, defs = C.order, C.towers
    local page, selectedSlot = 0, 0
    local slots = {}
    local function paint(slot, selected)
        slot.button:SetStyle({ backgroundImage = selected and goldFrame or cardFrame })
        slot.check:SetVisible(selected)
        slot.name:SetFontColor(selected and {71,59,34,255} or ink)
        local inset = selected and 12 or 9
        slot.picture:SetStyle(at({},inset,inset,251-2*inset,328-2*inset))
    end

    local pager = UI.Panel(at({ flexDirection = "row", gap = 14*scale, justifyContent = "center",
        alignItems = "center", pointerEvents = "box-none" },54,1018,1061,54))
    local pageNumber = label("",28,{ width = 108*scale, textAlign = "center" })
    ---@type Button
    local previous
    ---@type Button
    local nextPage
    ---@param index integer
    local function selectEntry(index)
        local id = ids[index]
        if not id then return end
        local nextRange = math.floor((index-1)/PAGE_SIZE)+1
        if nextRange == page and index == state.index then return end
        if page ~= nextRange then
            page, selectedSlot = nextRange, 0
            for i, slot in ipairs(slots) do
                local entry = ids[(page-1)*PAGE_SIZE+i]
                slot.button:SetVisible(entry ~= nil)
                if entry then
                    local skin = art[entry]
                    local path = skin and skin.card or Animals.spritePath(entry)
                    slot.picture:SetVisible(path ~= nil)
                    if path then slot.picture:SetStyle({backgroundImage = path, backgroundFit = skin and "fill" or "contain"}) end
                    slot.name:SetText(defs[entry].name)
                    paint(slot, false)
                end
            end
            local pages = math.ceil(#ids/PAGE_SIZE)
            pager:SetVisible(pages > 1)
            if pages > 1 then
                pageNumber:SetText(page .. " / " .. pages)
                previous:SetDisabled(page == 1)
                nextPage:SetDisabled(page == pages)
            end
        end
        if selectedSlot ~= 0 then paint(slots[selectedSlot], false) end
        selectedSlot = (index-1)%PAGE_SIZE+1
        paint(slots[selectedSlot], true)
        state.index = index
        if state.enemies then state.journalEnemy = id else state.journalGuard = id end
        local def, skin = defs[id], art[id]
        local role, text, foot = details(def, state.enemies)
        selectedName:SetText(def.name)
        selectedRole:SetText("·  " .. role)
        description:SetText(text)
        footnote:SetText(foot)
        local path = skin and skin.portrait or Animals.spritePath(id)
        portrait:SetVisible(path ~= nil)
        if path then
            local props = { backgroundImage = path, backgroundFit = "contain" }
            portrait:SetStyle(skin and at(props,17,15,682,520) or at(props,120,92,475,350))
        end
    end

    for i = 1, PAGE_SIZE do
        local cardImage = image(nil,9,9,233,310)
        local cardName = label("",36,at({ textAlign = "center", fontWeight = "bold" },10,327,231,76))
        local check = image("ui/journal/check.png",176,6,72,70,"journal_check_"..i)
        local card = button("journal_card_"..i,cardFrame,54+(i-1)%4*270,162+math.floor((i-1)/4)*436,255,418,
            function() selectEntry((page-1)*PAGE_SIZE+i) end, {cardImage, cardName, check})
        slots[i] = { button = card, picture = cardImage, name = cardName, check = check }
        spread:AddChild(card)
    end
    ---@param direction integer
    local function pageButton(id, text, direction)
        return UI.Button { id = id, width = 133*scale, height = 46*scale, text = text, fontSize = 20*scale,
            backgroundColor = {64,91,66,255}, textColor = cream,
            onClick = GameAudio.button(function() selectEntry((page-1+direction)*PAGE_SIZE+1) end) }
    end
    previous, nextPage = pageButton("journal_prev","上一页",-1), pageButton("journal_next","下一页",1)
    pager:AddChild(previous)
    pager:AddChild(pageNumber)
    pager:AddChild(nextPage)
    spread:AddChild(pager)

    local guardsLabel = label("守卫",36,at({ fontFamily = "title-pixel" },54,1,90,60))
    local enemiesLabel = label("敌人",36,at({ fontFamily = "title-pixel" },54,1,90,60))
    ---@type Button
    local guards
    ---@type Button
    local enemies
    local function category(showEnemies)
        state.enemies = showEnemies
        ids, defs = showEnemies and enemyIds or C.order, showEnemies and C.enemies or C.towers
        guards:SetStyle({backgroundImage = showEnemies and guardTab or guardTabOn})
        enemies:SetStyle({backgroundImage = showEnemies and enemyTabOn or enemyTab})
        guardsLabel:SetFontColor(showEnemies and cream or ink)
        enemiesLabel:SetFontColor(showEnemies and ink or cream)
        dossier:SetVisible(#ids > 0)
        if #ids == 0 then
            for _, slot in ipairs(slots) do slot.button:SetVisible(false) end
            pager:SetVisible(false)
            page, selectedSlot = 0, 0
            return
        end
        local preferred = state.journalGuard or "fox"
        if showEnemies then preferred = state.journalEnemy or ids[1] or "" end
        local index = 1
        for i, id in ipairs(ids) do if id == preferred then index = i; break end end
        page = 0
        selectEntry(index)
    end
    guards = button("journal_guards",guardTabOn,480,27,150,70,function() category(false) end,{guardsLabel})
    enemies = button("journal_enemies",enemyTab,642,27,150,70,function() category(true) end,{enemiesLabel})
    header:AddChild(guards)
    header:AddChild(enemies)
    header:AddChild(button("menu_back","ui/journal/back.png",sw/scale-212,28,160,69,onBack,{
        label("返回",36,at({ fontFamily = "title-pixel", fontColor = cream },68,0,88,60)) }))
    category(state.enemies)
    return root
end

return Journal
