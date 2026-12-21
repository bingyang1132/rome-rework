-- ===========================================================================
-- 罗马重做：罗马共同体 —— UI 侧公共工具库
-- 归属任务：T4（UI 三处）。
-- 加载位置：<ImportFiles>（LoadOrder 1）+ <Files>。被各 UI context 用 include() 取用：
--     include("RRW_UI_Utils");
--
-- 纪律（localization-plan §2 / 任务书「硬性纪律」）：
--   1. UI context **改不了游戏状态**。本文件里唯一的写操作是
--      RRW_UI.RequestPromote()，它走 UI.RequestPlayerOperation + EXECUTE_SCRIPT。
--   2. 不引用任何 HD 符号。ExposedMembers.DLHD.Utils 一概不用。
--   3. 「能否晋升」只有一个判定源：Gameplay 侧的 ExposedMembers.RRW.CanPromoteById。
--      **城市按钮与总览面板都必须调 RRW_UI.CanPromote()**，不要在任何 UI 文件里
--      另写一份名额计算（spec §4.4，两处否则会漂移出不一致的启用状态）。
--   4. 城市一律用对象 / (playerId, cityId)，**不碰城市名做标识**
--      （城市名只用于显示；玩家改名不能让链接错城，spec §4.4）。
--
-- 跨 context 调用一律用 **ById 版本**（两个数字，不让对象跨 VM），
-- 并且全部包 pcall —— Gameplay 侧没加载 / 成员缺失时 UI 要静默降级，不能炸。
-- ===========================================================================

RRW_UI = RRW_UI or {};

-- ---------------------------------------------------------------------------
-- 常量（与 Gameplay/RRW_GP_Utils.lua 一一对应，**不要单方面改**）
-- ---------------------------------------------------------------------------
RRW_UI.RANK_NONE       = 0;
RRW_UI.RANK_MUNICIPIUM = 1;
RRW_UI.RANK_COLONIA    = 2;
RRW_UI.RANK_METROPOLIS = 3;
RRW_UI.RANK_URBS       = 4;

RRW_UI.CITY_RANK_TAG = 'RRW_CITY_RANK';
RRW_UI.TRAIT_ROME    = 'TRAIT_CIVILIZATION_ALL_ROADS_TO_ROME';

-- 晋升动作的硬契约（Gameplay/RRW_Ranks.lua 的 GameEvents.RRW_PromoteCity）。
RRW_UI.PROMOTE_SCRIPT = 'RRW_PromoteCity';

-- 晋升音效。spec §4.4(4)：不是军事音，是「确认一个不可撤回的内政选择」。
-- T1 在 Gameplay 侧也放了一次带守卫的调用，但 UI.PlaySound 是 UI context API，
-- 那条路多数环境不执行 —— **这里才是主路径**。
RRW_UI.PROMOTE_SOUND = 'Confirm_Dedication';

-- LuaEvent 名（启动栏按钮 -> 总览面板）。两个文件共用，写在这里避免拼错。
RRW_UI.EVENT_TOGGLE_PANEL = 'RRW_TogglePanel';

-- ---------------------------------------------------------------------------
-- 颜色
-- ---------------------------------------------------------------------------
-- 设计方定的调色盘只保留三个角色，外加暗灰蓝做「未开放」与背景层次：
--   罗马紫  = 已拥有 / 系统身份
--   金色    = 描边 / 标题装饰 / 授予感
--   蓝白高亮 = 可晋升 / 悬停 / 可点击
-- 三个角色以外不要再引入第四种色相，否则「状态自解释」立刻失效。
--
-- UI.GetColorValueFromHexLiteral 吃的是 0xAABBGGRR（见 Base/Assets/UI/Colors.lua）。
-- 四元组形式记 (r, g, b, a)，打包在 RRW_UI.Color() 里做，避免手写 ABGR 记错顺序。
RRW_UI.C_PURPLE        = {  98,  48, 152, 255 };   -- 罗马紫：已拥有
RRW_UI.C_PURPLE_DEEP   = {  54,  24,  88, 235 };   -- Urbs 整行更深的底色
RRW_UI.C_GOLD          = { 226, 186, 108, 255 };   -- 金：描边 / 授予感 / ✓
RRW_UI.C_GOLD_DIM      = { 150, 120,  70, 170 };   -- 金（低对比度）：装饰线、脚注
RRW_UI.C_BLUE          = {  24,  58, 100, 255 };   -- 蓝白：深底变体
RRW_UI.C_BLUE_EDGE     = { 126, 200, 255, 255 };   -- 蓝白：亮调变体
RRW_UI.C_SLATE         = {  21,  29,  45, 235 };   -- 暗灰蓝：未开放 / 背景层次
RRW_UI.C_SLATE_EDGE    = {  44,  56,  76, 255 };   -- 暗灰蓝：几乎看不见的描边
RRW_UI.C_ROW_BG        = {   6,  11,  22, 185 };   -- 普通行底
RRW_UI.C_TRANSPARENT   = {   0,   0,   0,   0 };

-- --- 轨道块专用染色（Textures/RRW_Track.dds） --------------------------------
-- T5 第二批交付的轨道块是一张**白色大理石白模**，引擎按 `控件色 × 贴图` 相乘出图。
-- 这意味着染色值的语义和上面那些「实心 Box 的填充色」**不是一回事**：
--   Box 填充色：写多深就是多深；
--   白模染色值：就是成品在高光处的颜色 —— 写 C_BLUE(24,58,100) 这种「深底色」
--               会把整块压成近黑，读不出「蓝白高亮」。
-- 所以三态各起一个常量，取值在上面四个色彩角色（紫 / 金 / 蓝白 / 暗灰蓝）之内，
-- 但亮度按「乘在白模上」重新标定过。**不要直接拿 C_BLUE / C_SLATE 来染轨道。**
RRW_UI.C_TRACK_OWNED   = {  98,  48, 152, 255 };   -- 已拥有：罗马紫（= C_PURPLE，白模上正好是实心紫大理石）
RRW_UI.C_TRACK_NEXT    = { 150, 212, 255, 255 };   -- 可晋升：蓝白高亮（C_BLUE_EDGE 再提一档亮度，整块发亮）
RRW_UI.C_TRACK_LOCKED  = {  58,  74,  98, 130 };   -- 未开放：暗灰蓝 + 压低 alpha（保留轮廓，读得出「这里有一格」）

-- 旧名保留为别名：CityButton / LaunchButton 将来若引用不至于炸。
RRW_UI.COLOR_COVERED      = RRW_UI.C_PURPLE;
RRW_UI.COLOR_COVERED_EDGE = RRW_UI.C_GOLD;
RRW_UI.COLOR_NEXT         = RRW_UI.C_BLUE;
RRW_UI.COLOR_NEXT_EDGE    = RRW_UI.C_BLUE_EDGE;
RRW_UI.COLOR_BLOCKED      = RRW_UI.C_SLATE;
RRW_UI.COLOR_LOCKED       = RRW_UI.C_SLATE;
RRW_UI.COLOR_TRANSPARENT  = RRW_UI.C_TRANSPARENT;

-- ---------------------------------------------------------------------------
-- 行内四格 / 图例色块的三种状态
-- ---------------------------------------------------------------------------
-- 三态与底部图例三条一一对应。美术只有一张：RRW_Track.dds 的白模，三态只差染色。
--   owned    已拥有   罗马紫大理石 + 中央压一枚金色 ✓
--   next     可晋升   蓝白高亮，整块发亮
--   locked   未开放   暗灰蓝 + 低 alpha 的幽灵块
-- 「下一级但名额不足」归进 locked：图例只有三条，多一种颜色就读不出来了；
-- 缺的信息由 tooltip 与右列的状态字补。
--
-- **箭头浮雕怎么处理**（白模中央自带一个上箭头）：
--   next   —— 不叠任何字形。箭头浮雕本身就是「这一格能往上走」，
--             再叠一枚 [ICON_PressureUp] 是同一句话说两遍。
--   owned  —— 在箭头位置压一枚金色 [ICON_Checkmark]。
--             ✓ 盖住箭头，语义从「可以走」翻成「已经走过」，
--             顺带把「金」这个色彩角色带回轨道里（紫块本身没有金）。
--   locked —— 不叠 [ICON_Not]。整块已经压到低 alpha，箭头跟着变成幽灵；
--             再放一个禁止号，就变成「幽灵箭头 + 禁止号」两个符号在一格里打架。
--             「这一格是灰的」已经足够说明未开放，原因在 tooltip 里。
-- 净效果：一格里最多一个符号，而且只在它**改变**了浮雕原意的时候才出现。
RRW_UI.CELL_STATES = {
    owned  = { track = RRW_UI.C_TRACK_OWNED,  glyph = '[ICON_Checkmark]' },
    next   = { track = RRW_UI.C_TRACK_NEXT,   glyph = ''                 },
    locked = { track = RRW_UI.C_TRACK_LOCKED, glyph = ''                 },
};

function RRW_UI.GetCellState(name)
    return RRW_UI.CELL_STATES[name] or RRW_UI.CELL_STATES.locked;
end

-- 打包成引擎认的颜色值。拿不到 UI.GetColorValueFromHexLiteral 时返回 nil，
-- 调用点看到 nil 就跳过染色（控件保留 XML 里的默认色，不会炸）。
function RRW_UI.Color(r, g, b, a)
    if UI == nil or UI.GetColorValueFromHexLiteral == nil then return nil; end
    r = math.max(0, math.min(255, math.floor(r or 0)));
    g = math.max(0, math.min(255, math.floor(g or 0)));
    b = math.max(0, math.min(255, math.floor(b or 0)));
    a = math.max(0, math.min(255, math.floor(a == nil and 255 or a)));
    return UI.GetColorValueFromHexLiteral(a * 0x1000000 + b * 0x10000 + g * 0x100 + r);
end

-- 用上面那些四元组常量之一给控件染色。控件或颜色缺失时静默跳过。
function RRW_UI.SetColorTuple(control, tuple)
    if control == nil or control.SetColor == nil then return; end
    if tuple == nil then return; end
    local value = RRW_UI.Color(tuple[1], tuple[2], tuple[3], tuple[4]);
    if value == nil then return; end
    control:SetColor(value);
end

-- ---------------------------------------------------------------------------
-- 文本兜底
-- ---------------------------------------------------------------------------
-- Locale.Lookup 查不到某个 tag 时会把 tag 本身原样返回。这个函数在查不到时
-- 换成一份写死的兜底串，**tag 一旦落地就自动切过去，不需要再改 Lua**。
--
-- 现状：总览面板用到的那批 tag（LOC_ROME_RANK_PANEL_* 与 LOC_ROME_TIER_*_LATIN）
-- 已经全部落地到 Texts/Texts.sql 的 en_US + zh_Hans_CN 两侧，**兜底分支正常情况下
-- 已经走不到了**。保留它是为了两种非正常情况：
--   1) Texts 的 UpdateText 因 LoadOrder / criteria 没生效（实机上是静默失败）；
--   2) 将来有人新写一个 tag 而忘了同步 Texts.sql。
-- 这两种情况下界面会退化成兜底串，而不是满屏 LOC_ 裸 tag。
-- 中文兜底串在英文环境下会显中文 —— 这正是「兜底被触发了」的可见信号。
function RRW_UI.LocOr(tag, fallback)
    if tag == nil then return fallback or ""; end
    if Locale == nil or Locale.Lookup == nil then return fallback or tag; end
    local ok, text = pcall(Locale.Lookup, tag);
    if not ok or text == nil or text == "" or text == tag then
        return fallback or tag;
    end
    return text;
end

-- ---------------------------------------------------------------------------
-- 跨 context 桥：ExposedMembers.RRW
-- ---------------------------------------------------------------------------
-- 取一个暴露出来的函数。Gameplay 脚本还没跑完（读档早期）时会拿到 nil。
local function GetExposed(name)
    if ExposedMembers == nil then return nil; end
    local ns = ExposedMembers.RRW;
    if ns == nil then return nil; end
    local fn = ns[name];
    if type(fn) ~= 'function' then return nil; end
    return fn;
end

-- 调一个暴露出来的函数，最多三个入参、最多两个返回值。
-- 不用 table.pack/unpack：那两个在部分 Lua 版本上不在，显式写死更稳。
local function CallExposed(name, a, b, c, d)
    local fn = GetExposed(name);
    if fn == nil then return nil, nil; end
    local ok, r1, r2 = pcall(fn, a, b, c, d);
    if not ok then
        print("RRW: 调用 ExposedMembers.RRW." .. tostring(name) .. " 失败 —— " .. tostring(r1));
        return nil, nil;
    end
    return r1, r2;
end

RRW_UI.CallExposed = CallExposed;

-- Gameplay 侧是否已经就绪。UI 在它就绪之前应该把自己整个藏起来。
function RRW_UI.IsBridgeReady()
    return GetExposed('CanPromoteById') ~= nil;
end

-- ---------------------------------------------------------------------------
-- 等级定义表
-- ---------------------------------------------------------------------------
-- 单一事实来源是 Database/RRW_TableDefinations.sql 的 RRW_CityRanks。
-- UI context 能读 GameInfo 的自定义表（Bavaria 的面板就直接读 GameInfo.XHH_*），
-- 但读不到时给一份硬编码兜底 —— 兜底里的 tag 全部是 Texts/Texts.sql 已落地的，
-- **没有新造任何文本**。
local FALLBACK_RANKS = {
    [1] = { RankType = 'MUNICIPIUM', Level = 1, NameTag = 'LOC_ROME_TIER_MUNICIPIUM_NAME',
            DescriptionTag = 'LOC_ROME_TIER_MUNICIPIUM_DESCRIPTION', QuotaType = 'NONE'       },
    [2] = { RankType = 'COLONIA',    Level = 2, NameTag = 'LOC_ROME_TIER_COLONIA_NAME',
            DescriptionTag = 'LOC_ROME_TIER_COLONIA_DESCRIPTION',    QuotaType = 'COLONIA'    },
    [3] = { RankType = 'METROPOLIS', Level = 3, NameTag = 'LOC_ROME_TIER_METROPOLIS_NAME',
            DescriptionTag = 'LOC_ROME_TIER_METROPOLIS_DESCRIPTION', QuotaType = 'METROPOLIS' },
    [4] = { RankType = 'URBS',       Level = 4, NameTag = 'LOC_ROME_TIER_URBS_NAME',
            DescriptionTag = 'LOC_ROME_TIER_URBS_DESCRIPTION',       QuotaType = 'CAPITAL'    },
};

RRW_UI.RanksByLevel = {};
do
    local loaded = false;
    if GameInfo ~= nil and GameInfo.RRW_CityRanks ~= nil then
        local ok = pcall(function()
            for row in GameInfo.RRW_CityRanks() do
                if row.Level ~= nil then
                    RRW_UI.RanksByLevel[row.Level] = {
                        RankType       = row.RankType,
                        Level          = row.Level,
                        NameTag        = row.NameTag,
                        DescriptionTag = row.DescriptionTag,
                        QuotaType      = row.QuotaType,
                    };
                    loaded = true;
                end
            end
        end);
        if not ok then
            loaded = false;
        end
    end
    if not loaded then
        print("RRW: 警告 —— UI 侧读不到 GameInfo.RRW_CityRanks，改用硬编码等级定义兜底");
        for level, info in pairs(FALLBACK_RANKS) do
            RRW_UI.RanksByLevel[level] = info;
        end
    end
end

function RRW_UI.GetRankInfo(level)
    if level == nil then return nil; end
    return RRW_UI.RanksByLevel[level];
end

-- 等级名。拿不到定义时返回空串，绝不返回 nil（调用点都在做字符串拼接）。
function RRW_UI.GetRankName(level)
    local info = RRW_UI.GetRankInfo(level);
    if info == nil or info.NameTag == nil then return ""; end
    return Locale.Lookup(info.NameTag);
end

function RRW_UI.GetRankDescription(level)
    local info = RRW_UI.GetRankInfo(level);
    if info == nil or info.DescriptionTag == nil then return ""; end
    return Locale.Lookup(info.DescriptionTag);
end

-- 该级怎么拿到（名额规则），只进悬停提示。UA 已压成简版，规则在这里补全。
-- 罗马不列：它的描述本身以「仅限首都」开头。
-- 描述 tag 不能直接加这句 —— 等级建筑与自治市移动力能力也共用它。
RRW_UI.RANK_QUOTA_RULE_TAGS = {
    [1] = 'LOC_ROME_TIER_MUNICIPIUM_QUOTA_RULE',
    [2] = 'LOC_ROME_TIER_COLONIA_QUOTA_RULE',
    [3] = 'LOC_ROME_TIER_METROPOLIS_QUOTA_RULE',
};

function RRW_UI.GetRankQuotaRule(level)
    local tag = RRW_UI.RANK_QUOTA_RULE_TAGS[level];
    if tag == nil then return ""; end
    local text = Locale.Lookup(tag);
    if text == nil or text == tag then return ""; end
    return text;
end

-- 等级的拉丁文辅读名（设计方：中文主读、拉丁文辅读）。
-- tag 还没落地，先用写死的拉丁串兜底 —— 拉丁文不随语言变，兜底与正式文本等价。
RRW_UI.RANK_LATIN_TAGS = {
    [1] = { tag = 'LOC_ROME_TIER_MUNICIPIUM_LATIN', text = 'Municipium' },
    [2] = { tag = 'LOC_ROME_TIER_COLONIA_LATIN',    text = 'Colonia'    },
    [3] = { tag = 'LOC_ROME_TIER_METROPOLIS_LATIN', text = 'Metropolis' },
    [4] = { tag = 'LOC_ROME_TIER_URBS_LATIN',       text = 'Urbs'       },
};

function RRW_UI.GetRankLatin(level)
    local entry = RRW_UI.RANK_LATIN_TAGS[level];
    if entry == nil then return ""; end
    return RRW_UI.LocOr(entry.tag, entry.text);
end

-- ---------------------------------------------------------------------------
-- 文明判定
-- ---------------------------------------------------------------------------
-- 优先问 Gameplay（它还兼容 HD 的「占领城市窃取能力」）；
-- 桥没就绪时退回本地扫 GameInfo.CivilizationTraits，逻辑与 RRW.CivilizationHasTrait 同源。
function RRW_UI.IsPlayerRome(playerId)
    if playerId == nil or playerId < 0 then return false; end

    local fromGameplay = CallExposed('IsRome', playerId);
    if fromGameplay ~= nil then
        return fromGameplay == true;
    end

    local playerConfig = PlayerConfigurations and PlayerConfigurations[playerId] or nil;
    if playerConfig == nil then return false; end
    local civType = playerConfig:GetCivilizationTypeName();
    if civType == nil then return false; end

    if GameInfo == nil or GameInfo.CivilizationTraits == nil then return false; end
    for row in GameInfo.CivilizationTraits() do
        if row.CivilizationType == civType and row.TraitType == RRW_UI.TRAIT_ROME then
            return true;
        end
    end
    return false;
end

-- 城市徽记用的图标名。本 mod 没有per-city 的盾徽美术，退而用**城主的文明徽记**
-- （原版每个文明图集都声明了 30 档，所以调用点固定用 Size/IconSize = 30）。
-- 拿不到时返回 nil，调用点看到 nil 就把徽记藏起来。
function RRW_UI.GetCivIconForPlayer(playerId)
    if playerId == nil or playerId < 0 then return nil; end
    local playerConfig = PlayerConfigurations and PlayerConfigurations[playerId] or nil;
    if playerConfig == nil or playerConfig.GetCivilizationTypeName == nil then return nil; end
    local ok, civType = pcall(playerConfig.GetCivilizationTypeName, playerConfig);
    if not ok or civType == nil or civType == "" then return nil; end
    return "ICON_" .. civType;
end

function RRW_UI.GetLocalPlayerId()
    if Game == nil or Game.GetLocalPlayer == nil then return -1; end
    local id = Game.GetLocalPlayer();
    if id == nil then return -1; end
    return id;
end

function RRW_UI.IsLocalPlayerRome()
    local playerId = RRW_UI.GetLocalPlayerId();
    if playerId < 0 then return false; end
    local player = Players and Players[playerId] or nil;
    if player == nil then return false; end
    if player.IsHuman ~= nil and not player:IsHuman() then return false; end
    return RRW_UI.IsPlayerRome(playerId);
end

-- ---------------------------------------------------------------------------
-- 城市等级
-- ---------------------------------------------------------------------------
-- 权威来源是 Gameplay 侧的虚拟建筑；读不到时退回 city property（Gameplay 维护的副本）。
function RRW_UI.GetCityRank(city)
    if city == nil then return RRW_UI.RANK_NONE; end

    local fromGameplay = CallExposed('GetCityRankById', city:GetOwner(), city:GetID());
    if type(fromGameplay) == 'number' then return fromGameplay; end

    if city.GetProperty ~= nil then
        local prop = city:GetProperty(RRW_UI.CITY_RANK_TAG);
        if type(prop) == 'number' then return prop; end
    end
    return RRW_UI.RANK_NONE;
end

-- 下一级是几。已是都会 / 罗马时返回 nil（罗马只给首都，不手动晋升）。
-- 与 RRW.GetNextRankLevel 同语义；优先问 Gameplay 以免两边漂移。
--
-- 注意：契约里的 GetNextRankLevel 收的是**城市对象**，是本文件唯一一处跨 VM 传对象。
-- 失败一次就记下来，后面整局都走本地推导 —— 否则 20-30 座城 × 每次刷新会刷出一片
-- pcall 失败日志。本地推导与 Gameplay 侧逐行同构（rank<1 -> 1；rank>=3 -> nil；否则 +1）。
local m_NextLevelBridgeOk = true;

function RRW_UI.GetNextRankLevel(city)
    if city == nil then return nil; end

    if m_NextLevelBridgeOk then
        local fn = GetExposed('GetNextRankLevel');
        if fn ~= nil then
            local ok, level = pcall(fn, city);
            if ok and (level == nil or type(level) == 'number') then
                return level;
            end
            m_NextLevelBridgeOk = false;
            print("RRW: GetNextRankLevel 跨 context 传城市对象失败，本局改用 UI 侧本地推导");
        end
    end

    local rank = RRW_UI.GetCityRank(city);
    if rank < RRW_UI.RANK_MUNICIPIUM then return RRW_UI.RANK_MUNICIPIUM; end
    if rank >= RRW_UI.RANK_METROPOLIS then return nil; end
    return rank + 1;
end

-- ===========================================================================
-- RRW_UI.CanPromote(city) -> (canPromote, reasonTag)
-- ===========================================================================
-- **城市按钮与总览面板共用的唯一判定函数。** 它自己不算任何名额，
-- 只是把 Gameplay 侧的 CanPromoteById 原样转发（spec §4.4）。
--
-- 返回约定（与 Gameplay 侧完全一致）：
--   (true,  nil)                              可以晋升
--   (false, 'LOC_ROME_GRANT_RANK_NO_SLOTS')   名额不足   -> 灰显 + 原因
--   (false, 'LOC_ROME_GRANT_RANK_MAXED')      已是最高级 -> 灰显 + 原因
--   (false, nil)                              这座城不归罗马 / 桥没就绪 -> **整个隐藏按钮**
function RRW_UI.CanPromote(city)
    if city == nil then return false, nil; end
    local ok, reason = CallExposed('CanPromoteById', city:GetOwner(), city:GetID());
    if ok == nil then
        -- 桥没就绪。当作「不归罗马」处理，UI 把自己藏起来，不猜。
        return false, nil;
    end
    return ok == true, reason;
end

-- 便利版：直接给两个 id。面板里枚举城市时用得上。
function RRW_UI.CanPromoteById(playerId, cityId)
    if playerId == nil or cityId == nil then return false, nil; end
    local ok, reason = CallExposed('CanPromoteById', playerId, cityId);
    if ok == nil then return false, nil; end
    return ok == true, reason;
end

-- ---------------------------------------------------------------------------
-- 名额预算
-- ---------------------------------------------------------------------------
-- 返回 { colonia = { used, total }, metropolis = { used, total } }。
-- 全部来自 Gameplay 侧（GetRankQuota / GetRankQuotaUsed），
-- **UI 不自算名额** —— localization-plan 点名说两处迟早会漂移。
local function GetOneQuota(playerId, level)
    local total = CallExposed('GetRankQuota', playerId, level);
    local used  = CallExposed('GetRankQuotaUsed', playerId, level);

    -- 退路：老一层的直读函数（GP_Utils 也暴露了）。
    if type(total) ~= 'number' then
        if level == RRW_UI.RANK_COLONIA then
            total = CallExposed('GetColoniaQuota', playerId);
        elseif level == RRW_UI.RANK_METROPOLIS then
            total = CallExposed('GetMetropolisQuota', playerId);
        end
    end
    if type(used) ~= 'number' then
        used = CallExposed('CountCitiesAtLeast', playerId, level);
    end

    return {
        used  = (type(used)  == 'number') and used  or 0,
        total = (type(total) == 'number') and total or 0,
        known = (type(total) == 'number'),
    };
end

function RRW_UI.GetQuotas(playerId)
    if playerId == nil or playerId < 0 then
        return {
            colonia    = { used = 0, total = 0, known = false },
            metropolis = { used = 0, total = 0, known = false },
        };
    end
    return {
        colonia    = GetOneQuota(playerId, RRW_UI.RANK_COLONIA),
        metropolis = GetOneQuota(playerId, RRW_UI.RANK_METROPOLIS),
    };
end

-- 表头常驻的名额预算串，形如「特许市 4/6 · 都会 2/3」（spec §4.4(2)）。
-- 只由等级名 + 数字 + 分隔符拼出来，没有新文本。
function RRW_UI.GetQuotaSummaryText(playerId, quotas)
    quotas = quotas or RRW_UI.GetQuotas(playerId);
    local colonia = quotas.colonia;
    local metro   = quotas.metropolis;
    return RRW_UI.GetRankName(RRW_UI.RANK_COLONIA) .. " "
        .. tostring(colonia.used) .. "/" .. tostring(colonia.total)
        .. "  ·  "
        .. RRW_UI.GetRankName(RRW_UI.RANK_METROPOLIS) .. " "
        .. tostring(metro.used) .. "/" .. tostring(metro.total);
end

-- 某一级还有没有剩余名额。[ICON_New] 角标用它。
-- spec §4.4(2) 定的就是玛雅那套「points > points_used 就挂角标」，
-- 名额没用完角标一直在，比通知可靠（通知会被玩家划掉）。
function RRW_UI.HasFreeQuota(playerId)
    if playerId == nil or playerId < 0 then return false; end
    local q = RRW_UI.GetQuotas(playerId);
    if q.colonia.known and q.colonia.used < q.colonia.total then return true; end
    if q.metropolis.known and q.metropolis.used < q.metropolis.total then return true; end
    return false;
end

-- 某一级对应的名额表项（自治市无限、罗马只给首都，这两级返回 nil）。
function RRW_UI.GetQuotaFor(quotas, level)
    if quotas == nil then return nil; end
    if level == RRW_UI.RANK_COLONIA    then return quotas.colonia;    end
    if level == RRW_UI.RANK_METROPOLIS then return quotas.metropolis; end
    return nil;
end

-- ---------------------------------------------------------------------------
-- 城市枚举
-- ---------------------------------------------------------------------------
-- city:IsCapital() 只在 UI context 存在，且读档早期可能对象不完整，所以包一层。
local function IsCityCapital(city)
    if city == nil or city.IsCapital == nil then return false; end
    local ok, result = pcall(city.IsCapital, city);
    return ok and result == true;
end

-- 返回 { {city, rank, canPromote, reasonTag, nextLevel}, ... }，
-- **按等级降序分组**（罗马最上 -> 都会 -> 特许市 -> 自治市），同级按 cityId 稳定排序。
-- 全程用城市对象与 id，城市名只在显示时现取（spec §4.4）。
function RRW_UI.BuildCityRows(playerId)
    local rows = {};
    if playerId == nil or playerId < 0 then return rows; end

    local player = Players and Players[playerId] or nil;
    if player == nil or player.GetCities == nil then return rows; end

    local cities = player:GetCities();
    if cities == nil then return rows; end

    for _, city in cities:Members() do
        if city ~= nil then
            local canPromote, reasonTag = RRW_UI.CanPromote(city);
            table.insert(rows, {
                city       = city,
                cityId     = city:GetID(),
                rank       = RRW_UI.GetCityRank(city),
                nextLevel  = RRW_UI.GetNextRankLevel(city),
                canPromote = canPromote,
                reasonTag  = reasonTag,
                -- 首都判定。city:IsCapital() 是 **UI context 专有** API
                -- （localization-plan §10.2b 第 2 条：gameplay 侧用宫殿检测，两边不共用），
                -- 这里在 UI 侧，可以直接用；仍包 pcall 以防读档早期对象不完整。
                isCapital  = IsCityCapital(city),
            });
        end
    end

    table.sort(rows, function(a, b)
        if a.rank ~= b.rank then return a.rank > b.rank; end
        return a.cityId < b.cityId;
    end);

    return rows;
end

-- ---------------------------------------------------------------------------
-- 悬停提示
-- ---------------------------------------------------------------------------
-- 某一格的 tooltip：该级的效果与要求（spec §4.4(2)「悬停任意一格显示该级效果与要求」）。
-- state 取 'owned' / 'next' / 'locked'（与 RRW_UI.CELL_STATES、与底部图例三条一一对应）；
-- reasonTag 不为 nil 时追加原因（名额不足 / 已满级）。
-- city 不为 nil 时换成**单城动态版**：描述那一段替换成「这座城的这一级解锁了哪些、还差哪些」
-- （RRW_UI.GetRankProgress），其余段落不变。拿不到进度时退回静态描述。
function RRW_UI.BuildRankTooltip(level, state, reasonTag, quotas, city)
    local parts = {};
    -- 中文主读、拉丁辅读，与列头同一套排版。
    local name  = RRW_UI.GetRankName(level);
    local latin = RRW_UI.GetRankLatin(level);
    if name ~= "" and latin ~= "" then
        table.insert(parts, name .. "  ·  " .. latin);
    elseif name ~= "" then
        table.insert(parts, name);
    end

    local progress = (city ~= nil) and RRW_UI.GetRankProgress(city, level, state == 'owned') or nil;
    if progress ~= nil then
        for _, line in ipairs(progress.lines) do table.insert(parts, line); end
    else
        local desc = RRW_UI.GetRankDescription(level);
        if desc ~= "" then table.insert(parts, desc); end
    end

    local rule = RRW_UI.GetRankQuotaRule(level);
    if rule ~= "" then table.insert(parts, rule); end

    -- 名额要求：特许市 / 都会两级才有（自治市无限，罗马只给首都）。
    if quotas ~= nil then
        if level == RRW_UI.RANK_COLONIA and quotas.colonia.known then
            table.insert(parts, RRW_UI.GetRankName(RRW_UI.RANK_COLONIA) .. " "
                .. tostring(quotas.colonia.used) .. "/" .. tostring(quotas.colonia.total));
        elseif level == RRW_UI.RANK_METROPOLIS and quotas.metropolis.known then
            table.insert(parts, RRW_UI.GetRankName(RRW_UI.RANK_METROPOLIS) .. " "
                .. tostring(quotas.metropolis.used) .. "/" .. tostring(quotas.metropolis.total));
        end
    end

    if state == 'next' then
        table.insert(parts, Locale.Lookup('LOC_ROME_GRANT_RANK_BUTTON'));
    elseif reasonTag ~= nil then
        table.insert(parts, Locale.Lookup(reasonTag));
    end

    return table.concat(parts, "[NEWLINE]");
end

-- 城市按钮 / 面板晋升按钮的 tooltip。
function RRW_UI.BuildPromoteTooltip(city, canPromote, reasonTag, quotas)
    if not canPromote then
        if reasonTag ~= nil then
            return Locale.Lookup('LOC_ROME_GRANT_RANK_BUTTON') .. "[NEWLINE]"
                .. Locale.Lookup(reasonTag);
        end
        return Locale.Lookup('LOC_ROME_GRANT_RANK_BUTTON');
    end

    local nextLevel = RRW_UI.GetNextRankLevel(city);
    if nextLevel == nil then
        return Locale.Lookup('LOC_ROME_GRANT_RANK_BUTTON');
    end
    return Locale.Lookup('LOC_ROME_GRANT_RANK_BUTTON') .. "[NEWLINE]"
        .. RRW_UI.BuildRankTooltip(nextLevel, 'next', nil, quotas, city);
end

-- ---------------------------------------------------------------------------
-- 单城单级的特效进度（总览面板格子底部的金色分段条 + 动态悬停提示）
-- ---------------------------------------------------------------------------
-- 对称设计给了统一口径：前三级都是「授予即生效」+ 两个后续条件，固定 3 段；
-- 罗马是「商路系数」一行 + 五个颁布时刻（铜表 + 四阶，按**已颁布**计），5 段（0.3.0起取代原来的四个项目）。
--
-- 判据的来源，按「和真正的效果同源」排优先级：
--   自治市翻倍  —— 直接看 BUILDING_RRW_MUNI_DISTRICTS_3 在不在（修饰符就挂在它上面）；
--   区域计数    —— Gameplay 侧 RRW.CountDistrictsById（与翻倍用同一个计数函数）；
--   市政 / 人口 —— UI 侧直接问引擎（HasCivic / GetPopulation 两边同值）。
-- 条件判定**不看这座城是否已拥有这一级**：未拥有时照样算，
-- 这正是「可晋升」格子上暗金色预览（授予后立即亮几段）的数据来源。
local PROGRESS_CIVICS = {
    DEFENSIVE_TACTICS = 'CIVIC_DEFENSIVE_TACTICS',   -- HD 下显示名是「后勤补给」，CivicType 不变
    GUILDS            = 'CIVIC_GUILDS',
    CIVIL_SERVICE     = 'CIVIC_CIVIL_SERVICE',
};
local MUNI_DOUBLING_BUILDING = 'BUILDING_RRW_MUNI_DISTRICTS_3';
-- 晋升阶梯（罗马法）在特许市 / 都会的翻倍载体，与 Gameplay/RRW_GP_Utils.lua 的
-- RRW.SENIOR_COLONIA_BUILDING / SENIOR_METRO_BUILDING 同名。
local SENIOR_COLONIA_BUILDING = 'BUILDING_RRW_SENIOR_COLONIA';
local SENIOR_METRO_BUILDING   = 'BUILDING_RRW_SENIOR_METROPOLIS';
-- 晋升阶梯第二级（满 20 回合）的载体：公会返金翻倍 / 行政部门相邻加成本城无需市政。
local SENIOR_COLONIA_FULL_BUILDING = 'BUILDING_RRW_SENIOR_COLONIA_FULL';
local SENIOR_METRO_FULL_BUILDING   = 'BUILDING_RRW_SENIOR_METROPOLIS_FULL';
-- 罗马城每条商路给多少 %：问 Gameplay 的 RRW.GetRoutePctPerRoute（基础 3%，安东尼努斯敕令 4%，
-- 罗马和平翻倍）；桥没就绪时退回基础值。
local URBS_PCT_PER_ROUTE     = 3;     -- 兜底，与 Gameplay/RRW_GP_Utils.lua 的 ROUTE_PCT_BASE 一致

local function PlayerHasCivic(playerId, civicType)
    local info = GameInfo.Civics and GameInfo.Civics[civicType] or nil;
    local player = Players and Players[playerId] or nil;
    if info == nil or player == nil or player.GetCulture == nil then return false; end
    local culture = player:GetCulture();
    if culture == nil then return false; end
    local ok, has = pcall(culture.HasCivic, culture, info.Index);
    return ok and has == true;
end

local function CityHasBuilding(city, buildingType)
    local info = GameInfo.Buildings and GameInfo.Buildings[buildingType] or nil;
    if info == nil or city == nil or city.GetBuildings == nil then return false; end
    local buildings = city:GetBuildings();
    if buildings == nil then return false; end
    local ok, has = pcall(buildings.HasBuilding, buildings, info.Index);
    return ok and has == true;
end

local function Mark(met)
    return met and '[ICON_CheckSuccess] ' or '[ICON_CheckFail] ';
end

-- 授予即生效的那几条：已拥有打勾，未拥有用圆点（「授予后会有」，不是「缺条件」）。
local function BaseMark(owned)
    return owned and '[ICON_CheckSuccess] ' or '[ICON_Bullet] ';
end

-- 罗马法「晋升阶梯」第一级（0.3.1 起）：在本等级满 10 回合，翻倍要求降低一档
-- （自治市 3 -> 2 个区域、特许市 3 -> 2 个专业化区域、都会 10 -> 7 人口；0.3.x 是 8）。
-- 翻倍行本身显示「当前实际要求」（当前：x/2 或 x/3），这里只决定要不要在下面补一行说明：
--   不降档也已满足原要求          -> 不补
--   要求已降低（reduced）         -> 「颁布后在本等级满 10 回合，要求已降低一档」
--   未降低、已颁布、已在这一级上  -> 「在本等级再过 n 回合，要求降低一档」
--   未降低、已颁布、还没到这一级  -> 「获得本等级满 10 回合后，要求降低一档」
--   没颁布                        -> 不补（返回 nil，与颁布前完全一样）
-- reduced 由调用方给：特许市 / 都会看资历载体建筑（与 Database/Leges.sql 的效果同源），
-- 自治市看 Gameplay 的同一公式（RRW.GetSeniorityById，= RRW.IsCitySenior）。
local SENIORITY_TURNS_FALLBACK = 10;   -- 与 Gameplay/RRW_GP_Utils.lua 的 SENIORITY_TURNS 一致
local SENIORITY_TURNS_FULL_FALLBACK = 20;   -- 与 RRW.SENIORITY_TURNS_FULL 一致

-- 三级的翻倍要求：{ 原要求, 晋升阶梯降档后的要求 }。
-- 自治市优先读 Gameplay 的常量（RRW_Ranks.lua MUNI_DOUBLING_THRESHOLD / _SENIOR）；
-- 特许市 / 都会的数字写在 SQL 里（UA_Ranks.sql 的 RRW_REQ_CITY_HAS_3_SPECIALTY_DISTRICTS /
-- RRW_REQ_CITY_HAS_10_POPULATION，Leges.sql 的 RRW_REQ_CITY_HAS_2_SPECIALTY_DISTRICTS /
-- RRW_REQ_CITY_HAS_7_POPULATION），改那边要同步这里。
local function MuniThresholds()
    local base, senior = 3, 2;
    if ExposedMembers ~= nil and ExposedMembers.RRW ~= nil then
        if type(ExposedMembers.RRW.MUNI_DOUBLING_THRESHOLD) == 'number' then
            base = ExposedMembers.RRW.MUNI_DOUBLING_THRESHOLD;
        end
        if type(ExposedMembers.RRW.MUNI_DOUBLING_THRESHOLD_SENIOR) == 'number' then
            senior = ExposedMembers.RRW.MUNI_DOUBLING_THRESHOLD_SENIOR;
        end
    end
    return base, senior;
end
local COLONIA_SPECIALTY_BASE, COLONIA_SPECIALTY_SENIOR = 3, 2;
local METRO_POP_BASE,         METRO_POP_SENIOR         = 10, 7;

local function SeniorTurns()
    if ExposedMembers ~= nil and ExposedMembers.RRW ~= nil
       and type(ExposedMembers.RRW.SENIORITY_TURNS) == 'number' then
        return ExposedMembers.RRW.SENIORITY_TURNS;
    end
    return SENIORITY_TURNS_FALLBACK;
end

-- 本城在 level 上的第一级资历是否已满（与 RRW.IsCitySenior 同一公式）。
local function SeniorReached(playerId, cityId, level)
    local enacted, turnsLeft = CallExposed('GetSeniorityById', playerId, cityId, level, SeniorTurns());
    return enacted == true and turnsLeft == 0;
end

local function SeniorityNote(playerId, cityId, level, baseMet, reduced)
    if baseMet then return nil; end
    local turns = SeniorTurns();
    local L = Locale.Lookup;
    if reduced then
        return '    ' .. L('LOC_RRW_LEGES_SENIOR_MET', turns);
    end
    local enacted, turnsLeft = CallExposed('GetSeniorityById', playerId, cityId, level, turns);
    if enacted ~= true then return nil; end
    if type(turnsLeft) == 'number' then
        -- 资历已满但载体还没补上（回合开始时才刷新）：按「再 1 回合」报，不写 0。
        return '    ' .. L('LOC_RRW_LEGES_SENIOR_WAIT', math.max(turnsLeft, 1));
    end
    return '    ' .. L('LOC_RRW_LEGES_SENIOR_LATER', turns);
end

-- 晋升阶梯第二级：三级的「市政解锁」那一格 = 「玩家有市政」或「本城在本等级满 20 回合」。
-- 与 SeniorityNote 同一套写法：
--   因资历而亮（玩家没有这个市政）  -> 「已由晋升阶梯解锁：在本等级满 20 回合，本城无需该市政」
--   没亮、已颁布、已在这一级上      -> 「再 n 回合后本城也无需该市政」
--   没亮、已颁布、还没到这一级      -> 「获得本等级满 20 回合后本城也无需该市政」
--   没颁布 / 玩家已有市政            -> 不补
local function FullTurns()
    if ExposedMembers ~= nil and ExposedMembers.RRW ~= nil
       and type(ExposedMembers.RRW.SENIORITY_TURNS_FULL) == 'number' then
        return ExposedMembers.RRW.SENIORITY_TURNS_FULL;
    end
    return SENIORITY_TURNS_FULL_FALLBACK;
end

-- 本城在 level 上的第二级资历是否已满（自治市没有载体建筑，用这个；与 RRW.IsCitySeniorFull 同一公式）。
local function SeniorFullReached(playerId, cityId, level)
    local enacted, turnsLeft = CallExposed('GetSeniorityById', playerId, cityId, level, FullTurns());
    return enacted == true and turnsLeft == 0;
end

local function SeniorityFullNote(playerId, cityId, level, civicMet, lit)
    if civicMet then return nil; end
    local L = Locale.Lookup;
    local turns = FullTurns();
    if lit then
        return '    ' .. L('LOC_RRW_LEGES_SENIOR_FULL_MET', turns);
    end
    local enacted, turnsLeft = CallExposed('GetSeniorityById', playerId, cityId, level, turns);
    if enacted ~= true then return nil; end
    if type(turnsLeft) == 'number' then
        return '    ' .. L('LOC_RRW_LEGES_SENIOR_FULL_WAIT', math.max(turnsLeft, 1));
    end
    return '    ' .. L('LOC_RRW_LEGES_SENIOR_FULL_LATER', turns);
end

-- 往 lines 末尾追加一行（nil 不追加）。
local function AppendLine(lines, line)
    if line ~= nil then table.insert(lines, line); end
    return lines;
end

-- 返回 { total = 段数, lit = 已满足段数（含授予即生效那一段）, lines = {提示行...} }，
-- 拿不到数据（例如非首都的罗马格）返回 nil，调用方退回静态版。
function RRW_UI.GetRankProgress(city, level, owned)
    if city == nil or level == nil then return nil; end
    local playerId = city:GetOwner();
    local cityId   = city:GetID();
    local L = Locale.Lookup;

    -- 三级的翻倍行都有「晋升阶梯」分支（罗马法，资历满 10 回合翻倍要求降低一档）：
    -- 翻倍行写当前实际要求（降档后是 2 / 2 / 8），✓ 跟着效果载体走；
    -- 要求是资历降下来的，就在下面补一行说明。
    if level == RRW_UI.RANK_MUNICIPIUM then
        -- 计数不含市中心（12-19 玩家决定），口径与 RRW.CountCompletedDistricts 相同。
        local districts = CallExposed('CountDistrictsById', playerId, cityId) or 0;
        local base, senior = MuniThresholds();
        local reduced = SeniorReached(playerId, cityId, RRW_UI.RANK_MUNICIPIUM);
        local need    = reduced and senior or base;
        local doubled = CityHasBuilding(city, MUNI_DOUBLING_BUILDING);
        local moveCivic = PlayerHasCivic(playerId, PROGRESS_CIVICS.DEFENSIVE_TACTICS);
        -- 移动力没有载体建筑，Gameplay 侧按 RRW.IsCitySeniorFull 直接判，这里用同一公式。
        local move    = moveCivic or SeniorFullReached(playerId, cityId, RRW_UI.RANK_MUNICIPIUM);
        local lines = {
            BaseMark(owned) .. L('LOC_ROME_PROG_MUNI_DISTRICT'),
            BaseMark(owned) .. L('LOC_ROME_PROG_MUNI_YIELD', doubled and '0.8' or '0.4'),
            Mark(doubled)   .. L('LOC_ROME_PROG_MUNI_DOUBLE', math.min(districts, need), need),
        };
        AppendLine(lines, SeniorityNote(playerId, cityId, RRW_UI.RANK_MUNICIPIUM, districts >= base, reduced));
        table.insert(lines, Mark(move) .. L('LOC_ROME_PROG_MUNI_MOVE'));
        AppendLine(lines, SeniorityFullNote(playerId, cityId, RRW_UI.RANK_MUNICIPIUM, moveCivic, move));
        return {
            total = 3,
            lit   = 1 + (doubled and 1 or 0) + (move and 1 or 0),
            lines = lines,
        };
    end

    if level == RRW_UI.RANK_COLONIA then
        local _, specialty = CallExposed('CountDistrictsById', playerId, cityId);
        specialty = specialty or 0;
        -- 晋升阶梯的载体（Database/Leges.sql §3.2：3 个专业化区域 或（载体建筑 且 2 个））。
        local reduced = CityHasBuilding(city, SENIOR_COLONIA_BUILDING);
        local need    = reduced and COLONIA_SPECIALTY_SENIOR or COLONIA_SPECIALTY_BASE;
        local doubled = specialty >= need;
        local guildsCivic = PlayerHasCivic(playerId, PROGRESS_CIVICS.GUILDS);
        -- 晋升阶梯第二级的载体（Database/Leges.sql §3.5：公会 或 本城有 _FULL 建筑）。
        local guilds  = guildsCivic or CityHasBuilding(city, SENIOR_COLONIA_FULL_BUILDING);
        local pct = 25 * (doubled and 2 or 1) * (guilds and 2 or 1);
        local lines = {
            BaseMark(owned) .. L('LOC_ROME_PROG_COLONIA_TRADE'),
            BaseMark(owned) .. L('LOC_ROME_PROG_COLONIA_REFUND', pct),
            Mark(doubled)   .. L('LOC_ROME_PROG_COLONIA_DOUBLE', math.min(specialty, need), need),
        };
        AppendLine(lines, SeniorityNote(playerId, cityId, RRW_UI.RANK_COLONIA,
                                        specialty >= COLONIA_SPECIALTY_BASE, reduced));
        table.insert(lines, Mark(guilds) .. L('LOC_ROME_PROG_COLONIA_GUILDS'));
        AppendLine(lines, SeniorityFullNote(playerId, cityId, RRW_UI.RANK_COLONIA, guildsCivic, guilds));
        return {
            total = 3,
            lit   = 1 + (doubled and 1 or 0) + (guilds and 1 or 0),
            lines = lines,
        };
    end

    if level == RRW_UI.RANK_METROPOLIS then
        local pop = (city.GetPopulation ~= nil) and (city:GetPopulation() or 0) or 0;
        -- 晋升阶梯的载体：专家翻倍授予的一份 7 人口版挂在它上面（Database/Leges.sql §3.3）。
        local reduced = CityHasBuilding(city, SENIOR_METRO_BUILDING);
        local need    = reduced and METRO_POP_SENIOR or METRO_POP_BASE;
        local doubled = pop >= need;
        local adjCivic = PlayerHasCivic(playerId, PROGRESS_CIVICS.CIVIL_SERVICE);
        -- 晋升阶梯第二级的载体（Database/Leges.sql §3.5：行政部门 或 本城有 _FULL 建筑）。
        local adj = adjCivic or CityHasBuilding(city, SENIOR_METRO_FULL_BUILDING);
        local lines = {
            BaseMark(owned) .. L('LOC_ROME_PROG_METRO_SLOT'),
            BaseMark(owned) .. L('LOC_ROME_PROG_METRO_EXPERT', doubled and 2 or 1),
            Mark(doubled)   .. L('LOC_ROME_PROG_METRO_DOUBLE', math.min(pop, need), need),
        };
        AppendLine(lines, SeniorityNote(playerId, cityId, RRW_UI.RANK_METROPOLIS,
                                        pop >= METRO_POP_BASE, reduced));
        table.insert(lines, Mark(adj) .. L('LOC_ROME_PROG_METRO_ADJ'));
        AppendLine(lines, SeniorityFullNote(playerId, cityId, RRW_UI.RANK_METROPOLIS, adjCivic, adj));
        return {
            total = 3,
            lit   = 1 + (doubled and 1 or 0) + (adj and 1 or 0),
            lines = lines,
        };
    end

    if level == RRW_UI.RANK_URBS then
        -- 罗马只属于首都；其它城市的第四格退回静态版（「仅限首都」）。
        if not IsCityCapital(city) then return nil; end
        local routes = CallExposed('UI_CountIncomingDomesticRoutes', playerId, cityId) or 0;
        local per = CallExposed('GetRoutePctPerRoute', playerId, true);
        if type(per) ~= 'number' then per = URBS_PCT_PER_ROUTE; end
        -- 罗马格的分段条 = 五个颁布时刻（0.3.0起，取代原来的四个项目）：已颁布的亮。
        local lines = {
            BaseMark(owned) .. L('LOC_ROME_PROG_URBS_TRADE', routes, routes * per, per),
            L('LOC_RRW_LEGES_PROG_TITLE'),
        };
        local lit = 0;
        for stage = 0, RRW_UI.LAW_STAGE_COUNT - 1 do
            local stageRow = RRW_UI.LawStages[stage];
            local lawType = RRW_UI.GetEnactedLaw(playerId, stage);
            local law = lawType and RRW_UI.Laws[lawType] or nil;
            if law ~= nil then
                lit = lit + 1;
                table.insert(lines, Mark(true) .. L('LOC_RRW_LEGES_PROG_LINE', L(stageRow.NameTag), L(law.NameTag)));
            elseif stageRow ~= nil then
                local stateTag = RRW_UI.IsLawStageOpen(playerId, stage) and 'LOC_RRW_LEGES_STATE_OPEN'
                                 or stageRow.ConditionTag;
                table.insert(lines, Mark(false) .. L('LOC_RRW_LEGES_PROG_LINE', L(stageRow.NameTag), L(stateTag)));
            end
        end
        return { total = RRW_UI.LAW_STAGE_COUNT, lit = lit, lines = lines };
    end

    return nil;
end

-- ---------------------------------------------------------------------------
-- 晋升请求（UI -> Gameplay 的唯一通道）
-- ---------------------------------------------------------------------------
-- 事件名 'RRW_PromoteCity' 与参数名 'CityId' 是与 T1 的硬契约，不要改。
-- Gameplay 侧会自己再跑一遍 CanPromote，所以这里的判定只是防手滑，不是权威。
-- 返回 true 表示请求已发出（不代表晋升一定成功）。
function RRW_UI.RequestPromote(city)
    if city == nil then return false; end

    local localPlayerId = RRW_UI.GetLocalPlayerId();
    if localPlayerId < 0 then return false; end
    if city:GetOwner() ~= localPlayerId then return false; end

    local canPromote = RRW_UI.CanPromote(city);
    if not canPromote then return false; end

    if UI == nil or UI.RequestPlayerOperation == nil then return false; end
    if PlayerOperations == nil or PlayerOperations.EXECUTE_SCRIPT == nil then return false; end

    UI.RequestPlayerOperation(localPlayerId, PlayerOperations.EXECUTE_SCRIPT, {
        CityId  = city:GetID(),
        OnStart = RRW_UI.PROMOTE_SCRIPT,
    });

    -- spec §4.4(4)：音效在 UI 侧播。浮动文字由 Gameplay 侧的 ShowPromoteText 负责，
    -- **这里不要重复弹**。
    if UI.PlaySound ~= nil then
        UI.PlaySound(RRW_UI.PROMOTE_SOUND);
    end

    return true;
end


-- ---------------------------------------------------------------------------
-- 罗马法（Leges V1，0.3.0）：只读查询
-- ---------------------------------------------------------------------------
-- 数据：Database/Leges.sql（RRW_LawStages / RRW_Laws）。状态：Gameplay/RRW_Leges.lua 写的玩家 property
--   RRW_LAW_STAGE_<n> = LawType / RRW_LAW_STAGE_OPEN_<n> = 1 / RRW_LAW_SEAT_<n>_<k> = cityId
--   RRW_LAW_SAEC_PENDING = 1
-- 这些名字是跨文件契约，改一边必须改另一边。UI 只读；写操作走
-- UI.RequestPlayerOperation(..., EXECUTE_SCRIPT, { OnStart = 'RRW_EnactLaw' / 'RRW_DesignateSeat' /
-- 'RRW_LawCommemoration' })，见 UI/Custom/RRW_LegesPopup.lua 与 RRW_LegesCommemoration.lua。
-- （0.2.x 这里是四个罗马项目的完成状态与门槛查询，随项目一起删除。）
RRW_UI.ENACT_SCRIPT      = 'RRW_EnactLaw';
RRW_UI.SEAT_SCRIPT       = 'RRW_DesignateSeat';
RRW_UI.COMMEM_SCRIPT     = 'RRW_LawCommemoration';
RRW_UI.LAW_SAECULARES    = 'RRW_LAW_LUDI_SAECULARES';

RRW_UI.LawStages   = {};
RRW_UI.Laws        = {};
RRW_UI.LawsByStage = {};
RRW_UI.LAW_STAGE_COUNT = 0;
if GameInfo ~= nil and GameInfo.RRW_LawStages ~= nil then
    for row in GameInfo.RRW_LawStages() do
        RRW_UI.LawStages[row.Stage] = row;
        if row.Stage + 1 > RRW_UI.LAW_STAGE_COUNT then RRW_UI.LAW_STAGE_COUNT = row.Stage + 1; end
    end
end
if GameInfo ~= nil and GameInfo.RRW_Laws ~= nil then
    for row in GameInfo.RRW_Laws() do
        RRW_UI.Laws[row.LawType] = row;
        RRW_UI.LawsByStage[row.Stage] = RRW_UI.LawsByStage[row.Stage] or {};
        RRW_UI.LawsByStage[row.Stage][row.Slot] = row;
    end
end

local function GetPlayerProp(playerId, tag)
    playerId = playerId or Game.GetLocalPlayer();
    if playerId == nil or playerId < 0 then return nil; end
    local player = Players[playerId];
    if player == nil or player.GetProperty == nil then return nil; end
    return player:GetProperty(tag);
end

-- 与 Gameplay/RRW_GP_Utils.lua 的 RRW.GetEnactedLaw 同一规则：记录的法律不属于这一阶
-- （0.3.x 存档，0.4.0 重排了各阶）时当作没颁布。
function RRW_UI.GetEnactedLaw(playerId, stage)
    local v = GetPlayerProp(playerId, 'RRW_LAW_STAGE_' .. stage);
    if type(v) ~= 'string' or v == '' then return nil; end
    local law = RRW_UI.Laws ~= nil and RRW_UI.Laws[v] or nil;
    if law == nil or law.Stage ~= stage then return nil; end
    return v;
end

function RRW_UI.IsLawStageOpen(playerId, stage)
    return (GetPlayerProp(playerId, 'RRW_LAW_STAGE_OPEN_' .. stage) or 0) == 1;
end

-- 百年祭敕令颁布了、但还没挑着力点（弹窗关掉了；候选固定是古典时代，晚选没有好处）。
function RRW_UI.IsLawCommemorationPending(playerId)
    return (GetPlayerProp(playerId, 'RRW_LAW_SAEC_PENDING') or 0) == 1;
end

-- 某阶系数座的城市 id 列表（空座不列）。
function RRW_UI.GetLawSeats(playerId, stage)
    local out = {};
    local lawType = RRW_UI.GetEnactedLaw(playerId, stage);
    local law = lawType and RRW_UI.Laws[lawType] or nil;
    if law == nil then return out, 0; end
    local n = law.SeatCount or 0;
    for k = 1, n do
        local v = GetPlayerProp(playerId, 'RRW_LAW_SEAT_' .. stage .. '_' .. k);
        if v ~= nil and v >= 0 then table.insert(out, v); end
    end
    return out, n;
end

function RRW_UI.CountEmptySeats(playerId, stage)
    local seats, n = RRW_UI.GetLawSeats(playerId, stage);
    return n - #seats;
end

-- 可以当系数座的城（Gameplay 侧 RRW.IsSeatCandidate 是唯一判定源）。返回城市对象列表。
function RRW_UI.GetSeatCandidates(playerId)
    local out = {};
    local player = Players[playerId];
    if player == nil then return out; end
    for _, city in player:GetCities():Members() do
        if CallExposed('IsSeatCandidate', playerId, city:GetID()) == true then
            table.insert(out, city);
        end
    end
    return out;
end

-- 一块铜表格的状态：
--   'enacted'  已颁布，没有待办
--   'seat'     已颁布，系数座有空且有候选（点开补选）
--   'commem'   已颁布百年祭敕令，着力点还没选（点开选择）
--   'open'     已开放，未颁布
--   'locked'   未开放
function RRW_UI.GetLawTabletState(playerId, stage)
    local lawType = RRW_UI.GetEnactedLaw(playerId, stage);
    if lawType ~= nil then
        if lawType == RRW_UI.LAW_SAECULARES and RRW_UI.IsLawCommemorationPending(playerId) then
            return 'commem';
        end
        if RRW_UI.CountEmptySeats(playerId, stage) > 0 and #RRW_UI.GetSeatCandidates(playerId) > 0 then
            return 'seat';
        end
        return 'enacted';
    end
    if RRW_UI.IsLawStageOpen(playerId, stage) then return 'open'; end
    return 'locked';
end

-- ===========================================================================
-- 百科跳转（页面在 Database/Civilopedia.sql，「历史时刻」分区的「罗马城市等级与罗马法」组）
-- ===========================================================================
-- 原版 CivilopediaSupport 的 OnOpenCivilopedia(term) 先按 PageId 精确匹配，
-- 所以直接传 PageId 就能落到那一页。调用方先关掉自己的面板 / 弹窗再调，
-- 免得两个都吃输入的界面叠在一起。
RRW_UI.PEDIA_OVERVIEW = 'RRW_PEDIA_OVERVIEW';
RRW_UI.PEDIA_RANK_PAGES = {
    [RRW_UI.RANK_MUNICIPIUM] = 'RRW_PEDIA_RANK_MUNICIPIUM',
    [RRW_UI.RANK_COLONIA]    = 'RRW_PEDIA_RANK_COLONIA',
    [RRW_UI.RANK_METROPOLIS] = 'RRW_PEDIA_RANK_METROPOLIS',
    [RRW_UI.RANK_URBS]       = 'RRW_PEDIA_RANK_URBS',
};

function RRW_UI.GetPediaLawPage(stage)
    if stage == nil then return RRW_UI.PEDIA_OVERVIEW; end
    return 'RRW_PEDIA_LEGES_' .. tostring(stage);
end

function RRW_UI.OpenPedia(pageId)
    if LuaEvents == nil or LuaEvents.OpenCivilopedia == nil then return; end
    LuaEvents.OpenCivilopedia(pageId or RRW_UI.PEDIA_OVERVIEW);
end

print("RRW: RRW_UI_Utils.lua loaded");
