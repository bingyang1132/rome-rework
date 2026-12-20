-- ===========================================================================
-- 罗马重做：罗马共同体 —— 城市面板晋升按钮（逻辑）
-- 归属任务：T4（UI 三处），spec §4.4(1)「必做」。
-- 注册：只进 <Files>，不进 <AddUserInterfaces>（引擎按同名自动配对 .xml）。
--
-- 照抄源：Bavaria 的 UI/Custom/Festival_Celebration_Button.lua
--         （标准独立 mod 写法：ChangeParent 到 /InGame/CityPanel/ActionStack，零 HD 依赖）。
--
-- 纪律：
--   * 城市一律用 UI.GetHeadSelectedCity() 拿到的**对象**，后续只用 city:GetOwner() /
--     city:GetID()，**全程不碰城市名**（spec §4.4，玩家改名不能让链接错城）。
--   * 启用状态一律走 RRW_UI.CanPromote()，**与总览面板共用同一个判定函数**。
--     这里不写任何名额计算。
--   * (false, nil) = 这座城不归罗马 -> 整个 Stack 隐藏；
--     (false, tag) = 名额不足 / 已满级 -> 灰显 + 把原因写进 tooltip。
--   * 晋升音效在 RRW_UI.RequestPromote() 里播（UI.PlaySound 是 UI context API）。
--     晋升后的紫色浮动文字由 Gameplay 侧负责，本文件不重复弹。
-- ===========================================================================

include("RRW_UI_Utils");

-- ---------------------------------------------------------------------------
-- 状态
-- ---------------------------------------------------------------------------
local m_ButtonAttached  = false;   -- ChangeParent 只做一次
local m_PendingRefresh  = false;   -- 点击之后等 GameCore 处理完再刷新

-- 灰显时的透明度，与 Bavaria / 原版行动按钮一致。
local ALPHA_DISABLED = 0.4;
local ALPHA_ENABLED  = 1.0;

-- ---------------------------------------------------------------------------
-- 刷新
-- ---------------------------------------------------------------------------
function RRW_CityRankButtonReset()
    -- 控件可能还没建好（读档早期），一律先守。
    if Controls == nil or Controls.RRW_CityRankButtonStack == nil
       or Controls.RRW_CityRankButton == nil then
        return;
    end

    local stack  = Controls.RRW_CityRankButtonStack;
    local button = Controls.RRW_CityRankButton;

    -- 本地玩家不是罗马（或不是真人）时这个按钮根本不该存在。
    if not RRW_UI.IsLocalPlayerRome() then
        stack:SetHide(true);
        return;
    end

    local city = UI.GetHeadSelectedCity();
    if city == nil then
        stack:SetHide(true);
        return;
    end

    -- 观察别人的城市（看海 / 多人）时不给按钮。
    if city:GetOwner() ~= RRW_UI.GetLocalPlayerId() then
        stack:SetHide(true);
        return;
    end

    local canPromote, reasonTag = RRW_UI.CanPromote(city);

    -- (false, nil)：不归罗马 / 桥没就绪 —— 整个隐藏，不显示灰按钮。
    if (not canPromote) and reasonTag == nil then
        stack:SetHide(true);
        return;
    end

    stack:SetHide(false);

    local quotas = RRW_UI.GetQuotas(city:GetOwner());
    button:SetDisabled(not canPromote);
    button:SetAlpha(canPromote and ALPHA_ENABLED or ALPHA_DISABLED);
    button:SetToolTipString(RRW_UI.BuildPromoteTooltip(city, canPromote, reasonTag, quotas));
end

-- ---------------------------------------------------------------------------
-- 点击
-- ---------------------------------------------------------------------------
function RRW_CityRankButtonClick()
    local city = UI.GetHeadSelectedCity();
    if city == nil then return; end

    if not RRW_UI.RequestPromote(city) then
        return;
    end

    -- 请求是异步的：这一帧 Gameplay 还没处理完，先把按钮压住，
    -- 等 GameCoreEventPublishComplete 再按真实状态刷新，避免连点两次。
    if Controls ~= nil and Controls.RRW_CityRankButton ~= nil then
        Controls.RRW_CityRankButton:SetDisabled(true);
        Controls.RRW_CityRankButton:SetAlpha(ALPHA_DISABLED);
    end
    m_PendingRefresh = true;

    -- 面板如果开着，让它一起跟着刷新。
    if LuaEvents ~= nil and LuaEvents.RRW_RankChanged ~= nil then
        LuaEvents.RRW_RankChanged();
    end
end

-- ---------------------------------------------------------------------------
-- 挂载
-- ---------------------------------------------------------------------------
-- 挂到原版城市面板的行动按钮栏。路径已核：
--   Base/Assets/UI/Panels/CityPanel.xml 里 <Stack ID="ActionStack" .../>。
function RRW_AttachCityRankButton()
    if m_ButtonAttached then
        RRW_CityRankButtonReset();
        return;
    end

    if Controls == nil or Controls.RRW_CityRankButtonStack == nil
       or Controls.RRW_CityRankButton == nil then
        return;
    end

    local actionStack = ContextPtr:LookUpControl("/InGame/CityPanel/ActionStack");
    if actionStack == nil then
        -- 城市面板还没建好。下一次刷新事件会再来一次。
        return;
    end

    Controls.RRW_CityRankButtonStack:ChangeParent(actionStack);
    Controls.RRW_CityRankButton:RegisterCallback(Mouse.eLClick, RRW_CityRankButtonClick);
    Controls.RRW_CityRankButton:RegisterCallback(Mouse.eMouseEnter, function()
        UI.PlaySound("Main_Menu_Mouse_Over");
    end);

    m_ButtonAttached = true;
    RRW_CityRankButtonReset();
end

-- ---------------------------------------------------------------------------
-- 事件
-- ---------------------------------------------------------------------------
function RRW_OnCitySelectionChanged(ownerId, cityId, i, j, k, isSelected)
    if ownerId == RRW_UI.GetLocalPlayerId() and isSelected then
        RRW_CityRankButtonReset();
    end
end

-- 晋升请求是异步的。GameCoreEventPublishComplete 在 Gameplay 侧这一批事件
-- 全部处理完之后触发，是 UI 侧「等结果」的标准落点（原版多处如此用）。
function RRW_OnGameCoreEventPublishComplete()
    if not m_PendingRefresh then return; end
    m_PendingRefresh = false;
    RRW_CityRankButtonReset();
end

-- ===========================================================================
-- Initialize
-- ===========================================================================
function Initialize()
    -- 挂载时机：与 Bavaria 一致，视图就绪后挂一次；后面每次刷新都会再补一次挂载尝试。
    Events.LoadGameViewStateDone.Add(RRW_AttachCityRankButton);

    Events.CitySelectionChanged.Add(RRW_OnCitySelectionChanged);
    Events.LocalPlayerChanged.Add(RRW_AttachCityRankButton);

    -- 名额是「城市总数 / 政体层级」的派生量，所以这些事件都会改变按钮状态。
    Events.CityAddedToMap.Add(RRW_CityRankButtonReset);
    Events.CityRemovedFromMap.Add(RRW_CityRankButtonReset);
    Events.GovernmentChanged.Add(RRW_CityRankButtonReset);
    Events.LocalPlayerTurnBegin.Add(RRW_CityRankButtonReset);
    Events.CityProductionChanged.Add(RRW_CityRankButtonReset);
    Events.CityProductionCompleted.Add(RRW_CityRankButtonReset);

    Events.GameCoreEventPublishComplete.Add(RRW_OnGameCoreEventPublishComplete);

    -- 面板里点晋升之后，城市按钮也要跟着变（共用判定函数，状态必须同步）。
    if LuaEvents.RRW_RankChanged ~= nil then
        LuaEvents.RRW_RankChanged.Add(function()
            m_PendingRefresh = true;
        end);
    end
end
Initialize();

print("RRW: CityButton_RomeRank.lua loaded");
