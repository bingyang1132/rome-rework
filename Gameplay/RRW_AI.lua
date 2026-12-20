-- ===========================================================================
-- 罗马重做：罗马共同体 —— AI 罗马自动授予城市等级（0.3.0）
-- 加载位置：AddGameplayScripts，criteria = Expansion2，LoadOrder 20000，排在最后
--           （GameEvents.PlayerTurnStarted 的回调按注册顺序执行，
--            所以本文件的回调在 RRW.RefreshPlayer 与罗马法的回合刷新之后）。
-- 规格：设计稿 DESIGN_PROJECTS.md（作者本地，未随仓库公开） 第 6 节。
--
--   * 只对 AI 罗马生效；人类玩家永远不自动授予。
--   * 每回合最多授予 2 次：一座特许市 + 一座都会。
--   * 授予一律走 RRW.PromoteCity（内部重新判 CanPromote，名额、继承、反馈、系数刷新都沿用）。
--   * 排除首都、到手不满 5 回合的城（城市 property RRW_ACQUIRED_TURN，RRW_Ranks 记；
--     旧存档里没有记录的城视为早就到手）。
--   * 特许市：有空名额就授予，人口 >= 3，按 score_C 取最高。
--   * 都会：只从特许市里选，人口 >= 7；最佳候选人口 >= 10，或名额已空置 >= 10 回合才授予。
-- 规格里「有山 / 河的相邻格数 × 0.5」一项是可选的，没做（费性能，且打分已经够区分）。
-- 「区域位已满」按规格给的近似：专业化区域数 >= 1 + floor((人口 - 1) / 3)。
-- 「在商路射程内」按规格给的近似：到首都格距 <= 15。
-- ===========================================================================

ExposedMembers.RRW = ExposedMembers.RRW or {};
RRW = ExposedMembers.RRW;

if RRW.BinaryCompress == nil or RRW.PromoteCity == nil then
    print("RRW_AI: 致命 —— RRW_GP_Utils.lua / RRW_Ranks.lua 尚未加载，本文件放弃初始化");
    return;
end

local MIN_TURNS_OWNED      = 5;
local YOUNG_CITY_TURNS     = 15;
local ROUTE_RANGE_APPROX   = 15;
local COLONIA_MIN_POP      = 3;
local METRO_MIN_POP        = 7;
local METRO_READY_POP      = 10;
local METRO_IDLE_TURNS     = 10;
local METRO_FREE_SINCE_TAG = 'RRW_AI_METRO_FREE_SINCE';

-- 商业中心 / 港口，连同各文明的替代区域。
local TRADE_DISTRICTS = {};
do
    local base = { DISTRICT_COMMERCIAL_HUB = true, DISTRICT_HARBOR = true };
    for districtType, _ in pairs(base) do
        local info = GameInfo.Districts[districtType];
        if info ~= nil then TRADE_DISTRICTS[info.Index] = true; end
    end
    if GameInfo.DistrictReplaces ~= nil then
        for row in GameInfo.DistrictReplaces() do
            if base[row.ReplacesDistrictType] then
                local info = GameInfo.Districts[row.CivUniqueDistrictType];
                if info ~= nil then TRADE_DISTRICTS[info.Index] = true; end
            end
        end
    end
end

local function HasTradeDistrict(city)
    local districts = city:GetDistricts();
    if districts == nil then return false; end
    local total = districts:GetNumDistricts() or 0;
    for index = 0, total - 1 do
        local district = districts:GetDistrictByIndex(index);
        if district ~= nil and (district.IsComplete == nil or district:IsComplete())
           and TRADE_DISTRICTS[district:GetType()] then
            return true;
        end
    end
    return false;
end

local function FindCapital(player)
    for _, city in player:GetCities():Members() do
        if RRW.IsCapitalCity(city) then return city; end
    end
    return nil;
end

local function DistanceToCapital(city, capital)
    if capital == nil or Map.GetPlotDistance == nil then return 999; end
    return Map.GetPlotDistance(city:GetX(), city:GetY(), capital:GetX(), capital:GetY());
end

local function TurnsOwned(city)
    local since = city:GetProperty(RRW.ACQUIRED_TURN_TAG or 'RRW_ACQUIRED_TURN');
    if since == nil then return 9999; end
    return Game.GetCurrentGameTurn() - since;
end

local function IsEligible(city, minPop)
    if RRW.IsCapitalCity(city) then return false; end
    if TurnsOwned(city) < MIN_TURNS_OWNED then return false; end
    return city:GetPopulation() >= minPop;
end

local function Specialty(city)
    if RRW.CountCompletedSpecialtyDistricts == nil then return 0; end
    return RRW.CountCompletedSpecialtyDistricts(city) or 0;
end

local function ScoreColonia(city, capital)
    local score = city:GetPopulation() + Specialty(city) * 3;
    if HasTradeDistrict(city) then score = score + 3; end
    if DistanceToCapital(city, capital) <= ROUTE_RANGE_APPROX then score = score + 2; end
    if TurnsOwned(city) < YOUNG_CITY_TURNS then score = score - 2; end
    return score;
end

local function ScoreMetropolis(city, capital)
    local pop = city:GetPopulation();
    local spec = Specialty(city);
    local score = pop * 2 + spec * 4;
    if spec >= 1 + math.floor((pop - 1) / 3) then score = score + 5; end
    if DistanceToCapital(city, capital) <= ROUTE_RANGE_APPROX then score = score + 2; end
    return score;
end

-- 取 rank == fromLevel 且合格的最高分城市；平分取离首都近的。
local function PickBest(player, capital, fromLevel, minPop, scorer)
    local best, bestScore, bestDist = nil, nil, nil;
    for _, city in player:GetCities():Members() do
        if RRW.GetCityRank(city) == fromLevel and IsEligible(city, minPop) then
            local score = scorer(city, capital);
            local dist = DistanceToCapital(city, capital);
            if best == nil or score > bestScore or (score == bestScore and dist < bestDist) then
                best, bestScore, bestDist = city, score, dist;
            end
        end
    end
    return best, bestScore;
end

local function TryGrant(playerId, city, level, score)
    local before = RRW.GetCityRank(city);
    RRW.PromoteCity(playerId, { CityId = city:GetID() });
    if RRW.GetCityRank(city) <= before then return false; end
    print("RRW AI: " .. Locale.Lookup(city:GetName()) .. " -> "
          .. tostring(RRW.RanksByLevel[level] and RRW.RanksByLevel[level].RankType)
          .. "，score=" .. tostring(score)
          .. "，名额 " .. tostring(RRW.GetRankQuotaUsed(playerId, level))
          .. "/" .. tostring(RRW.GetRankQuota(playerId, level)));
    return true;
end

local function HasFreeSlot(playerId, level)
    local quota = RRW.GetRankQuota(playerId, level);
    if quota == nil then return false; end
    return RRW.GetRankQuotaUsed(playerId, level) < quota;
end

function RRW.AutoGrantRanksForAI(playerId)
    if not RRW.IsRome(playerId) then return; end
    local player = Players[playerId];
    if player == nil or player:IsHuman() then return; end
    local capital = FindCapital(player);

    -- 特许市：有空名额就授予。
    if HasFreeSlot(playerId, RRW.RANK_COLONIA) then
        local city, score = PickBest(player, capital, RRW.RANK_MUNICIPIUM, COLONIA_MIN_POP, ScoreColonia);
        if city ~= nil then TryGrant(playerId, city, RRW.RANK_COLONIA, score); end
    end

    -- 都会：记录名额空置了多久。
    local turn = Game.GetCurrentGameTurn();
    if HasFreeSlot(playerId, RRW.RANK_METROPOLIS) then
        local freeSince = player:GetProperty(METRO_FREE_SINCE_TAG);
        if freeSince == nil or freeSince < 0 then
            freeSince = turn;
            player:SetProperty(METRO_FREE_SINCE_TAG, turn);
        end
        local city, score = PickBest(player, capital, RRW.RANK_COLONIA, METRO_MIN_POP, ScoreMetropolis);
        if city ~= nil and (city:GetPopulation() >= METRO_READY_POP or turn - freeSince >= METRO_IDLE_TURNS) then
            if TryGrant(playerId, city, RRW.RANK_METROPOLIS, score) then
                player:SetProperty(METRO_FREE_SINCE_TAG, -1);
            end
        end
    else
        if (player:GetProperty(METRO_FREE_SINCE_TAG) or -1) >= 0 then
            player:SetProperty(METRO_FREE_SINCE_TAG, -1);
        end
    end
end

GameEvents.PlayerTurnStarted.Add(RRW.AutoGrantRanksForAI);

print("RRW: RRW_AI.lua loaded");
