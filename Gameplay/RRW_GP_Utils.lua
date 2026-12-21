-- ===========================================================================
-- 罗马重做：罗马共同体 —— Gameplay 侧公共工具库
-- 加载位置：AddGameplayScripts，criteria = Expansion2，LoadOrder 20000。
-- **必须最先加载**：RRW_Ranks.lua / RRW_Metropolis.lua / RRW_Ranks_HD.lua 都依赖它。
--
-- 设计纪律（localization-plan §2 落差表）：
--   本 mod 不调用 HD 的 ExposedMembers.DLHD.Utils，全部自研等价物。
--   需要「照抄」的每一样东西底层都是原版 API，HD 只是包了一层。
--
-- 本文件是 T1/T2/T4 的共享契约，**不要在任务分支里私自改函数签名**；
-- 确需改动时先同步其余任务。
-- ===========================================================================

-- ---------------------------------------------------------------------------
-- 共享命名空间 —— 这三行是本 mod 每个 Lua 文件的固定开头，一个字都不能省
-- ---------------------------------------------------------------------------
-- **Civ6 的每个 gameplay 脚本跑在自己独立的 Lua state 里。**
-- 这不是猜测，是实机日志证明的：Lua.log 里每一行都带 context 前缀
-- （RRW_GP_Utils: / RRW_Ranks: / RRW_Metropolis:），而在 RRW_GP_Utils 里
-- 设好的**全局** RRW，到了 RRW_Ranks 里就是 nil。
--
-- 所以跨文件共享只有一条路：ExposedMembers（引擎提供的跨 state 共享表）。
-- HD 在它每一个 gameplay 脚本顶部都重复 ExposedMembers.DLHD.Utils 那三行，
-- 正是因为这个；照抄它的做法。
--
-- 纪律：所有要跨文件用的东西一律挂在 RRW（= ExposedMembers.RRW）上；
-- 纯文件内部的东西才用 local。**不要再写 `RRW = RRW or {}`** —— 那会在
-- 每个 state 里各建一张互不相干的表，正是这次翻车的原因。
ExposedMembers.RRW = ExposedMembers.RRW or {};
RRW = ExposedMembers.RRW;

-- ---------------------------------------------------------------------------
-- 常量
-- ---------------------------------------------------------------------------
RRW.TRAIT_ROME = 'TRAIT_CIVILIZATION_ALL_ROADS_TO_ROME';

-- 城市等级。数值等于 RRW_CityRanks.Level，越大越高。
RRW.RANK_NONE       = 0;
RRW.RANK_MUNICIPIUM = 1;
RRW.RANK_COLONIA    = 2;
RRW.RANK_METROPOLIS = 3;
RRW.RANK_URBS       = 4;

-- 城市 property：UI 快速读取用的冗余副本。**权威来源始终是虚拟建筑。**
RRW.CITY_RANK_TAG = 'RRW_CITY_RANK';

-- 玩家 property：名额沿变检测（用于「本回合名额变多 -> 发通知」）。
RRW.LAST_COLONIA_QUOTA_TAG = 'RRW_LAST_COLONIA_QUOTA';
RRW.LAST_METRO_QUOTA_TAG   = 'RRW_LAST_METRO_QUOTA';

-- 从自定义表读等级定义，建立 Level <-> RankType <-> 虚拟建筑 index 的映射。
-- 单一事实来源是 Database/RRW_TableDefinations.sql 的 RRW_CityRanks 表。
RRW.RanksByLevel = {};   -- [level] = { RankType, Level, NameTag, DescriptionTag, QuotaType, BuildingType, BuildingIndex }
RRW.RanksByType  = {};   -- [RankType] = 同上
do
    for row in GameInfo.RRW_CityRanks() do
        local info = {
            RankType       = row.RankType,
            Level          = row.Level,
            NameTag        = row.NameTag,
            DescriptionTag = row.DescriptionTag,
            QuotaType      = row.QuotaType,
            BuildingType   = row.BuildingType,
            BuildingIndex  = nil,
        };
        local buildingInfo = row.BuildingType and GameInfo.Buildings[row.BuildingType] or nil;
        if buildingInfo ~= nil then
            info.BuildingIndex = buildingInfo.Index;
        else
            -- T1 的虚拟建筑还没建好时会走到这里；不报错，只记一条日志。
            print("RRW: 警告 —— 等级 " .. tostring(row.RankType) .. " 的虚拟建筑 "
                .. tostring(row.BuildingType) .. " 不存在");
        end
        RRW.RanksByLevel[row.Level] = info;
        RRW.RanksByType[row.RankType] = info;
    end
end

-- ---------------------------------------------------------------------------
-- property 包装（都是 4 行的原版调用，内联在这里，不 include HD 的版本）
-- ---------------------------------------------------------------------------
function RRW.GetPlayerProperty(playerId, tag)
    local player = Players[playerId];
    if not player then return nil; end
    return player:GetProperty(tag);
end

function RRW.SetPlayerProperty(playerId, tag, value)
    local player = Players[playerId];
    if not player then return; end
    player:SetProperty(tag, value);
end

function RRW.GetCityProperty(playerId, cityId, tag)
    local city = CityManager.GetCity(playerId, cityId);
    if not city then return nil; end
    return city:GetProperty(tag);
end

function RRW.SetCityProperty(playerId, cityId, tag, value)
    local city = CityManager.GetCity(playerId, cityId);
    if not city then return; end
    city:SetProperty(tag, value);
end

-- ---------------------------------------------------------------------------
-- 文明判定
-- ---------------------------------------------------------------------------
-- 自研「玩家是否拥有某文明特性」。等价于 HD 的 CivilizationHasTrait，但不依赖 HD。
-- HD 有「占领城市窃取能力」机制，会把被窃取的特性记在玩家 property
-- '<TraitType>_CAPTURED' 上；这里一并兼容，没有 HD 时该 property 恒为 nil。
function RRW.CivilizationHasTrait(playerId, traitType)
    local player = Players[playerId];
    if not player then return false; end

    if player:GetProperty(traitType .. '_CAPTURED') == true then
        return true;
    end

    local playerConfig = PlayerConfigurations[playerId];
    if not playerConfig then return false; end
    local civType = playerConfig:GetCivilizationTypeName();
    if not civType then return false; end

    for row in GameInfo.CivilizationTraits() do
        if row.CivilizationType == civType and row.TraitType == traitType then
            return true;
        end
    end
    return false;
end

-- 本 mod 到处都在问这一句，单独给个短名。
function RRW.IsRome(playerId)
    return RRW.CivilizationHasTrait(playerId, RRW.TRAIT_ROME);
end

-- ---------------------------------------------------------------------------
-- 首都判定
-- ---------------------------------------------------------------------------
-- **不能用 city:IsCapital()** —— 那是 UI context 的方法，gameplay state 里是 nil。
-- 实机后果：罗马落地后拿不到 Urbs（第四级永远空着，而且因为
-- GetNextRankLevel 在都会之上返回 nil，手动也升不上去）。
-- HD 在 gameplay 侧一律用宫殿检测（Gameplay/Misc.lua:202
-- `city:GetBuildings():HasBuilding(PALACE_INDEX)`），照抄。
local PALACE_INFO = GameInfo.Buildings['BUILDING_PALACE'];
local PALACE_INDEX = PALACE_INFO and PALACE_INFO.Index or nil;

function RRW.IsCapitalCity(city)
    if city == nil or PALACE_INDEX == nil then return false; end
    local buildings = city:GetBuildings();
    if buildings == nil then return false; end
    return buildings:HasBuilding(PALACE_INDEX);
end

-- ---------------------------------------------------------------------------
-- 政体层级（spec §3.1）
-- ---------------------------------------------------------------------------
-- 返回 0..4。酋邦（Governments.Tier 为 NULL）返回 0。
-- **绝不能绑具体市政** —— 每个层级有多个平行政体，前置市政各不相同。
-- 实库已核：Governments.Tier 是文本 'Tier1'..'Tier4'，GovernmentTiers(TierType, Sorting) 给 1..4。
--
-- **实现方式：玩家 property 缓存 + Events.GovernmentChanged 维护。**
-- 不能用 player:GetCulture():GetCurrentGovernment() —— 那是 **UI context 专有 API**，
-- 在 gameplay state 里是 nil，直接抛 "function expected instead of nil"。
-- （它出现在 HD 的 UI/Replacement/citystates.lua 里，那是 UI 侧文件，我一开始抄错了地方。）
-- 基础游戏的 gameplay 脚本里也找不到任何读当前政体的调用，只能自己记。
RRW.GOV_TIER_TAG = 'RRW_GOV_TIER';

-- 由 Events.GovernmentChanged(playerId, governmentId) 调用，把层级写进 property。
function RRW.RecordGovernmentTier(playerId, governmentId)
    local player = Players[playerId];
    if not player then return 0; end

    local tier = RRW.GetTierForGovernment(governmentId);

    player:SetProperty(RRW.GOV_TIER_TAG, tier);
    -- 罗马法的阶 1..4 看「曾经达到的最高层级」：退回低层政体不收回已开放的颁布时刻。
    local maxTier = player:GetProperty(RRW.MAX_GOV_TIER_TAG) or 0;
    if tier > maxTier then
        player:SetProperty(RRW.MAX_GOV_TIER_TAG, tier);
    end
    return tier;
end

function RRW.GetGovernmentTier(playerId)
    local player = Players[playerId];
    if not player then return 0; end
    return player:GetProperty(RRW.GOV_TIER_TAG) or 0;
end

-- ---------------------------------------------------------------------------
-- 建造队列
-- ---------------------------------------------------------------------------
-- **取造价与进度必须绕道 UI context。**
-- BuildQueue:GetBuildingCost / GetDistrictCost / ... 这一族方法**在 gameplay state 里是 nil**，
-- 直接调会抛 "function expected instead of nil"（实机踩过，自治市区域进度与水渠立即完成整个哑火）。
-- 它们的包装在 UI/Custom/RRW_Bridge.lua 里，挂在同一张 ExposedMembers.RRW 上。
-- HD 的结构完全一样：Utils.GetCityCurrentBuildQueueCost 定义在 UI/Additions/HD_Utils.lua，
-- 由 Gameplay/HD_Common.lua 隔着共享表调用。
--
-- 桥还没加载时（理论上 UI context 晚于 gameplay 起）返回 nil，调用点据此跳过本次。
local function CallBridge(name, ...)
    local fn = RRW[name];
    if fn == nil then
        print("RRW: 警告 —— 桥函数 " .. name .. " 尚未就绪（RRW_Bridge.lua 未加载？），本次跳过");
        return nil;
    end
    return fn(...);
end

-- kind: 0 建筑 / 1 区域 / 2 单位 / 3 项目（原版 BuildQueue 的 hash kind）
function RRW.GetBuildQueueCost(playerId, cityId, kind, objectIndex)
    return CallBridge('UI_GetBuildQueueCost', playerId, cityId, kind, objectIndex);
end

function RRW.GetBuildQueueProgress(playerId, cityId, kind, objectIndex)
    return CallBridge('UI_GetBuildQueueProgress', playerId, cityId, kind, objectIndex);
end

-- 以本城为终点的国内商路条数。同样是 UI 专有 API（City:GetTrade():GetIncomingRoutes）。
function RRW.CountIncomingDomesticRoutes(playerId, cityId)
    return CallBridge('UI_CountIncomingDomesticRoutes', playerId, cityId) or 0;
end

-- 城市的原始所有者（建城者）。先试 gameplay 侧的方法，没有再走桥（UI_GetCityOriginalOwner）。
-- 都拿不到时返回 nil，调用方按「不是自建」处理。
function RRW.GetCityOriginalOwner(city)
    if city == nil then return nil; end
    if city.GetOriginalOwner ~= nil then
        local ok, owner = pcall(function() return city:GetOriginalOwner(); end);
        if ok and owner ~= nil then return owner; end
    end
    return CallBridge('UI_GetCityOriginalOwner', city:GetOwner(), city:GetID());
end

-- 当前在造项目的 (kind, objectIndex, info)。都造不出来时返回 nil。
function RRW.GetCurrentlyBuilding(city)
    local current = city:GetBuildQueue():CurrentlyBuilding();
    if current == nil then return nil; end

    local districtInfo = GameInfo.Districts[current];
    if districtInfo ~= nil then return 1, districtInfo.Index, districtInfo; end

    local buildingInfo = GameInfo.Buildings[current];
    if buildingInfo ~= nil then return 0, buildingInfo.Index, buildingInfo; end

    local unitInfo = GameInfo.Units[current];
    if unitInfo ~= nil then return 2, unitInfo.Index, unitInfo; end

    local projectInfo = GameInfo.Projects[current];
    if projectInfo ~= nil then return 3, projectInfo.Index, projectInfo; end

    return nil;
end

-- 按百分比推进当前建造项目的进度，**不产生溢出锤**。
-- 自研版，等价于 HD 的 Utils.CityAddProgressPercentage。
-- extra = { AddViewText = bool }
-- 返回实际加上的锤数（0 表示没加）。
function RRW.CityAddProgressPercentage(playerId, cityId, percentage, extra)
    local city = CityManager.GetCity(playerId, cityId);
    if city == nil then return 0; end

    local kind, objectIndex = RRW.GetCurrentlyBuilding(city);
    if kind == nil then return 0; end

    local cost     = RRW.GetBuildQueueCost(playerId, cityId, kind, objectIndex) or 0;
    local progress = RRW.GetBuildQueueProgress(playerId, cityId, kind, objectIndex) or 0;
    if cost <= 0 then return 0; end

    local amount = math.floor(cost * percentage / 100);
    amount = math.min(amount, cost - progress);     -- 关键：不溢出
    if amount <= 0 then return 0; end

    city:GetBuildQueue():AddProgress(amount);

    if extra ~= nil and extra.AddViewText then
        Game.AddWorldViewText(playerId, "+" .. amount .. " [ICON_PRODUCTION]", city:GetX(), city:GetY());
    end
    return amount;
end

-- ---------------------------------------------------------------------------
-- 二进制折叠（localization-plan §5.5）
-- ---------------------------------------------------------------------------
-- 把一个整数按二进制位写进地块属性，SQL 侧用 REQUIREMENT_PLOT_PROPERTY_MATCHES
-- 按位挂修饰符。开销与数值大小无关，只与位数有关。
-- 这是自研版，用我们自己的 GlobalParameters 行与自己的 key 命名空间，
-- **绝不碰 HD 的 HD_BINARY_COMPRESS_MAX_EXP / HD_Binary_Compress_Keys**。
RRW.BINARY_COMPRESS_MAX_EXP = GlobalParameters.RRW_BINARY_COMPRESS_MAX_EXP or 7;   -- 8 位，0-255%

function RRW.BinaryCompress(amount, plot, key)
    if plot == nil then return; end
    amount = math.max(0, math.floor(amount or 0));

    local totalKey = 'TOTAL_' .. key;
    -- 早退：数值未变时零成本。每回合重算几乎不花钱全靠这一句。
    if (plot:GetProperty(totalKey) or 0) == amount then return; end
    plot:SetProperty(totalKey, amount);

    local maxExp = RRW.BINARY_COMPRESS_MAX_EXP;
    local num = math.min(amount, math.pow(2, maxExp + 1) - 1);
    for i = maxExp, 0, -1 do
        plot:SetProperty(key .. '_' .. i, 0);
        local divisor = math.pow(2, i);
        if num >= divisor then
            num = num % divisor;
            plot:SetProperty(key .. '_' .. i, 1);
        end
    end
end

-- ---------------------------------------------------------------------------
-- 罗马法（Leges V1，0.3.0）：只读查询
-- ---------------------------------------------------------------------------
-- 数据在 Database/Leges.sql（RRW_LawStages / RRW_Laws），运行时在 Gameplay/RRW_Leges.lua。
-- 这里只放**各文件都要读**的东西：法律表缓存、HasLaw、资历判定。写入一律归 RRW_Leges.lua。
--
-- 玩家 property：
--   RRW_LAW_STAGE_<n>       该阶已颁布的 LawType（字符串）；nil = 未颁布
--   RRW_LAW_STAGE_OPEN_<n>  1 = 该阶已开放（达成过触发条件，永不回收）
--   RRW_LAW_ENACTED_TURN_<n> 该阶颁布的回合（0.3.1 起；RRW_Leges.lua 颁布时写，旧存档在回合开始补记）
--   RRW_MAX_GOV_TIER        曾经达到过的最高政体层级（阶 1..4 的触发条件看它，不看当前政体）
-- 城市 property：
--   RRW_RANK_SINCE_<level>  获得该等级的回合（晋升阶梯资历起点的一半，另一半是颁布回合，见 GetSeniorityStart）
RRW.LAW_STAGE_TAG      = 'RRW_LAW_STAGE_';
RRW.LAW_STAGE_OPEN_TAG = 'RRW_LAW_STAGE_OPEN_';
RRW.LAW_ENACTED_TURN_TAG = 'RRW_LAW_ENACTED_TURN_';
RRW.MAX_GOV_TIER_TAG   = 'RRW_MAX_GOV_TIER';
RRW.RANK_SINCE_TAG     = 'RRW_RANK_SINCE_';

RRW.SENIORITY_TURNS      = 10;   -- 晋升阶梯第一级：在当前等级上满 10 回合 -> 翻倍要求降低一档（0.3.1 起）
RRW.SENIORITY_TURNS_FULL = 20;   -- 晋升阶梯第二级：满 20 回合 -> 该等级靠市政解锁的那一格本城也无需市政
RRW.COLONIAE_MAX_BONUS  = 3;     -- 殖民法（0.4.0）：特许市名额 +1，之后每升一级政体再 +1，最多 +3
RRW.IUS_LATII_COLONIA_BONUS = 2; -- 拉丁权（0.4.0）：特许市名额 +2
RRW.IUS_LATII_METRO_BONUS   = 1; -- 拉丁权（0.4.0）：都会名额 +1

RRW.LawStages  = {};   -- [stage] = row（RRW_LawStages）
RRW.Laws       = {};   -- [LawType] = row（RRW_Laws）
RRW.LawsByStage = {};  -- [stage] = { [slot] = row }
RRW.LAW_STAGE_COUNT = 0;
do
    if GameInfo.RRW_LawStages ~= nil then
        for row in GameInfo.RRW_LawStages() do
            RRW.LawStages[row.Stage] = row;
            if row.Stage + 1 > RRW.LAW_STAGE_COUNT then
                RRW.LAW_STAGE_COUNT = row.Stage + 1;
            end
        end
    end
    if GameInfo.RRW_Laws ~= nil then
        for row in GameInfo.RRW_Laws() do
            RRW.Laws[row.LawType] = row;
            RRW.LawsByStage[row.Stage] = RRW.LawsByStage[row.Stage] or {};
            RRW.LawsByStage[row.Stage][row.Slot] = row;
        end
    end
end

-- 记录的法律不属于这一阶时当作没颁布：0.4.0 重排了各阶（拉丁权、城界、百年祭敕令换了阶），
-- 0.3.x 存档里「阶 n = 某法律」的记录可能对不上。读旧档不报错，这一阶重新开放可颁布；
-- 0.3.x 的存档仍建议开新局（CHANGELOG 0.4.0）。UI 侧 RRW_UI.GetEnactedLaw 同一规则。
function RRW.GetEnactedLaw(playerId, stage)
    local player = Players[playerId];
    if not player then return nil; end
    local lawType = player:GetProperty(RRW.LAW_STAGE_TAG .. stage);
    if lawType == nil or lawType == '' or lawType == 0 then return nil; end
    local row = RRW.Laws[lawType];
    if row == nil or row.Stage ~= stage then return nil; end
    return lawType;
end

function RRW.HasLaw(playerId, lawType)
    local row = RRW.Laws[lawType];
    if row == nil then return false; end
    return RRW.GetEnactedLaw(playerId, row.Stage) == lawType;
end

-- 这部法律颁布的回合。没颁布、或已颁布但没有记录（0.3.0 及更早的存档，回合开始时由
-- RRW_Leges.BackfillLawEnactedTurns 补记）时返回 nil。
function RRW.GetLawEnactedTurn(playerId, lawType)
    if not RRW.HasLaw(playerId, lawType) then return nil; end
    local turn = RRW.GetPlayerProperty(playerId, RRW.LAW_ENACTED_TURN_TAG .. RRW.Laws[lawType].Stage);
    if type(turn) ~= 'number' then return nil; end
    return turn;
end

function RRW.IsLawStageOpen(playerId, stage)
    local player = Players[playerId];
    if not player then return false; end
    return (player:GetProperty(RRW.LAW_STAGE_OPEN_TAG .. stage) or 0) == 1;
end

-- 政体 id -> 层级（1..4），不写任何 property。RecordGovernmentTier 也用同一套换算。
function RRW.GetTierForGovernment(governmentId)
    local governmentInfo = GameInfo.Governments[governmentId];
    if governmentInfo ~= nil and governmentInfo.Tier ~= nil then
        local tierInfo = GameInfo.GovernmentTiers[governmentInfo.Tier];
        if tierInfo ~= nil and tierInfo.Sorting ~= nil then
            return tierInfo.Sorting;
        end
    end
    return 0;
end

-- 获得该等级的回合。没有记录（0.2.x 的旧存档）时返回 nil，由 RRW_Ranks.RefreshPlayer 补记为当前回合。
-- 只表示「获得等级」；晋升阶梯的资历起点另见 GetSeniorityStart，不要拿这个直接判资历。
function RRW.GetRankSince(city, level)
    if city == nil then return nil; end
    return city:GetProperty(RRW.RANK_SINCE_TAG .. level);
end

-- 晋升阶梯的资历起点（0.3.1，12-20 玩家决定）= max(颁布晋升阶梯的回合, 获得该等级的回合)：
-- 资历从颁布之后才开始算，早就是这一级的城（首都等）不会颁布当回合就满。
-- 10 回合档与 20 回合档都用它；IsCitySenior 与 GetSeniorityById 只从这里取起点。
-- 获得等级的回合没有记录时返回 nil（不满资历）。
-- 已颁布但没有颁布回合记录（0.3.0 的存档，回合开始时才补记）时按当前回合算 ——
-- 补记也写当前回合，所以补记前后都不会提前判满（保守：不追溯）。
function RRW.GetSeniorityStart(city, level)
    if city == nil then return nil; end
    local since = RRW.GetRankSince(city, level);
    if since == nil then return nil; end
    local enacted = RRW.GetLawEnactedTurn(city:GetOwner(), 'RRW_LAW_CURSUS_HONORUM')
                    or Game.GetCurrentGameTurn();
    return math.max(since, enacted);
end

-- 晋升阶梯：本城已颁布晋升阶梯、等级 >= level、并自资历起点起满 turns 回合
-- （turns 省略时 = SENIORITY_TURNS，即第一级的 10 回合）。
-- 「满 10 回合」= 资历起点 + 10 <= 当前回合；起点见 GetSeniorityStart。
function RRW.IsCitySenior(city, level, turns)
    if city == nil then return false; end
    local ownerId = city:GetOwner();
    if not RRW.HasLaw(ownerId, 'RRW_LAW_CURSUS_HONORUM') then return false; end
    if RRW.GetCityRank(city) < level then return false; end
    local start = RRW.GetSeniorityStart(city, level);
    if start == nil then return false; end
    return start + (turns or RRW.SENIORITY_TURNS) <= Game.GetCurrentGameTurn();
end

-- 晋升阶梯第二级：满 SENIORITY_TURNS_FULL（20）回合，该等级「靠市政解锁的那一格」本城无需市政：
--   自治市 = 后勤补给的 +1 移动力（RRW_Ranks.lua RefreshMunicipiumMovement 直接判）
--   特许市 = 公会的返金翻倍、都会 = 行政部门的相邻加成（载体建筑 BUILDING_RRW_SENIOR_*_FULL，RRW_Leges.lua 授予）
function RRW.IsCitySeniorFull(city, level)
    return RRW.IsCitySenior(city, level, RRW.SENIORITY_TURNS_FULL);
end

-- 暴露给 UI（总览面板的翻倍行与市政行）：晋升阶梯在这座城、这一级上的资历状态。只读。
-- turns 省略 = 第一级（10 回合）；传 RRW.SENIORITY_TURNS_FULL 问第二级（20 回合）。
-- 返回 (enacted, turnsLeft)：
--   enacted   = 本城城主已颁布晋升阶梯
--   turnsLeft = 还差几回合满资历（0 = 已满）；本城尚未获得这一级、或没有资历记录时为 nil
-- 判据与 IsCitySenior 同一套（GetSeniorityStart 起点 + SENIORITY_TURNS <= 当前回合），UI 不另写一份公式。
-- 真正的翻倍以效果载体为准（自治市 BUILDING_RRW_MUNI_DISTRICTS_3，特许市 / 都会
-- BUILDING_RRW_SENIOR_*），这里只给 UI 写「已由晋升阶梯满足 / 还差 n 回合」用。
function RRW.GetSeniorityById(playerId, cityId, level, turns)
    local city = CityManager.GetCity(playerId, cityId);
    if city == nil or level == nil then return false, nil; end
    if not RRW.HasLaw(city:GetOwner(), 'RRW_LAW_CURSUS_HONORUM') then return false, nil; end
    if RRW.GetCityRank(city) < level then return true, nil; end
    local start = RRW.GetSeniorityStart(city, level);
    if start == nil then return true, nil; end
    local left = start + (turns or RRW.SENIORITY_TURNS) - Game.GetCurrentGameTurn();
    if left < 0 then left = 0; end
    return true, left;
end

-- 罗马法用到的全部虚拟建筑（Database/Leges.sql）。城市离开罗马时一并摘掉。
-- BUILDING_RRW_LAW_LATIN 是 0.3.x 拉丁权的旧载体，0.4.0 起没有效果，留在名单里只为把旧存档里的摘干净。
RRW.LAW_BUILDING_LATIN     = 'BUILDING_RRW_LAW_LATIN';
RRW.LAW_BUILDING_POMERIUM  = 'BUILDING_RRW_LAW_POMERIUM';
RRW.LAW_BUILDING_LEX_JULIA = 'BUILDING_RRW_LAW_LEX_JULIA';
RRW.SENIOR_COLONIA_BUILDING = 'BUILDING_RRW_SENIOR_COLONIA';
RRW.SENIOR_METRO_BUILDING   = 'BUILDING_RRW_SENIOR_METROPOLIS';
RRW.SENIOR_COLONIA_FULL_BUILDING = 'BUILDING_RRW_SENIOR_COLONIA_FULL';
RRW.SENIOR_METRO_FULL_BUILDING   = 'BUILDING_RRW_SENIOR_METROPOLIS_FULL';
RRW.LAW_DUMMY_BUILDINGS = {
    'BUILDING_RRW_LAW_LATIN',
    'BUILDING_RRW_LAW_POMERIUM',
    'BUILDING_RRW_LAW_LEX_JULIA',
    'BUILDING_RRW_SENIOR_COLONIA',
    'BUILDING_RRW_SENIOR_METROPOLIS',
    'BUILDING_RRW_SENIOR_COLONIA_FULL',
    'BUILDING_RRW_SENIOR_METROPOLIS_FULL',
    'BUILDING_RRW_LAW_NOVA_ROMA',
    'BUILDING_RRW_LAW_TETRARCHIA',
};

-- 城市 property：这座城到罗马手里的回合（AI 自动授予用）。
RRW.ACQUIRED_TURN_TAG = 'RRW_ACQUIRED_TURN';

-- 0.3.x 的殖民法给城市打的「不占名额」标记。0.4.0 起不再读它（殖民法改为加名额），
-- 只在城市易主时顺手清掉旧存档里的残留（RRW_Ranks.lua）。
RRW.COLONIA_EXEMPT_TAG = 'RRW_COLONIA_EXEMPT';

-- 商路系数：每条以本城为终点的国内商路给多少 %（科技与文化各一份）。
-- 基础 3%；安东尼努斯敕令（0.4.0）让罗马城（首都，Urbs）这一份变成 4%，新罗马 / 共治之都不变；
-- 罗马和平在此基础上翻倍（位修饰符只挂在罗马城与系数座上，所以只对它们有意义）。
-- Gameplay/RRW_Metropolis.lua 写地块属性、UI/Additions/RRW_UI_Utils.lua 写进度提示，都从这里取。
RRW.ROUTE_PCT_BASE        = 3;
RRW.ROUTE_PCT_ANTONINIANA = 4;

-- 罗马和平：系数翻倍。
function RRW.GetRouteCoefficientMultiplier(playerId)
    if RRW.HasLaw(playerId, 'RRW_LAW_PAX_ROMANA') then return 2; end
    return 1;
end

-- isUrbs = 这座城是罗马城（首都）。
function RRW.GetRoutePctPerRoute(playerId, isUrbs)
    local base = RRW.ROUTE_PCT_BASE;
    if isUrbs and RRW.HasLaw(playerId, 'RRW_LAW_ANTONINIANA') then
        base = RRW.ROUTE_PCT_ANTONINIANA;
    end
    return base * RRW.GetRouteCoefficientMultiplier(playerId);
end

-- ---------------------------------------------------------------------------
-- 城市等级读取（只读；写入与晋升判定归 RRW_Ranks.lua）
-- ---------------------------------------------------------------------------
-- 权威来源是虚拟建筑：从高到低找第一栋存在的。
-- 找不到任何一栋时回落到 property，再不行返回 RANK_NONE。
function RRW.GetCityRank(city)
    if city == nil then return RRW.RANK_NONE; end

    local buildings = city:GetBuildings();
    if buildings ~= nil then
        for level = RRW.RANK_URBS, RRW.RANK_MUNICIPIUM, -1 do
            local info = RRW.RanksByLevel[level];
            if info ~= nil and info.BuildingIndex ~= nil
               and buildings:HasBuilding(info.BuildingIndex) then
                return level;
            end
        end
    end

    return city:GetProperty(RRW.CITY_RANK_TAG) or RRW.RANK_NONE;
end

function RRW.GetCityRankById(playerId, cityId)
    return RRW.GetCityRank(CityManager.GetCity(playerId, cityId));
end

-- 殖民法的名额加成：颁布 +1，之后每升一级政体再 +1，最多 +3。
-- 殖民法只能在一级政体时颁布，所以 = min(3, 曾经达到的最高政体层级)，至少 1。
-- 看「曾经达到的最高层级」（与罗马法各阶的开放条件同一个 property）：换回低级政体不收回名额。
function RRW.GetColoniaeBonus(playerId)
    if not RRW.HasLaw(playerId, 'RRW_LAW_COLONIAE') then return 0; end
    local maxTier = RRW.GetPlayerProperty(playerId, RRW.MAX_GOV_TIER_TAG);
    if type(maxTier) ~= 'number' then maxTier = RRW.GetGovernmentTier(playerId); end
    return math.max(1, math.min(RRW.COLONIAE_MAX_BONUS, maxTier));
end

-- 名额：特许市 = ceil(城市总数 / 2)，向上取整。
-- 向下取整时开局只有罗马会算出 0，破坏基石链（spec §3.2）。
-- 罗马法（0.4.0）：
--   殖民法          +1..+3（GetColoniaeBonus）
--   拉丁权          +2
--   安东尼努斯敕令  名额 = 城市总数（每座城都是特许市，名额等于取消，上面两条不再有意义）
function RRW.GetColoniaQuota(playerId)
    local player = Players[playerId];
    if not player then return 0; end
    local count = 0;
    for _, city in player:GetCities():Members() do
        count = count + 1;
    end
    if RRW.HasLaw(playerId, 'RRW_LAW_ANTONINIANA') then
        return count;
    end
    local quota = math.ceil(count / 2) + RRW.GetColoniaeBonus(playerId);
    if RRW.HasLaw(playerId, 'RRW_LAW_IUS_LATII') then
        quota = quota + RRW.IUS_LATII_COLONIA_BONUS;
    end
    return quota;
end

-- 名额：都会 = 按政体层级查 RRW_MetropolisQuota。
-- 罗马法「拉丁权」（0.4.0）：+1。
local function BaseMetropolisQuota(tier)
    local row = GameInfo.RRW_MetropolisQuota[tier];
    if row ~= nil then return row.Quota; end
    -- 自定义表的主键不是 Index，保险起见再遍历一次。
    for r in GameInfo.RRW_MetropolisQuota() do
        if r.GovernmentTier == tier then return r.Quota; end
    end
    return 1;
end

function RRW.GetMetropolisQuota(playerId)
    local quota = BaseMetropolisQuota(RRW.GetGovernmentTier(playerId));
    if RRW.HasLaw(playerId, 'RRW_LAW_IUS_LATII') then
        quota = quota + RRW.IUS_LATII_METRO_BONUS;
    end
    return quota;
end

-- 已用名额：拥有该等级或更高等级的城市数（继承制，高等级占用全部低等级名额）。
function RRW.CountCitiesAtLeast(playerId, level)
    local player = Players[playerId];
    if not player then return 0; end
    local count = 0;
    for _, city in player:GetCities():Members() do
        if RRW.GetCityRank(city) >= level then
            count = count + 1;
        end
    end
    return count;
end

-- ---------------------------------------------------------------------------
-- 暴露给 UI 与其他 gameplay 脚本
-- ---------------------------------------------------------------------------
-- 这里不需要再逐个转存：RRW 本身就是 ExposedMembers.RRW，
-- 上面每一句 `function RRW.Xxx()` 已经直接写在共享表上了。

print("RRW: RRW_GP_Utils.lua loaded");
