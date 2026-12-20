-- ===========================================================================
-- 罗马重做：罗马共同体 —— 罗马法颁布弹窗（UI context，0.3.0）
-- 配套 RRW_LegesPopup.xml，注册在 <AddUserInterfaces> Context=InGame。
--
-- 入口（两个都打开同一个弹窗）：
--   1) 右侧通知栏：Events.NotificationActivated(playerId, notificationId, activatedByUser)，
--      按通知类型 NOTIFICATION_ROME_LAW_AVAILABLE 的 hash 认出来（写法照原版 HistoricMoments.lua：
--      NotificationManager.Find + GetType + GetValue）。通知不阻塞结束回合、不自动消失，
--      颁布之后由本文件 Dismiss 掉。
--   2) 总览面板的五块铜表格：LuaEvents.RRW_OpenLegesPopup(stage)。
--
-- 三种模式：
--   enact  该阶已开放、未颁布：两张卡可选，「颁布」把选择交给 Gameplay
--          （UI.RequestPlayerOperation(..., EXECUTE_SCRIPT, { OnStart = 'RRW_EnactLaw', Stage, Slot, CityId })）
--   seat   该阶已颁布、系数座空着：只显示已颁布那张卡 + 候选都会，「指定」发 RRW_DesignateSeat
--   view   已颁布（没有待办）或未开放：只读；未开放时副标题写开放条件
-- 写操作只有上面两条通道，UI 不改任何游戏状态。
-- ===========================================================================

include("InstanceManager");
include("RRW_UI_Utils");

local NOTIFICATION_TYPE = 'NOTIFICATION_ROME_LAW_AVAILABLE';
local NOTIFICATION_HASH = (DB ~= nil and DB.MakeHash ~= nil) and DB.MakeHash(NOTIFICATION_TYPE) or nil;

local m_SeatIM     = InstanceManager:new("RRWLegesSeatInstance", "RRWLegesSeatButton", Controls.RRWLegesSeatStack);
local m_Stage      = nil;
local m_Mode       = 'view';
local m_Slot       = nil;     -- 选中的法律（1 / 2）
local m_SeatCity   = -1;      -- 选中的系数座城市 id
local m_SeatInsts  = {};

local L = Locale.Lookup;

local function Card(k, name)
    return Controls['RRWLegesCard' .. k .. name];
end

-- ---------------------------------------------------------------------------
-- 系数座列表
-- ---------------------------------------------------------------------------
local function RefreshSeatList(playerId, law)
    m_SeatIM:ResetInstances();
    m_SeatInsts = {};
    local show = law ~= nil and (law.SeatCount or 0) > 0 and (m_Mode == 'enact' or m_Mode == 'seat');
    Controls.RRWLegesSeatArea:SetHide(not show);
    if not show then return; end

    local empty = (m_Mode == 'seat') and RRW_UI.CountEmptySeats(playerId, law.Stage) or law.SeatCount;
    Controls.RRWLegesSeatTitle:SetText(L('LOC_RRW_LEGES_SEAT_TITLE', L(law.NameTag), empty));

    local candidates = RRW_UI.GetSeatCandidates(playerId);
    Controls.RRWLegesSeatEmpty:SetText(L('LOC_RRW_LEGES_SEAT_NONE'));
    Controls.RRWLegesSeatEmpty:SetHide(#candidates > 0);
    for _, city in ipairs(candidates) do
        local cityId = city:GetID();
        local inst = m_SeatIM:GetInstance();
        m_SeatInsts[cityId] = inst;
        inst.RRWLegesSeatName:SetText(L(city:GetName()) .. '  [ICON_Citizen]' .. tostring(city:GetPopulation()));
        inst.RRWLegesSeatButton:SetSelected(cityId == m_SeatCity);
        inst.RRWLegesSeatButton:RegisterCallback(Mouse.eLClick, function()
            m_SeatCity = (m_SeatCity == cityId) and -1 or cityId;
            for id, other in pairs(m_SeatInsts) do
                other.RRWLegesSeatButton:SetSelected(id == m_SeatCity);
            end
            if m_Mode == 'seat' then
                Controls.RRWLegesConfirm:SetDisabled(m_SeatCity < 0);
            end
        end);
    end
    Controls.RRWLegesSeatStack:CalculateSize();
    Controls.RRWLegesSeatScroll:CalculateInternalSize();
end

-- ---------------------------------------------------------------------------
-- 卡片
-- ---------------------------------------------------------------------------
local function FillCard(k, law, enactedType)
    local container = Controls['RRWLegesCard' .. k];
    if law == nil then
        container:SetHide(true);
        return;
    end
    container:SetHide(false);
    Card(k, 'Pic'):SetIcon(law.Icon);
    Card(k, 'PicNote'):SetHide(true);      -- 配图已是正式图，原来的「（占位图）」小字不再显示
    Card(k, 'Name'):SetText(L(law.NameTag));
    Card(k, 'Latin'):SetText(L(law.LatinTag) .. ' · ' .. L(law.YearTag));
    Card(k, 'Effect'):SetText(L(law.EffectTag));
    Card(k, 'Rule'):SetText(L(law.RuleTag));
    Card(k, 'History'):SetText(L(law.HistoryTag));
    Card(k, 'Stack'):CalculateSize();

    local state = '';
    if enactedType == law.LawType then
        state = L('LOC_RRW_LEGES_CARD_ENACTED');
    elseif enactedType ~= nil then
        state = L('LOC_RRW_LEGES_CARD_NOT_CHOSEN');
    end
    Card(k, 'State'):SetText(state);
    Card(k, 'Button'):SetSelected(m_Slot == law.Slot);
    Card(k, 'Button'):SetDisabled(m_Mode ~= 'enact');

    local alpha = (enactedType ~= nil and enactedType ~= law.LawType) and 0.45 or 1.0;
    container:SetAlpha(alpha);
end

local function Refresh()
    local playerId = RRW_UI.GetLocalPlayerId();
    if playerId < 0 or m_Stage == nil then return; end
    local stageRow = RRW_UI.LawStages[m_Stage];
    local laws = RRW_UI.LawsByStage[m_Stage] or {};
    if stageRow == nil then return; end

    local enactedType = RRW_UI.GetEnactedLaw(playerId, m_Stage);
    local tablet = RRW_UI.GetLawTabletState(playerId, m_Stage);
    if enactedType == nil and RRW_UI.IsLawStageOpen(playerId, m_Stage) then
        m_Mode = 'enact';
    elseif tablet == 'seat' then
        m_Mode = 'seat';
    else
        m_Mode = 'view';
    end
    if enactedType ~= nil then
        m_Slot = RRW_UI.Laws[enactedType] and RRW_UI.Laws[enactedType].Slot or nil;
    end

    Controls.RRWLegesTitle:SetText(L('LOC_RRW_LEGES_POPUP_TITLE'));
    local sub = L(stageRow.NameTag) .. ' · ' .. L(stageRow.LatinTag);
    if m_Mode == 'enact' then
        sub = sub .. '[NEWLINE]' .. L('LOC_RRW_LEGES_POPUP_CHOOSE');
    elseif enactedType == nil then
        sub = sub .. '[NEWLINE]' .. L('LOC_RRW_LEGES_STATE_LOCKED', L(stageRow.ConditionTag));
    end
    Controls.RRWLegesStage:SetText(sub);

    FillCard(1, laws[1], enactedType);
    FillCard(2, laws[2], enactedType);

    local selected = m_Slot and laws[m_Slot] or nil;
    RefreshSeatList(playerId, selected);

    if m_Mode == 'enact' then
        Controls.RRWLegesConfirm:SetHide(false);
        Controls.RRWLegesConfirm:SetText(L('LOC_RRW_LEGES_BUTTON_ENACT'));
        Controls.RRWLegesConfirm:SetDisabled(m_Slot == nil);
        Controls.RRWLegesLater:SetText(L('LOC_RRW_LEGES_BUTTON_LATER'));
    elseif m_Mode == 'seat' then
        Controls.RRWLegesConfirm:SetHide(false);
        Controls.RRWLegesConfirm:SetText(L('LOC_RRW_LEGES_BUTTON_DESIGNATE'));
        Controls.RRWLegesConfirm:SetDisabled(m_SeatCity < 0);
        Controls.RRWLegesLater:SetText(L('LOC_RRW_LEGES_BUTTON_CLOSE'));
    else
        Controls.RRWLegesConfirm:SetHide(true);
        Controls.RRWLegesLater:SetText(L('LOC_RRW_LEGES_BUTTON_CLOSE'));
    end
end

-- ---------------------------------------------------------------------------
-- 开 / 关（与着力点弹窗同款：走原版模态弹窗队列，压住总览面板）
-- ---------------------------------------------------------------------------
local function Close()
    if UIManager ~= nil and UIManager.DequeuePopup ~= nil then
        UIManager:DequeuePopup(ContextPtr);
    end
    ContextPtr:SetHide(true);
    Controls.RRWLegesPanel:SetHide(true);
    if UI ~= nil and UI.PlaySound ~= nil then
        UI.PlaySound("Tech_Tray_Slide_Closed");
    end
end

local function Open(stage)
    local playerId = RRW_UI.GetLocalPlayerId();
    if playerId < 0 or not RRW_UI.IsPlayerRome(playerId) then return; end
    if stage == nil then
        -- 通知没带阶号时：最早一个已开放、未颁布的阶。
        for s = 0, RRW_UI.LAW_STAGE_COUNT - 1 do
            if RRW_UI.IsLawStageOpen(playerId, s) and RRW_UI.GetEnactedLaw(playerId, s) == nil then
                stage = s;
                break;
            end
        end
    end
    if stage == nil or RRW_UI.LawStages[stage] == nil then return; end

    m_Stage, m_Slot, m_SeatCity = stage, nil, -1;
    Refresh();

    ContextPtr:SetHide(false);
    Controls.RRWLegesPanel:SetHide(false);
    if UIManager ~= nil and UIManager.QueuePopup ~= nil then
        UIManager:QueuePopup(ContextPtr, PopupPriority.High);
    end
    if UI ~= nil and UI.PlaySound ~= nil then
        UI.PlaySound("Tech_Tray_Slide_Open");
    end
end

-- 颁布之后把这一阶的通知撤掉（Gameplay 侧随后会发下一阶的那一条）。
local function DismissLawNotifications(playerId, stage)
    if NOTIFICATION_HASH == nil or NotificationManager == nil
       or NotificationManager.FindType == nil or NotificationManager.Dismiss == nil then
        return;
    end
    pcall(function()
        local ids = NotificationManager.FindType(NOTIFICATION_HASH, playerId);
        if ids == nil then return; end
        for _, id in ipairs(ids) do
            local n = NotificationManager.Find(playerId, id);
            local s = (n ~= nil and n.GetValue ~= nil) and n:GetValue('RRW_LawStage') or nil;
            if s == nil or s == stage then
                NotificationManager.Dismiss(playerId, id);
            end
        end
    end);
end

local function OnConfirm()
    local playerId = RRW_UI.GetLocalPlayerId();
    if playerId < 0 or m_Stage == nil then return; end

    if m_Mode == 'enact' and m_Slot ~= nil then
        local law = RRW_UI.LawsByStage[m_Stage][m_Slot];
        UI.RequestPlayerOperation(playerId, PlayerOperations.EXECUTE_SCRIPT, {
            OnStart = RRW_UI.ENACT_SCRIPT,
            Stage   = m_Stage,
            Slot    = m_Slot,
            CityId  = m_SeatCity,
        });
        DismissLawNotifications(playerId, m_Stage);
        if UI.PlaySound ~= nil then UI.PlaySound("Confirm_Dedication"); end
        LuaEvents.RRW_LegesChanged();
        Close();
        -- 百年祭敕令：紧接着选着力点（true = 不等 pending，颁布请求还没被 Gameplay 处理）。
        if law ~= nil and law.LawType == RRW_UI.LAW_SAECULARES then
            LuaEvents.RRW_OpenLawCommemoration(true);
        end
    elseif m_Mode == 'seat' and m_SeatCity >= 0 then
        UI.RequestPlayerOperation(playerId, PlayerOperations.EXECUTE_SCRIPT, {
            OnStart = RRW_UI.SEAT_SCRIPT,
            Stage   = m_Stage,
            CityId  = m_SeatCity,
        });
        if UI.PlaySound ~= nil then UI.PlaySound("Confirm_Dedication"); end
        LuaEvents.RRW_LegesChanged();
        Close();
    end
end

local function OnCardClicked(slot)
    if m_Mode ~= 'enact' then return; end
    m_Slot = (m_Slot == slot) and nil or slot;
    m_SeatCity = -1;
    Refresh();
end

-- ---------------------------------------------------------------------------
-- 事件
-- ---------------------------------------------------------------------------
local function OnNotificationActivated(playerId, notificationId, activatedByUser)
    if NOTIFICATION_HASH == nil or playerId ~= Game.GetLocalPlayer() then return; end
    if NotificationManager == nil or NotificationManager.Find == nil then return; end
    local n = NotificationManager.Find(playerId, notificationId);
    if n == nil or n:GetType() ~= NOTIFICATION_HASH then return; end
    Open(n:GetValue('RRW_LawStage'));
end

local function OnOpenRequested(stage)
    Open(stage);
end

local function OnInputHandler(pInputStruct)
    if pInputStruct:GetMessageType() == KeyEvents.KeyUp and pInputStruct:GetKey() == Keys.VK_ESCAPE then
        Close();
        return true;
    end
    return true;   -- 模态：开着的时候吃掉全部输入
end

local function Initialize()
    ContextPtr:SetHide(true);
    Controls.RRWLegesPanel:SetHide(true);
    ContextPtr:SetInputHandler(OnInputHandler, true);

    Controls.RRWLegesCloseButton:RegisterCallback(Mouse.eLClick, Close);
    Controls.RRWLegesLater:RegisterCallback(Mouse.eLClick, Close);
    -- 「在百科中查看」：先按原路关掉弹窗（出模态队列），再开百科的本阶页面。
    Controls.RRWLegesPediaLabel:SetText(L('LOC_RRW_PEDIA_LINK'));
    Controls.RRWLegesPedia:RegisterCallback(Mouse.eLClick, function()
        local stage = m_Stage;
        Close();
        RRW_UI.OpenPedia(RRW_UI.GetPediaLawPage(stage));
    end);
    Controls.RRWLegesConfirm:RegisterCallback(Mouse.eLClick, OnConfirm);
    Controls.RRWLegesCard1Button:RegisterCallback(Mouse.eLClick, function() OnCardClicked(1); end);
    Controls.RRWLegesCard2Button:RegisterCallback(Mouse.eLClick, function() OnCardClicked(2); end);

    Events.NotificationActivated.Add(OnNotificationActivated);
    LuaEvents.RRW_OpenLegesPopup.Add(OnOpenRequested);

    print("RRW: RRW_LegesPopup.lua loaded");
end
Initialize();
