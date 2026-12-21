-- ===========================================================================
-- 罗马重做：罗马共同体 —— 都会系数（商路统计 + 二进制折叠下发）
-- 归属任务：T2（都会系数）。
-- 加载位置：AddGameplayScripts，criteria = Expansion2，LoadOrder 20000。
-- 依赖：RRW_GP_Utils.lua（RRW.BinaryCompress / RRW.GetCityRank / RRW.RANK_METROPOLIS）。
--       modinfo 里 RRW_GP_Utils.lua 排在本文件之前，已保证。
--
-- 对应 spec §2.3 / §6.2，localization-plan §5.5。
--
-- 效果：每座都会（含罗马）按**以本城为终点的国内商路条数** n 得到 3n% 科技与 3n% 文化。
-- 数据侧的 14 条位修饰符在 Database/UA_Metropolis.sql。
--
-- 性能红线（spec §6.1）：开销来自被求值的 Modifier 行数，与数值大小无关。
-- 本文件每回合最多重算一次，且 RRW.BinaryCompress 的 pre_total == amount 早退
-- 让「数值没变」的回合近乎零成本 —— **不要绕过那个早退**。
-- ===========================================================================

-- ---------------------------------------------------------------------------
-- 共享命名空间（每个文件都要有，一个字不能省）
-- ---------------------------------------------------------------------------
-- Civ6 的每个 gameplay 脚本跑在自己独立的 Lua state 里，全局变量不跨文件。
-- 跨文件共享只有 ExposedMembers 一条路，写法与 RRW_GP_Utils.lua 完全一致。
-- 详见 RRW_GP_Utils.lua 顶部的说明。
ExposedMembers.RRW = ExposedMembers.RRW or {};
RRW = ExposedMembers.RRW;

-- RRW_GP_Utils.lua 在 modinfo 的 AddGameplayScripts 里排在本文件之前，
-- 所以它的函数此时已经挂在共享表上。这里只校验一个代表性成员，
-- 缺失说明加载顺序被改坏了，直接放弃初始化而不是让后面每一行都炸。
if RRW.BinaryCompress == nil then
    print("RRW: 致命 —— RRW_GP_Utils.lua 尚未加载（ExposedMembers.RRW 不完整），本文件放弃初始化");
    return;
end
-- ---------------------------------------------------------------------------
-- 常量
-- ---------------------------------------------------------------------------
-- 基础 3% 是规格书 §6.3 定死的数值，不要改。罗马法会改它（安东尼努斯敕令：罗马城 4%；
-- 罗马和平：翻倍），所以每条商路给多少一律问 RRW.GetRoutePctPerRoute（RRW_GP_Utils.lua）。
-- 这里的常量只在那个函数缺失时兜底。
local PCT_PER_ROUTE = 3;

-- 二进制折叠的 key。必须与 UA_Metropolis.sql 里 requirement 的 PropertyName 前缀
-- 逐字一致（RRW.BinaryCompress 写的是 key .. '_' .. i）。
local KEY_SCIENCE = 'RRW_PLOT_BC_METRO_SCIENCE';
local KEY_CULTURE = 'RRW_PLOT_BC_METRO_CULTURE';

-- 玩家 property：上一次写过属性的地块索引表。
-- 用途是「等级掉了 / 城市没了」时把残留的位属性清零 —— 城市一旦不在
-- player:GetCities() 里，正常的逐城遍历就够不着它的市中心地块了。
-- 存玩家 property 而不是 Lua 局部表，是为了跨存档读档存活。
local TRACKED_PLOTS_TAG = 'RRW_METRO_BC_PLOTS';

-- ---------------------------------------------------------------------------
-- 去抖状态（照抄 HD RegionalYields.lua 末尾那套 pendingRefresh）
-- ---------------------------------------------------------------------------
local pendingRefresh = {};
local m_initialized  = false;

-- ---------------------------------------------------------------------------
-- 统计：以本城为终点的国内商路条数
-- ---------------------------------------------------------------------------
-- 口径三条写死（spec §2.3），缺一条数字就会跑：
--   1) 只数国内         route.OriginCityPlayer == route.DestinationCityPlayer
--   2) 只数以本城为终点  route.DestinationCityPlayer/ID == 本城
--   3) 每对城市限 1 条   按起点城市去重
-- 第 3 条在 HD 现有规则下本就自动成立（1 对 1 单向限 1），这里仍然显式去重，
-- 免得将来哪个 mod 放开了限制就让系数偷偷翻倍。
--
-- **数据来源必须绕道 UI context。**
-- city:GetTrade():GetIncomingRoutes() 在 gameplay state 里是 nil，
-- 直接调会抛 "function expected instead of nil"（实机踩过，都会系数整个哑火）。
-- 当初误以为它是 gameplay API，是因为 HD 用它的那个文件在 `Gameplay/` 目录下 ——
-- 但 HD 的 Gameplay/Temp_Interface.lua 实际注册在 <AddUserInterfaces> 下，
-- **是 UI context**。目录名不代表 context。
--
-- 实现搬到了 UI/Custom/RRW_Bridge.lua 的 UI_CountIncomingDomesticRoutes，
-- 三条口径也在那里写死。这里只是个转发。
local function CountIncomingDomesticRoutes(city)
    if city == nil then return 0; end
    return RRW.CountIncomingDomesticRoutes(city:GetOwner(), city:GetID()) or 0;
end

-- ---------------------------------------------------------------------------
-- 下发 / 清零
-- ---------------------------------------------------------------------------
local function WritePlot(plot, pct)
    if plot == nil then return; end
    -- 早退在 RRW.BinaryCompress 内部，这里不要自己再判一次，
    -- 否则 TOTAL_ 属性与位属性可能不同步。
    RRW.BinaryCompress(pct, plot, KEY_SCIENCE);
    RRW.BinaryCompress(pct, plot, KEY_CULTURE);
end

local function ClearPlotByIndex(plotIndex)
    if plotIndex == nil then return; end
    local plot = Map.GetPlotByIndex(plotIndex);
    if plot == nil then return; end
    WritePlot(plot, 0);
end

-- ---------------------------------------------------------------------------
-- 全量重算（幂等，不做增量）
-- ---------------------------------------------------------------------------
-- 只处理罗马玩家。等级不够都会的城市一律写 0，等级掉了 / 城市没了也一并清零。
function RRW_RefreshMetropolisYields(playerId)
    if playerId == nil or playerId < 0 then return; end
    if not RRW.IsRome(playerId) then return; end

    local player = Players[playerId];
    if player == nil then return; end

    local cities = player:GetCities();
    if cities == nil then return; end

    -- 上一轮写过的地块，用于清理残留。
    local previous = player:GetProperty(TRACKED_PLOTS_TAG);
    local stale = {};
    if type(previous) == 'table' then
        for _, plotIndex in pairs(previous) do
            if type(plotIndex) == 'number' then
                stale[plotIndex] = true;
            end
        end
    end

    local tracked = {};

    -- 罗马法：安东尼努斯敕令（0.4.0）让罗马城每条 4%，罗马和平再翻倍（罗马城最高 8%）。
    -- 位修饰符只挂在罗马城与新罗马 / 四帝共治的系数座上，别的都会写了也不生效。
    -- BinaryCompress 的上限是 255%（8 位）：8% 时要 32 条抵达罗马的国内商路才封顶。
    local function PctPerRoute(city)
        if RRW.GetRoutePctPerRoute == nil then return PCT_PER_ROUTE; end
        return RRW.GetRoutePctPerRoute(playerId, RRW.GetCityRank(city) >= RRW.RANK_URBS) or PCT_PER_ROUTE;
    end

    for _, city in cities:Members() do
        if city ~= nil then
            local plot = Map.GetPlot(city:GetX(), city:GetY());
            if plot ~= nil then
                local plotIndex = plot:GetIndex();
                stale[plotIndex] = nil;          -- 这块地本轮还归我们管，不算残留

                local pct = 0;
                if RRW.GetCityRank(city) >= RRW.RANK_METROPOLIS then
                    pct = PctPerRoute(city) * CountIncomingDomesticRoutes(city);
                end

                WritePlot(plot, pct);

                -- 只跟踪真正写了非 0 的地块；写 0 的地块下一轮不需要再清一次
                -- （RRW.BinaryCompress 的早退会让重复清零也几乎免费，但表越小越好）。
                if pct > 0 then
                    tracked[#tracked + 1] = plotIndex;
                end
            end
        end
    end

    -- 残留清零：等级掉了、城市易主、城市被摧毁。
    for plotIndex, _ in pairs(stale) do
        ClearPlotByIndex(plotIndex);
    end

    player:SetProperty(TRACKED_PLOTS_TAG, tracked);
end

-- ---------------------------------------------------------------------------
-- 去抖（照抄 RegionalYields.lua 的 RefreshRegionalYieldIfPending）
-- ---------------------------------------------------------------------------
-- nil 也算脏：开局 / 读档后的第一次回合事件必须跑一遍。
function RRW_RefreshMetropolisYieldsIfPending(playerId)
    if playerId == nil then return; end
    if (pendingRefresh[playerId] == nil) or (pendingRefresh[playerId] == 1) then
        RRW_RefreshMetropolisYields(playerId);
        pendingRefresh[playerId] = 0;
    end
end

-- 只置脏标记，不立刻重算。所有事件钩子都走这一条。
function RRW_MarkMetropolisDirty(playerId)
    if playerId == nil or playerId < 0 then return; end
    pendingRefresh[playerId] = 1;
end

-- 供 T1（等级晋升）在需要「立刻见效」时主动调用，避免它去依赖一个还不存在的事件。
-- 不调也不会错：等级变化会在下一次回合刷新时被自然吃到。
RRW.MarkMetropolisDirty        = RRW_MarkMetropolisDirty;
RRW.RefreshMetropolisYields    = RRW_RefreshMetropolisYields;

-- ---------------------------------------------------------------------------
-- 事件挂载
-- ---------------------------------------------------------------------------
-- 事件名都已在 Mods/Civ6HarmonyInDiversity 与 Mods/Horse 里 grep 确认为实际可用：
--   Events.TradeRouteAddedToMap(playerId, x, y)
--       —— HD Gameplay/CivilizationTraits.lua:4235（阿拉伯）
--   Events.TradeRouteActivityChanged(playerId, originPlayerId, originCityId,
--                                    targetPlayerId, targetCityId)
--       —— HD Gameplay/Buildings.lua:203、CivilizationTraits.lua:1550 等多处
--   Events.CityAddedToMap(playerId, cityId, x, y)
--       —— HD Gameplay/RegionalYields.lua
--   GameEvents.PlayerTurnStarted / GameEvents.OnPlayerTurnEnded
--       —— HD Gameplay/RegionalYields.lua 的 Initialize()
-- 只在 HD 的 UI context 里见过的 Events.TradeRouteRemovedFromMap 与
-- Events.CityRemovedFromMap 做了存在性守卫，Gameplay context 里没有也不会报错；
-- 即使两者都缺，回合刷新照样能把商路到期与城市消失吃进来（全量重算，不做增量）。
function RRW_MetropolisInitialize()
    if m_initialized then return; end
    m_initialized = true;

    -- 统一重算的两个时点
    GameEvents.PlayerTurnStarted.Add(RRW_RefreshMetropolisYieldsIfPending);
    GameEvents.OnPlayerTurnEnded.Add(RRW_RefreshMetropolisYieldsIfPending);

    -- 商路建立
    Events.TradeRouteAddedToMap.Add(function(playerId, x, y)
        RRW_MarkMetropolisDirty(playerId);
    end);

    -- 商路启用 / 到期。起点与终点两侧都可能是罗马，两边都标脏。
    Events.TradeRouteActivityChanged.Add(function(playerId, originPlayerId, originCityId, targetPlayerId, targetCityId)
        RRW_MarkMetropolisDirty(playerId);
        RRW_MarkMetropolisDirty(originPlayerId);
        RRW_MarkMetropolisDirty(targetPlayerId);
    end);

    if Events.TradeRouteRemovedFromMap ~= nil then
        Events.TradeRouteRemovedFromMap.Add(function(playerId, x, y)
            RRW_MarkMetropolisDirty(playerId);
        end);
    end

    -- 城市增减。城市等级变化目前没有事件，靠回合刷新兜底（见文件头说明）。
    Events.CityAddedToMap.Add(function(playerId, cityId, x, y)
        RRW_MarkMetropolisDirty(playerId);
    end);

    if Events.CityRemovedFromMap ~= nil then
        Events.CityRemovedFromMap.Add(function(playerId, cityId)
            RRW_MarkMetropolisDirty(playerId);
        end);
    end

    print("RRW: RRW_Metropolis.lua events hooked");
end

Events.LoadGameViewStateDone.Add(RRW_MetropolisInitialize);

print("RRW: RRW_Metropolis.lua loaded");
