-- ===========================================================================
-- 罗马重做：罗马共同体 —— 启动栏图标（逻辑）
-- 归属任务：T4（UI 三处），spec §4.4(2)「必做」。
-- 注册：只进 <Files>，不进 <AddUserInterfaces>（引擎按同名自动配对 .xml）。
--
-- 照抄源：mayaRework 的 UI/Additions/GreatPeopleMRLCPopup_Button.lua 的 AttachLaunchButton()。
--
-- 本文件负责三件事：
--   1) 把按钮实例挂进 /InGame/LaunchBar/ButtonStack，并按玛雅那套重算启动栏宽度；
--   2) [ICON_New] 角标 —— 名额没用完就一直挂着（spec §4.4(2)：这是主要防呆手段，
--      比通知可靠，通知会被玩家划掉）；
--   3) 点击 -> LuaEvents.RRW_TogglePanel()，由 RomeRank_Panel.lua 监听。
--
-- **通知不在这里发。** spec §4.4(3) 的示例把发送函数放在启动栏文件里，但本 mod 的
-- 名额沿变检测在 Gameplay 侧（RRW_Ranks.lua 的 SendQuotaNotification，挂在回合开始的
-- RefreshQuotaWatch 上），那里才拿得到权威的名额与 RRW_LAST_*_QUOTA 两个玩家 property。
-- T4 在数据侧只补 Database/Notifications.sql 的 Types + Notifications 两行。
-- 在 UI 侧再发一遍会重复弹。
-- ===========================================================================

include("RRW_UI_Utils");

-- ---------------------------------------------------------------------------
-- 状态
-- ---------------------------------------------------------------------------
local m_LaunchButtonInstance = {};
local m_LaunchButtonLocked   = false;   -- 只挂一次的守卫（照抄玛雅）
local m_AlertDirty           = false;   -- 角标待重算（晋升请求是异步的，见下）

-- ---------------------------------------------------------------------------
-- 角标
-- ---------------------------------------------------------------------------
-- 玛雅的逻辑是 points > points_used 就显示。我们的等价物是
-- 「特许市或都会还有剩余名额」，由 RRW_UI.HasFreeQuota 统一判定（读 Gameplay 侧名额）。
function RRW_RefreshLaunchAlert()
    if not m_LaunchButtonLocked then return; end

    local alert = m_LaunchButtonInstance.RRW_RankLaunchAlert;
    if alert == nil then return; end

    local playerId = RRW_UI.GetLocalPlayerId();
    if playerId < 0 or not RRW_UI.IsPlayerRome(playerId) then
        alert:SetHide(true);
        return;
    end

    alert:SetHide(not RRW_UI.HasFreeQuota(playerId));
end

-- 晋升请求是异步的：点完这一帧 Gameplay 还没处理，名额已用量要等
-- GameCoreEventPublishComplete 之后才准。用一个脏位去抖，避免每批事件都跨 VM 重算一遍名额。
function RRW_MarkAlertDirty()
    m_AlertDirty = true;
end

function RRW_OnGameCoreEventPublishComplete()
    if not m_AlertDirty then return; end
    m_AlertDirty = false;
    RRW_RefreshLaunchAlert();
end

-- ---------------------------------------------------------------------------
-- 点击
-- ---------------------------------------------------------------------------
function RRW_ToggleRankPanel()
    LuaEvents.RRW_TogglePanel();
    -- 角标不在点击时清掉：名额没用掉就应该继续挂着（spec §4.4(2)）。
    -- 玛雅那边点一下就 SetHide(true) 是因为它的点数是「看过即知」，我们的语义不同。
    RRW_RefreshLaunchAlert();
end

-- ---------------------------------------------------------------------------
-- 挂载
-- ---------------------------------------------------------------------------
-- 路径已核：Base/Assets/UI/LaunchBar.xml
--   <Stack ID="ButtonStack" .../> / <Grid ID="LaunchBacking" .../> / <Image ID="LaunchBackingTile" .../>
function RRW_AttachLaunchButton()
    local buttonStack = ContextPtr:LookUpControl("/InGame/LaunchBar/ButtonStack");
    if buttonStack == nil then
        print("RRW: 找不到 /InGame/LaunchBar/ButtonStack，启动栏按钮本次不挂");
        return false;
    end

    ContextPtr:BuildInstanceForControl("RRW_RankLaunchItem", m_LaunchButtonInstance, buttonStack);

    local button = m_LaunchButtonInstance.RRW_RankLaunchButton;
    if button == nil then
        print("RRW: BuildInstanceForControl 没建出 RRW_RankLaunchButton，启动栏按钮放弃");
        return false;
    end

    button:RegisterCallback(Mouse.eLClick, RRW_ToggleRankPanel);
    button:RegisterCallback(Mouse.eMouseEnter, function()
        UI.PlaySound("Main_Menu_Mouse_Over");
    end);
    -- tooltip 用 UA 名（「罗马共同体」/ Orbis Romanus），这是面板自己的名字，
    -- 没有为此新造文本。
    button:SetToolTipString(Locale.Lookup('LOC_TRAIT_CIVILIZATION_ALL_ROADS_TO_ROME_NAME'));

    -- 图标不染色：ICON_RRW_LAUNCHBAR 是全彩图（金桂冠 + 象牙 R），
    -- 颜色已在贴图里。spec §4.4(3) 说的 SetColorByName 染色是针对灰度图的方案。
    -- 若将来换成灰度图，在这里加一行：
    --   m_LaunchButtonInstance.RRW_RankLaunchIcon:SetColor(RRW_UI.Color(150, 92, 205, 255));

    -- 重算启动栏宽度。四行照抄玛雅，数字（+116 / -20）也照抄。
    buttonStack:CalculateSize();

    local backing = ContextPtr:LookUpControl("/InGame/LaunchBar/LaunchBacking");
    if backing ~= nil then
        backing:SetSizeX(buttonStack:GetSizeX() + 116);
    end

    local backingTile = ContextPtr:LookUpControl("/InGame/LaunchBar/LaunchBackingTile");
    if backingTile ~= nil then
        backingTile:SetSizeX(buttonStack:GetSizeX() - 20);
    end

    LuaEvents.LaunchBar_Resize(buttonStack:GetSizeX());
    return true;
end

-- 挂载时机与守卫照抄玛雅：只在本地玩家是真人**且确实是罗马**时挂；
-- m_LaunchButtonLocked 保证只挂一次；成功后把自己从 LocalPlayerTurnBegin 摘掉。
function RRW_LaunchButtonSetup()
    if m_LaunchButtonLocked then
        Events.LocalPlayerTurnBegin.Remove(RRW_LaunchButtonSetup);
        return;
    end

    local playerId = RRW_UI.GetLocalPlayerId();
    if playerId < 0 then return; end

    local player = Players[playerId];
    if player == nil or not player:IsHuman() then return; end

    if not RRW_UI.IsPlayerRome(playerId) then return; end

    if RRW_AttachLaunchButton() then
        m_LaunchButtonLocked = true;
        Events.LocalPlayerTurnBegin.Remove(RRW_LaunchButtonSetup);
        RRW_RefreshLaunchAlert();
    end
end

-- ===========================================================================
-- Initialize
-- ===========================================================================
function Initialize()
    RRW_LaunchButtonSetup();
    Events.LocalPlayerTurnBegin.Add(RRW_LaunchButtonSetup);

    -- 角标刷新时机：名额来自「城市总数」与「政体层级」，已用量来自城市等级。
    Events.LocalPlayerTurnBegin.Add(RRW_RefreshLaunchAlert);
    Events.CityAddedToMap.Add(RRW_RefreshLaunchAlert);
    Events.CityRemovedFromMap.Add(RRW_RefreshLaunchAlert);
    Events.GovernmentChanged.Add(RRW_RefreshLaunchAlert);
    Events.GameCoreEventPublishComplete.Add(RRW_OnGameCoreEventPublishComplete);

    -- 任意一处晋升完成后（城市按钮或面板）都要重算角标，但要等 Gameplay 处理完，
    -- 所以这里只置脏位。
    LuaEvents.RRW_RankChanged.Add(RRW_MarkAlertDirty);
end
Events.LoadGameViewStateDone.Add(Initialize);

print("RRW: RomeRank_LaunchButton.lua loaded");
