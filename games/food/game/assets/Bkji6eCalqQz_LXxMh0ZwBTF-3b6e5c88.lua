local Pixel = {}

Pixel.palette = {
    ink = { 42, 58, 50 }, wood = { 109, 80, 56 }, bark = { 165, 119, 69 },
    earth = { 160, 123, 72 }, road = { 224, 186, 119 }, sand = { 249, 215, 150 },
    grass = { 118, 160, 97 }, meadow = { 155, 185, 110 }, moss = { 95, 140, 89 },
    deep = { 57, 99, 72 }, mint = { 186, 210, 134 }, light = { 244, 239, 183 },
    amber = { 250, 190, 76 }, cream = { 255, 244, 214 }, coral = { 213, 125, 90 },
    lilac = { 170, 155, 197 }, steel = { 117, 151, 156 },
}
function Pixel.paint(v, c)
    nvgFillColor(v, nvgRGBA(c[1], c[2], c[3], c[4] or 255))
    nvgFill(v)
end

function Pixel.box(v, x, y, w, h, c)
    nvgBeginPath(v)
    nvgRect(v, x, y, w, h)
    Pixel.paint(v, c)
end

-- Compile rows into solid runs once. Each ink is filled in a single draw path.
function Pixel.stamp(rows, inks)
    local groups, width = {}, 0
    for row, line in ipairs(rows) do
        width = math.max(width, #line)
        for start, char in line:gmatch("()([^%.])") do
            local group = groups[char]
            if not group then group = {}; groups[char] = group end
            local last = group[#group]
            if last and last[2] == row - 1 and last[1] + last[3] == start - 1 then
                last[3] = last[3] + 1
            else
                group[#group + 1] = { start - 1, row - 1, 1 }
            end
        end
    end
    return { groups = groups, width = width, height = #rows, inks = inks }
end

function Pixel.blit(v, sprite, x, y, pixel, face, tint)
    nvgSave(v)
    nvgShapeAntiAlias(v, 0)
    nvgTranslate(v, math.floor(x + 0.5), math.floor(y + 0.5))
    nvgScale(v, pixel * (face or 1), pixel)
    nvgTranslate(v, -sprite.width / 2, -sprite.height / 2)
    for key, runs in pairs(sprite.groups) do
        nvgBeginPath(v)
        for _, run in ipairs(runs) do nvgRect(v, run[1], run[2], run[3], 1) end
        Pixel.paint(v, sprite.inks[key] or tint)
    end
    nvgRestore(v)
end

return Pixel
