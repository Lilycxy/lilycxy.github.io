local ImageCache = require("urhox-libs/UI/Core/ImageCache")

local Animals = {}

-- facing is the direction the animal faces in its source PNG.
---@type table<string, {path: string, facing: integer}>
local sprites = {
    ant    = { path = "sprites/敌人/蚂蚁.png", facing = -1 },
    rabbit = { path = "sprites/敌人/野兔.png", facing = -1 },
    mouse  = { path = "sprites/敌人/田鼠.png", facing = -1 },
    boar   = { path = "sprites/敌人/野猪.png", facing = -1 },
    locust = { path = "sprites/敌人/蝗虫.png", facing = -1 },
    beetle = { path = "sprites/敌人/甲虫.png", facing = -1 },
    lizard = { path = "sprites/敌人/蜥蜴.png", facing = -1 },
    deer   = { path = "sprites/敌人/野鹿.png", facing = -1 },
    frog   = { path = "sprites/防御塔/青蛙.png", facing = 1 },
    fox    = { path = "sprites/防御塔/赤狐.png", facing = 1 },
    owl    = { path = "sprites/防御塔/猫头鹰.png", facing = 1 },
    wolf   = { path = "sprites/防御塔/灰狼.png", facing = 1 },
    mantis = { path = "sprites/防御塔/螳螂.png", facing = 1 },
    hedgehog = { path = "sprites/防御塔/刺猬.png", facing = 1 },
    lynx   = { path = "sprites/防御塔/猞猁.png", facing = 1 },
    egret  = { path = "sprites/防御塔/白鹭.png", facing = 1 },
    ladybug = { path = "sprites/防御塔/七星瓢虫.png", facing = 1 },
    aphid = { path = "sprites/敌人/蚜虫.png", facing = -1 },
    woodpecker = { path = "sprites/防御塔/大斑啄木鸟.png", facing = 1 },
    bagworm = { path = "sprites/敌人/蓑蛾幼虫.png", facing = -1 },
    long_eared_bat = { path = "sprites/防御塔/长耳蝠.png", facing = 1 },
    moth = { path = "sprites/敌人/夜蛾.png", facing = -1 },
    funnel_spider = { path = "sprites/防御塔/漏斗蛛.png", facing = 1 },
    cricket = { path = "sprites/敌人/蟋蟀.png", facing = -1 },
    otter = { path = "sprites/防御塔/水獭.png", facing = 1 },
    river_crab = { path = "sprites/敌人/溪蟹.png", facing = -1 },
    snapping_turtle = { path = "sprites/防御塔/鳄龟.png", facing = 1 },
    water_snake = { path = "sprites/敌人/水蛇.png", facing = -1 },
    weasel = { path = "sprites/防御塔/黄鼬.png", facing = 1 },
    chipmunk = { path = "sprites/敌人/花栗鼠.png", facing = -1 },
    sparrowhawk = { path = "sprites/防御塔/雀鹰.png", facing = 1 },
    spotted_dove = { path = "sprites/敌人/珠颈斑鸠.png", facing = -1 },
    meerkat = { path = "sprites/防御塔/狐獴.png", facing = 1 },
    scorpion = { path = "sprites/敌人/沙蝎.png", facing = -1 },
    tiger = { path = "sprites/防御塔/孟加拉虎.png", facing = 1 },
    buffalo = { path = "sprites/敌人/野水牛.png", facing = -1 },
}

---@param kind string
---@return string?
function Animals.spritePath(kind)
    local sprite = sprites[kind]
    return sprite and sprite.path
end

function Animals.draw(v, kind, x, y, size, direction, t)
    local sprite = sprites[kind]
    if not sprite then return end
    local image = ImageCache.Get(sprite.path)
    if image <= 0 then return end
    local w, h = ImageCache.GetSize(sprite.path)
    if w <= 0 or h <= 0 then return end

    -- Fit both the map and the cards using their existing center and scale.
    local scale = math.min(88 / w, 64 / h) * size
    local width, height = w * scale, h * scale
    local bob = math.sin(t or 0) > 0.45 and -3 * size or 0
    nvgSave(v)
    nvgTranslate(v, math.floor(x + 0.5), math.floor(y + bob + 0.5))
    nvgScale(v, (direction or 1) * sprite.facing, 1)
    local left, top = -width / 2, -height / 2
    nvgBeginPath(v)
    nvgRect(v, left, top, width, height)
    nvgFillPaint(v, nvgImagePattern(v, left, top, width, height, 0, image, 1))
    nvgFill(v)
    nvgRestore(v)
end

return Animals
