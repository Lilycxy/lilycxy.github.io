local enemies = require("Game.EnemyConfig")
local guardians = require("Game.TowerConfig")
local Levels = { cellSize = 64 }
local habitats = { ["."]="land", H="land", T="tree", C="cave", ["~"]="pond" }
local routes = { ["#"]="#", S="entry", G="core" }
local directions = { {1,0}, {-1,0}, {0,1}, {0,-1} }

---@class BattlefieldCell
---@field col integer
---@field row integer
---@field x number
---@field y number
---@field ground string
---@field terrain string
---@field route string
---@field habitat? string
---@field dx? number
---@field dy? number
---@field brush? boolean
---@field quicksand? boolean

---@class BattlefieldLevel
---@field id string
---@field name string
---@field cols integer
---@field rows integer
---@field width number
---@field height number
---@field initialEnergy integer
---@field coreHp integer
---@field maxGuardians integer
---@field waves {name:string,kinds:string[],count:integer,gap:number}[]
---@field brushImmune table<string,boolean>
---@field cells BattlefieldCell[][]
---@field routeCells BattlefieldCell[]
---@field path number[][]
---@field roadRects {x1:number,y1:number,x2:number,y2:number}[]
---@field length number

local function list(value, label)
    assert(type(value) == "table", label .. "需为列表")
    for k in pairs(value) do
        assert(type(k) == "number" and math.tointeger(k) and k >= 1 and k <= #value, label .. "含无效下标")
    end
    return value
end

local function integer(value, minimum)
    return type(value) == "number" and math.tointeger(value) and value >= minimum and value <= 9007199254740991
end

local function label(value)
    return type(value) == "string" and value:find("%S")
end

local function compileRoute(level, start, total)
    local cell, previous = start, nil
    repeat
        local nextCell, count = nil, 0
        for _, d in ipairs(directions) do
            local row = level.cells[cell.row+d[2]]
            local n = row and row[cell.col+d[1]]
            if n and n.route ~= "." then
                count = count + 1
                if n ~= previous then nextCell = n end
            end
        end
        local required = cell.route == "#" and 2 or 1
        assert(count == required, string.format("路线 (%d,%d) 有断点或岔路",cell.col,cell.row))
        table.insert(level.routeCells, cell)
        if nextCell then
            cell.dx, cell.dy = nextCell.col-cell.col, nextCell.row-cell.row
        end
        if not previous or not nextCell or cell.dx ~= previous.dx or cell.dy ~= previous.dy then
            local points = level.path
            local last = points[#points]
            if last then
                table.insert(level.roadRects, {x1=math.min(last[1],cell.x)-25, x2=math.max(last[1],cell.x)+25,
                    y1=math.min(last[2],cell.y)-25, y2=math.max(last[2],cell.y)+25})
            end
            table.insert(points, {cell.x,cell.y})
        end
        previous, cell = cell, nextCell
    until not cell
    assert(previous.route=="G" and #level.routeCells==total,"路线含未连通的路段")
    level.length = (#level.routeCells-1)*Levels.cellSize
end

local function compileWaves(rawWaves, stage)
    local allowed, pool = {}, {}
    for _, guardian in ipairs(guardians) do
        if guardian.unlockStage <= stage and not allowed[guardian.prey] then
            allowed[guardian.prey] = true
            pool[#pool + 1] = guardian.prey
        end
    end
    local waves = {}
    for i, wave in ipairs(list(rawWaves, "波次")) do
        local where = "第 " .. i .. " 波"
        assert(type(wave) == "table" and label(wave.name) and integer(wave.count, 1)
            and type(wave.gap) == "number" and wave.gap > 0 and wave.gap < math.huge, where .. "的名称、数量或间隔无效")
        assert(#list(wave.kinds, where .. "出场顺序") > 0, where .. "缺少敌人")
        local kinds = {}
        for _, kind in ipairs(wave.kinds) do
            assert(enemies[kind], where .. "含未知敌人 " .. tostring(kind))
            if allowed[kind] then kinds[#kinds + 1] = kind end
        end
        -- 旧工坊地图可能整波都是后续关卡的敌人，保留该波的数量和间隔。
        if #kinds == 0 then kinds = pool end
        assert(#kinds > 0, where .. "没有可用的克制目标")
        waves[i] = { name = wave.name, kinds = kinds, count = wave.count, gap = wave.gap }
    end
    assert(#waves > 0, "至少需要一波敌人")
    return waves
end

---@return BattlefieldLevel
function Levels.compile(raw, stage)
    assert(type(raw)=="table" and type(raw.id)=="string" and #raw.id<=64
        and raw.id:match("^[%w_][%w_%-]*$") and label(raw.name),"关卡 ID 或名称无效")
    assert(integer(raw.initialEnergy,0) and integer(raw.coreHp,1) and integer(raw.maxGuardians,1),"初始能量、核心生命或守卫上限无效")
    local h = #list(raw.ground,"地形")
    local w = type(raw.ground[1])=="string" and #raw.ground[1] or 0
    assert(w>=2 and w<=64 and h>=2 and h<=48 and #list(raw.route,"路线")==h,"地图尺寸无效")
    ---@type BattlefieldLevel
    local level = { id=raw.id,name=raw.name,cols=w,rows=h,width=w*64,height=h*64,
        initialEnergy=raw.initialEnergy,coreHp=raw.coreHp,maxGuardians=raw.maxGuardians,
        waves=compileWaves(raw.waves, stage or 1), brushImmune={}, cells={}, routeCells={}, path={}, roadRects={}, length=0 }
    for _,kind in ipairs(list(raw.brushImmuneEnemies,"草丛免伤名单")) do
        assert(enemies[kind],"草丛免伤名单含未知敌人"); level.brushImmune[kind]=true
    end
    local start, goals, total = nil, 0, 0
    for y=1,h do
        local ground,route=raw.ground[y],raw.route[y]
        assert(type(ground)=="string" and #ground==w and type(route)=="string" and #route==w,"第 "..y.." 行宽度不一致")
        level.cells[y]={}
        for x=1,w do
            local tile,r=ground:sub(x,x),route:sub(x,x)
            assert((habitats[tile] or tile=="R") and (routes[r] or r=="."),string.format("地块 (%d,%d) 含未知字符",x,y))
            local cell={col=x,row=y,x=(x-0.5)*64,y=(y-0.5)*64,ground=tile,route=r,terrain=routes[r] or tile,habitat=habitats[tile]}
            level.cells[y][x]=cell
            if r~="." then total=total+1 end
            if r=="S" then assert(not start,"存在多个入口");start=cell end
            if r=="G" then goals=goals+1 end
        end
    end
    assert(start and goals==1,"需要一个入口和一个核心")
    compileRoute(level,start,total)
    assert(type(raw.effects)=="table","缺少地块状态")
    for kind,points in pairs(raw.effects) do
        assert(kind=="brush" or kind=="quicksand","未知地块状态 "..tostring(kind))
        for _,p in ipairs(list(points,kind)) do
            assert(type(p)=="table" and #p==2 and integer(p[1],1) and integer(p[2],1)
                and p[1]<=w and p[2]<=h,kind.."坐标越界")
            local cell=level.cells[p[2]][p[1]]
            assert(not cell[kind],kind.."坐标重复");cell[kind]=true
        end
    end
    return level
end

---@return BattlefieldCell?
function Levels.cellAt(level,x,y)
    if not x or not y or x<0 or y<0 or x>=level.width or y>=level.height then return nil end
    return level.cells[math.floor(y/64)+1][math.floor(x/64)+1]
end

function Levels.groundAt(level,x,y,canDeployOnRoad)
    local cell=Levels.cellAt(level,x,y)
    if not cell then return nil,"请在地图内选择地块" end
    if cell.route=="S" then return nil,"请避开入口" end
    if cell.route=="G" then return nil,"请避开核心" end
    if cell.ground=="R" then return nil,"请避开岩石" end
    if cell.route=="#" and not canDeployOnRoad then return nil,"请避开道路" end
    return cell.habitat
end

---@param fallback BattlefieldLevel
---@return BattlefieldLevel[], string[]
function Levels.unpack(pack, fallback)
    local levels,errors,seen={},{},{}
    if type(pack)~="table" or pack.version~=1 or type(pack.levels)~="table" or #pack.levels==0 then
        return {fallback},{"关卡包为空或版本不受支持"}
    end
    for i,raw in ipairs(pack.levels) do
        local ok,result=pcall(Levels.compile,raw,#levels+1)
        if ok and not seen[result.id] then
            levels[#levels+1]=result;seen[result.id]=true
        else
            local name=type(raw)=="table" and raw.name or i
            errors[#errors+1]=tostring(name).." · "..(ok and "关卡 ID 重复" or tostring(result):gsub("^.-:%d+: ",""))
        end
    end
    if #levels==0 then levels[1]=fallback end
    return levels,errors
end

function Levels.decode(text, fallback)
    local ok,pack=pcall(cjson.decode,text)
    if not ok then return {fallback},{"关卡包 JSON 无法解析"} end
    return Levels.unpack(pack,fallback)
end

function Levels.load(fallback)
    local path="Levels/levels.json"
    if not cache:Exists(path) then return {fallback},{"未找到关卡包，使用晨光草甸"} end
    local file=cache:GetFile(path)
    if not file then return {fallback},{"无法读取关卡包"} end
    local text=file:ReadString()
    file:Close()
    return Levels.decode(text,fallback)
end

return Levels
