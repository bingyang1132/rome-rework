-- ===========================================================================
-- 罗马重做：罗马共同体 —— 罗马法（Leges V1，0.3.0）运行时
-- 加载位置：AddGameplayScripts，criteria = Expansion2，LoadOrder 20000，
--           排在 RRW_GP_Utils / RRW_Ranks / RRW_Metropolis 之后。
-- 0.3.0 起取代了四个罗马项目（整体删除）；原世纪祭典的着力点挂载代码改名后归到本文件
-- （「百年祭敕令」一节），选择弹窗改名为 UI/Custom/RRW_LegesCommemoration.*。
-- 数据：Database/Leges.sql（RRW_LawStages / RRW_Laws + 五栋虚拟建筑）。
-- 设计：设计稿 DESIGN_LEGES.md（作者本地，未随仓库公开） §3（V1）+ 设计方 12-18 的定稿（见 Leges.sql 文件头）。
--
-- ---------------------------------------------------------------------------
-- 本文件干的事
-- ---------------------------------------------------------------------------
--   1) 颁布时刻：法典（阶 0）、政体层级 1..4（阶 1..4，看曾经达到的最高层级）。
--      开放后永不回收。人类玩家：右侧通知栏一次一条（最早一个未颁布的阶），
--      不阻塞结束回合、不自动消失；AI：直接颁布该阶第一项（设计方：AI 用不用得好不重要）。
--   2) 颁布：GameEvents.RRW_EnactLaw { Stage, Slot, CityId } —— UI 弹窗经
--      UI.RequestPlayerOperation(..., EXECUTE_SCRIPT, ...) 调到这里。
--   3) 每部法律的效果（0.4.0 的阶与效果见 Database/Leges.sql 文件头）。名额类（殖民法 / 拉丁权 /
--      安东尼努斯敕令）直接写在 RRW_GP_Utils.lua 的名额函数里；商路系数（安东尼努斯敕令的 4%、
--      罗马和平的翻倍）在 RRW_GP_Utils.GetRoutePctPerRoute，由 RRW_Metropolis.lua 下发；
--      自治市的资历在 RRW_Ranks.lua 的 RefreshMunicipiumDoubling。本文件负责的是
--      「要放虚拟建筑 / 要挂修饰符 / 要一次性授予等级」的那几部：
--        城界       首都 -> BUILDING_RRW_LAW_POMERIUM（迁都时跟着走）
--        晋升阶梯   特许市 / 都会资历满 10 回合（从颁布与获得等级中较晚的一回合起算）
--                   -> BUILDING_RRW_SENIOR_COLONIA / _METROPOLIS（翻倍要求降一档，Leges.sql §3.2 / §3.3）；
--                   满 20 回合 -> BUILDING_RRW_SENIOR_COLONIA_FULL / _METROPOLIS_FULL
--        殖民法     颁布时挂一次两条玩家级修饰符：开拓者 +25% 生产力（RRW_COLONIAE_SETTLER_PRODUCTION）、
--                   之后亲手建立的城市 +1 人口（RRW_COLONIAE_NEW_CITY_POPULATION，NewOnly）
--        尤利乌斯市政法  每座有等级的城市 -> BUILDING_RRW_LAW_LEX_JULIA（专业化区域给伟人点，Leges.sql §3.1）
--        安东尼努斯 所有城市 -> 特许市（以后得到的城也是）
--        百年祭敕令 人类：置 pending，弹窗选古典时代的着力点；AI：取古典时代第一个着力点
--        新罗马 / 四帝共治  指定 1 / 2 座都会为系数座 -> 座建筑（挂罗马同款系数位修饰符）
--   4) 系数座的指定：GameEvents.RRW_DesignateSeat { Stage, CityId }（颁布时没选、或座丢了以后补选）。
--
-- ---------------------------------------------------------------------------
-- property（跨文件契约；UI/Additions/RRW_UI_Utils.lua 读它们）
-- ---------------------------------------------------------------------------
--   玩家  RRW_LAW_STAGE_<n>        已颁布的 LawType
--         RRW_LAW_ENACTED_TURN_<n> 该阶颁布的回合（0.3.1 起；旧存档由 BackfillLawEnactedTurns 补记）
--         RRW_LAW_STAGE_OPEN_<n>   1 = 已开放
--         RRW_LAW_NOTIFIED_<n>     1 = 这个阶的通知已经发过
--         RRW_LAW_SEAT_<n>_<k>     系数座城市 id；-1 = 空
--         RRW_COLONIAE_ATTACHED    1 = 殖民法的两条修饰符已经挂过（0.4.0）
--         （0.3.x 的 RRW_COLONIAE_GRANTED 不再读写）
--         RRW_MAX_GOV_TIER         曾经达到的最高政体层级（RRW_GP_Utils.RecordGovernmentTier 维护）
--         RRW_LAW_SAEC_PENDING     1 = 百年祭敕令颁布后还欠着一次着力点选择
--         RRW_LEGACY_MIGRATED      1 = 0.2.x 旧存档的迁移已经做过
--   城市  （0.3.x 的 RRW_COLONIA_EXEMPT 不再读，城市易主时 RRW_Ranks.lua 顺手清掉）
--         RRW_RANK_SINCE_<level>   获得该等级的回合（RRW_Ranks.GrantRankBuilding 记）
--   晋升阶梯的资历起点 = max(颁布回合, 获得等级回合)，见 RRW_GP_Utils.GetSeniorityStart。
-- ===========================================================================

ExposedMembers.RRW = ExposedMembers.RRW or {};
RRW = ExposedMembers.RRW;

if RRW.BinaryCompress == nil or RRW.LawStages == nil then
    print("RRW_Leges: 致命 —— RRW_GP_Utils.lua 尚未加载（ExposedMembers.RRW 不完整），本文件放弃初始化");
    return;
end

local NOTIFICATION_TYPE    = 'NOTIFICATION_ROME_LAW_AVAILABLE';
local NOTIFIED_TAG         = 'RRW_LAW_NOTIFIED_';
local SEAT_TAG             = 'RRW_LAW_SEAT_';
local COLONIAE_ATTACHED_TAG = 'RRW_COLONIAE_ATTACHED';
-- 殖民法的两条玩家级修饰符（Database/Leges.sql §3.0b）：开拓者 +25% 生产力、新建立的城市 +1 人口。
local COLONIAE_MODIFIERS = { 'RRW_COLONIAE_SETTLER_PRODUCTION', 'RRW_COLONIAE_NEW_CITY_POPULATION' };

RRW.LAW_SEAT_TAG = SEAT_TAG;

local function BuildingIndex(buildingType)
    local info = buildingType and GameInfo.Buildings[buildingType] or nil;
    return info and info.Index or nil;
end

local LATIN_INDEX          = BuildingIndex(RRW.LAW_BUILDING_LATIN);       -- 0.3.x 旧载体，只摘不放
local POMERIUM_INDEX       = BuildingIndex(RRW.LAW_BUILDING_POMERIUM);
local LEX_JULIA_INDEX      = BuildingIndex(RRW.LAW_BUILDING_LEX_JULIA);
local SENIOR_COLONIA_INDEX = BuildingIndex(RRW.SENIOR_COLONIA_BUILDING);
local SENIOR_METRO_INDEX   = BuildingIndex(RRW.SENIOR_METRO_BUILDING);
local SENIOR_COLONIA_FULL_INDEX = BuildingIndex(RRW.SENIOR_COLONIA_FULL_BUILDING);
local SENIOR_METRO_FULL_INDEX   = BuildingIndex(RRW.SENIOR_METRO_FULL_BUILDING);

-- 有系数座的法律：{ Stage, LawType, SeatCount, BuildingIndex }
local SEAT_LAWS = {};
for lawType, row in pairs(RRW.Laws) do
    if (row.SeatCount or 0) > 0 then
        table.insert(SEAT_LAWS, {
            Stage = row.Stage, LawType = lawType, SeatCount = row.SeatCount,
            BuildingIndex = BuildingIndex(row.SeatBuilding),
        });
    end
end
table.sort(SEAT_LAWS, function(a, b) return a.Stage < b.Stage; end);

local function IsHuman(playerId)
    local player = Players[playerId];
    return player ~= nil and player:IsHuman();
end

local function SetBuilding(city, index, want)
    if city == nil or index == nil then return false; end
    local buildings = city:GetBuildings();
    if buildings == nil then return false; end
    local has = buildings:HasBuilding(index);
    if want and not has then
        local bq = city:GetBuildQueue();
        if bq ~= nil then bq:CreateBuilding(index); return true; end
    elseif has and not want then
        buildings:RemoveBuilding(index);
        return true;
    end
    return false;
end

-- 罗马城（Urbs）不能当系数座；首都判定走宫殿检测。
local function IsUrbsCity(city)
    return RRW.GetCityRank(city) >= RRW.RANK_URBS or RRW.IsCapitalCity(city);
end


-- ===========================================================================
-- 系数座
-- ===========================================================================
function RRW.GetLawSeat(playerId, stage, k)
    local v = RRW.GetPlayerProperty(playerId, SEAT_TAG .. stage .. '_' .. k);
    if v == nil then return -1; end
    return v;
end

local function SetLawSeat(playerId, stage, k, cityId)
    RRW.SetPlayerProperty(playerId, SEAT_TAG .. stage .. '_' .. k, cityId);
end

local function IsSeatOfAnyLaw(playerId, cityId)
    for _, def in ipairs(SEAT_LAWS) do
        for k = 1, def.SeatCount do
            if RRW.GetLawSeat(playerId, def.Stage, k) == cityId then return true; end
        end
    end
    return false;
end

local function IsSeatOfStage(playerId, stage, seatCount, cityId)
    for k = 1, seatCount do
        if RRW.GetLawSeat(playerId, stage, k) == cityId then return true; end
    end
    return false;
end

-- 可以当系数座的城：归自己、都会（不是罗马城）、还没当任何一部法律的座。
function RRW.IsSeatCandidate(playerId, cityId)
    local city = CityManager.GetCity(playerId, cityId);
    if city == nil then return false; end
    if RRW.GetCityRank(city) < RRW.RANK_METROPOLIS then return false; end
    if IsUrbsCity(city) then return false; end
    if IsSeatOfAnyLaw(playerId, cityId) then return false; end
    return true;
end

-- 座位丢了（城市易主 / 被毁 / 迁都后变成罗马城）就清空，玩家可以重新指定。
local function ValidateSeats(playerId)
    local changed = false;
    for _, def in ipairs(SEAT_LAWS) do
        local enacted = RRW.HasLaw(playerId, def.LawType);
        for k = 1, def.SeatCount do
            local cityId = RRW.GetLawSeat(playerId, def.Stage, k);
            if cityId ~= -1 then
                local city = CityManager.GetCity(playerId, cityId);
                local ok = enacted and city ~= nil
                           and RRW.GetCityRank(city) >= RRW.RANK_METROPOLIS
                           and not IsUrbsCity(city);
                if not ok then
                    SetLawSeat(playerId, def.Stage, k, -1);
                    changed = true;
                    print("RRW_Leges: 系数座失效，已清空（阶 " .. def.Stage .. " 第 " .. k .. " 座）");
                end
            end
        end
    end
    return changed;
end

-- 有空座吗（法律已颁布）。返回第一个空座的序号。
local function FirstEmptySeat(playerId, def)
    if not RRW.HasLaw(playerId, def.LawType) then return nil; end
    for k = 1, def.SeatCount do
        if RRW.GetLawSeat(playerId, def.Stage, k) == -1 then return k; end
    end
    return nil;
end

local function FindSeatLaw(stage)
    for _, def in ipairs(SEAT_LAWS) do
        if def.Stage == stage then return def; end
    end
    return nil;
end

function RRW.CountEmptySeats(playerId, stage)
    local def = FindSeatLaw(stage);
    if def == nil or not RRW.HasLaw(playerId, def.LawType) then return 0; end
    local n = 0;
    for k = 1, def.SeatCount do
        if RRW.GetLawSeat(playerId, def.Stage, k) == -1 then n = n + 1; end
    end
    return n;
end

local function DesignateSeatInternal(playerId, stage, cityId)
    local def = FindSeatLaw(stage);
    if def == nil then return false; end
    local k = FirstEmptySeat(playerId, def);
    if k == nil then return false; end
    if not RRW.IsSeatCandidate(playerId, cityId) then return false; end
    SetLawSeat(playerId, stage, k, cityId);
    local city = CityManager.GetCity(playerId, cityId);
    print("RRW_Leges: 指定系数座 " .. (city and Locale.Lookup(city:GetName()) or tostring(cityId))
          .. "（" .. def.LawType .. " 第 " .. k .. " 座）");
    return true;
end

-- AI：空座自动给人口最多的候选都会。
local function AutoDesignateSeats(playerId)
    local player = Players[playerId];
    if player == nil then return false; end
    local changed = false;
    for _, def in ipairs(SEAT_LAWS) do
        while FirstEmptySeat(playerId, def) ~= nil do
            local best, bestPop = nil, -1;
            for _, city in player:GetCities():Members() do
                if RRW.IsSeatCandidate(playerId, city:GetID()) and city:GetPopulation() > bestPop then
                    best, bestPop = city, city:GetPopulation();
                end
            end
            if best == nil then break; end
            if not DesignateSeatInternal(playerId, def.Stage, best:GetID()) then break; end
            changed = true;
        end
    end
    return changed;
end


-- ===========================================================================
-- 每座城的法律建筑
-- ===========================================================================
function RRW.RefreshLawCity(playerId, city)
    if city == nil then return; end
    local rank = RRW.GetCityRank(city);

    -- 0.3.x 拉丁权的旧载体（+1 贸易路线容量）：0.4.0 的拉丁权改为加名额，旧存档里残留的一律摘掉。
    SetBuilding(city, LATIN_INDEX, false);

    -- 城界：只在首都（宫殿检测）。迁都后旧首都摘掉、新首都放上。
    SetBuilding(city, POMERIUM_INDEX, RRW.HasLaw(playerId, 'RRW_LAW_POMERIUM') and RRW.IsCapitalCity(city));

    -- 尤利乌斯市政法：每座有等级的城市一栋，数额由等级建筑决定（Leges.sql §3.1）。
    SetBuilding(city, LEX_JULIA_INDEX, RRW.HasLaw(playerId, 'RRW_LAW_LEX_JULIA')
                                       and rank >= RRW.RANK_MUNICIPIUM);

    -- 晋升阶梯：资历满 10 回合（IsCitySenior 里已经判了法律与等级）。
    SetBuilding(city, SENIOR_COLONIA_INDEX, RRW.IsCitySenior(city, RRW.RANK_COLONIA));
    SetBuilding(city, SENIOR_METRO_INDEX,   RRW.IsCitySenior(city, RRW.RANK_METROPOLIS));
    -- 晋升阶梯第二级：资历满 20 回合 -> 公会返金翻倍 / 行政部门相邻加成本城无需市政
    -- （Database/Leges.sql 的「市政 或 本城有 _FULL 建筑」）。自治市那一格（移动力）在 RRW_Ranks.lua 直接判。
    SetBuilding(city, SENIOR_COLONIA_FULL_INDEX, RRW.IsCitySeniorFull(city, RRW.RANK_COLONIA));
    SetBuilding(city, SENIOR_METRO_FULL_INDEX,   RRW.IsCitySeniorFull(city, RRW.RANK_METROPOLIS));

    -- 系数座。
    local cityId = city:GetID();
    for _, def in ipairs(SEAT_LAWS) do
        local want = RRW.HasLaw(playerId, def.LawType)
                     and IsSeatOfStage(playerId, def.Stage, def.SeatCount, cityId);
        SetBuilding(city, def.BuildingIndex, want);
    end
end


-- ===========================================================================
-- 殖民法 / 安东尼努斯敕令
-- ===========================================================================
-- 殖民法（0.4.0）：开拓者 +25% 生产力、新建立的城市 +1 人口，两条玩家级修饰符各挂一次。
-- 新城人口那条是 NewOnly（只给挂上之后才建立的城市），所以颁布当场就挂，不等回合开始。
-- 写成「有法律、没挂过就挂」的幂等检查，颁布当时和每回合刷新都调。
local function EnsureColoniaeModifier(playerId)
    if not RRW.HasLaw(playerId, 'RRW_LAW_COLONIAE') then return; end
    local player = Players[playerId];
    if player == nil then return; end
    if (player:GetProperty(COLONIAE_ATTACHED_TAG) or 0) == 1 then return; end
    for _, modifierId in ipairs(COLONIAE_MODIFIERS) do
        if GameInfo.Modifiers[modifierId] ~= nil then
            player:AttachModifierByID(modifierId);
        else
            print("RRW_Leges: 警告 —— 修饰符 " .. modifierId .. " 不存在");
        end
    end
    player:SetProperty(COLONIAE_ATTACHED_TAG, 1);
    print("RRW_Leges: 殖民法 —— 开拓者 +25% 生产力、新城 +1 人口已生效（玩家 " .. playerId .. "）");
end

local function GrantAllColonia(playerId)
    if not RRW.HasLaw(playerId, 'RRW_LAW_ANTONINIANA') then return false; end
    local player = Players[playerId];
    if player == nil then return false; end
    local changed = false;
    for _, city in player:GetCities():Members() do
        if RRW.GetCityRank(city) < RRW.RANK_COLONIA then
            RRW.GrantRanksUpTo(city, RRW.RANK_COLONIA);
            changed = true;
        end
    end
    return changed;
end


-- ===========================================================================
-- 百年祭敕令：着力点授予
-- ===========================================================================
-- 设计方 12-18：「永久获得所选着力点的效果，任何时代都生效；允许和时代转换时选同一个叠加」。
-- 对该着力点的每一行 CommemorationModifiers：
--   * 有 RRW_PERM_<id> 复制品（原修饰符顶层带黄金时代门槛，Database/Last.sql 生成）-> 挂复制品；
--   * 没有复制品时：任务类（主体 PLAYER_ELIGIBLE_FOR_COMMEMORATION_QUEST）不挂，那是黄金时代的任务；
--     id 以 _ATTACH / _ATTACH_EXTRA 结尾的包装行不挂（挂到首都给特定领袖的额外一份，里面包的
--     仍是带黄金时代门槛的原修饰符，挂了也不会变成永久）；其余本来就不带门槛的照挂原修饰符。
-- 再置 property HD_COMMEMORATION_HAS_<Index> = 1：装了 HD 时，HD 的 Lua 侧着力点效果读这个前缀
-- （这里只是一个字符串，不引用 HD 的任何定义；不装 HD 时没人读）。
-- 不排重：复制品与时代转换时选的本体是不同的修饰符，同一个着力点可以叠加。
RRW.LAW_SAEC_PENDING_TAG    = 'RRW_LAW_SAEC_PENDING';
local HD_COMMEMORATION_HAS  = 'HD_COMMEMORATION_HAS_';
local PERM_PREFIX           = 'RRW_PERM_';
local QUEST_SUBJECT         = 'PLAYER_ELIGIBLE_FOR_COMMEMORATION_QUEST';

local function EndsWith(s, suffix)
    return s ~= nil and #s >= #suffix and string.sub(s, -#suffix) == suffix;
end

function RRW.GrantLawCommemoration(playerId, commemorationIndex)
    local player = Players[playerId];
    if player == nil then return false; end
    local info = commemorationIndex and GameInfo.CommemorationTypes[commemorationIndex] or nil;
    if info == nil then
        print("RRW_Leges: 着力点参数无效：" .. tostring(commemorationIndex));
        return false;
    end

    local perm, plain, skipped = 0, 0, 0;
    for row in GameInfo.CommemorationModifiers() do
        if row.CommemorationType == info.CommemorationType then
            local permId = PERM_PREFIX .. row.ModifierId;
            if GameInfo.Modifiers[permId] ~= nil then
                player:AttachModifierByID(permId);
                perm = perm + 1;
            else
                local mod = GameInfo.Modifiers[row.ModifierId];
                if mod == nil or mod.SubjectRequirementSetId == QUEST_SUBJECT
                   or EndsWith(row.ModifierId, '_ATTACH') or EndsWith(row.ModifierId, '_ATTACH_EXTRA') then
                    skipped = skipped + 1;
                else
                    player:AttachModifierByID(row.ModifierId);
                    plain = plain + 1;
                end
            end
        end
    end

    player:SetProperty(HD_COMMEMORATION_HAS .. tostring(info.Index), 1);
    player:SetProperty(RRW.LAW_SAEC_PENDING_TAG, 0);
    print("RRW_Leges: 百年祭敕令 —— 永久授予 " .. info.CommemorationType
          .. "（永久复制品 " .. perm .. " 条，原样 " .. plain .. " 条，跳过 " .. skipped .. " 条）");
    return true;
end

-- 百年祭敕令可选的着力点（0.4.0）：固定为古典时代，不看当前时代
-- （与 UI/Custom/RRW_LegesCommemoration.lua 的过滤规则一致）。
local LUDI_ERA_TYPE = 'ERA_CLASSICAL';
function RRW.CollectLawCommemorations()
    local eraInfo = GameInfo.Eras[LUDI_ERA_TYPE];
    local era = eraInfo and eraInfo.Index or 1;
    local out = {};
    for row in GameInfo.CommemorationTypes() do
        local minInfo = row.MinimumGameEra and GameInfo.Eras[row.MinimumGameEra] or nil;
        local maxInfo = row.MaximumGameEra and GameInfo.Eras[row.MaximumGameEra] or nil;
        local minEra  = minInfo and minInfo.Index or 0;
        local maxEra  = maxInfo and maxInfo.Index or 8;
        if minEra <= era and era <= maxEra then
            table.insert(out, row);
        end
    end
    return out;
end

-- UI 弹窗的确认：GameEvents.RRW_LawCommemoration { CommemorationId = Index }。
-- 只在欠着一次选择时生效，防重复点确认。
function RRW.OnLawCommemorationRequest(playerId, param)
    if (RRW.GetPlayerProperty(playerId, RRW.LAW_SAEC_PENDING_TAG) or 0) ~= 1 then
        print("RRW_Leges: 收到着力点选择但当前并不欠着，忽略");
        return;
    end
    RRW.GrantLawCommemoration(playerId, param and param.CommemorationId or nil);
end


-- ===========================================================================
-- 0.2.x 旧存档的一次性迁移
-- ===========================================================================
-- 四个罗马项目已删除，只留了隐藏的兼容定义（Database/Legacy_ProjectsShim.sql）。读旧档后：
--   * 「罗马」城里残留的项目门槛旗标建筑摘掉；
--   * 做完世纪祭典但还没选着力点的（旧 property RRW_PROJECT_SAEC_PENDING = 1），
--     转成百年祭敕令的待选状态，面板里百年祭敕令那块铜表格可以点开选择 —— 不让玩家白丢一次奖励。
local LEGACY_MIGRATED_TAG = 'RRW_LEGACY_MIGRATED';
local LEGACY_FLAG_INDICES = {};
for row in GameInfo.Buildings() do
    if string.sub(row.BuildingType, 1, 18) == 'BUILDING_RRW_PROJ_' then
        table.insert(LEGACY_FLAG_INDICES, row.Index);
    end
end

local function MigrateLegacySave(playerId)
    local player = Players[playerId];
    if player == nil then return; end
    if (player:GetProperty(LEGACY_MIGRATED_TAG) or 0) == 1 then return; end
    local removed = 0;
    for _, city in player:GetCities():Members() do
        local buildings = city:GetBuildings();
        if buildings ~= nil then
            for _, index in ipairs(LEGACY_FLAG_INDICES) do
                if buildings:HasBuilding(index) then
                    buildings:RemoveBuilding(index);
                    removed = removed + 1;
                end
            end
        end
    end
    if (player:GetProperty('RRW_PROJECT_SAEC_PENDING') or 0) == 1 then
        player:SetProperty(RRW.LAW_SAEC_PENDING_TAG, 1);
        player:SetProperty('RRW_PROJECT_SAEC_PENDING', 0);
        print("RRW_Leges: 旧存档的世纪祭典待选状态已转为百年祭敕令待选（玩家 " .. playerId .. "）");
    end
    if removed > 0 then
        print("RRW_Leges: 摘掉旧项目旗标建筑 " .. removed .. " 栋（玩家 " .. playerId .. "）");
    end
    player:SetProperty(LEGACY_MIGRATED_TAG, 1);
end

-- 0.3.0 的存档里没有颁布回合（RRW_LAW_ENACTED_TURN_<n>，0.3.1 起颁布时写）：
-- 从读档后第一次刷新算起（保守：不追溯，晋升阶梯要从这一回合起再满 10 / 20 回合才生效）。
-- 照 RRW_Ranks.BackfillRankSince 的做法；所有阶通用，目前只有晋升阶梯读它。
-- RRW_Ranks.RefreshPlayer 开头调一次（回合开始时它先跑，自治市翻倍刷新之前就要补好），
-- 本文件的回合开始刷新再调一次兜底。
function RRW.BackfillLawEnactedTurns(playerId)
    local player = Players[playerId];
    if player == nil then return; end
    local turn = nil;
    for stage = 0, RRW.LAW_STAGE_COUNT - 1 do
        if RRW.GetEnactedLaw(playerId, stage) ~= nil
           and player:GetProperty(RRW.LAW_ENACTED_TURN_TAG .. stage) == nil then
            turn = turn or Game.GetCurrentGameTurn();
            player:SetProperty(RRW.LAW_ENACTED_TURN_TAG .. stage, turn);
            print("RRW_Leges: 旧存档没有阶 " .. stage .. " 的颁布回合，补记为第 " .. turn .. " 回合（玩家 " .. playerId .. "）");
        end
    end
end


-- ===========================================================================
-- 玩家级刷新
-- ===========================================================================
local function AfterRankChange(playerId)
    if RRW.MarkRankChanged ~= nil then RRW.MarkRankChanged(playerId); end
    if RRW.RefreshQuotaWatch ~= nil then RRW.RefreshQuotaWatch(playerId); end
end

function RRW.RefreshLawsForPlayer(playerId)
    if not RRW.IsRome(playerId) then return; end
    local player = Players[playerId];
    if player == nil then return; end

    local ranksChanged = false;
    if GrantAllColonia(playerId) then ranksChanged = true; end
    EnsureColoniaeModifier(playerId);

    local seatsChanged = ValidateSeats(playerId);
    if not IsHuman(playerId) and AutoDesignateSeats(playerId) then seatsChanged = true; end

    for _, city in player:GetCities():Members() do
        RRW.RefreshLawCity(playerId, city);
    end

    if ranksChanged then AfterRankChange(playerId); end
    if seatsChanged and RRW.MarkMetropolisDirty ~= nil then RRW.MarkMetropolisDirty(playerId); end
end


-- ===========================================================================
-- 颁布时刻
-- ===========================================================================
local function IsStageTriggered(playerId, row)
    local player = Players[playerId];
    if player == nil then return false; end
    if row.TriggerType == 'CIVIC' then
        local civic = row.TriggerCivic and GameInfo.Civics[row.TriggerCivic] or nil;
        if civic == nil then return false; end
        local culture = player:GetCulture();
        return culture ~= nil and culture:HasCivic(civic.Index);
    elseif row.TriggerType == 'GOV_TIER' then
        local maxTier = RRW.GetPlayerProperty(playerId, RRW.MAX_GOV_TIER_TAG);
        if maxTier == nil then
            -- 0.2.x 的旧存档：没有「最高层级」记录，用当前层级起步。
            maxTier = RRW.GetGovernmentTier(playerId);
            RRW.SetPlayerProperty(playerId, RRW.MAX_GOV_TIER_TAG, maxTier);
        end
        return maxTier >= (row.TriggerTier or 99);
    end
    return false;
end

-- 最早一个已开放、未颁布的阶；没有返回 nil。
function RRW.GetNextOpenLawStage(playerId)
    for stage = 0, RRW.LAW_STAGE_COUNT - 1 do
        if RRW.IsLawStageOpen(playerId, stage) and RRW.GetEnactedLaw(playerId, stage) == nil then
            return stage;
        end
    end
    return nil;
end

local m_NotificationHash = nil;
local function GetLawNotificationHash()
    if m_NotificationHash ~= nil then return m_NotificationHash; end
    if DB == nil or DB.MakeHash == nil then return nil; end
    local ok, row = pcall(function() return GameInfo.Types[NOTIFICATION_TYPE]; end);
    if not ok or row == nil then
        print("RRW_Leges: 警告 —— 通知类型 " .. NOTIFICATION_TYPE .. " 没有注册，不发通知");
        return nil;
    end
    m_NotificationHash = DB.MakeHash(NOTIFICATION_TYPE);
    return m_NotificationHash;
end

-- 一次一条：只给最早那个未颁布的阶发，每个阶只发一次。
-- 玩家右键关掉了也不再补发 —— 左上角面板的铜表格会一直高亮，那是另一个入口。
local function SendNextLawNotification(playerId)
    if not IsHuman(playerId) then return; end
    local stage = RRW.GetNextOpenLawStage(playerId);
    if stage == nil then return; end
    if (RRW.GetPlayerProperty(playerId, NOTIFIED_TAG .. stage) or 0) == 1 then return; end

    local hash = GetLawNotificationHash();
    if hash == nil then return; end
    if NotificationManager == nil or NotificationManager.SendNotification == nil then return; end

    local stageRow = RRW.LawStages[stage];
    local ok, err = pcall(function()
        local data = {};
        if ParameterTypes ~= nil then
            data[ParameterTypes.MESSAGE] = Locale.Lookup('LOC_NOTIFICATION_ROME_LAW_AVAILABLE_MESSAGE');
            data[ParameterTypes.SUMMARY] = Locale.Lookup('LOC_NOTIFICATION_ROME_LAW_AVAILABLE_SUMMARY',
                                                         Locale.Lookup(stageRow.NameTag));
        end
        data.RRW_LawStage = stage;
        NotificationManager.SendNotification(playerId, hash, data);
    end);
    if ok then
        RRW.SetPlayerProperty(playerId, NOTIFIED_TAG .. stage, 1);
    else
        print("RRW_Leges: 发送颁布通知失败 —— " .. tostring(err));
    end
end

local EnactLawInternal;   -- 前向声明

-- 检查触发条件、开放新阶；AI 直接颁布第一项；人类发通知。
function RRW.RefreshLawStages(playerId)
    if not RRW.IsRome(playerId) then return; end
    for stage = 0, RRW.LAW_STAGE_COUNT - 1 do
        local row = RRW.LawStages[stage];
        if row ~= nil and not RRW.IsLawStageOpen(playerId, stage) and IsStageTriggered(playerId, row) then
            RRW.SetPlayerProperty(playerId, RRW.LAW_STAGE_OPEN_TAG .. stage, 1);
            print("RRW_Leges: 玩家 " .. playerId .. " 开放颁布时刻 " .. stage);
        end
    end

    if IsHuman(playerId) then
        SendNextLawNotification(playerId);
    else
        -- AI：每个开放而未颁布的阶都颁布第一项。
        for stage = 0, RRW.LAW_STAGE_COUNT - 1 do
            if RRW.IsLawStageOpen(playerId, stage) and RRW.GetEnactedLaw(playerId, stage) == nil then
                EnactLawInternal(playerId, stage, 1, -1);
            end
        end
    end
end


-- ===========================================================================
-- 颁布
-- ===========================================================================
local function ApplyLawOnEnact(playerId, row, cityId)
    local lawType = row.LawType;
    if lawType == 'RRW_LAW_LUDI_SAECULARES' then
        if IsHuman(playerId) then
            -- 弹窗由 UI 侧在发出颁布请求后立刻打开（UI/Custom/RRW_LegesPopup.lua
            -- -> UI/Custom/RRW_LegesCommemoration.lua）。
            -- 关掉不丢：pending 一直留着，面板的铜表格可以重开。
            RRW.SetPlayerProperty(playerId, RRW.LAW_SAEC_PENDING_TAG, 1);
        else
            local rows = RRW.CollectLawCommemorations();
            if rows[1] ~= nil then
                RRW.GrantLawCommemoration(playerId, rows[1].Index);
            end
        end
    end

    if (row.SeatCount or 0) > 0 and cityId ~= nil and cityId >= 0 then
        DesignateSeatInternal(playerId, row.Stage, cityId);
    end
end

EnactLawInternal = function(playerId, stage, slot, cityId)
    if not RRW.IsRome(playerId) then return false; end
    if not RRW.IsLawStageOpen(playerId, stage) then
        print("RRW_Leges: 阶 " .. tostring(stage) .. " 尚未开放，忽略颁布请求");
        return false;
    end
    if RRW.GetEnactedLaw(playerId, stage) ~= nil then
        print("RRW_Leges: 阶 " .. tostring(stage) .. " 已经颁布过，忽略");
        return false;
    end
    local row = RRW.LawsByStage[stage] and RRW.LawsByStage[stage][slot] or nil;
    if row == nil then
        print("RRW_Leges: 阶 " .. tostring(stage) .. " 没有第 " .. tostring(slot) .. " 项");
        return false;
    end

    RRW.SetPlayerProperty(playerId, RRW.LAW_STAGE_TAG .. stage, row.LawType);
    RRW.SetPlayerProperty(playerId, RRW.LAW_ENACTED_TURN_TAG .. stage, Game.GetCurrentGameTurn());
    print("RRW_Leges: 玩家 " .. playerId .. " 颁布 " .. row.LawType);

    ApplyLawOnEnact(playerId, row, cityId);
    RRW.RefreshLawsForPlayer(playerId);

    -- 名额、系数、翻倍门槛当回合就要见效。
    if RRW.RefreshPlayer ~= nil then RRW.RefreshPlayer(playerId); end
    AfterRankChange(playerId);
    if RRW.RefreshMetropolisYields ~= nil then RRW.RefreshMetropolisYields(playerId); end

    SendNextLawNotification(playerId);
    return true;
end

-- GameEvents.RRW_EnactLaw { Stage, Slot, CityId }
function RRW.OnEnactLawRequest(playerId, param)
    if param == nil then return; end
    EnactLawInternal(playerId, param.Stage, param.Slot, param.CityId or -1);
end

-- GameEvents.RRW_DesignateSeat { Stage, CityId }
function RRW.OnDesignateSeatRequest(playerId, param)
    if param == nil or param.Stage == nil or param.CityId == nil then return; end
    if not RRW.IsRome(playerId) then return; end
    if DesignateSeatInternal(playerId, param.Stage, param.CityId) then
        RRW.RefreshLawsForPlayer(playerId);
        if RRW.RefreshMetropolisYields ~= nil then RRW.RefreshMetropolisYields(playerId); end
    end
end


-- ===========================================================================
-- 事件
-- ===========================================================================
function RRW.OnTurnStarted_Leges(playerId)
    MigrateLegacySave(playerId);   -- 非罗马也要扫：旗标建筑会随城市易主
    if not RRW.IsRome(playerId) then return; end
    RRW.BackfillLawEnactedTurns(playerId);
    RRW.RefreshLawStages(playerId);
    RRW.RefreshLawsForPlayer(playerId);
end

-- Events.CivicCompleted(playerId, civicIndex, isCanceled)：法典一完成，阶 0 当回合开放。
function RRW.OnCivicCompleted_Leges(playerId, civicIndex)
    if not RRW.IsRome(playerId) then return; end
    RRW.RefreshLawStages(playerId);
end

-- Events.GovernmentChanged：RRW_Ranks.lua 的监听先跑（加载顺序在前），
-- 那里已经把 RRW_MAX_GOV_TIER 更新好了。
function RRW.OnGovernmentChanged_Leges(playerId, governmentId)
    if not RRW.IsRome(playerId) then return; end
    RRW.RefreshLawStages(playerId);
end

-- 新得到的城：安东尼努斯敕令当场生效（RRW_Ranks 的监听先给了自治市），
-- 尤利乌斯市政法的载体当场放上，不等回合开始。
function RRW.OnCityAddedToMap_Leges(playerId, cityId, x, y)
    if not RRW.IsRome(playerId) then return; end
    if GrantAllColonia(playerId) then AfterRankChange(playerId); end
    local city = CityManager.GetCity(playerId, cityId);
    if city ~= nil then RRW.RefreshLawCity(playerId, city); end
end


function RRW.OnDistrictChanged_Leges(playerId, districtId, cityId)
    if not RRW.IsRome(playerId) then return; end
    local city = CityManager.GetCity(playerId, cityId);
    if city ~= nil then RRW.RefreshLawCity(playerId, city); end
end

-- 晋升之后：尤利乌斯市政法的载体（自治市以上）、系数座的候选变了。RRW_Ranks 的 RRW_PromoteCity 监听先跑。
function RRW.OnPromoteCity_Leges(playerId, param)
    if param == nil or param.CityId == nil then return; end
    if not RRW.IsRome(playerId) then return; end
    local city = CityManager.GetCity(playerId, param.CityId);
    if city ~= nil then RRW.RefreshLawCity(playerId, city); end
end

function RRW.InitializeLeges()
    GameEvents.PlayerTurnStarted.Add(RRW.OnTurnStarted_Leges);
    Events.CivicCompleted.Add(RRW.OnCivicCompleted_Leges);
    Events.GovernmentChanged.Add(RRW.OnGovernmentChanged_Leges);
    Events.CityAddedToMap.Add(RRW.OnCityAddedToMap_Leges);
    Events.DistrictAddedToMap.Add(RRW.OnDistrictChanged_Leges);
    Events.DistrictRemovedFromMap.Add(RRW.OnDistrictChanged_Leges);
    -- 生产完成时整个玩家刷新一遍：在别的城重建宫殿后，城界要从旧首都摘掉、放到新首都，
    -- 只刷完成的那座城会让两座城同时有城界，直到下回合开始。每座城只是几次 HasBuilding，开销可忽略。
    -- 参数 (playerId, cityId, orderType, objectId, cancelled)。
    Events.CityProductionCompleted.Add(function(playerId, cityId, orderType, objectId, cancelled)
        if cancelled then return; end
        RRW.RefreshLawsForPlayer(playerId);
    end);

    -- UI -> Gameplay（名字与 UI/Custom/RRW_LegesPopup.lua 的 OnStart 一致）。
    GameEvents.RRW_EnactLaw.Add(RRW.OnEnactLawRequest);
    GameEvents.RRW_DesignateSeat.Add(RRW.OnDesignateSeatRequest);
    GameEvents.RRW_LawCommemoration.Add(RRW.OnLawCommemorationRequest);
    GameEvents.RRW_PromoteCity.Add(RRW.OnPromoteCity_Leges);
end

RRW.InitializeLeges();

print("RRW: RRW_Leges.lua loaded");
