-- ===========================================================================
-- 罗马重做：罗马共同体 —— 百科页面模板「RRW_OrbisRomanus」
-- 加载：<ImportFiles>（LoadOrder 1）+ <Files>。不进 <AddUserInterfaces>：
--   原版 CivilopediaScreen.lua 在初始化前 include("CivilopediaPage_", true)，
--   把 VFS 里所有以这个前缀开头的脚本都载进百科的 context，本文件就是这样被加载的。
--   HD 自己的百科页脚本（CivilopediaPage_Commemoration.lua 等）与 Bavaria 的
--   （CivilopediaPage_Festival_Celebration.lua）都是同一个做法；HD 没有替换
--   CivilopediaScreen.lua / CivilopediaSupport.lua，所以装不装 HD 都按前缀加载。
--
-- 数据：Database/Civilopedia.sql（页面组、页面、章节）。三个版面共用这一个模板：
--   RRW_PEDIA_OVERVIEW  概览       章节来自数据库；右栏：月桂徽记 + 四个等级（可点击跳页）
--   RRW_PEDIA_RANK      城市等级   章节来自数据库；右栏：四个等级（可点击跳页）
--   RRW_PEDIA_LAW       罗马法一阶 章节由本文件按 RRW_LawStages / RRW_Laws 生成，两部法律依次并列；
--                                  右栏：铜表配图 + 颁布时机
--
-- 图标的取舍：百科的图片槽只有三档 —— 右栏大图 256、正文图标 80、右栏小图标 50。
-- 罗马法配图 ATLAS_RRW_LAWS 只有 38 / 128 两档，一档都对不上（playbook §1.3(b)：
-- 尺寸不命中声明过的档位就解析不到），所以罗马法页的大图用 ATLAS_RRW_ICONS 256 档里
-- 已有的「铜表 + 金铁笔」（罗马法通知图标），单部法律不配图。
-- 加档位要重出贴图，成本高，不在这一轮做。等级徽记 ATLAS_RRW_RANKS 有 50 档，右栏小图标可用。
-- 每个图标先用 IconManager:FindIconAtlas 探一次，解析不到就不放（不让百科显示问号图）。
--
-- 纪律：只读。不 include 本 mod 的 UI 工具库（百科 context 里用不到桥），
-- 不引用任何 HD 符号。
-- ===========================================================================

local L = Locale.Lookup;

local RANK_PAGES = {
    { PageId = 'RRW_PEDIA_RANK_MUNICIPIUM', RankType = 'MUNICIPIUM', Icon = 'ICON_RRW_RANK_MUNICIPIUM', LatinTag = 'LOC_ROME_TIER_MUNICIPIUM_LATIN' },
    { PageId = 'RRW_PEDIA_RANK_COLONIA',    RankType = 'COLONIA',    Icon = 'ICON_RRW_RANK_COLONIA',    LatinTag = 'LOC_ROME_TIER_COLONIA_LATIN'    },
    { PageId = 'RRW_PEDIA_RANK_METROPOLIS', RankType = 'METROPOLIS', Icon = 'ICON_RRW_RANK_METROPOLIS', LatinTag = 'LOC_ROME_TIER_METROPOLIS_LATIN' },
    { PageId = 'RRW_PEDIA_RANK_URBS',       RankType = 'URBS',       Icon = 'ICON_RRW_RANK_URBS',       LatinTag = 'LOC_ROME_TIER_URBS_LATIN'       },
};
local LAW_PAGE_PREFIX   = 'RRW_PEDIA_LEGES_';
local OVERVIEW_PORTRAIT = 'ICON_RRW_LAUNCHBAR';                      -- ATLAS_RRW_ICONS Index 0（月桂），有 256 档
local LAW_PORTRAIT      = 'ICON_NOTIFICATION_ROME_LAW_AVAILABLE';    -- ATLAS_RRW_ICONS Index 2（铜表 + 金铁笔），有 256 档

-- 这个图标在这个尺寸上解析得到吗。拿不到 IconManager 时当作解析不到。
local function HasIcon(icon, size)
    if icon == nil or IconManager == nil or IconManager.FindIconAtlas == nil then return false; end
    local ok, x, y, sheet = pcall(function() return IconManager:FindIconAtlas(icon, size); end);
    return ok and sheet ~= nil;
end

local function RankRow(rankType)
    if GameInfo.RRW_CityRanks == nil then return nil; end
    for row in GameInfo.RRW_CityRanks() do
        if row.RankType == rankType then return row; end
    end
    return nil;
end

-- 与原版 Simple 版面同一套：按版面声明的章节顺序，标题 / 正文都从数据库取。
local function AddChaptersFromDatabase(page)
    local chapters = GetPageChapters(page.PageLayoutId);
    if chapters == nil then return; end
    for _, chapter in ipairs(chapters) do
        local header = GetChapterHeader(page.SectionId, page.PageId, chapter.ChapterId);
        local body   = GetChapterBody(page.SectionId, page.PageId, chapter.ChapterId);
        if body ~= nil then
            if header ~= nil then
                AddChapter(header, body);
            else
                AddParagraphs(body);
            end
        end
    end
end

-- 右栏：四个城市等级，点击跳到各自的页（HookupIcon 的第三项是搜索词，PageId 精确匹配）。
local function AddRankListBox()
    AddRightColumnStatBox('LOC_RRW_PEDIA_RANK_BOX', function(s)
        s:AddSeparator();
        for _, info in ipairs(RANK_PAGES) do
            local row = RankRow(info.RankType);
            if row ~= nil then
                -- 英文下等级名就是拉丁名（Municipium · Municipium），相同时只写一次。
                local name, latin = L(row.NameTag), L(info.LatinTag);
                local caption = (name == latin) and name or (name .. '  ·  ' .. latin);
                if HasIcon(info.Icon, 50) then
                    s:AddIconLabel({ info.Icon, nil, info.PageId }, caption);
                else
                    s:AddLabel(caption);
                end
            end
        end
        s:AddSeparator();
    end);
end

local function RenderOverview(page)
    SetPageHeader(L('LOC_RRW_PEDIA_GROUP_NAME'));
    SetPageSubHeader(L('LOC_ROME_RANK_PANEL_TITLE_LATIN'));
    -- 右栏要在正文之前加：AddPortrait / AddRightColumnStatBox 把版面切成两栏，
    -- 之后的 AddChapter 才会进左栏（原版各版面都是这个顺序）。
    if HasIcon(OVERVIEW_PORTRAIT, 256) then AddPortrait(OVERVIEW_PORTRAIT); end
    AddRankListBox();
    AddChaptersFromDatabase(page);
end

local function RenderRank(page)
    local info;
    for _, r in ipairs(RANK_PAGES) do
        if r.PageId == page.PageId then info = r; end
    end
    SetPageHeader(page.Title);
    if info ~= nil then SetPageSubHeader(L(info.LatinTag)); end
    AddRankListBox();
    AddChaptersFromDatabase(page);
end

local function RenderLaw(page)
    local stage = tonumber(string.sub(page.PageId, string.len(LAW_PAGE_PREFIX) + 1));
    local stageRow;
    if stage ~= nil and GameInfo.RRW_LawStages ~= nil then
        for row in GameInfo.RRW_LawStages() do
            if row.Stage == stage then stageRow = row; end
        end
    end

    SetPageHeader(page.Title);
    if stageRow == nil then return; end
    SetPageSubHeader(L(stageRow.LatinTag));

    if HasIcon(LAW_PORTRAIT, 256) then AddPortrait(LAW_PORTRAIT); end
    AddRightColumnStatBox('LOC_RRW_PEDIA_LAW_BOX', function(s)
        s:AddSeparator();
        s:AddLabel(L('LOC_RRW_PEDIA_LAW_OPENS', L(stageRow.ConditionTag)));
        s:AddSeparator();
        s:AddLabel(L('LOC_RRW_LEGES_POPUP_CHOOSE'));
        s:AddSeparator();
    end);

    -- 两部法律按 Slot 依次排开，结构完全相同（与颁布弹窗的卡片同序）：
    -- 标题只写法律名称（栏目窄，长标题会溢出）；正文第一段「拉丁名 · 年份」，然后效果、史实。
    -- 「改写：……」那段（RuleTag）不放进百科（0.3.1 玩家反馈：对玩家没用）；颁布弹窗的卡片仍显示它。
    -- 百科不标本地玩家颁布了哪一部（那在颁布弹窗和总览面板的铜表格上看）。
    local laws = {};
    if GameInfo.RRW_Laws ~= nil then
        for row in GameInfo.RRW_Laws() do
            if row.Stage == stage then table.insert(laws, row); end
        end
    end
    table.sort(laws, function(a, b) return a.Slot < b.Slot; end);

    for _, law in ipairs(laws) do
        local paragraphs = { L(law.LatinTag) .. '  ·  ' .. L(law.YearTag), L(law.EffectTag) };
        -- 百科专用的细节段（<法律>_PEDIA_DETAIL）：效果文本保持简短，具体数字只在百科里列出。
        -- 没有定义这个键的法律就不加（Locale.Lookup 查不到会原样返回键名）。
        local detailTag = string.gsub(law.EffectTag, '_EFFECT$', '_PEDIA_DETAIL');
        local has = (Locale.HasTextKey ~= nil and Locale.HasTextKey(detailTag))
                    or (Locale.HasTextKey == nil and L(detailTag) ~= detailTag);
        if has then
            table.insert(paragraphs, L(detailTag));
        end
        table.insert(paragraphs, L(law.HistoryTag));
        AddChapter(L(law.NameTag), paragraphs);
    end
end

PageLayouts["RRW_OrbisRomanus"] = function(page)
    local pageId = page.PageId or '';
    if page.PageLayoutId == 'RRW_PEDIA_LAW' or string.sub(pageId, 1, string.len(LAW_PAGE_PREFIX)) == LAW_PAGE_PREFIX then
        RenderLaw(page);
    elseif page.PageLayoutId == 'RRW_PEDIA_RANK' then
        RenderRank(page);
    else
        RenderOverview(page);
    end
end
