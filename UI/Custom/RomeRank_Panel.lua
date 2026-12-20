-- ===========================================================================
-- 罗马重做：罗马共同体 —— 「罗马共同体」总览面板（逻辑）
-- 归属任务：T4（UI 三处），spec §4.4(2)「必做」。
-- 注册：只进 <Files>，不进 <AddUserInterfaces>（引擎按同名自动配对 .xml）。
--
-- 这个面板的目标不是「展示城市列表」，而是让玩家以最低认知负担完成
-- **城市等级的分配决策**。因此：预算先于列表、状态自解释、Urbs 被特殊对待。
-- 分区（A 标题 / B 预算 / C 工具条 / D 轨道列表 / 图例）的控件名与几何写在
-- 配对的 RomeRank_Panel.xml 顶部，改一处要同步改另一处。
--
-- spec §4.4(2) 的功能要求逐条落点：
--   * 名额预算常驻    -> B 区两张摘要卡，RefreshQuotaCards()，任何重画都会更新。
--   * 按等级分组排序  -> RRW_UI.BuildCityRows() 已按 rank 降序 + cityId 稳定排序。
--   * 仅显示可晋升过滤 -> C 区 CheckBox，m_OnlyPromotable。
--   * 滚动条          -> ScrollPanel + 填充后 CalculateSize/CalculateInternalSize。
--   * 与城市按钮共用判定 -> 只调 RRW_UI.CanPromote()，本文件不写任何名额计算。
--   * 悬停任意一格看该级效果与要求 -> 每格 Container 都 SetToolTipString。
--
-- 纪律（localization-plan §10.2b）：
--   1) UI context 与 gameplay context 的 API 不是一套。本文件只用 UI 侧 API
--      （Players / PlayerConfigurations / city:IsCapital / UI.RequestPlayerOperation），
--      写操作唯一出口是 RRW_UI.RequestPromote。
--   2) 图标的 Size / IconSize 必须命中已声明的图集档位 —— 全部固定在 .xml 里，
--      本文件**不在运行时切换不同图集的图标**，唯一的 SetIcon 是城市徽记，
--      用的是「ICON_ + 文明类型」，所有文明图集都声明了 30 档。
--   3) 城市一律用对象 / id，城市名只在 SetText 那一行现取。
-- ===========================================================================

include("InstanceManager");
include("RRW_UI_Utils");

-- ---------------------------------------------------------------------------
-- 状态
-- ---------------------------------------------------------------------------
local m_RowIM          = nil;     -- 延迟建：Controls 在 Initialize 之前不保证就绪
local m_OnlyPromotable = false;   -- 「仅显示可晋升」过滤

-- 异步刷新（见文件末尾「刷新」一节的长注释）
local m_IsDirty        = false;   -- 已经观察到实打实的状态变更，等下一次 flush 重画
local m_PromoteWatch   = 0;       -- 刚发出晋升请求，还没看到状态变更，再守这么多批事件
local PROMOTE_WATCH_BATCHES = 3;

-- 行内四格的控件名前缀。四格**升序**：自治市 -> 特许市 -> 都会 -> 罗马
-- （spec §4.4(2)：升序时整行就是一条进度条，已覆盖从左往右填，符合直觉）。
local CELL_IDS = {
    [RRW_UI.RANK_MUNICIPIUM] = 'RRW_Cell1',
    [RRW_UI.RANK_COLONIA]    = 'RRW_Cell2',
    [RRW_UI.RANK_METROPOLIS] = 'RRW_Cell3',
    [RRW_UI.RANK_URBS]       = 'RRW_Cell4',
};

-- 格与格之间的连接短线，让四格读起来是一条「轨道」而不是四个格子。
local LINK_IDS = { 'RRW_Link1', 'RRW_Link2', 'RRW_Link3' };

-- ---------------------------------------------------------------------------
-- 小工具
-- ---------------------------------------------------------------------------
local function SafeSetText(control, text)
    if control == nil or control.SetText == nil then return; end
    control:SetText(text or "");
end

local function SafeSetHide(control, hide)
    if control == nil or control.SetHide == nil then return; end
    control:SetHide(hide and true or false);
end

local function SafeSetToolTip(control, text)
    if control == nil or control.SetToolTipString == nil then return; end
    control:SetToolTipString(text or "");
end

-- 给一格上色。T5 交付轨道块美术（Textures/RRW_Track.dds，120x34 的白色大理石白模）
-- 之后，一格就只剩**一张图**要染：轮廓、内嵌线脚、中央上箭头浮雕全在贴图里，
-- 原来那套「Fill 一个 Box + 四条 2px 描边 Box + 一层 parent+4 的 Glow」六件套删干净了。
--   * 描边 Box 画的是六边形的外接矩形，压在尖角块上会把两端的角切掉；
--   * Glow 靠 parent+4 撑一圈，散装贴图不缩放，撑不出来 ——
--     「可晋升」改用高亮度染色本身跳出来（白模 × 蓝白 = 整块真的亮）。
-- 三态取值与语义见 RRW_UI_Utils.lua 的 C_TRACK_* 与 CELL_STATES。
local function PaintCell(instance, cellId, state)
    if instance == nil or state == nil then return; end
    RRW_UI.SetColorTuple(instance[cellId .. 'Track'], state.track);
end

-- 格子底部的特效进度条（XML 里前三格 3 段、罗马格 5 段，位置写死）。
-- 已拥有 -> 满足的段亮金；可晋升 -> 暗金预览「授予后立即亮几段」；其余整条隐藏。
-- 金色本来就在调色盘里（描边 / ✓），不引入第四种色相。
local C_SEG_ON        = { 236, 196, 110, 255 };   -- 已拥有且已满足
local C_SEG_OFF       = {  26,  14,  44, 200 };   -- 已拥有但未满足（压在紫大理石上的暗槽）
local C_SEG_PREVIEW   = { 140, 100,  40, 240 };   -- 可晋升格：授予后立即生效的段
local C_SEG_PREV_OFF  = {  56,  84, 124, 170 };   -- 可晋升格：还差条件的段
local MAX_SEGS = 5;

local function PaintSegments(instance, cellId, stateName, progress)
    local show = progress ~= nil and (stateName == 'owned' or stateName == 'next');
    for k = 1, MAX_SEGS do
        local seg = instance[cellId .. 'Seg' .. k];
        if seg ~= nil then
            if show and k <= progress.total then
                local on = k <= progress.lit;
                local color;
                if stateName == 'owned' then
                    color = on and C_SEG_ON or C_SEG_OFF;
                else
                    color = on and C_SEG_PREVIEW or C_SEG_PREV_OFF;
                end
                RRW_UI.SetColorTuple(seg, color);
                seg:SetHide(false);
            else
                seg:SetHide(true);
            end
        end
    end
end

-- ===========================================================================
-- A 顶部标题区 / C 工具条 / 图例 —— 只在初始化与语言变化时需要，做一次即可
-- ===========================================================================
-- 文本全部走 RRW_UI.LocOr(tag, 兜底串)。本面板用到的 21 个 LOC_ROME_RANK_PANEL_*
-- 与 4 个 LOC_ROME_TIER_*_LATIN 都已落地到 Texts/Texts.sql（中英双写），
-- 兜底分支正常情况下走不到；保留它只为 Texts 静默没生效时不至于满屏裸 tag。
local function RefreshStaticText()
    if Controls == nil then return; end

    -- A 标题区
    SafeSetText(Controls.RRW_TitleLatin,
        RRW_UI.LocOr('LOC_ROME_RANK_PANEL_TITLE_LATIN', 'Orbis Romanus'));

    -- 筛选开关。勾选框的文字走 .xml 的 String=（CheckBox 的 SetText 在原版里
    -- 没有用例，不冒险）。原来挂在下面的那行小字被 v2 稿去掉了，说明并进 tooltip：
    -- 第一行是标题、第二行是原来那句说明，信息一点没丢。
    SafeSetToolTip(Controls.RRW_FilterCheck,
        Locale.Lookup('LOC_ROME_RANK_PANEL_FILTER_PROMOTABLE')
        .. '[NEWLINE]'
        .. RRW_UI.LocOr('LOC_ROME_RANK_PANEL_FILTER_PROMOTABLE_SUB', 'Show only upgradeable cities'));

    -- B2 罗马法区的静态文案（每块铜表格的名字随状态变，在 RefreshLeges 里设）。
    SafeSetText(Controls.RRW_UrbsName,     RRW_UI.GetRankName(RRW_UI.RANK_URBS));
    SafeSetText(Controls.RRW_UrbsSubtitle,
        RRW_UI.LocOr('LOC_ROME_RANK_PANEL_URBS_SUBTITLE', '永恒之城 · 世界之都'));
    SafeSetText(Controls.RRW_LegesTitle,
        RRW_UI.LocOr('LOC_RRW_LEGES_PANEL_TITLE', '罗马法 · Leges'));

    -- D 列头：中文为主、拉丁为辅，与行内四格严格对齐。
    SafeSetText(Controls.RRW_ColCityName,
        RRW_UI.LocOr('LOC_ROME_RANK_PANEL_COL_CITY', '城市'));
    SafeSetText(Controls.RRW_ColCityLatin,
        RRW_UI.LocOr('LOC_ROME_RANK_PANEL_COL_CITY_LATIN', 'Civitas'));
    SafeSetText(Controls.RRW_ColAction,
        RRW_UI.LocOr('LOC_ROME_RANK_PANEL_COL_ACTION_LATIN', 'Actio'));

    SafeSetText(Controls.RRW_ColHeader1, RRW_UI.GetRankName(RRW_UI.RANK_MUNICIPIUM));
    SafeSetText(Controls.RRW_ColHeader2, RRW_UI.GetRankName(RRW_UI.RANK_COLONIA));
    SafeSetText(Controls.RRW_ColHeader3, RRW_UI.GetRankName(RRW_UI.RANK_METROPOLIS));
    SafeSetText(Controls.RRW_ColHeader4, RRW_UI.GetRankName(RRW_UI.RANK_URBS));
    SafeSetText(Controls.RRW_ColLatin1,  RRW_UI.GetRankLatin(RRW_UI.RANK_MUNICIPIUM));
    SafeSetText(Controls.RRW_ColLatin2,  RRW_UI.GetRankLatin(RRW_UI.RANK_COLONIA));
    SafeSetText(Controls.RRW_ColLatin3,  RRW_UI.GetRankLatin(RRW_UI.RANK_METROPOLIS));
    SafeSetText(Controls.RRW_ColLatin4,  RRW_UI.GetRankLatin(RRW_UI.RANK_URBS));

    -- 列头 tooltip：悬停列头看该级的效果与要求（与行内格子同源，spec §4.4(2)），
    -- 末尾提示「点击查看百科」。透明 Button 盖在列头上，tooltip 两层都设，悬停哪层都看得到。
    local pediaHint = '[NEWLINE][NEWLINE]' .. Locale.Lookup('LOC_RRW_PEDIA_HINT_CLICK');
    local colLevels = { RRW_UI.RANK_MUNICIPIUM, RRW_UI.RANK_COLONIA, RRW_UI.RANK_METROPOLIS, RRW_UI.RANK_URBS };
    for n, level in ipairs(colLevels) do
        local tip = RRW_UI.BuildRankTooltip(level, 'owned') .. pediaHint;
        SafeSetToolTip(Controls['RRW_ColBox' .. n], tip);
        SafeSetToolTip(Controls['RRW_ColHit' .. n], tip);
    end

    -- 图例：三种状态各一条。色块不再是「拿同一组颜色画的近似方块」，
    -- 而是**和行内四格同一张 RRW_Track.dds 白模、同一组 C_TRACK_* 染色**，
    -- 所以图例与格子一定不会漂移（这也是图例带从 600 加宽到 790 的原因）。
    local legend = {
        { track = 'RRW_Leg1Track',
          name = 'RRW_Leg1Name', latin = 'RRW_Leg1Latin', state = 'owned',
          nameTag = 'LOC_ROME_RANK_PANEL_LEGEND_OWNED',      nameText = '已拥有',
          latinTag = 'LOC_ROME_RANK_PANEL_LEGEND_OWNED_SUB', latinText = 'Owned' },
        { track = 'RRW_Leg2Track',
          name = 'RRW_Leg2Name', latin = 'RRW_Leg2Latin', state = 'next',
          nameTag = 'LOC_ROME_RANK_PANEL_LEGEND_UPGRADABLE',      nameText = '可晋升',
          latinTag = 'LOC_ROME_RANK_PANEL_LEGEND_UPGRADABLE_SUB', latinText = 'Upgradeable' },
        { track = 'RRW_Leg3Track',
          name = 'RRW_Leg3Name', latin = 'RRW_Leg3Latin', state = 'locked',
          nameTag = 'LOC_ROME_RANK_PANEL_LEGEND_LOCKED',      nameText = '未开放',
          latinTag = 'LOC_ROME_RANK_PANEL_LEGEND_LOCKED_SUB', latinText = 'Locked' },
    };
    for _, item in ipairs(legend) do
        local state = RRW_UI.GetCellState(item.state);
        RRW_UI.SetColorTuple(Controls[item.track], state.track);
        SafeSetText(Controls[item.name],  RRW_UI.LocOr(item.nameTag,  item.nameText));
        SafeSetText(Controls[item.latin], RRW_UI.LocOr(item.latinTag, item.latinText));
    end
end

-- ===========================================================================
-- B 资源摘要区：两张徽章式摘要卡
-- ===========================================================================
-- 「已用/总量」的字号比标签大（FontFlair26 vs FontNormal16/11），
-- 因为玩家打开面板的第一件事是看预算，不是读标签。
-- 名额本身**一律来自 Gameplay**（RRW_UI.GetQuotas），UI 不自算。
local function RefreshQuotaCards(quotas)
    if Controls == nil then return; end

    local cards = {
        { level = RRW_UI.RANK_COLONIA,
          name = 'RRW_QuotaColoniaName', latin = 'RRW_QuotaColoniaLatin',
          value = 'RRW_QuotaColoniaValue',
          edgeT = 'RRW_QuotaColoniaEdgeT', edgeB = 'RRW_QuotaColoniaEdgeB' },
        { level = RRW_UI.RANK_METROPOLIS,
          name = 'RRW_QuotaMetroName', latin = 'RRW_QuotaMetroLatin',
          value = 'RRW_QuotaMetroValue',
          edgeT = 'RRW_QuotaMetroEdgeT', edgeB = 'RRW_QuotaMetroEdgeB' },
    };

    for _, card in ipairs(cards) do
        local quota = RRW_UI.GetQuotaFor(quotas, card.level);
        SafeSetText(Controls[card.name],  RRW_UI.GetRankName(card.level));
        SafeSetText(Controls[card.latin], RRW_UI.GetRankLatin(card.level));

        if quota == nil then
            SafeSetText(Controls[card.value], "—");
        else
            SafeSetText(Controls[card.value],
                tostring(quota.used) .. "/" .. tostring(quota.total));
        end

        -- 还有余量 -> 卡片上下沿点一道金线（「这里还能花」）；用完就熄掉。
        -- 这与启动栏的 [ICON_New] 角标同一个判据（spec §4.4(2)）。
        local hasFree = (quota ~= nil) and quota.known and (quota.used < quota.total);
        local edge = hasFree and RRW_UI.C_GOLD or RRW_UI.C_TRANSPARENT;
        RRW_UI.SetColorTuple(Controls[card.edgeT], edge);
        RRW_UI.SetColorTuple(Controls[card.edgeB], edge);

        SafeSetToolTip(Controls[card.value],
            RRW_UI.BuildRankTooltip(card.level, 'owned', nil, quotas));
    end
end

-- ===========================================================================
-- B2 罗马法：五块铜表格（0.3.0，取代原来的四个项目格）
-- ===========================================================================
-- 状态来自 RRW_UI.GetLawTabletState（UI/Additions/RRW_UI_Utils.lua）：
--   enacted  法律配图全彩 + 法律名 + 金勾；点开只读查看这一阶的两部法律
--   seat     已颁布但系数座空着：蓝边，点开补选
--   commem   百年祭敕令的着力点还没选：蓝边，点开着力点选择
--   open     可颁布：TABLET_OPEN + 蓝边，点开颁布弹窗
--   locked   未开放：TABLET_LOCKED 压暗，tooltip 写开放条件；点开预览两部法律
-- 「蓝色 = 可以点」与轨道上「可晋升」那一格同源（GetCellState('next').track），
-- 玩家在这个面板里只需要学一次。
local C_LAW_DONE    = { 255, 255, 255, 255 };
local C_LAW_OPEN    = { 255, 240, 200, 255 };
local C_LAW_LOCKED  = { 150, 156, 172, 190 };

local function RefreshLeges(playerId)
    if Controls == nil then return; end
    local L = Locale.Lookup;
    for stage = 0, RRW_UI.LAW_STAGE_COUNT - 1 do
        local k = stage + 1;
        local stageRow = RRW_UI.LawStages[stage];
        local state = RRW_UI.GetLawTabletState(playerId, stage);
        local lawType = RRW_UI.GetEnactedLaw(playerId, stage);
        local law = lawType and RRW_UI.Laws[lawType] or nil;

        local icon, tint, name = 'ICON_RRW_LAW_TABLET_LOCKED', C_LAW_LOCKED, L(stageRow.NameTag);
        if law ~= nil then
            icon, tint, name = law.Icon, C_LAW_DONE, L(law.NameTag);
        elseif state == 'open' then
            icon, tint = 'ICON_RRW_LAW_TABLET_OPEN', C_LAW_OPEN;
        end
        local image = Controls['RRW_Law' .. k .. 'Icon'];
        if image ~= nil then image:SetIcon(icon); end
        RRW_UI.SetColorTuple(image, tint);
        SafeSetText(Controls['RRW_Law' .. k .. 'Name'], name);
        SafeSetHide(Controls['RRW_Law' .. k .. 'Check'], state ~= 'enacted');

        local clickable = (state == 'open' or state == 'seat' or state == 'commem');
        local edgeColor = clickable and RRW_UI.GetCellState('next').track or { 0, 0, 0, 0 };
        for _, side in ipairs({ 'T', 'B', 'L', 'R' }) do
            RRW_UI.SetColorTuple(Controls['RRW_Law' .. k .. 'Edge' .. side], edgeColor);
        end

        local hit = Controls['RRW_Law' .. k .. 'Hit'];
        if hit ~= nil then
            hit:RegisterCallback(Mouse.eLClick, function()
                if state == 'commem' then
                    LuaEvents.RRW_OpenLawCommemoration(false);
                else
                    LuaEvents.RRW_OpenLegesPopup(stage);
                end
            end);
            -- 右键：打开这一阶的百科页（原版科技 / 市政树同样是右键开百科）。
            hit:RegisterCallback(Mouse.eRClick, function()
                RRW_OnClose();
                RRW_UI.OpenPedia(RRW_UI.GetPediaLawPage(stage));
            end);
        end

        -- tooltip：阶名（拉丁）/ 状态 / 已颁布的法律效果。
        local tip = L(stageRow.NameTag) .. ' · ' .. L(stageRow.LatinTag) .. '[NEWLINE]';
        if state == 'locked' then
            tip = tip .. L('LOC_RRW_LEGES_STATE_LOCKED', L(stageRow.ConditionTag));
        elseif state == 'open' then
            tip = tip .. L('LOC_RRW_LEGES_STATE_OPEN_CLICK');
        elseif law ~= nil then
            tip = tip .. L(law.NameTag) .. '[NEWLINE]' .. L(law.EffectTag);
            if state == 'seat' then
                tip = tip .. '[NEWLINE][NEWLINE]' .. L('LOC_RRW_LEGES_STATE_SEAT_CLICK');
            elseif state == 'commem' then
                tip = tip .. '[NEWLINE][NEWLINE]' .. L('LOC_RRW_LEGES_STATE_COMMEM_CLICK');
            end
        end
        tip = tip .. '[NEWLINE][NEWLINE]' .. L('LOC_RRW_PEDIA_HINT_RCLICK');
        SafeSetToolTip(Controls['RRW_Law' .. k], tip);
    end
end

-- ===========================================================================
-- D 主体列表区：一行的四格轨道
-- ===========================================================================
-- 四格里**永远只有一格是可晋升的**（等级严格顺序 + 继承制），所以这实质是
-- 「进度条 + 一个动作提示」。设计方要求把「当前等级显示」与「动作触发」分离：
-- **格子一律只读**（只出 tooltip，不可点），动作只在右列那一个按钮上。
local function FillCells(instance, row, quotas)
    for level = RRW_UI.RANK_MUNICIPIUM, RRW_UI.RANK_URBS do
        local cellId = CELL_IDS[level];
        local cell   = instance[cellId];
        if cell ~= nil then
            local stateName;
            if level <= row.rank then
                stateName = 'owned';
            elseif row.nextLevel ~= nil and level == row.nextLevel and row.canPromote then
                stateName = 'next';
            else
                -- 「下一级但名额不足」也归 locked：图例只有三种状态，
                -- 多一种颜色玩家就读不出来了。缺的信息在 tooltip 与右列的状态字里。
                stateName = 'locked';
            end

            local state = RRW_UI.GetCellState(stateName);
            PaintCell(instance, cellId, state);

            -- Urbs 行的第四格是「唯一占位」：不画 ✓，改放 T5 的 Urbs 徽记
            -- （ICON_RRW_RANK_URBS，SPQR 鹰徽 + 桂冠，32 档），
            -- 让整行一眼就和其它城市不一样（设计方：Urbs 必须被特殊对待）。
            -- 徽记 32x32 压在 120x34 的紫色轨道块中央，正好盖掉白模自带的箭头浮雕。
            local isUrbsSlot = (level == RRW_UI.RANK_URBS) and (stateName == 'owned');
            SafeSetHide(instance[cellId .. 'Crown'], not isUrbsSlot);
            SafeSetText(instance[cellId .. 'Glyph'], isUrbsSlot and "" or state.glyph);

            -- 进度条与悬停提示用同一份进度数据（RRW_UI.GetRankProgress），两者不会对不上。
            local progress = RRW_UI.GetRankProgress(row.city, level, stateName == 'owned');
            PaintSegments(instance, cellId, stateName, progress);

            SafeSetToolTip(cell,
                RRW_UI.BuildRankTooltip(level, stateName,
                    (stateName == 'locked') and row.reasonTag or nil, quotas, row.city));
        end
    end

    -- 连接短线：已走过的段落用金色，其余用暗灰蓝，整行读起来是一条轨道。
    for i = 1, 3 do
        local link = instance[LINK_IDS[i]];
        if link ~= nil then
            local passed = (row.rank > i);
            RRW_UI.SetColorTuple(link, passed and RRW_UI.C_GOLD or RRW_UI.C_SLATE_EDGE);
        end
    end
end

-- 左列：城市徽记 + 中文名（首都前挂 [ICON_Capital]）+ 拉丁小字。
-- 本 mod 没有 per-city 盾徽美术，徽记退而用城主的文明徽记（见交付报告的美术需求）。
-- 拉丁小字放的是**当前等级的拉丁名**而不是城市名的拉丁拼写 —— 运行时只加载
-- 当前语言的文本，拿不到城市名的拉丁/英文写法，硬编一份必然和玩家改名打架。
local function FillCityColumn(instance, row, playerId)
    local crest = instance.RRW_CityCrest;
    if crest ~= nil then
        local iconName = RRW_UI.GetCivIconForPlayer(playerId);
        if iconName ~= nil and crest.SetIcon ~= nil then
            -- 图集档位：所有文明图集都声明了 30 档，.xml 里 Size/IconSize 也写死 30，
            -- 这里再把 30 显式传给 SetIcon（两参形式已核：Base/Assets/UI 多处如
            -- SetIcon(icons.CivIcon, 45)）。三处一致，才不会落到没声明的档位上。
            crest:SetIcon(iconName, 30);
            crest:SetHide(false);
            -- Urbs 用金色、其余压成低对比度，避免每行一个一样的徽记抢视线。
            RRW_UI.SetColorTuple(crest, row.isCapital and RRW_UI.C_GOLD
                                                       or { 150, 162, 180, 140 });
        else
            crest:SetHide(true);
        end
    end

    local name = Locale.Lookup(row.city:GetName());
    if row.isCapital then
        name = "[ICON_Capital]" .. name;
    end
    SafeSetText(instance.RRW_CityName, name);

    -- 副标题：Urbs 行给一句专属的，其余行给当前等级的拉丁名。
    if row.rank >= RRW_UI.RANK_URBS then
        -- 罗马这一行的小字与其它城市保持一致：写当前等级的拉丁名（Urbs）。
        -- 「永恒之城 · 世界之都」那句只出现在上面罗马法区的身份牌里，不在列表里重复。
        SafeSetText(instance.RRW_CityLatin, RRW_UI.GetRankLatin(row.rank));
    elseif row.rank >= RRW_UI.RANK_MUNICIPIUM then
        SafeSetText(instance.RRW_CityLatin, RRW_UI.GetRankLatin(row.rank));
    else
        SafeSetText(instance.RRW_CityLatin, "");
    end
end

-- 整行的底色与描边。Urbs 行：更深的紫底 + 细金边（设计方点名要求）。
local function PaintRow(instance, row)
    if row.rank >= RRW_UI.RANK_URBS then
        RRW_UI.SetColorTuple(instance.RRW_RowBacking, RRW_UI.C_PURPLE_DEEP);
        RRW_UI.SetColorTuple(instance.RRW_RowEdgeT, RRW_UI.C_GOLD);
        RRW_UI.SetColorTuple(instance.RRW_RowEdgeB, RRW_UI.C_GOLD);
        RRW_UI.SetColorTuple(instance.RRW_RowEdgeL, RRW_UI.C_GOLD);
        RRW_UI.SetColorTuple(instance.RRW_RowEdgeR, RRW_UI.C_GOLD);
    else
        RRW_UI.SetColorTuple(instance.RRW_RowBacking, RRW_UI.C_ROW_BG);
        RRW_UI.SetColorTuple(instance.RRW_RowEdgeT, RRW_UI.C_TRANSPARENT);
        RRW_UI.SetColorTuple(instance.RRW_RowEdgeB, RRW_UI.C_TRANSPARENT);
        RRW_UI.SetColorTuple(instance.RRW_RowEdgeL, RRW_UI.C_TRANSPARENT);
        RRW_UI.SetColorTuple(instance.RRW_RowEdgeR, RRW_UI.C_TRANSPARENT);
    end
end

-- 右列动作区。三种形态互斥：
--   可晋升      -> 「授予」按钮（唯一的可点目标）
--   Urbs        -> 金桂冠徽章（「唯一首都」，没有动作）
--   其它不可晋升 -> 一个灰色状态字，tooltip 写原因
local function FillActionArea(instance, row, quotas)
    local grant  = instance.RRW_RowGrantButton;
    local badge  = instance.RRW_RowUrbsBadge;
    local glyph  = instance.RRW_RowStateGlyph;

    local isUrbs = (row.rank >= RRW_UI.RANK_URBS);

    SafeSetHide(grant, not row.canPromote);
    SafeSetHide(badge, not isUrbs);
    SafeSetHide(glyph, row.canPromote or isUrbs);

    if grant ~= nil then
        -- 按钮上放**短**标签：现成的 LOC_ROME_GRANT_RANK_BUTTON 是
        -- 「授予更高城市等级 / Grant Higher City Rank」，72px 的按钮塞不下，
        -- 它留给 tooltip。短标签 tag 还没落地，兜底用一个语言无关的上箭头字体图标，
        -- 免得英文环境下蹦出中文。
        grant:SetText(RRW_UI.LocOr('LOC_ROME_RANK_PANEL_GRANT_SHORT', '[ICON_PressureUp]'));
        grant:SetDisabled(not row.canPromote);
        grant:SetToolTipString(
            RRW_UI.BuildPromoteTooltip(row.city, row.canPromote, row.reasonTag, quotas));
        if row.canPromote then
            local city = row.city;
            grant:RegisterCallback(Mouse.eLClick, function()
                RRW_OnGrantClicked(city);
            end);
        else
            grant:ClearCallback(Mouse.eLClick);
        end
    end

    if badge ~= nil and isUrbs then
        SafeSetToolTip(badge,
            RRW_UI.LocOr('LOC_ROME_RANK_PANEL_URBS_BADGE', '唯一首都')
            .. "[NEWLINE]" .. RRW_UI.GetRankDescription(RRW_UI.RANK_URBS));
    end

    if glyph ~= nil and (not row.canPromote) and (not isUrbs) then
        glyph:SetText('[ICON_Not]');
        SafeSetToolTip(glyph,
            RRW_UI.BuildPromoteTooltip(row.city, false, row.reasonTag, quotas));
    end
end

-- ===========================================================================
-- 重画
-- ===========================================================================
function RRW_RefreshPanel()
    if Controls == nil or Controls.RRW_CityStack == nil then return; end
    if m_RowIM == nil then return; end

    local playerId = RRW_UI.GetLocalPlayerId();
    local quotas   = RRW_UI.GetQuotas(playerId);

    RefreshQuotaCards(quotas);

    m_RowIM:ResetInstances();

    -- 已按等级降序分组（罗马最上 -> 都会 -> 特许市 -> 自治市），同级按 cityId 稳定排序。
    local rows  = RRW_UI.BuildCityRows(playerId);

    RefreshLeges(playerId);

    local shown = 0;
    for _, row in ipairs(rows) do
        if (not m_OnlyPromotable) or row.canPromote then
            shown = shown + 1;
            local instance = m_RowIM:GetInstance();
            if instance ~= nil then
                PaintRow(instance, row);
                FillCityColumn(instance, row, playerId);
                FillCells(instance, row, quotas);
                FillActionArea(instance, row, quotas);
            end
        end
    end

    -- 空状态：开了「仅显示可晋升」而一座都不剩时，给一句话，别只留一片空白。
    SafeSetText(Controls.RRW_EmptyLabel, Locale.Lookup('LOC_ROME_RANK_PANEL_EMPTY'));
    SafeSetHide(Controls.RRW_EmptyLabel, shown > 0);

    -- 滚动条必须在填充之后重算，否则拖不动（spec §4.4(2)：城市可能 20-30 座）。
    Controls.RRW_CityStack:CalculateSize();
    if Controls.RRW_ScrollPanel ~= nil then
        Controls.RRW_ScrollPanel:CalculateInternalSize();
    end
end

-- ===========================================================================
-- 交互
-- ===========================================================================
-- 面板里的晋升与城市按钮走同一条路：RRW_UI.RequestPromote（内含共用的 CanPromote 判定、
-- UI.RequestPlayerOperation 桥、以及 Confirm_Dedication 音效）。
function RRW_OnGrantClicked(city)
    if city == nil then return; end
    if not RRW_UI.RequestPromote(city) then return; end

    -- 请求是异步的，这一帧 Gameplay 还没处理完。先把按钮压住防连点，
    -- 真正的重画交给下面的 dirty/flush（见「刷新」一节）。
    m_PromoteWatch = PROMOTE_WATCH_BATCHES;
    LuaEvents.RRW_RankChanged();
end

function RRW_OnFilterChecked(isChecked)
    m_OnlyPromotable = (isChecked == true);
    RRW_RefreshPanel();
end

-- ===========================================================================
-- 开关
-- ===========================================================================
function RRW_OnTogglePanel()
    if not RRW_UI.IsLocalPlayerRome() then return; end

    if Controls == nil or Controls.RRW_Panel == nil then return; end

    if ContextPtr:IsHidden() then
        RefreshStaticText();
        RRW_RefreshPanel();
        ContextPtr:SetHide(false);
        Controls.RRW_Panel:SetHide(false);
        UI.PlaySound("Tech_Tray_Slide_Open");
    else
        RRW_OnClose();
    end
end

function RRW_OnClose()
    ContextPtr:SetHide(true);
    if Controls ~= nil and Controls.RRW_Panel ~= nil then
        Controls.RRW_Panel:SetHide(true);
    end
    m_IsDirty      = false;
    m_PromoteWatch = 0;
    UI.PlaySound("Tech_Tray_Slide_Closed");
end

function RRW_OnInputHandler(pInputStruct)
    if pInputStruct:GetMessageType() == KeyEvents.KeyUp then
        if pInputStruct:GetKey() == Keys.VK_ESCAPE then
            RRW_OnClose();
            return true;
        end
    end
    -- 面板开着时吃掉输入（与 Bavaria 面板一致，它是模态的）。
    return true;
end

-- ===========================================================================
-- 刷新（原「点完晋升要关掉重开才看得到变化」的 bug 就修在这一节）
-- ===========================================================================
-- 病因：原来的 m_PendingRefresh 是在**点击那一帧**置位的，然后由
-- Events.GameCoreEventPublishComplete 消费。可是 UI.RequestPlayerOperation 只是
-- 把操作排进队列，GameCore 要到后面才真的跑 RRW_PromoteCity；而点击这一帧
-- 本身就会引发一批无关的 gamecore 事件，其 PublishComplete 抢先到达，
-- 把标志位吃掉并按**旧状态**重画了一次。等真正的晋升落地时已经没人再画了。
--
-- 修法（两条腿，都不是轮询）：
--   1) 主路：把「置脏」挂到真正的状态变更事件上，而不是挂到点击上。
--      晋升 = Gameplay 侧 bq:CreateBuilding(等级虚拟建筑)，在 UI context 里
--      对应的原版事件就是 Events.BuildingAddedToMap
--      （已核：Base/Assets/UI/GenVFX.lua:56、TutorialUIRoot.lua:3378 都在 UI 侧挂它）。
--      置脏后由 Events.GameCoreEventPublishComplete 统一 flush ——
--      这正是原版 CivicsChooser / ResearchChooser / CityBannerManager 的
--      dirty + "This event is raised directly after a series of gamecore events" 写法，
--      一批事件只重画一次，不会 20 座城刷 20 遍。
--   2) 保险：点完晋升额外守 PROMOTE_WATCH_BATCHES 批事件，每批强制重画一次。
--      万一虚拟建筑那条路不发 BuildingAddedToMap（dummy building 的行为没有
--      官方保证），这条也能把界面拉正。
--      它**不是轮询**：GameCoreEventPublishComplete 只在 GameCore 真的发布了
--      一批事件时才触发，没有事件就一次都不跑；而且最多跑 3 次就自己归零。
--
-- 为什么不用 Events.CitySelectionChanged / CityProductionChanged 之类：
-- 前者和晋升没有因果关系（玩家不点城市就永远不触发），后者只在生产队列变化时发，
-- 两个都会漏。BuildingAddedToMap 才是「这座城的状态真的变了」的那个信号。
local function MarkDirty()
    m_IsDirty = true;
end

-- 面板开着才重画，关着的时候不花这个钱（重新打开时 RRW_OnTogglePanel 会全量刷）。
local function RefreshIfVisible()
    if ContextPtr:IsHidden() then return; end
    RRW_RefreshPanel();
end

local function MarkDirtyIfVisible()
    if ContextPtr:IsHidden() then return; end
    MarkDirty();
end

-- Events.BuildingAddedToMap(plotX, plotY, buildingType, ...) 对**全世界**的建筑都发，
-- AI 每造一栋都会进来。只有本地玩家自己地块上的建筑才可能改变这张表，
-- 先按地块归属过滤掉其余的，免得面板开着的时候被 AI 的建造刷成每回合几十次重画。
-- 第 4 个形参在原版里叫 playerType 但用法没有保证（GenVFX.lua 与 TutorialUIRoot.lua
-- 的签名都不一致），所以不信它，改查地块归属 —— Map.GetPlot 在 UI context 可用。
local function OnBuildingAddedToMap(plotX, plotY)
    if ContextPtr:IsHidden() then return; end
    if Map == nil or Map.GetPlot == nil or plotX == nil or plotY == nil then
        MarkDirty();
        return;
    end
    local plot = Map.GetPlot(plotX, plotY);
    if plot == nil or plot.GetOwner == nil then
        MarkDirty();
        return;
    end
    if plot:GetOwner() == RRW_UI.GetLocalPlayerId() then
        MarkDirty();
    end
end

function RRW_OnGameCoreEventPublishComplete()
    if ContextPtr:IsHidden() then
        m_IsDirty      = false;
        m_PromoteWatch = 0;
        return;
    end

    if m_IsDirty then
        m_IsDirty      = false;
        m_PromoteWatch = 0;
        RRW_RefreshPanel();
        return;
    end

    if m_PromoteWatch > 0 then
        m_PromoteWatch = m_PromoteWatch - 1;
        RRW_RefreshPanel();
    end
end

-- ===========================================================================
-- Initialize
-- ===========================================================================
function Initialize()
    if Controls == nil or Controls.RRW_Panel == nil or Controls.RRW_CityStack == nil then
        print("RRW: RomeRank_Panel 的控件没建出来，面板放弃初始化");
        return;
    end

    m_RowIM = InstanceManager:new("RRW_CityRowInstance", "RRW_CityRow", Controls.RRW_CityStack);

    ContextPtr:SetHide(true);
    Controls.RRW_Panel:SetHide(true);
    ContextPtr:SetInputHandler(RRW_OnInputHandler, true);

    if Controls.RRW_CloseButton ~= nil then
        Controls.RRW_CloseButton:RegisterCallback(Mouse.eLClick, RRW_OnClose);
    end

    -- 列头四格：点击打开该等级的百科页。先关面板（它吃掉全部输入），再开百科。
    local colLevels = { RRW_UI.RANK_MUNICIPIUM, RRW_UI.RANK_COLONIA, RRW_UI.RANK_METROPOLIS, RRW_UI.RANK_URBS };
    for n, level in ipairs(colLevels) do
        local hit = Controls['RRW_ColHit' .. n];
        if hit ~= nil then
            hit:RegisterCallback(Mouse.eLClick, function()
                RRW_OnClose();
                RRW_UI.OpenPedia(RRW_UI.PEDIA_RANK_PAGES[level]);
            end);
        end
    end

    -- <CheckBox Style="MainCheckBox"> 自己翻转勾选态，回调收到的是翻转后的值。
    -- 原版同款：Base/Assets/UI/EndGame/EndGameReplayLogic.lua:274。
    if Controls.RRW_FilterCheck ~= nil then
        Controls.RRW_FilterCheck:SetCheck(m_OnlyPromotable);
        Controls.RRW_FilterCheck:RegisterCheckHandler(RRW_OnFilterChecked);
    end

    RefreshStaticText();

    LuaEvents.RRW_TogglePanel.Add(RRW_OnTogglePanel);
    -- 城市面板上的按钮点了晋升 -> 面板也进入「守望」状态，等状态真的变了再画。
    LuaEvents.RRW_RankChanged.Add(function()
        m_PromoteWatch = PROMOTE_WATCH_BATCHES;
    end);
    -- 颁布法律 / 指定系数座 / 选着力点之后同样要等 Gameplay 处理完再画。
    LuaEvents.RRW_LegesChanged.Add(function()
        m_PromoteWatch = PROMOTE_WATCH_BATCHES;
    end);

    -- 主路：真正的状态变更信号。
    Events.BuildingAddedToMap.Add(OnBuildingAddedToMap);
    Events.CityAddedToMap.Add(MarkDirtyIfVisible);
    Events.CityRemovedFromMap.Add(MarkDirtyIfVisible);
    Events.CapitalCityChanged.Add(MarkDirtyIfVisible);
    -- 名额是「城市总数 / 政体层级」的派生量，政体一变预算就变。
    Events.GovernmentChanged.Add(MarkDirtyIfVisible);

    -- 统一 flush 点。
    Events.GameCoreEventPublishComplete.Add(RRW_OnGameCoreEventPublishComplete);

    -- 回合开始直接全量重画一次（这时不会有别的事件把它挤掉）。
    Events.LocalPlayerTurnBegin.Add(RefreshIfVisible);
end
Initialize();

print("RRW: RomeRank_Panel.lua loaded");
