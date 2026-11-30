local UI = require("urhox-libs/UI")
local C = require("Game.Config")
local Campaign = require("Game.Campaign")
local RunSlots = require("Game.RunSlots")
local Simulation = require("Game.Simulation")
local View = require("Game.View")
local TitleMenu = require("Game.TitleMenu")
local GameAudio = require("Game.Audio")
local guardianKeys = { KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8 }
local checkpointElapsed = 0.0
local appBackground = false
---@type number?
local pointerListener

---@class FoodChainRuntime
---@field game GameSimulationState
---@field view FoodChainView
---@field simulation table
---@field width number
---@field height number
---@type FoodChainRuntime
FoodChain = {}

function Start()
    graphics.windowTitle = "食物链防线"
    input.mouseVisible = true
    input.mouseMode = MM_FREE
    local theme = UI.Theme.ExtendTheme(require("urhox-libs/UI/Theme/DefaultTaptap"), {
        colors = {
            primary = { 53, 105, 76, 255 }, primaryHover = { 65, 122, 87, 255 },
            primaryPressed = { 40, 85, 60, 255 }, text = { 42, 68, 53, 255 },
            background = { 247, 246, 238, 255 }, surface = { 255, 254, 248, 255 },
            disabled = { 221, 229, 209, 255 }, disabledText = { 139, 154, 129, 255 },
        },
        components = { Button = { borderWidth = 0, pressedBorderWidth = 0, padding = 0, pressedPadding = 0 } },
    })
    table.insert(theme.fonts, { family = "title-pixel", weights = { normal = "ui/title/FusionPixel-12px-Mono-zh_hans.ttf" } })
    UI.Init({ theme = theme, scale = UI.Scale.DEFAULT, fontSizeMethod = "pixel" })
    -- 图鉴名称中的“鹭”等字超出像素字体的字符集。
    nvgAddFallbackFont(UI.GetNVGContext(), "title-pixel", "sans")
    C.loadLevels()
    appBackground = false
    GameAudio.start()
    FoodChain.game = Simulation.new(TitleMenu.loadSpeed(), C.levels[1], Campaign.new(C.levels, Campaign.playerSavePrefix))
    FoodChain.game.onSound = GameAudio.play
    FoodChain.game.runSlots = RunSlots.new(Campaign.playerSavePrefix)
    checkpointElapsed = 0.0
    FoodChain.view = View.new(FoodChain.game, { open = true, page = "home", index = 1, enemies = false })
    FoodChain.simulation = Simulation
    FoodChain.width = UI.GetWidth()
    FoodChain.height = UI.GetHeight()
    SubscribeToEvent("Update", "HandleUpdate")
    SubscribeToEvent("KeyDown", "HandleKeyDown")
    pointerListener = UI.Input.On(UI.Input.PointerDown, GameAudio.interact)
    SubscribeToEvent("AppWillEnterBackground", "HandleFoodChainBackground")
    SubscribeToEvent("AppWillEnterForeground", "HandleFoodChainForeground")
    SubscribeToEvent("AppTerminating", "SaveFoodChainRun")
    SubscribeToEvent("ExitRequested", "SaveFoodChainRun")
    SubscribeToEvent("InputFocus", "HandleFoodChainFocus")
    common.setDeviceOrientation({ value = "landscape", onError = function() end })
    print(string.format("[食物链] %d×%d 田野，最多部署 %d 只守卫", FoodChain.game.level.cols, FoodChain.game.level.rows, FoodChain.game.level.maxGuardians))
end

function SaveFoodChainRun()
    if FoodChain.view and not FoodChain.view:SaveRun() then
        print("[战局存档] 自动保存失败，保留上次存档")
    end
end

function HandleFoodChainFocus(eventType, eventData)
    local focused = eventData:GetBool("Focus")
    GameAudio.setSuspended(appBackground or not focused)
    if not focused then SaveFoodChainRun() end
end

function HandleFoodChainBackground()
    appBackground = true
    GameAudio.setSuspended(true)
    SaveFoodChainRun()
end

function HandleFoodChainForeground()
    appBackground = false
    GameAudio.setSuspended(not input:HasFocus())
end

function HandleUpdate(eventType, eventData)
    local elapsed = eventData["TimeStep"]:GetFloat()
    local dt = math.min(elapsed, 0.05)
    if not FoodChain.game then return end
    local menu = FoodChain.view.menu.state
    if not menu.open then
        local g = FoodChain.game
        local previous = g.state
        Simulation.update(g, dt)
        if g.state == "wave" and not g.paused then checkpointElapsed = checkpointElapsed + dt end
        if previous ~= g.state or checkpointElapsed >= 10 then
            SaveFoodChainRun()
            checkpointElapsed = 0.0
        end
    else
        checkpointElapsed = 0.0
    end
    local w, h = UI.GetWidth(), UI.GetHeight()
    if math.abs(w - FoodChain.width) > 1 or math.abs(h - FoodChain.height) > 1 then
        if FoodChain.view.helpOpen then FoodChain.view:Help(false) end
        local oldRoot = FoodChain.view.root
        FoodChain.view = View.new(FoodChain.game, menu)
        oldRoot:Destroy()
        FoodChain.width, FoodChain.height = w, h
    end
    GameAudio.update(elapsed, menu.open, FoodChain.game.state, FoodChain.game.paused)
    FoodChain.view:Update()
end

function HandleKeyDown(eventType, eventData)
    GameAudio.interact()
    local key = eventData["Key"]:GetInt()
    local g = FoodChain.game
    local view = FoodChain.view
    if not view or not g then return end
    if view.menu.state.open then
        if key == KEY_ESCAPE and view.menu.state.page ~= "home" then view.menu:ShowPage("home") end
        return
    end
    if g.state == "choosing" then
        if key == KEY_ESCAPE then view:SetTitleOpen(true) end
        return
    end
    if FoodChain.view.helpOpen then
        if key == KEY_ESCAPE then FoodChain.view:Help(false) end
        return
    end
    if key == KEY_SPACE then
        if g.state == "ready" then Simulation.startWave(g) else Simulation.togglePause(g) end
    elseif key == KEY_ESCAPE then
        if g.deploying or g.selectedTower then Simulation.cancel(g) else Simulation.togglePause(g) end
    elseif key == KEY_F then
        Simulation.toggleSpeed(g)
    else
        for i, shortcut in ipairs(guardianKeys) do
            if key == shortcut and g.lineup[i] then Simulation.select(g, g.lineup[i]); break end
        end
    end
end

function Stop()
    SaveFoodChainRun()
    if pointerListener then
        UI.Input.Off(UI.Input.PointerDown, pointerListener)
        pointerListener = nil
    end
    GameAudio.stop()
    if FoodChain.game then FoodChain.game.campaign:flush() end
    FoodChain.view = nil
    FoodChain.game = nil
    UI.Shutdown()
end
