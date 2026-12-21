-- ===========================================================================
-- 罗马重做：罗马共同体 —— 罗马法「百年祭敕令」的着力点选择弹窗（UI context）
-- 配套 RRW_LegesCommemoration.xml，注册在 <AddUserInterfaces> Context=InGame。
-- 0.3.0前叫 RRW_CommemorationPicker，属于已删除的「世纪祭典」项目；
-- 现在归到罗马法下面，由百年祭敕令复用。
--
--   * 列出古典时代的着力点（0.4.0 起固定为古典，不看当前时代），玩家挑一个，走
--     UI.RequestPlayerOperation(..., EXECUTE_SCRIPT, { OnStart = 'RRW_LawCommemoration' })
--     交给 Gameplay/RRW_Leges.lua 挂修饰符（RRW.GrantLawCommemoration）。
--   * 打开时机：颁布弹窗发出「颁布百年祭敕令」之后立刻打开（LuaEvents.RRW_OpenLawCommemoration(true)，
--     true = 不等 pending：颁布请求是异步的，这一帧 Gameplay 还没把 pending 写上）；
--     之后关掉也不丢 —— pending 一直留着，面板上百年祭敕令那块铜表格点开重开（参数 false，校验 pending）。
--   * 没有「每回合欠着就再弹一次」：那样会和原版时代转换的着力点弹窗叠在一起。
-- ===========================================================================

include("InstanceManager");

-- ---------------------------------------------------------------------------
-- 共享命名空间
-- ---------------------------------------------------------------------------
-- 与 RRW_Bridge.lua 同一张表。这里挂的东西 gameplay 侧隔着 ExposedMembers 调。
ExposedMembers.RRW = ExposedMembers.RRW or {};
local RRW = ExposedMembers.RRW;

-- ---------------------------------------------------------------------------
-- 常量
-- ---------------------------------------------------------------------------
-- 必须与 Gameplay/RRW_Leges.lua 完全一致。
local SAEC_PENDING_TAG     = 'RRW_LAW_SAEC_PENDING';
local SELECT_SCRIPT        = 'RRW_LawCommemoration';
-- 百年祭敕令只选这个时代的着力点（与 Gameplay/RRW_Leges.lua 的 LUDI_ERA_TYPE 一致）。
-- 时代固定，所以「先关掉、以后再选」不会换来别的候选。
local LUDI_ERA_TYPE        = 'ERA_CLASSICAL';

-- ---------------------------------------------------------------------------
-- 变量
-- ---------------------------------------------------------------------------
local m_ItemIM    = InstanceManager:new("RRWSaecItemInstance", "RRWSaecItem", Controls.RRWSaecStack);
local m_Selected  = -1;      -- 当前选中的 CommemorationTypes.Index，-1 = 没选
local m_Instances = {};      -- Index -> instance，用于切换选中态


-- ===========================================================================
-- 取古典时代的着力点
-- ===========================================================================
-- 过滤规则逐行照抄 HD 的 China_Panel.lua（Open() 的「通用时代着力点」分支）：
--   MinimumGameEra / MaximumGameEra 为空时分别当 0 / 8，
--   落在 [min, max] 区间内的就是本时代可选的。
-- 这两列的实库取值形如 ('COMMEMORATION_SCIENTIFIC', 'ERA_CLASSICAL', 'ERA_CLASSICAL')，
-- 后期几个（TOURISM / AERONAUTICAL / AUTOMATON）的 MaximumGameEra 是 NULL。
local function GetLudiEraIndex()
    local info = GameInfo.Eras[LUDI_ERA_TYPE];
    return info and info.Index or nil;
end

local function CollectCommemorations(era)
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

-- 注：这里**曾经**有一段「查玩家当前已生效的着力点、在列表里标注出来」。
-- 设计方要求去掉：既然设计上就允许叠加生效，那就没必要提醒玩家选过什么 ——
-- 标注（一个叉号 + 「已在生效中」）反而像在说「这个别选」，误导。
-- 所以候选列表现在只按时代窗口过滤，不看玩家已有什么。
-- Game.GetEras():GetPlayerActiveCommemorations 是 UI 侧 API
-- （HD 的 Gameplay/Temp_Interface.lua:452 在用，那个文件注册在 AddUserInterfaces 下）。


-- ===========================================================================
-- 列表项
-- ===========================================================================
local function OnItemClicked(commemorationIndex)
    if m_Selected == commemorationIndex then
        m_Selected = -1;
    else
        m_Selected = commemorationIndex;
    end
    for index, inst in pairs(m_Instances) do
        inst.RRWSaecItemButton:SetSelected(index == m_Selected);
    end
    Controls.RRWSaecConfirm:SetDisabled(m_Selected == -1);
end

local function CreateItem(row)
    local inst = m_ItemIM:GetInstance();
    m_Instances[row.Index] = inst;

    -- 图标。HD 允许用 CommemorationIcons 改名，有就用它的（China_Panel.lua 同款守卫）。
    local iconName = "ICON_" .. row.CommemorationType;
    if GameInfo.CommemorationIcons ~= nil
       and GameInfo.CommemorationIcons[row.CommemorationType] ~= nil then
        iconName = GameInfo.CommemorationIcons[row.CommemorationType].Icon;
    end
    inst.RRWSaecItemIcon:SetIcon(iconName);

    inst.RRWSaecItemName:SetText(Locale.ToUpper(Locale.Lookup(row.CategoryDescription)));

    -- 黄金时代与普通时代两档效果都列出来，与原版着力点选择界面一致。
    local bonus = "[ICON_GLORY_GOLDEN_AGE] " .. Locale.Lookup('LOC_RRW_LEGES_COMMEM_GOLDEN')
                  .. ": " .. Locale.Lookup(row.GoldenAgeBonusDescription)
                  .. "[NEWLINE][ICON_GLORY_NORMAL_AGE] " .. Locale.Lookup('LOC_RRW_LEGES_COMMEM_NORMAL')
                  .. ": " .. Locale.Lookup(row.NormalAgeBonusDescription);
    inst.RRWSaecItemBonus:SetText(bonus);

    inst.RRWSaecItemButton:SetSelected(false);
    inst.RRWSaecItemButton:RegisterCallback(Mouse.eLClick, function() OnItemClicked(row.Index); end);
end


-- ===========================================================================
-- 开 / 关
-- ===========================================================================
-- 层级：走原版的模态弹窗队列，**不要靠 <AddUserInterfaces> 的注册顺序**。
--
-- 实机问题：总览面板会盖住这个弹窗，得先把面板关掉才看得见它。
-- 两者原来都只是 ContextPtr:SetHide(false)，同一层里谁在上面取决于注册顺序，
-- 不可靠也不好控。
--
-- UIManager:QueuePopup(ContextPtr, PopupPriority.High) 是原版模态窗的标准做法
-- （实查 Base/Assets/UI 与 DLC 共 88 处 QueuePopup 用例，优先级取值有
-- Current / Low / Medium / MediumHigh / High / Utmost 等）。
-- High 压得住普通面板；关闭时 DequeuePopup 出队，否则它会一直占着弹窗层。
local function Close()
    if UIManager ~= nil and UIManager.DequeuePopup ~= nil then
        UIManager:DequeuePopup(ContextPtr);
    end
    ContextPtr:SetHide(true);
    Controls.RRWSaecPanel:SetHide(true);
    if UI ~= nil and UI.PlaySound ~= nil then
        UI.PlaySound("Tech_Tray_Slide_Closed");
    end
end

local function Open()
    local playerId = Game.GetLocalPlayer();
    if playerId == nil or playerId < 0 then return; end

    local era = GetLudiEraIndex();
    if era == nil then
        print("RRW_LegesCommemoration: 取不到古典时代（" .. LUDI_ERA_TYPE .. "），放弃开窗");
        return;
    end

    m_Selected = -1;
    m_Instances = {};
    m_ItemIM:ResetInstances();

    local eraInfo = GameInfo.Eras[era];
    Controls.RRWSaecEra:SetText(eraInfo and Locale.Lookup(eraInfo.Name) or "");
    -- 副标题里带上时代名，并说明效果是永久的。
    Controls.RRWSaecSubHeader:SetText(Locale.Lookup(
        'LOC_RRW_LEGES_COMMEM_SUBHEADER',
        eraInfo and Locale.Lookup(eraInfo.Name) or ""));

    local rows = CollectCommemorations(era);
    for _, row in ipairs(rows) do
        CreateItem(row);
    end

    Controls.RRWSaecEmpty:SetHide(#rows > 0);
    Controls.RRWSaecConfirm:SetDisabled(true);

    Controls.RRWSaecStack:CalculateSize();
    Controls.RRWSaecScroll:CalculateInternalSize();
    Controls.RRWSaecScroll:SetScrollValue(0);

    ContextPtr:SetHide(false);
    Controls.RRWSaecPanel:SetHide(false);
    -- 见 Close() 上面的长注释：靠弹窗队列压住总览面板，不靠注册顺序。
    if UIManager ~= nil and UIManager.QueuePopup ~= nil then
        UIManager:QueuePopup(ContextPtr, PopupPriority.High);
    end
    if UI ~= nil and UI.PlaySound ~= nil then
        UI.PlaySound("Tech_Tray_Slide_Open");
    end

    print("RRW_LegesCommemoration: 打开百年祭敕令着力点选择，时代 " .. tostring(era)
          .. "，候选 " .. #rows .. " 个");
end

-- 还欠着一次选择没做吗。
local function IsPending(playerId)
    local player = Players[playerId];
    if player == nil or player.GetProperty == nil then return false; end
    return (player:GetProperty(SAEC_PENDING_TAG) or 0) == 1;
end


-- ===========================================================================
-- 确认
-- ===========================================================================
local function OnConfirm()
    if m_Selected == -1 then return; end

    local playerId = Game.GetLocalPlayer();
    if playerId == nil or playerId < 0 then return; end

    -- **唯一的 UI -> Gameplay 写操作通道**（playbook §3.4）。
    -- 跨 state 只传数字：这里只传着力点的 Index。
    UI.RequestPlayerOperation(playerId, PlayerOperations.EXECUTE_SCRIPT, {
        OnStart         = SELECT_SCRIPT,
        CommemorationId = m_Selected,
    });

    if UI.PlaySound ~= nil then
        UI.PlaySound("Confirm_Dedication");
    end
    LuaEvents.RRW_LegesChanged();

    Close();
end


-- ===========================================================================
-- 事件
-- ===========================================================================
-- LuaEvents.RRW_OpenLawCommemoration(force)：force = true 时不校验 pending（刚发出颁布请求）。
-- 仍然校验本地玩家：UI 事件是全局的，不能假设只有自己人会发。
local function OnOpenRequested(force)
    local playerId = Game.GetLocalPlayer();
    if playerId == nil or playerId < 0 then return; end
    if force ~= true and not IsPending(playerId) then
        print("RRW_LegesCommemoration: 收到重开请求但当前并不欠着，忽略");
        return;
    end
    Open();
end

local function OnInputHandler(pInputStruct)
    if pInputStruct:GetMessageType() == KeyEvents.KeyUp then
        if pInputStruct:GetKey() == Keys.VK_ESCAPE then
            Close();
            return true;
        end
    end
    -- 模态：开着的时候吃掉全部输入。
    return true;
end




-- ===========================================================================
-- Initialize
-- ===========================================================================
local function Initialize()
    ContextPtr:SetHide(true);
    Controls.RRWSaecPanel:SetHide(true);
    ContextPtr:SetInputHandler(OnInputHandler, true);

    Controls.RRWSaecCloseButton:RegisterCallback(Mouse.eLClick, Close);
    Controls.RRWSaecConfirm:RegisterCallback(Mouse.eLClick, OnConfirm);

    -- 颁布弹窗 / 总览面板请求打开（另一个 context，只能走 LuaEvents）。
    LuaEvents.RRW_OpenLawCommemoration.Add(OnOpenRequested);

    print("RRW: RRW_LegesCommemoration.lua loaded");
end
Initialize();
