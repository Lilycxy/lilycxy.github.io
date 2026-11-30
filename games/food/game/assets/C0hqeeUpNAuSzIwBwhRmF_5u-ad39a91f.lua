-- 键是怪物 id，供防御塔的 prey 和波次的 kinds 引用。
-- hp 为基础血量，speed 为每秒移动的地图单位，damage 为抵达核心时的伤害。
---@type table<string, table>
local enemies = {
    ant = { name = "蚂蚁", hp = 36, speed = 78, reward = 8, damage = 1, size = 0.65 },
    rabbit = { name = "野兔", hp = 82, speed = 93, reward = 13, damage = 1, size = 0.92 },
    mouse = { name = "田鼠", hp = 66, speed = 112, reward = 11, damage = 1, size = 0.75 },
    boar = { name = "野猪", hp = 235, speed = 48, reward = 24, damage = 3, size = 1.1 },
    locust = { name = "蝗虫", hp = 48, speed = 100, reward = 9, damage = 1, size = 0.72 },
    beetle = { name = "甲虫", hp = 125, speed = 62, reward = 15, damage = 2, size = 0.82 },
    lizard = { name = "蜥蜴", hp = 96, speed = 125, reward = 16, damage = 1, size = 0.90 },
    deer = { name = "野鹿", hp = 320, speed = 54, reward = 30, damage = 3, size = 1.20 },
    aphid = { name = "蚜虫", hp = 26, speed = 72, reward = 6, damage = 1, size = 0.60,
        skill = "密集虫群", habitatNote = "草地、林缘小路", detail = "成群爬行，适合用连扑或群攻驱离。" },
    bagworm = { name = "蓑蛾幼虫", hp = 46, speed = 59, reward = 12, damage = 1, size = 0.80,
        skill = "两根护枝", habitatNote = "树木临路的林地", detail = "两根护枝各挡一次命中，快速连击可以拆枝。" },
    moth = { name = "夜蛾", hp = 78, speed = 86, reward = 12, damage = 1, size = 0.85,
        skill = "枯叶伪装", habitatNote = "洞口、林荫道路", detail = "合翅时仅近处守卫可锁定，回声标记可使它显形。" },
    cricket = { name = "蟋蟀", hp = 72, speed = 80, reward = 10, damage = 1, size = 0.76,
        skill = "折腿跳", habitatNote = "草地弯道", detail = "每走三秒跳过一格，途经蛛网仍会被拦下。" },
    river_crab = { name = "溪蟹", hp = 148, speed = 62, reward = 17, damage = 2, size = 0.92,
        skill = "举螯护送", habitatNote = "池塘岸边道路", detail = "护送前方同伴并挡一次单体命中，翻倒可破护送。" },
    water_snake = { name = "水蛇", hp = 106, speed = 86, reward = 15, damage = 1, size = 0.90,
        skill = "直道蓄速", habitatNote = "池边长直道", detail = "沿直道逐格加速，拐弯或被鳄龟截住便减速。" },
    chipmunk = { name = "花栗鼠", hp = 90, speed = 82, reward = 13, damage = 1, size = 0.84,
        skill = "丢果冲刺", habitatNote = "林缘、洞口附近的弯道", detail = "首次降到半血便丢果加速，回复生命后仍会冲刺。" },
    spotted_dove = { name = "珠颈斑鸠", hp = 94, speed = 56, reward = 16, damage = 1, size = 0.90,
        skill = "两粒谷", habitatNote = "湿地林缘、树旁道路", detail = "携两粒谷，优先治疗前方最近的伤员。" },
    scorpion = { name = "沙蝎", hp = 136, speed = 66, reward = 17, damage = 2, size = 0.88,
        skill = "举尾干扰", habitatNote = "洞口、砂石弯道", detail = "举尾一秒后拖慢附近守卫的下一击，受伤即打断。" },
    buffalo = { name = "野水牛", hp = 420, speed = 42, reward = 36, damage = 4, size = 1.32,
        skill = "重型先锋", habitatNote = "草地、湿地出口", detail = "生命极高、行动缓慢，抵达核心扣四点生命。" },
}

return enemies
