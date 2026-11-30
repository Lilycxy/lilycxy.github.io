local Pixel = require("Game.Art.Pixel")

local Icons = {}
local palette = Pixel.palette

-- Dots are transparent, x uses the caller's tint, and c uses cream.
local iconRows = {
    leaf = { ".....xxx", "...xxxxx", "..xxxcxx", ".xxxcxxx", ".xxcxxx.", "..cxxx..", ".xx.....", "xx......" },
    shield = { ".xxxxxx.", "xxxxxxxx", "xxxxxcxx", "xxcxccxx", ".xcccxx.", ".xxxxxx.", "..xxxx..", "...xx..." },
    flag = { ".xxxxxxx", ".xxxxxx.", ".xxxxx..", ".xxxxxx.", ".x......", ".x......", ".x......" },
    sun = { "...xx...", ".x....x.", "..xxxx..", "x.xxxx.x", "x.xxxx.x", "..xxxx..", ".x....x.", "...xx..." },
}
local icons = {}
for name, rows in pairs(iconRows) do icons[name] = Pixel.stamp(rows, { c = palette.cream }) end

function Icons.draw(v, kind, x, y, size, tint)
    if icons[kind] then Pixel.blit(v, icons[kind], x, y, size * 4, 1, tint) end
end

local badges = {}
local badgeColors = { a = palette.mint, b = palette.bark, c = palette.sand, g = palette.grass, w = { 122, 207, 207 } }
badges.land = Pixel.stamp({ "..a..", "g.a.g", ".ggg.", "..b.." }, badgeColors)
badges.pond = Pixel.stamp({ "..w..", ".www.", "wwwww", ".www." }, badgeColors)
badges.cave = Pixel.stamp({ "..c..", ".ccc.", "cc.cc", "c...c" }, badgeColors)
badges.tree = Pixel.stamp({ "..a..", ".aaa.", "ggggg", "..b.." }, badgeColors)

function Icons.drawHabitat(v, habitat, x, y, pixel)
    Pixel.blit(v, badges[habitat], x, y, pixel)
end

local upRows = {
    "....o....", "...oao...", "..oaaao..",
    ".oaaaaao.", "oaaaaaaao", "oooaaaooo",
    "..oaaao..", "..oaaao..", "..ooooo..",
}
local downRows = {}
for i = #upRows, 1, -1 do downRows[#downRows + 1] = upRows[i] end
local upArrow = Pixel.stamp(upRows, { o = palette.ink, a = { 97, 238, 111 } })
local downArrow = Pixel.stamp(downRows, { o = palette.ink, a = { 255, 90, 82 } })

function Icons.affinityArrow(multiplier)
    if multiplier > 1 then return upArrow end
    if multiplier < 1 then return downArrow end
end

return Icons
