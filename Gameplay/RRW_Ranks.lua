-- ===========================================================================
-- 罗马重做：罗马共同体 —— 城市等级体系主逻辑
-- 归属任务：T1（等级体系）。
-- 加载位置：AddGameplayScripts，criteria = Expansion2，LoadOrder 20000。
-- 依赖：RRW_GP_Utils.lua（**必须先加载**，modinfo 里已排在本文件之前）。
--
-- 本文件实现（spec §2-§4 / localization-plan §5）：
--   1) 虚拟建筑的授予 / 撤销 / 幂等重建（§5.1）
--   2) RRW.CanPromote —— 城市按钮与总览面板**共用**的唯一判定函数（spec §4.4）
--   3) GameEvents.RRW_PromoteCity —— 与 T4 的桥（契约，名字不要改）
--   4) 易主处理（§5.1「易错点」）
--   5) 自治市第 1 条：区域建造立即完成一定比例
--   6) 自治市第 3 条：领土内单位 +1 移动力（动态能力增删）
--   7) 名额沿变检测 + 通知
--
-- **晋升不可撤回**（spec §4.2）：本文件没有、也不应该有任何降级路径。
-- 唯一会撤销虚拟建筑的地方是「城市不再属于罗马」。
--
-- ---------------------------------------------------------------------------
-- 事件注册顺序的跨任务依赖（重要，改动前先读）
-- ---------------------------------------------------------------------------
-- 本文件在 Events.CityProductionChanged 上挂「区域建造立即完成一定比例」。
-- **T3 会在同一个事件上挂「水渠立即完成」**（Gameplay 侧，移植自
-- Horse/Gameplay/CivilizationTraits.lua 的 RomeAqueductProductionChanged）。
-- spec §7.1 / localization-plan §7.1 要求 **区域进度加成先跑、FinishProgress 后跑**
-- （先加百分比再立即完成，一锤不浪费；反过来则那一发全打水漂）。
--
-- 两个钩子在不同文件里，靠 RomeRework.modinfo 的 AddGameplayScripts 中
-- **RRW_Ranks.lua 排在 T3 的文件之前**来保证注册顺序（Civ6 按注册顺序回调）。
-- 如果将来把水渠逻辑并进本文件，也必须放在本文件 Initialize() 的
-- Events.CityProductionChanged.Add(OnCityProductionChanged) **之后**注册。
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
-- 「本城的某个区域已经吃过自动进度」的城市 property 前缀。
-- 每种区域在一座城里只能造一次，所以按 DistrictType 记一个永久标记就够，
-- 不会因为玩家「切走再切回生产队列」重复触发 Events.CityProductionChanged
-- 而反复送锤。
RRW.MUNICIPIUM_BOOST_TAG_PREFIX = 'RRW_MUNI_BOOST_';

-- 自治市区域自动完成的百分比（spec §2.1 第 1 条）。
-- **这是这个数字唯一的存放处。** 别的地方（本文件其余注释、UD_Bath.sql、
-- UA_Ranks.sql）一律只说「区域进度加成」，不复述具体数值 ——
-- 0.2.9 从 33 改成 20 时，十几处注释全体漏改过一次。
RRW.MUNICIPIUM_DISTRICT_BOOST_PERCENT = 20;

-- 自治市领土内单位 +1 移动力用的动态能力（Database/UA_Ranks.sql，Inactive = 1）。
RRW.MUNICIPIUM_MOVEMENT_ABILITY = 'ABILITY_RRW_MUNICIPIUM_MOVEMENT';

-- 后勤补给（HD 显示名）= 原版的 CIVIC_DEFENSIVE_TACTICS。HasCivic 收的是索引不是字符串，
-- 所以在这里查一次存成常量；查不到就记 nil，RefreshMunicipiumMovement 会当成未解锁。
local _civic = GameInfo.Civics['CIVIC_DEFENSIVE_TACTICS'];
RRW.MUNICIPIUM_MOVEMENT_CIVIC_INDEX = _civic and _civic.Index or nil;

-- 通知类型。**命名冲突已裁定为 NOTIFICATION_ROME_RANK_AVAILABLE**，依据：
--   spec §4.4(3) 用的就是这个名字，文本 tag 也是 LOC_NOTIFICATION_ROME_RANK_AVAILABLE_*，
--   而图标名是引擎硬拼的 "ICON_" + 类型名，三者必须一致。
--   localization-plan 里一度写成 NOTIFICATION_RRW_RANK_AVAILABLE，已改正；
--   Icons/Icons.xml 的图标定义也已同步为 ICON_NOTIFICATION_ROME_RANK_AVAILABLE。
-- 仍保留存在性探测：DB.MakeHash 对未注册的字符串会返回一个无人监听的哈希，
-- SendNotification 不报错但通知也不出现，属于静默失败，必须防。
RRW.NOTIFICATION_TYPE_CANDIDATES = {
    'NOTIFICATION_ROME_RANK_AVAILABLE',
};

-- ---------------------------------------------------------------------------
-- 虚拟建筑索引
-- ---------------------------------------------------------------------------
-- RRW_GP_Utils.lua 已经在 RRW.RanksByLevel[level].BuildingIndex 里建好了映射，
-- 并且对「建筑不存在」做了 nil 兜底。这里只是把取值收成一个带守卫的函数，
-- 避免每个调用点都写一遍 nil 判断。
local function GetRankBuildingIndex(level)
    local info = RRW.RanksByLevel[level];
    if info == nil then return nil; end
    return info.BuildingIndex;   -- 可能是 nil（SQL 侧建筑缺失时）
end

local function GetRankNameTag(level)
    local info = RRW.RanksByLevel[level];
    if info == nil or info.NameTag == nil then return nil; end
    return info.NameTag;
end

-- ---------------------------------------------------------------------------
-- 授予 / 撤销
-- ---------------------------------------------------------------------------
-- 授予单独一级。已经有了就跳过（幂等）。
-- 返回 true 表示这次调用真的加上了一栋。
function RRW.GrantRankBuilding(city, level)
    if city == nil then return false; end
    local index = GetRankBuildingIndex(level);
    if index == nil then return false; end

    local buildings = city:GetBuildings();
    if buildings == nil then return false; end
    if buildings:HasBuilding(index) then return false; end

    local bq = city:GetBuildQueue();
    if bq == nil then return false; end
    bq:CreateBuilding(index);
    -- 罗马法「晋升阶梯」的资历起点（0.3.0）。每一级各记各的：
    -- 自治市的资历从建城算，特许市从授予特许市那一回合算。
    city:SetProperty(RRW.RANK_SINCE_TAG .. level, Game.GetCurrentGameTurn());
    return true;
end

-- 继承制：授予 1..level 的全部虚拟建筑。
-- 罗马（Urbs）天然拥有前三级，就是靠这一个函数，不需要任何特判。
function RRW.GrantRanksUpTo(city, level)
    if city == nil then return false; end
    local granted = false;
    for lv = RRW.RANK_MUNICIPIUM, level do
        if RRW.GrantRankBuilding(city, lv) then
            granted = true;
        end
    end
    if granted or level > RRW.RANK_NONE then
        RRW.SyncCityRankProperty(city);
    end
    return granted;
end

-- 撤销全部四栋 + 清 property。
-- **只在「城市不再属于罗马」时调用。** 晋升不可撤回，没有别的撤销入口。
function RRW.ClearAllRankBuildings(city)
    if city == nil then return false; end
    local buildings = city:GetBuildings();
    if buildings == nil then return false; end

    local removed = false;
    for lv = RRW.RANK_URBS, RRW.RANK_MUNICIPIUM, -1 do
        local index = GetRankBuildingIndex(lv);
        if index ~= nil and buildings:HasBuilding(index) then
            buildings:RemoveBuilding(index);
            removed = true;
        end
    end

    -- 「3 区域翻倍」的门控建筑跟着等级建筑一起摘，否则敌方拿着罗马的每人口产出。
    -- 用 GameInfo 现查而不是文件顶部的 local 索引：本函数在那个 local 之前定义。
    local doublingInfo = GameInfo.Buildings[RRW.MUNI_DOUBLING_BUILDING];
    if doublingInfo ~= nil and buildings:HasBuilding(doublingInfo.Index) then
        buildings:RemoveBuilding(doublingInfo.Index);
        removed = true;
    end

    -- 罗马法的虚拟建筑同理：城界、尤利乌斯市政法、四栋资历（10 回合 / 20 回合各两栋）、新罗马 / 四帝共治的系数座，
    -- 以及 0.3.x 拉丁权的旧载体。
    -- 系数座摘掉后，那座城在罗马的「座」记录由 RRW_Leges.lua 的回合刷新发现并清掉
    -- （它已不在罗马的城市列表里），罗马可以重新指定。
    for _, buildingType in ipairs(RRW.LAW_DUMMY_BUILDINGS) do
        local info = GameInfo.Buildings[buildingType];
        if info ~= nil and buildings:HasBuilding(info.Index) then
            buildings:RemoveBuilding(info.Index);
            removed = true;
        end
    end
    for lv = RRW.RANK_MUNICIPIUM, RRW.RANK_URBS do
        if city:GetProperty(RRW.RANK_SINCE_TAG .. lv) ~= nil then
            city:SetProperty(RRW.RANK_SINCE_TAG .. lv, nil);
        end
    end
    if (city:GetProperty(RRW.COLONIA_EXEMPT_TAG) or 0) ~= 0 then
        city:SetProperty(RRW.COLONIA_EXEMPT_TAG, 0);
    end
    if city:GetProperty(RRW.ACQUIRED_TURN_TAG) ~= nil then
        city:SetProperty(RRW.ACQUIRED_TURN_TAG, nil);
    end

    -- property 一律清掉，哪怕一栋建筑都没删到（可能是残留的脏数据）。
    -- 写 RANK_NONE（0）而不是 nil：SetProperty 传 nil 的删除语义在各版本上
    -- 表现不一致，而 0 与 RRW.GetCityRank 的兜底返回值完全对齐，读侧无歧义。
    city:SetProperty(RRW.CITY_RANK_TAG, RRW.RANK_NONE);
    return removed;
end

-- 把 city property 同步成「建筑说了算」的那个值。
-- 权威来源始终是虚拟建筑；property 只是 UI 的快速读取副本（localization-plan §5.1）。
function RRW.SyncCityRankProperty(city)
    if city == nil then return; end
    local rank = RRW.GetCityRank(city);
    if (city:GetProperty(RRW.CITY_RANK_TAG) or RRW.RANK_NONE) ~= rank then
        city:SetProperty(RRW.CITY_RANK_TAG, rank);
    end
end

-- ---------------------------------------------------------------------------
-- 名额与晋升判定
-- ---------------------------------------------------------------------------
-- 下一级是几。已经是罗马、或当前是都会（再上一级的罗马是首都自动，不能手动晋升）
-- 时返回 nil。
function RRW.GetNextRankLevel(city)
    if city == nil then return nil; end
    local rank = RRW.GetCityRank(city);
    if rank < RRW.RANK_MUNICIPIUM then return RRW.RANK_MUNICIPIUM; end
    if rank >= RRW.RANK_METROPOLIS then return nil; end   -- 都会之上只有罗马，不手动给
    return rank + 1;
end

-- 某一级的名额总量 / 已用量。已用 = 拥有该级或更高级的城市数（继承制，
-- 高等级占用全部低等级名额，spec §3.2）。
function RRW.GetRankQuota(playerId, level)
    if level == RRW.RANK_COLONIA then
        return RRW.GetColoniaQuota(playerId);
    elseif level == RRW.RANK_METROPOLIS then
        return RRW.GetMetropolisQuota(playerId);
    end
    return nil;   -- 自治市无限、罗马不走名额
end

-- 0.4.0 起没有「不占名额」的特许市（殖民法改为直接加名额），已用 = 拥有该级或更高级的城市数。
function RRW.GetRankQuotaUsed(playerId, level)
    return RRW.CountCitiesAtLeast(playerId, level);
end

-- ===========================================================================
-- RRW.CanPromote(city) -> (bool, reasonTag)
-- ===========================================================================
-- **城市按钮与总览面板必须共用这一个函数**（spec §4.4，两处否则会漂移出
-- 不一致的启用状态）。通过 ExposedMembers.RRW.CanPromote 暴露给 UI context。
--
-- reasonTag 取值（文本已在 Texts/Texts.sql）：
--   'LOC_ROME_GRANT_RANK_NO_SLOTS'  名额不足
--   'LOC_ROME_GRANT_RANK_MAXED'     已是最高等级（含「都会之上只有首都才有的罗马」）
-- 可以晋升时返回 (true, nil)。
--
-- 城市不是罗马的 / 参数非法时返回 (false, nil) —— 这种情况下 UI 应该整个隐藏按钮，
-- 而不是显示一个带原因的灰按钮。
function RRW.CanPromote(city)
    if city == nil then return false, nil; end

    local playerId = city:GetOwner();
    if playerId == nil or playerId < 0 then return false, nil; end
    if not RRW.IsRome(playerId) then return false, nil; end

    local nextLevel = RRW.GetNextRankLevel(city);
    if nextLevel == nil then
        return false, 'LOC_ROME_GRANT_RANK_MAXED';
    end

    -- 自治市是自动授予的，不该由按钮来发；真出现「罗马城市没有自治市」
    -- 说明状态机漏了一拍，这里允许按钮补一下，不占名额。
    if nextLevel == RRW.RANK_MUNICIPIUM then
        return true, nil;
    end

    local quota = RRW.GetRankQuota(playerId, nextLevel);
    if quota == nil then
        return false, 'LOC_ROME_GRANT_RANK_MAXED';
    end

    local used = RRW.GetRankQuotaUsed(playerId, nextLevel);
    if used >= quota then
        return false, 'LOC_ROME_GRANT_RANK_NO_SLOTS';
    end

    return true, nil;
end

function RRW.CanPromoteById(playerId, cityId)
    return RRW.CanPromote(CityManager.GetCity(playerId, cityId));
end

-- ---------------------------------------------------------------------------
-- 晋升反馈（音效 + 浮动文字）
-- ---------------------------------------------------------------------------
-- **音效的处置（spec §4.4(4)）**：
--   UI.PlaySound 是 UI context 的 API。本文件跑在 Gameplay context，
--   实地对照 HD 的写法可以确认这一点 —— China_Panel.lua（UI）里是
--   UI.PlaySound("Confirm_Dedication")，而 CivilizationTraits.lua（Gameplay）
--   里一次都没出现过 UI.PlaySound。
--   所以这里做**有则调、无则跳**的守卫，并由 **T4 在 UI 侧的按钮回调里
--   再播一次**作为主路径（那里 UI 一定在）。两边都播不会重叠：
--   Gameplay 侧这一次在多数环境下根本不会执行。
local function PlayPromoteSound()
    if UI ~= nil and UI.PlaySound ~= nil then
        UI.PlaySound("Confirm_Dedication");
    end
end

local function ShowPromoteText(playerId, city, level)
    if city == nil then return; end
    local nameTag = GetRankNameTag(level);
    if nameTag == nil then return; end
    if Game == nil or Game.AddWorldViewText == nil then return; end

    Game.AddWorldViewText(
        playerId,
        "[COLOR:ResCultureLabelCS]" .. Locale.Lookup(nameTag) .. "[ENDCOLOR]",
        city:GetX(), city:GetY());
end

-- ===========================================================================
-- GameEvents.RRW_PromoteCity —— UI -> Gameplay 的晋升入口
-- ===========================================================================
-- 等级发生变化（晋升 / 易主剥夺）后调一次，通知依赖等级的其他模块重算。
-- 目前只有都会系数（RRW_Metropolis.lua）需要；它在本文件之后加载，
-- 运行时一定已定义，守卫是为了「单独禁掉那一块也不炸」。
function RRW.MarkRankChanged(playerId)
    if RRW.MarkMetropolisDirty ~= nil then
        RRW.MarkMetropolisDirty(playerId);
    end
end

-- **这个事件名是和 T4 的契约，不要改。**
-- UI 侧的调用形态（spec §4.4 / HD 的 China_Panel.lua 同款）：
--   UI.RequestPlayerOperation(playerId, PlayerOperations.EXECUTE_SCRIPT,
--       { CityId = <id>, OnStart = 'RRW_PromoteCity' })
-- 引擎会把参数表整个塞进第二个形参。
function RRW.PromoteCity(playerId, param)
    if param == nil then return; end
    local cityId = param.CityId;
    if cityId == nil then return; end

    if not RRW.IsRome(playerId) then return; end

    local city = CityManager.GetCity(playerId, cityId);
    if city == nil then return; end

    -- 重新走一遍 CanPromote：UI 可能拿的是过期状态（别的城这一回合先用掉了名额）。
    local ok, reason = RRW.CanPromote(city);
    if not ok then
        print("RRW: 晋升被拒 —— " .. Locale.Lookup(city:GetName())
            .. " 原因 " .. tostring(reason));
        return;
    end

    local nextLevel = RRW.GetNextRankLevel(city);
    if nextLevel == nil then return; end

    -- 继承制：补齐 1..nextLevel，低级建筑一栋都不撤。
    RRW.GrantRanksUpTo(city, nextLevel);
    RRW.SyncCityRankProperty(city);

    -- AI 罗马（RRW_AI.lua 自动授予）也走这里：音效和浮字只给人类玩家，
    -- 否则 AI 每晋升一次，屏幕前的人都会听到一声确认音。
    local owner = Players[playerId];
    if owner ~= nil and owner:IsHuman() then
        PlayPromoteSound();
        ShowPromoteText(playerId, city, nextLevel);
    end

    -- 等级变了要让都会系数当回合就重算，否则玩家晋升完看不到 +3%，
    -- 要等到下一次回合刷新才生效（T2 的去抖只挂在回合与商路事件上）。
    -- RRW_Metropolis.lua 在本文件之后加载，运行时一定已定义；仍加存在性守卫，
    -- 这样单独禁用都会那一块时本文件也不会炸。
    RRW.MarkRankChanged(playerId);

    print("RRW: " .. Locale.Lookup(city:GetName()) .. " 晋升为 "
        .. tostring(RRW.RanksByLevel[nextLevel] and RRW.RanksByLevel[nextLevel].RankType));
end
GameEvents.RRW_PromoteCity.Add(RRW.PromoteCity);

-- ===========================================================================
-- 城市进入 / 离开罗马手中
-- ===========================================================================
-- 用原版 Events.CityAddedToMap(playerId, cityId, x, y)。
-- 它对**自建与占领一视同仁**，正是 spec §4.3 要的语义；
-- 易主时也会以新 owner 的身份再触发一次，所以撤销分支挂在同一个事件上。
--
-- **易错点（localization-plan §5.1）**：虚拟建筑会随城走。
-- 城市易主给非罗马时必须把四栋全部摘掉并清 property，否则敌方拿着罗马的
-- 区域位、商路容量和伟人点加成。
function RRW.OnCityAddedToMap(playerId, cityId, x, y)
    local city = CityManager.GetCity(playerId, cityId);
    if city == nil then return; end

    if not RRW.IsRome(playerId) then
        -- 新 owner 不是罗马 -> 四栋全部移除 + 清 property。
        if RRW.ClearAllRankBuildings(city) then
            print("RRW: 城市易主给非罗马，已剥夺全部城市等级");
            -- 这里**不**调 RRW.MarkRankChanged：拿不到「上一个 owner」。
            -- city:GetOriginalOwner() 是建城者，不是刚刚失去这座城的人
            -- （罗马从埃及手里打下来又丢掉时，它返回埃及）。
            -- 不需要补救：丢掉的若是一座都会，罗马自己下回合的全量刷新会发现
            -- 这块地已不在自己的城市列表里，由 RRW_Metropolis.lua 的地块差集
            -- 清扫（玩家 property RRW_METRO_BC_PLOTS）把残留的位属性清掉。
        end
        return;
    end

    -- 新 owner 是罗马 -> 默认自治市（spec §2.1 / §4.3：自建与占领一律为此级）。
    -- 先清掉上一任罗马 owner 可能留下的资历 / 殖民法记录（城市易手两次又回到罗马时）。
    for lv = RRW.RANK_MUNICIPIUM, RRW.RANK_URBS do
        if city:GetProperty(RRW.RANK_SINCE_TAG .. lv) ~= nil
           and RRW.GetCityRank(city) < lv then
            city:SetProperty(RRW.RANK_SINCE_TAG .. lv, nil);
        end
    end
    -- 得到这座城的回合：AI 自动授予等级时排除「刚拿到 5 回合内」的城（DESIGN_PROJECTS §6）。
    -- 只在没有记录时写：读档时引擎也会对已有城市触发 CityAddedToMap，不能每次读档都重置。
    -- 城市易主给非罗马时 ClearAllRankBuildings 会清掉它，再回到罗马手里就重新计时。
    if city:GetProperty(RRW.ACQUIRED_TURN_TAG) == nil then
        city:SetProperty(RRW.ACQUIRED_TURN_TAG, Game.GetCurrentGameTurn());
    end
    RRW.GrantRanksUpTo(city, RRW.RANK_MUNICIPIUM);

    -- 首都额外授予罗马（连带前三栋，继承制）。
    -- 注意：开局第一座城「装上宫殿」的时点不一定早于本事件，所以这里判不出首都
    -- 也不算错 —— 回合开始的兜底扫描 RRW.RefreshPlayer 会补上。
    -- 判定走 RRW.IsCapitalCity（宫殿检测），不要用 city:IsCapital()：后者是 UI 专有。
    if RRW.IsCapitalCity(city) then
        RRW.GrantRanksUpTo(city, RRW.RANK_URBS);
    end

    -- 城市总数变了 -> 特许市名额 ceil(城市总数 / 2) 可能变了。
    -- 在这里补一次沿变检测，让「名额增加的那一回合就弹通知」（spec 验收第 9 条）
    -- 成立；否则建城当回合看不到提示，要等到下一个回合开始的兜底扫描。
    -- RefreshQuotaWatch 只在数值真的变大时才发通知，重复调用无害。
    RRW.RefreshQuotaWatch(playerId);

    -- 打下来的城可能已经有 3 个区域：当场按区域数决定翻倍，不等回合开始。
    RRW.RefreshMunicipiumDoubling(city);
end

-- ===========================================================================
-- 自治市第 1 条：区域建造立即完成 RRW.MUNICIPIUM_DISTRICT_BOOST_PERCENT%
-- ===========================================================================
-- Events.CityProductionChanged(playerId, cityId, productionId, objectId)
-- 结构与 Horse 的 RomeAqueductProductionChanged 同型。
--
-- 去重：每种区域在一座城里只能造一次，所以用 city property
-- RRW_MUNI_BOOST_<DistrictType> 记一个永久标记。
-- 不去重的话，玩家在生产队列里切走再切回同一个区域会反复触发本事件，
-- 每次都白送一份进度。Horse 那版没有这个问题只是因为 FinishProgress 本身幂等。
function RRW.OnCityProductionChanged(playerId, cityId, productionId, objectId)
    if not RRW.IsRome(playerId) then return; end

    local city = CityManager.GetCity(playerId, cityId);
    if city == nil then return; end
    if RRW.GetCityRank(city) < RRW.RANK_MUNICIPIUM then return; end

    local bq = city:GetBuildQueue();
    if bq == nil then return; end

    local current = bq:CurrentlyBuilding();
    if current == nil then return; end

    -- **nil 守卫**：GameInfo.Districts[hash] 在当前在造的不是区域时返回 nil。
    local districtInfo = GameInfo.Districts[current];
    if districtInfo == nil then return; end
    -- 「含市中心与非专业化区域」（spec §2.1 第 1 条括注）：不按 RequiresPopulation 过滤。

    local tag = RRW.MUNICIPIUM_BOOST_TAG_PREFIX .. districtInfo.DistrictType;
    if (city:GetProperty(tag) or 0) == 1 then return; end

    local added = RRW.CityAddProgressPercentage(
        playerId, cityId, RRW.MUNICIPIUM_DISTRICT_BOOST_PERCENT, { AddViewText = true });

    if added > 0 then
        city:SetProperty(tag, 1);
        print("RRW: " .. Locale.Lookup(city:GetName()) .. " 自治市自动完成 "
            .. RRW.MUNICIPIUM_DISTRICT_BOOST_PERCENT .. "% —— "
            .. districtInfo.DistrictType .. " +" .. added);
    end
end

-- ===========================================================================
-- 自治市第 3 条：领土内单位 +1 移动力
-- ===========================================================================
-- 单城作用域的修饰符覆盖不到「在该城领土内的单位」，所以走动态能力：
-- SQL 侧 ABILITY_RRW_MUNICIPIUM_MOVEMENT 是 Inactive = 1，
-- 这里按单位所在地块的归属城市增删（写法照 Mod接口整理.md 样例 2）。
--
-- 触发时机：**回合结束**为主、回合开始为辅。
--   spec 的措辞是「在本城领土内**开始回合**的单位 +1 移动力」。
--   单位在我方回合结束后到下一次回合开始之间不会移动，所以在回合结束时
--   按当前位置定好能力，下一回合刷新移动力时就已经带着 +1 了。
--   只挂回合开始的话，能力可能晚于移动力结算一拍（待实机确认，见报告 TODO）。
--   回合开始那一次是兜底，覆盖第一回合与本回合新造出来的单位。
-- 返回地块所属的本方城市（等级 >= 自治市），否则 nil。
local function OwnMunicipiumAt(playerId, x, y)
    local plot = Map.GetPlot(x, y);
    if plot == nil then return nil; end
    if plot:GetOwner() ~= playerId then return nil; end

    local city = Cities.GetPlotPurchaseCity(plot);
    if city == nil then return nil; end
    if city:GetOwner() ~= playerId then return nil; end

    if RRW.GetCityRank(city) >= RRW.RANK_MUNICIPIUM then return city; end
    return nil;
end

function RRW.RefreshMunicipiumMovement(playerId)
    if not RRW.IsRome(playerId) then return; end

    local player = Players[playerId];
    if player == nil then return; end

    -- 0.2.9：这一条改成「解锁后勤补给之后才生效」（设计定稿）。
    -- 后勤补给 = CIVIC_DEFENSIVE_TACTICS —— HD 只是把它改了个显示名
    -- （LOC_CIVIC_DEFENSIVE_TACTICS_HD_NAME = 后勤补给），**CivicType 是原版的**，
    -- 所以这里写原版类型两种环境都对。
    -- HasCivic 在 gameplay context 可用（HD 的 RegionalYields.lua 就在用）。
    local culture = player:GetCulture();
    local unlocked = culture ~= nil
        and RRW.MUNICIPIUM_MOVEMENT_CIVIC_INDEX ~= nil
        and culture:HasCivic(RRW.MUNICIPIUM_MOVEMENT_CIVIC_INDEX);

    -- 晋升阶梯第二级（满 20 回合）：还没有后勤补给时，资历满 20 回合的那座城的领土内照样 +1。
    -- 按单位所在地块的城市逐个判（RRW.IsCitySeniorFull 内部再判法律、等级与起点回合）。
    local maySenior = (not unlocked) and RRW.HasLaw(playerId, 'RRW_LAW_CURSUS_HONORUM');

    local units = player:GetUnits();
    if units == nil then return; end

    -- **单位能力的 API 是 GetAbilityCount / ChangeAbilityCount(类型, ±n)。**
    -- 0.2.22 之前这里写的是 AddAbilityCount / RemoveAbilityCount —— 这两个方法不存在
    -- （原版、DLC、已装 mod 全局零处使用；Firaxis 剧本与 HD 周边一律用 ChangeAbilityCount），
    -- 所以解锁后勤补给后单位从来没拿到过 +1 移动力（实机报告）。
    -- 用计数而不是 HasAbility 判断：计数 > 1 时（别的路径也加过）一次性收回到 0 / 置成 1，保持幂等。
    local abilityType = RRW.MUNICIPIUM_MOVEMENT_ABILITY;
    for _, unit in units:Members() do
        local ability = unit:GetAbility();
        if ability ~= nil then
            local count = ability:GetAbilityCount(abilityType) or 0;
            local should = false;
            if unlocked or maySenior then
                local city = OwnMunicipiumAt(playerId, unit:GetX(), unit:GetY());
                should = city ~= nil
                    and (unlocked or RRW.IsCitySeniorFull(city, RRW.RANK_MUNICIPIUM));
            end
            if should and count ~= 1 then
                ability:ChangeAbilityCount(abilityType, 1 - count);
            elseif (not should) and count > 0 then
                ability:ChangeAbilityCount(abilityType, -count);
            end
        end
    end
end

-- ===========================================================================
-- 名额沿变检测 + 通知
-- ===========================================================================
-- **名额一律实时派生，不存已用数**（localization-plan §5.2）。
-- 只存 RRW_LAST_COLONIA_QUOTA / RRW_LAST_METRO_QUOTA 两个玩家 property，
-- 用途仅仅是「本回合名额比上次多了 -> 发一条通知」。
--
-- 通知的 SQL 定义（Types + Notifications）归 T4 的 Database/Notifications.sql，
-- 本文件只负责发。类型名两边不一致（见文件头 RRW.NOTIFICATION_TYPE_CANDIDATES
-- 的注释），所以这里探测后再发，探不到就静默跳过。
local m_NotificationHash        = nil;
local m_NotificationHashProbed  = false;

local function GetRankNotificationHash()
    if m_NotificationHashProbed then return m_NotificationHash; end
    m_NotificationHashProbed = true;

    if DB == nil or DB.MakeHash == nil then return nil; end

    for _, typeName in ipairs(RRW.NOTIFICATION_TYPE_CANDIDATES) do
        -- GameInfo.Types[...] 在类型未注册时返回 nil —— 这就是我们要的探测。
        local ok, row = pcall(function() return GameInfo.Types[typeName]; end);
        if ok and row ~= nil then
            m_NotificationHash = DB.MakeHash(typeName);
            print("RRW: 名额通知使用类型 " .. typeName);
            return m_NotificationHash;
        end
    end

    print("RRW: 警告 —— 没有找到已注册的城市等级通知类型（T4 的 Notifications.sql 还没落地？），本局不发通知");
    return nil;
end

local function SendQuotaNotification(playerId, rankLevel, delta)
    -- 只给真人发。AI 用不到通知栏，发了只是白占右侧通知栏的处理开销。
    -- （mayaRework 的 SendNotification_MRLC 也是先判 IsHuman。）
    local player = Players[playerId];
    if player == nil or not player:IsHuman() then return; end

    local hash = GetRankNotificationHash();
    if hash == nil then return; end
    if NotificationManager == nil or NotificationManager.SendNotification == nil then return; end

    local nameTag = GetRankNameTag(rankLevel);
    if nameTag == nil then return; end

    -- 整段包 pcall：ParameterTypes 在某些 context 下可能缺失，
    -- 发通知失败绝不能把回合开始的整条回调链带崩。
    local ok, err = pcall(function()
        local data = {};
        if ParameterTypes ~= nil then
            data[ParameterTypes.MESSAGE] = Locale.Lookup('LOC_NOTIFICATION_ROME_RANK_AVAILABLE_MESSAGE');
            data[ParameterTypes.SUMMARY] = Locale.Lookup('LOC_NOTIFICATION_ROME_RANK_AVAILABLE_SUMMARY',
                                                         Locale.Lookup(nameTag), delta);
        end
        NotificationManager.SendNotification(playerId, hash, data);
    end);

    if not ok then
        print("RRW: 发送名额通知失败 —— " .. tostring(err));
    end
end

-- 比较并在变多时发通知。首次（property 为 nil）只记录不发，
-- 否则开局第一回合会平白弹两条。
local function CheckQuotaGrowth(playerId, tag, rankLevel, quotaNow)
    local last = RRW.GetPlayerProperty(playerId, tag);
    if last ~= nil and quotaNow > last then
        SendQuotaNotification(playerId, rankLevel, quotaNow - last);
    end
    if last == nil or last ~= quotaNow then
        RRW.SetPlayerProperty(playerId, tag, quotaNow);
    end
end

function RRW.RefreshQuotaWatch(playerId)
    if not RRW.IsRome(playerId) then return; end
    CheckQuotaGrowth(playerId, RRW.LAST_COLONIA_QUOTA_TAG, RRW.RANK_COLONIA,
                     RRW.GetColoniaQuota(playerId));
    CheckQuotaGrowth(playerId, RRW.LAST_METRO_QUOTA_TAG,   RRW.RANK_METROPOLIS,
                     RRW.GetMetropolisQuota(playerId));
end

-- ===========================================================================
-- 兜底扫描
-- ===========================================================================
-- 回合开始时把整个玩家的等级状态校准一遍。覆盖这些漏网情况：
--   - 开局第一座城在 CityAddedToMap 时还没被标记为首都；
--   - 老存档载入（虚拟建筑存在但 property 丢了，或反过来）；
--   - 任何一次事件回调因为异常提前 return。
-- 这是**只补不减**的：除了「城市不属于罗马」那条路径，任何地方都不撤销等级。
-- ===========================================================================
-- 自治市第 2 条的门槛：「建成 3 个区域后翻倍」
-- ===========================================================================
-- 口径：**不含市中心，含非专业化区域**（浴场、水渠、社区、水坝、运河、航天中心……）。
-- 12-19 玩家决定：原先按 spec §2.1 括注把市中心算作 1 个，结果只有市中心 + 1 个区域
-- 的小城也太快翻倍；改为不算市中心，数值不动（每人口 +0.4，满 3 个区域翻倍）。
-- 原版没有能数全部区域的 requirement（只有 REQUIREMENT_CITY_HAS_X_SPECIALTY_DISTRICTS，
-- 它只数 RequiresPopulation = 1 的九种），所以这一条只能由 Lua 数，
-- 再用一栋辅助虚拟建筑 BUILDING_RRW_MUNI_DISTRICTS_3 把结果喂给修饰符系统。
--
-- 口径：city:GetDistricts():GetNumDistricts() 逐个取 district，只数**已建成**的
-- （district:IsComplete()），跳过市中心（及取代市中心的专属区域，如有）。
-- 被劫掠的区域仍然算「已建成」—— 劫掠不该让翻倍消失。
--
-- 幂等：够 3 个就确保建筑在，不够就确保建筑不在。每回合全量重算一次，
-- 不做增量（与 localization-plan §5.6 对 Urbs 的纪律同源）。
RRW.MUNI_DOUBLING_BUILDING = 'BUILDING_RRW_MUNI_DISTRICTS_3';
RRW.MUNI_DOUBLING_THRESHOLD = 3;
-- 罗马法「晋升阶梯」第一级（0.3.1 起）：资历满 10 回合，翻倍要求降一档 3 -> 2。
-- UI/Additions/RRW_UI_Utils.lua 的面板读 ExposedMembers.RRW 上这两个常量。
RRW.MUNI_DOUBLING_THRESHOLD_SENIOR = 2;

-- 本城当前的翻倍要求（区域数，不含市中心）：晋升阶梯资历满 10 回合时 2，否则 3。
function RRW.GetMuniDoublingThreshold(city)
    if RRW.IsCitySenior(city, RRW.RANK_MUNICIPIUM) then
        return RRW.MUNI_DOUBLING_THRESHOLD_SENIOR;
    end
    return RRW.MUNI_DOUBLING_THRESHOLD;
end

local MUNI_DOUBLING_BUILDING_INDEX = nil;
do
    local info = GameInfo.Buildings[RRW.MUNI_DOUBLING_BUILDING];
    if info ~= nil then
        MUNI_DOUBLING_BUILDING_INDEX = info.Index;
    else
        print("RRW: 警告 —— " .. RRW.MUNI_DOUBLING_BUILDING .. " 不存在，自治市翻倍不会生效");
    end
end

-- 不计入自治市区域数的区域类型：市中心，以及 DistrictReplaces 里取代市中心的专属区域
-- （原版没有，留给别的 mod）。按 DistrictType 判，不写死 index。
local MUNI_UNCOUNTED_DISTRICTS = { DISTRICT_CITY_CENTER = true };
if GameInfo.DistrictReplaces ~= nil then
    for row in GameInfo.DistrictReplaces() do
        if row.ReplacesDistrictType == 'DISTRICT_CITY_CENTER' then
            MUNI_UNCOUNTED_DISTRICTS[row.CivUniqueDistrictType] = true;
        end
    end
end

-- 数本城已建成的区域数（**不含市中心**，含非专业化区域）。自治市翻倍与总览面板的
-- 「（当前：n/3）」共用这一个函数（经 CountDistrictsById），两边口径天然一致。
function RRW.CountCompletedDistricts(city)
    if city == nil then return 0; end
    local districts = city:GetDistricts();
    if districts == nil then return 0; end

    local total = districts:GetNumDistricts();
    if total == nil or total <= 0 then return 0; end

    local count = 0;
    for index = 0, total - 1 do
        local district = districts:GetDistrictByIndex(index);
        if district ~= nil then
            local info = GameInfo.Districts[district:GetType()];
            local counted = (info == nil) or not MUNI_UNCOUNTED_DISTRICTS[info.DistrictType];
            -- IsComplete 在个别版本上可能缺失；缺失时保守地按「已建成」计。
            if counted and (district.IsComplete == nil or district:IsComplete()) then
                count = count + 1;
            end
        end
    end
    return count;
end

-- 数本城已建成的**专业化**区域。只给总览面板的进度条 / 悬停提示显示用，
-- 真正的特许市翻倍由修饰符的 REQUIREMENT_CITY_HAS_X_SPECIALTY_DISTRICTS 判定。
-- 口径照那条 requirement 对齐：只数 RequiresPopulation = 1 的区域类型（见上面的注释）。
-- 两边若对不上，悬停提示里的「(n/3)」和实际返金会不一致 —— 实机一眼能看出来。
function RRW.CountCompletedSpecialtyDistricts(city)
    if city == nil then return 0; end
    local districts = city:GetDistricts();
    if districts == nil then return 0; end

    local total = districts:GetNumDistricts();
    if total == nil or total <= 0 then return 0; end

    local count = 0;
    for index = 0, total - 1 do
        local district = districts:GetDistrictByIndex(index);
        if district ~= nil and (district.IsComplete == nil or district:IsComplete()) then
            local info = GameInfo.Districts[district:GetType()];
            if info ~= nil and info.RequiresPopulation then
                count = count + 1;
            end
        end
    end
    return count;
end

-- 暴露给 UI：两个数字（全部已建成区域，其中专业化区域）。
function RRW.CountDistrictsById(playerId, cityId)
    local city = CityManager.GetCity(playerId, cityId);
    if city == nil then return 0, 0; end
    return RRW.CountCompletedDistricts(city), RRW.CountCompletedSpecialtyDistricts(city);
end

function RRW.RefreshMunicipiumDoubling(city)
    if city == nil or MUNI_DOUBLING_BUILDING_INDEX == nil then return; end

    local buildings = city:GetBuildings();
    if buildings == nil then return; end

    local has = buildings:HasBuilding(MUNI_DOUBLING_BUILDING_INDEX);
    -- 罗马法「晋升阶梯」：自治市资历满 10 回合，翻倍要求从 3 个区域降到 2 个（0.3.1 起；
    -- 0.3.0 是「视为满足」）。资历从颁布与获得等级中较晚的一回合起算，见 RRW.GetSeniorityStart。
    local qualified = RRW.CountCompletedDistricts(city) >= RRW.GetMuniDoublingThreshold(city);

    -- 只有自治市及以上才有资格（罗马的城市一律至少自治市，这里是防御性判断：
    -- 城市易主后 ClearAllRankBuildings 会摘掉等级建筑，这栋也要跟着走）。
    if qualified and RRW.GetCityRank(city) < RRW.RANK_MUNICIPIUM then
        qualified = false;
    end

    if qualified and not has then
        local bq = city:GetBuildQueue();
        if bq ~= nil then bq:CreateBuilding(MUNI_DOUBLING_BUILDING_INDEX); end
    elseif has and not qualified then
        buildings:RemoveBuilding(MUNI_DOUBLING_BUILDING_INDEX);
    end
end

-- 0.2.x 的旧存档里没有资历起点：从读档后第一次刷新算起（保守：不追溯，满 10 回合才生效）。
function RRW.BackfillRankSince(city)
    local rank = RRW.GetCityRank(city);
    local turn = nil;
    for lv = RRW.RANK_MUNICIPIUM, rank do
        if city:GetProperty(RRW.RANK_SINCE_TAG .. lv) == nil then
            turn = turn or Game.GetCurrentGameTurn();
            city:SetProperty(RRW.RANK_SINCE_TAG .. lv, turn);
        end
    end
end

function RRW.RefreshPlayer(playerId)
    if not RRW.IsRome(playerId) then return; end

    local player = Players[playerId];
    if player == nil then return; end
    local cities = player:GetCities();
    if cities == nil then return; end

    -- 0.3.0 存档的罗马法颁布回合，要在下面的自治市翻倍刷新（晋升阶梯资历）之前补好。
    -- 定义在 RRW_Leges.lua（加载在本文件之后，运行时已就绪）。
    if RRW.BackfillLawEnactedTurns ~= nil then RRW.BackfillLawEnactedTurns(playerId); end

    for _, city in cities:Members() do
        RRW.GrantRanksUpTo(city, RRW.RANK_MUNICIPIUM);
        if RRW.IsCapitalCity(city) then
            RRW.GrantRanksUpTo(city, RRW.RANK_URBS);
        end
        RRW.SyncCityRankProperty(city);
        RRW.BackfillRankSince(city);
        RRW.RefreshMunicipiumDoubling(city);
    end

    RRW.RefreshQuotaWatch(playerId);
end

function RRW.OnPlayerTurnStarted(playerId)
    RRW.RefreshPlayer(playerId);
    RRW.RefreshMunicipiumMovement(playerId);
end

function RRW.OnPlayerTurnEnded(playerId)
    -- 单位在回合结束到下一回合开始之间不会移动，所以这里定好的能力
    -- 正是「在本城领土内开始回合」的那一批。
    RRW.RefreshMunicipiumMovement(playerId);
end

-- 政体变了 -> 都会名额可能变了。**绑的是层级不是市政**
-- （RRW.GetGovernmentTier 走 Governments.Tier -> GovernmentTiers.Sorting，
-- spec §3.1 点名的实现陷阱，验收第 3 条专查这个）。
-- Events.GovernmentChanged(playerId, governmentId)
-- **必须在这里把层级记进 property。** gameplay context 没有任何 API 能查「当前政体」
-- （UI 侧的 GetCurrentGovernment 在这边是 nil），所以事件参数是唯一的信息来源。
-- 记完再跑名额沿变检测，这样「切到政治哲学 -> 都会名额 +1 -> 弹通知」同回合完成。
function RRW.OnGovernmentChanged(playerId, governmentId)
    RRW.RecordGovernmentTier(playerId, governmentId);
    RRW.RefreshQuotaWatch(playerId);
end

-- ===========================================================================
-- 暴露给 UI（ExposedMembers.RRW，只读查询）
-- ===========================================================================
-- CanPromote 是 spec §4.4 要求的「城市按钮与总览面板共用的同一个判定函数」。
-- T4 直接用这里的，**不要在 UI 侧另写一份名额计算** —— 两处迟早会漂移。
--
-- 给 T4 的用法提示：
--   跨 context 调用时优先用 **CanPromoteById(playerId, cityId)**，参数是两个数字，
--   没有任何对象跨 VM 的问题。CanPromote(city) 保留是因为任务书点名要它，
--   在 UI 侧传 UI.GetHeadSelectedCity() 的返回值也能跑（函数体只用到
--   city:GetOwner / GetBuildings():HasBuilding / GetProperty 这几个两边都有的方法），
--   但两个数字的版本更稳。
--   拿到 (false, reasonTag) 时把按钮置灰并用 Locale.Lookup(reasonTag) 当 tooltip；
--   拿到 (false, nil) 说明这座城根本不归罗马，按钮应整个隐藏。
-- ===========================================================================
-- Initialize
-- ===========================================================================
-- 注册顺序在本文件内是有意义的：Events.CityProductionChanged 上的区域进度加成
-- 必须先于 T3 的水渠 FinishProgress（见文件头的跨任务依赖说明）。
-- 区域增减时立刻重算「3 区域翻倍」，不必等到下个回合。
-- Events.DistrictAddedToMap(playerId, districtId, cityId, x, y, districtType, percentComplete)
-- Events.DistrictRemovedFromMap(playerId, districtId, cityId, x, y, districtType)
-- 两个都是原版事件（HD 的 RegionalYields.lua 的 Initialize 里就挂着这两个）。
function RRW.OnDistrictChanged(playerId, districtId, cityId, x, y, districtType, percentComplete)
    if not RRW.IsRome(playerId) then return; end
    local city = CityManager.GetCity(playerId, cityId);
    if city == nil then return; end
    RRW.RefreshMunicipiumDoubling(city);
end

-- 0.4.0 实机（12-20）：区域在「放下」时触发 DistrictAddedToMap，**建成**时不触发；
-- 只靠回合开始刷新的话，建成那一回合翻倍没有跟上。建成走 CityProductionCompleted
-- （HD 的 Gameplay/Buildings.lua、Boosts.lua 在 gameplay context 里也挂这个事件）。
-- 任何产品完成都重算一次本城，开销只是一座城，不按 orderType 过滤。
-- Events.CityProductionCompleted(playerId, cityId, orderType, objectId, cancelled)
function RRW.OnCityProductionCompleted_Ranks(playerId, cityId, orderType, objectId, cancelled)
    if cancelled then return; end
    if not RRW.IsRome(playerId) then return; end
    local city = CityManager.GetCity(playerId, cityId);
    if city == nil then return; end
    RRW.RefreshMunicipiumDoubling(city);
end

function RRW.InitializeRanks()
    Events.CityAddedToMap.Add(RRW.OnCityAddedToMap);
    Events.CityProductionChanged.Add(RRW.OnCityProductionChanged);
    Events.GovernmentChanged.Add(RRW.OnGovernmentChanged);
    Events.DistrictAddedToMap.Add(RRW.OnDistrictChanged);
    Events.DistrictRemovedFromMap.Add(RRW.OnDistrictChanged);
    Events.CityProductionCompleted.Add(RRW.OnCityProductionCompleted_Ranks);

    GameEvents.PlayerTurnStarted.Add(RRW.OnPlayerTurnStarted);
    GameEvents.OnPlayerTurnEnded.Add(RRW.OnPlayerTurnEnded);
end
RRW.InitializeRanks();

-- ===========================================================================
-- T3：UD 水渠 —— 建造水渠 / 浴场时立即完成
-- ===========================================================================
-- 移植自 Horse/Gameplay/CivilizationTraits.lua:4011-4035（RomeAqueductProductionChanged），
-- 把 HD 的 CivilizationHasTrait 换成自研的 RRW.IsRome。
-- spec §7.1：保留水渠现有全部效果，只新增「可立即建造完成」。
--
-- **注册顺序是硬依赖，不是风格问题。** 本段必须在上面
-- RRW.InitializeRanks() 里那条 Events.CityProductionChanged.Add(RRW.OnCityProductionChanged)
-- （自治市的区域进度加成）**之后**注册。Civ6 按 Add 的先后依次回调：
--   先加那个百分比（内部 min(cost*pct/100, cost-progress)，不溢出）再 FinishProgress()
--   一发补满，不浪费锤；反过来的话 FinishProgress() 先把区域做完，那一发就打在
--   下一个建造项目上了 —— 那是 bug，不是「浪费锤」。
-- 因为本段位于 InitializeRanks() 调用点之后的文件尾部，顺序天然正确。

-- 罗马的「立即完成」区域白名单。
--   DISTRICT_BATH     浴场 = 罗马的替代水渠，正常情况下走的就是这一条
--   DISTRICT_AQUEDUCT 原版水渠。罗马平时造不到，但别的 mod 有可能关掉 UD 替换，
--                     一并收进来，与 Horse 原实现保持一致。
RRW.INSTANT_FINISH_DISTRICTS = {
    ['DISTRICT_AQUEDUCT'] = true,
    ['DISTRICT_BATH']     = true,
};

function RRW.OnCityProductionChanged_InstantAqueduct(playerId, cityId, productionId, objectId)
    if not RRW.IsRome(playerId) then return; end

    local player = Players[playerId];
    if player == nil then return; end

    local city = player:GetCities():FindID(cityId);
    if city == nil then return; end

    -- kind: 0 建筑 / 1 区域 / 2 单位 / 3 项目
    local kind, _, info = RRW.GetCurrentlyBuilding(city);
    if kind ~= 1 or info == nil then return; end

    if not RRW.INSTANT_FINISH_DISTRICTS[info.DistrictType] then return; end

    print("RRW: 水渠立即完成 —— 城市=" .. tostring(city:GetName())
          .. ", 区域=" .. tostring(info.DistrictType));

    -- 纯原版 API。FinishProgress() 会再次触发 CityProductionChanged，
    -- 但那时 CurrentlyBuilding() 已经换成了下一个项目（或 nil），
    -- 上面的 kind / 白名单判断会直接 return，不会递归。
    city:GetBuildQueue():FinishProgress();
    -- 浴场当场建成：自治市翻倍立刻按新的区域数重算（不确定 FinishProgress 会不会再发
    -- CityProductionCompleted，这里直接调，幂等）。
    RRW.RefreshMunicipiumDoubling(city);
end

-- 这一行必须在区域进度钩子注册之后 —— 见上面的注册顺序说明。
Events.CityProductionChanged.Add(RRW.OnCityProductionChanged_InstantAqueduct);

print("RRW: 水渠立即完成 已挂载（T3）");

print("RRW: RRW_Ranks.lua loaded");
