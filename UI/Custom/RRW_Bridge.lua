-- ===========================================================================
-- 罗马重做：罗马共同体 —— UI 专有 API 的桥
-- ===========================================================================
-- 配套 RRW_Bridge.xml（空 context）。本文件不画任何东西，只把一批
-- **只有 UI context 才有**的 API 包装好挂到共享表上，供 gameplay 脚本调用。
--
-- 背景（localization-plan §10.2b 第 (2) 条，实机两轮换来的）：
-- Civ6 的 UI context 与 gameplay context 是两套不同的 API 表面。下面这些方法
-- 在 gameplay state 里全是 nil，调用直接抛 "function expected instead of nil"：
--     BuildQueue:GetBuildingCost / GetDistrictCost / GetUnitCost / GetProjectCost
--     BuildQueue:GetBuildingProgress / GetDistrictProgress / ...
--     City:GetTrade():GetIncomingRoutes()
--     City:IsCapital()
-- 一个 API 出现在 HD 的 `Gameplay/` 目录下**不代表**它能在 gameplay 用 ——
-- HD 的 Gameplay/Temp_Interface.lua 其实注册在 <AddUserInterfaces> 下，
-- 我们被目录名骗过一次。
--
-- HD 的解法与本文件一致：UI 侧定义、挂共享表、gameplay 侧隔着表调。
-- 参见 HD 的 UI/Additions/HD_Utils.lua 与 Gameplay/HD_Common.lua。
--
-- **跨 state 只传数字**：所有函数都收 (playerId, cityId, ...)，在本函数内部
-- 重新取城市对象，绝不让 city 这种 userdata 跨 VM。
-- ===========================================================================

ExposedMembers.RRW = ExposedMembers.RRW or {};
local RRW = ExposedMembers.RRW;

-- kind: 0 建筑 / 1 区域 / 2 单位 / 3 项目（原版 BuildQueue 的 hash kind）
function RRW.UI_GetBuildQueueCost(playerId, cityId, kind, objectIndex)
    local city = CityManager.GetCity(playerId, cityId);
    if city == nil then return 0; end
    local bq = city:GetBuildQueue();
    if bq == nil then return 0; end
    if     kind == 0 then return bq:GetBuildingCost(objectIndex) or 0;
    elseif kind == 1 then return bq:GetDistrictCost(objectIndex) or 0;
    elseif kind == 2 then return bq:GetUnitCost(objectIndex) or 0;
    elseif kind == 3 then return bq:GetProjectCost(objectIndex) or 0;
    end
    return 0;
end

function RRW.UI_GetBuildQueueProgress(playerId, cityId, kind, objectIndex)
    local city = CityManager.GetCity(playerId, cityId);
    if city == nil then return 0; end
    local bq = city:GetBuildQueue();
    if bq == nil then return 0; end
    if     kind == 0 then return bq:GetBuildingProgress(objectIndex) or 0;
    elseif kind == 1 then return bq:GetDistrictProgress(objectIndex) or 0;
    elseif kind == 2 then return bq:GetUnitProgress(objectIndex) or 0;
    elseif kind == 3 then return bq:GetProjectProgress(objectIndex) or 0;
    end
    return 0;
end

-- 数「以本城为终点的国内商路」条数（spec §6.2 的三条口径在这里写死）。
-- 返回一个整数，不返回表 —— 表跨 state 要序列化，没必要。
function RRW.UI_CountIncomingDomesticRoutes(playerId, cityId)
    local city = CityManager.GetCity(playerId, cityId);
    if city == nil then return 0; end

    local trade = city:GetTrade();
    if trade == nil or trade.GetIncomingRoutes == nil then return 0; end

    local routes = trade:GetIncomingRoutes();
    if routes == nil then return 0; end

    local seenOrigins = {};
    local count = 0;
    for _, route in ipairs(routes) do
        if route ~= nil
           and route.OriginCityPlayer ~= nil
           and route.DestinationCityPlayer ~= nil then
            -- 口径 1：只数国内（起点与终点属于同一玩家）
            local isDomestic = (route.OriginCityPlayer == route.DestinationCityPlayer);
            -- 口径 2：只数以本城为终点的
            local endsHere = (route.DestinationCityPlayer == playerId)
                             and (route.DestinationCityID == cityId);
            if isDomestic and endsHere then
                -- 口径 3：每对城市限 1 条。HD 现有规则本就是 1 对 1 单向限 1，
                -- 这一条自动成立；仍然显式去重，防将来有 mod 放开限制导致系数偷偷翻倍。
                local key = tostring(route.OriginCityPlayer) .. '_' .. tostring(route.OriginCityID);
                if not seenOrigins[key] then
                    seenOrigins[key] = true;
                    count = count + 1;
                end
            end
        end
    end
    return count;
end

print("RRW: RRW_Bridge.lua loaded（UI 专有 API 已挂到 ExposedMembers.RRW）");


-- ===========================================================================
-- 桥：city:GetOriginalOwner() 的 UI 侧包装（0.3.0，罗马法「殖民法」用）
-- ===========================================================================
-- 殖民法只认「您亲自建立的城市」= 原始所有者是自己。GetOriginalOwner 在原版里只见于
-- UI 侧文件（WorldRankings.lua 等），gameplay 侧有没有没核实过，所以照本文件的惯例走桥：
-- gameplay 侧 RRW.GetCityOriginalOwner 先试城市自己的方法，没有再隔着共享表问这里。
-- 跨 state 只传数字。（0.2.x 这里住的是凯旋仪式用的 UI_PlayerHasCapturedOriginalCapital，
-- 随四个罗马项目一起删了。）
function RRW.UI_GetCityOriginalOwner(playerId, cityId)
    local city = CityManager.GetCity(playerId, cityId);
    if city == nil or city.GetOriginalOwner == nil then return nil; end
    return city:GetOriginalOwner();
end
