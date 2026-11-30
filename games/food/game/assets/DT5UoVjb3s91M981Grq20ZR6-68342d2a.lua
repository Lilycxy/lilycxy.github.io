local Animals = require("Game.Art.Animals")
local Icons = require("Game.Art.Icons")
local Map = require("Game.Art.Map")
local Pixel = require("Game.Art.Pixel")

return {
    animal = Animals.draw,
    icon = Icons.draw,
    backdrop = Map.backdrop,
    map = Map.draw,
    box = Pixel.box,
}
