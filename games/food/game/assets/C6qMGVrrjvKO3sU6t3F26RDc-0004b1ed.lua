local GameAudio = {}

local defaultSettingsFile = "food-chain-audio.txt"
local settingsFile = defaultSettingsFile
local volume = { music = 60, effects = 80 }
local dirty = false
local clickSerial = 0

---@type table<string, string>
local attacks = {
    frog = "tongue", fox = "pounce", lynx = "pounce", hedgehog = "pounce",
    weasel = "pounce", meerkat = "pounce", tiger = "pounce",
    mantis = "insect", ladybug = "insect", funnel_spider = "insect",
    egret = "peck", woodpecker = "peck", owl = "wing", sparrowhawk = "wing",
    otter = "water", snapping_turtle = "water", wolf = "howl", long_eared_bat = "echo",
}
---@type table<string, number>
local gains = {
    click = 0.55, deploy = 0.72, hit = 0.32, tongue = 0.52, pounce = 0.57,
    insect = 0.49, peck = 0.55, wing = 0.55, water = 0.54, howl = 0.59, echo = 0.51,
    wave_start = 0.78, wave_clear = 0.68, core = 0.94, upgrade = 0.72, recycle = 0.66, blocked = 0.56,
}
---@type table<string, number>
local intervals = { hit = 0.075, core = 0.22, blocked = 0.12 }
---@type table<string, integer>
local priorities = { hit = 0, wave_start = 3, wave_clear = 3, core = 4 }
local encounterTracks = { "battle", "won", "lost" }

---@class FoodChainAudioVoice
---@field source SoundSource
---@field priority integer
---@field started number

---@class FoodChainAudioSession
---@field scene Scene
---@field music SoundSource
---@field voices FoodChainAudioVoice[]
---@field sounds table<string, Sound?>
---@field loading table<string, boolean>
---@field retryAt table<string, number>
---@field nextCue table<string, number>
---@field clock number
---@field gain number
---@field track? string
---@field prefetched boolean
---@field suspended boolean
---@field interacted boolean

---@type FoodChainAudioSession?
local session

function GameAudio.getVolume(channel)
    return volume[channel]
end

function GameAudio.setVolume(channel, value)
    local level = math.max(0, math.min(100, math.floor(value + 0.5)))
    if volume[channel] == level then return end
    volume[channel] = level
    dirty = true
    audio:SetMasterGain(channel == "music" and SOUND_MUSIC or SOUND_EFFECT, level / 100)
end

function GameAudio.saveVolume()
    if not dirty then return end
    local file = File(settingsFile, FILE_WRITE)
    if file and file:IsOpen() then
        dirty = not file:WriteLine(string.format("%d %d", volume.music, volume.effects))
        file:Close()
    end
end

local function loadVolume()
    volume.music, volume.effects, dirty = 60, 80, false
    if fileSystem:FileExists(settingsFile) then
        local file = File(settingsFile, FILE_READ)
        if file and file:IsOpen() then
            local music, effects = file:ReadLine():match("^(%d+) (%d+)$")
            file:Close()
            if music and effects then
                volume.music = math.min(100, math.tointeger(music) or 60)
                volume.effects = math.min(100, math.tointeger(effects) or 80)
            end
        end
    end
    audio:SetMasterGain(SOUND_MUSIC, volume.music / 100)
    audio:SetMasterGain(SOUND_EFFECT, volume.effects / 100)
end

---@param s FoodChainAudioSession
local function loadMusic(s, key)
    if s.sounds[key] or s.loading[key] or (s.retryAt[key] or 0) > s.clock then return end
    s.loading[key] = true
    cache:GetResourceAsync("Sound", "audio/music/" .. key .. ".ogg", function(resource)
        if session ~= s then return end
        s.loading[key] = nil
        if resource then
            local sound = resource --[[@as Sound]]
            sound.looped = true
            s.sounds[key] = sound
        else
            s.retryAt[key] = s.clock + 5
        end
    end)
end

---@param preferencesFile? string 本地设置文件名，默认使用玩家设置。
function GameAudio.start(preferencesFile)
    settingsFile = preferencesFile or defaultSettingsFile
    loadVolume()
    local scene = Scene()
    local mixer = scene:CreateChild("FieldAudio")
    local music = mixer:CreateComponent("SoundSource") --[[@as SoundSource]]
    music:SetSoundType(SOUND_MUSIC)
    ---@type FoodChainAudioSession
    local s = { scene = scene, music = music, voices = {}, sounds = {}, loading = {}, retryAt = {}, nextCue = {},
        clock = 0.0, gain = 0.0, prefetched = false, suspended = false, interacted = false }
    session = s
    for i = 1, 8 do
        local source = mixer:CreateComponent("SoundSource") --[[@as SoundSource]]
        s.voices[i] = { source = source, priority = 0, started = -1.0 }
    end
    for key in pairs(gains) do
        local sound = cache:GetResource("Sound", "audio/fx/" .. key .. ".wav") --[[@as Sound?]]
        if sound then s.sounds[key] = sound end
    end
    loadMusic(s, "menu")
end

function GameAudio.interact()
    local s = session
    if not s or s.suspended or (s.interacted and audio.playing) then return end
    if audio.initialized then
        s.interacted = audio:Play()
    elseif not s.interacted then
        s.interacted = audio:SetMode(50, 44100, true, true)
    end
    local track = s.track and s.sounds[s.track]
    if s.interacted and track and not s.music.playing then
        s.music:Play(track, 0, s.gain)
    end
end

---@param s FoodChainAudioSession
---@param priority integer
---@return FoodChainAudioVoice?
local function availableVoice(s, priority)
    local weakest
    for _, voice in ipairs(s.voices) do
        if not voice.source.playing then return voice end
        if voice.priority < priority and (not weakest or voice.priority < weakest.priority
            or (voice.priority == weakest.priority and voice.started < weakest.started)) then
            weakest = voice
        end
    end
    return weakest
end

function GameAudio.play(cue, guardian)
    local s = session
    if not s then return end
    clickSerial = clickSerial + 1
    local attack = cue == "attack"
    local key = attack and attacks[guardian] or cue
    local sound = s.sounds[key]
    if s.suspended or volume.effects == 0 or not sound or (s.nextCue[key] or 0) > s.clock then return end
    local priority = attack and 1 or (priorities[key] or 2)
    local voice = availableVoice(s, priority)
    if not voice then return end
    s.nextCue[key] = s.clock + (intervals[key] or (attack and 0.035 or 0))
    voice.priority, voice.started = priority, s.clock
    voice.source:Play(sound, 0, gains[key])
end

-- A button that deployed, upgraded or rejected a move already supplied its feedback.
function GameAudio.button(callback)
    return function(...)
        GameAudio.interact()
        local before = clickSerial
        callback(...)
        if before == clickSerial then GameAudio.play("click") end
    end
end

function GameAudio.update(dt, menuOpen, phase, paused)
    local s = session
    if not s or s.suspended then return end
    s.clock = s.clock + dt
    local wanted = menuOpen and "menu" or ((phase == "won" or phase == "lost") and phase or "battle")
    if not menuOpen and not s.prefetched then
        s.prefetched = true
        for _, key in ipairs(encounterTracks) do loadMusic(s, key) end
    end
    loadMusic(s, wanted)
    local target = wanted == "battle" and paused and 0.30 or 0.84
    if s.track ~= wanted then
        s.gain = math.max(0, s.gain - dt * 4)
        if s.gain == 0 then
            if s.track then
                s.music:Stop()
                s.track = nil
            end
            local nextTrack = s.sounds[wanted]
            if nextTrack then
                s.music:Play(nextTrack, 0, 0)
                s.track = wanted
            end
        end
    elseif s.gain < target then
        s.gain = math.min(target, s.gain + dt * 3)
    else
        s.gain = math.max(target, s.gain - dt * 3)
    end
    s.music.gain = s.gain
end

function GameAudio.setSuspended(suspended)
    local s = session
    if not s or s.suspended == suspended then return end
    s.suspended = suspended
    if suspended then
        for _, voice in ipairs(s.voices) do voice.source:Stop() end
        audio:PauseSoundType(SOUND_MUSIC)
        GameAudio.saveVolume()
    else
        if audio.initialized and not audio.playing then audio:Play() end
        audio:ResumeSoundType(SOUND_MUSIC)
        s.interacted = false
    end
end

function GameAudio.stop()
    GameAudio.saveVolume()
    local s = session
    if not s then return end
    session = nil
    s.music:Stop()
    for _, voice in ipairs(s.voices) do voice.source:Stop() end
    audio:ResumeSoundType(SOUND_MUSIC)
    s.scene:Clear()
end

return GameAudio
