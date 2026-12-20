-- 罗马重做：罗马共同体 —— 百科（Civilopedia）页面组「罗马城市等级与罗马法」
-- criteria = Expansion2，LoadOrder 20000（RRW_DATABASE）。不依赖 HD。
--
-- ---------------------------------------------------------------------------
-- 放在哪：「历史时刻」分区（MOMENTS），自成一个页面组
-- ---------------------------------------------------------------------------
-- 12-19 玩家决定：和 HD 的「中国“天命”着力点」（同一分区，组 SortIndex 71）放在一起，
-- 两者都是文明专属的特殊机制。MOMENTS 分区是资料片原版就有的（Expansion1/2_Civilopedia.xml），
-- 不装 HD 也存在。组 SortIndex 取 75，排在 HD 的着力点（70）和中国着力点（71）之后。
--
-- HD 在 16010（DL_Civilopedia.xml）删的是 CIVILIZATIONS 分区的页面，与 MOMENTS 无关；
-- 本文件在 20000，反正也排在它之后。HD_Last 的 CivilopediaPageExcludes 只排 BUILDINGS 分区。
--
-- ---------------------------------------------------------------------------
-- 页面
-- ---------------------------------------------------------------------------
--   RRW_PEDIA_OVERVIEW           概览：文明能力原文、等级怎么授予、名额、罗马法何时颁布
--   RRW_PEDIA_RANK_<RankType>    四个城市等级各一页：效果 + 如何获得
--   RRW_PEDIA_LEGES_<Stage>      罗马法按颁布时刻每阶一页（铜表 + 一至四阶），并列两个选项
-- PageId 全局唯一即可（CivilopediaSearch 先按 PageId 精确匹配），
-- 所以 LuaEvents.OpenCivilopedia('RRW_PEDIA_RANK_COLONIA') 能直接跳到页
-- （UI/Additions/RRW_UI_Utils.lua 的 RRW_UI.OpenPedia）。
--
-- 版面：三个 PageLayoutId 都用自定义 ScriptTemplate「RRW_OrbisRomanus」，
-- 脚本是 UI/Civilopedia/CivilopediaPage_RRW_OrbisRomanus.lua（ImportFiles 进 VFS，
-- 原版 CivilopediaScreen.lua 的 include("CivilopediaPage_", true) 按前缀自动加载；
-- HD 与 Bavaria 都这样加页面脚本，HD 没有替换 CivilopediaScreen.lua）。
-- 概览与等级页的正文在下面的章节表里；罗马法页的正文由脚本直接读 RRW_LawStages / RRW_Laws，
-- 第四阶换一组候选时百科自动跟随，不用回来改这里。
--
-- 文字一律引用已有 tag（四级描述 LOC_ROME_TIER_*_DESCRIPTION、名额规则 *_QUOTA_RULE、
-- 文明能力 LOC_TRAIT_*_DESCRIPTION、罗马法 LOC_RRW_LAW_*），不重抄数字。
-- 新 tag（组名、页名、章节标题、概览正文）在 Texts/Texts_Pedia.sql。

-- 版面 -> 脚本模板
insert or replace into CivilopediaPageLayouts
  (PageLayoutId,              ScriptTemplate)
values
  ('RRW_PEDIA_OVERVIEW',      'RRW_OrbisRomanus'),
  ('RRW_PEDIA_RANK',          'RRW_OrbisRomanus'),
  ('RRW_PEDIA_LAW',           'RRW_OrbisRomanus');

-- 章节（罗马法页不在这里：章节由脚本按 RRW_Laws 生成）
insert or replace into CivilopediaPageLayoutChapters
  (PageLayoutId,              ChapterId,      SortIndex)
values
  ('RRW_PEDIA_OVERVIEW',      'ABILITY',      10),
  ('RRW_PEDIA_OVERVIEW',      'GRANT',        20),
  ('RRW_PEDIA_OVERVIEW',      'QUOTA',        30),
  ('RRW_PEDIA_OVERVIEW',      'LEGES',        40),
  ('RRW_PEDIA_RANK',          'EFFECT',       10),
  ('RRW_PEDIA_RANK',          'OBTAIN',       20);

-- 页面组
insert or replace into CivilopediaPageGroups
  (SectionId,         PageGroupId,            Name,                         Tooltip,  VisibleIfEmpty,  SortIndex)
values
  ('MOMENTS',         'RRW_ORBIS_ROMANUS',    'LOC_RRW_PEDIA_GROUP_NAME',   NULL,     0,               75);

-- 页面。组内按 SortIndex 排：概览、四个等级（由低到高）、五阶罗马法（按颁布先后）。
insert or replace into CivilopediaPages
  (SectionId,         PageId,                        PageGroupId,           PageLayoutId,           Name,                               Tooltip,  SortIndex)
values
  ('MOMENTS',         'RRW_PEDIA_OVERVIEW',          'RRW_ORBIS_ROMANUS',   'RRW_PEDIA_OVERVIEW',   'LOC_RRW_PEDIA_OVERVIEW_NAME',      NULL,     1),
  ('MOMENTS',         'RRW_PEDIA_RANK_MUNICIPIUM',   'RRW_ORBIS_ROMANUS',   'RRW_PEDIA_RANK',       'LOC_ROME_TIER_MUNICIPIUM_NAME',    NULL,     2),
  ('MOMENTS',         'RRW_PEDIA_RANK_COLONIA',      'RRW_ORBIS_ROMANUS',   'RRW_PEDIA_RANK',       'LOC_ROME_TIER_COLONIA_NAME',       NULL,     3),
  ('MOMENTS',         'RRW_PEDIA_RANK_METROPOLIS',   'RRW_ORBIS_ROMANUS',   'RRW_PEDIA_RANK',       'LOC_ROME_TIER_METROPOLIS_NAME',    NULL,     4),
  ('MOMENTS',         'RRW_PEDIA_RANK_URBS',         'RRW_ORBIS_ROMANUS',   'RRW_PEDIA_RANK',       'LOC_ROME_TIER_URBS_NAME',          NULL,     5),
  ('MOMENTS',         'RRW_PEDIA_LEGES_0',           'RRW_ORBIS_ROMANUS',   'RRW_PEDIA_LAW',        'LOC_RRW_PEDIA_LEGES_0_NAME',       NULL,     10),
  ('MOMENTS',         'RRW_PEDIA_LEGES_1',           'RRW_ORBIS_ROMANUS',   'RRW_PEDIA_LAW',        'LOC_RRW_PEDIA_LEGES_1_NAME',       NULL,     11),
  ('MOMENTS',         'RRW_PEDIA_LEGES_2',           'RRW_ORBIS_ROMANUS',   'RRW_PEDIA_LAW',        'LOC_RRW_PEDIA_LEGES_2_NAME',       NULL,     12),
  ('MOMENTS',         'RRW_PEDIA_LEGES_3',           'RRW_ORBIS_ROMANUS',   'RRW_PEDIA_LAW',        'LOC_RRW_PEDIA_LEGES_3_NAME',       NULL,     13),
  ('MOMENTS',         'RRW_PEDIA_LEGES_4',           'RRW_ORBIS_ROMANUS',   'RRW_PEDIA_LAW',        'LOC_RRW_PEDIA_LEGES_4_NAME',       NULL,     14);

-- 章节标题
insert or replace into CivilopediaPageChapterHeaders
  (SectionId,         PageId,                        ChapterId,   Header)
values
  ('MOMENTS',         'RRW_PEDIA_OVERVIEW',          'ABILITY',   'LOC_RRW_PEDIA_CH_ABILITY'),
  ('MOMENTS',         'RRW_PEDIA_OVERVIEW',          'GRANT',     'LOC_RRW_PEDIA_CH_GRANT'),
  ('MOMENTS',         'RRW_PEDIA_OVERVIEW',          'QUOTA',     'LOC_RRW_PEDIA_CH_QUOTA'),
  ('MOMENTS',         'RRW_PEDIA_OVERVIEW',          'LEGES',     'LOC_RRW_LEGES_PANEL_TITLE'),
  ('MOMENTS',         'RRW_PEDIA_RANK_MUNICIPIUM',   'EFFECT',    'LOC_RRW_PEDIA_CH_EFFECT'),
  ('MOMENTS',         'RRW_PEDIA_RANK_MUNICIPIUM',   'OBTAIN',    'LOC_RRW_PEDIA_CH_OBTAIN'),
  ('MOMENTS',         'RRW_PEDIA_RANK_COLONIA',      'EFFECT',    'LOC_RRW_PEDIA_CH_EFFECT'),
  ('MOMENTS',         'RRW_PEDIA_RANK_COLONIA',      'OBTAIN',    'LOC_RRW_PEDIA_CH_OBTAIN'),
  ('MOMENTS',         'RRW_PEDIA_RANK_METROPOLIS',   'EFFECT',    'LOC_RRW_PEDIA_CH_EFFECT'),
  ('MOMENTS',         'RRW_PEDIA_RANK_METROPOLIS',   'OBTAIN',    'LOC_RRW_PEDIA_CH_OBTAIN'),
  ('MOMENTS',         'RRW_PEDIA_RANK_URBS',         'EFFECT',    'LOC_RRW_PEDIA_CH_EFFECT'),
  ('MOMENTS',         'RRW_PEDIA_RANK_URBS',         'OBTAIN',    'LOC_RRW_PEDIA_CH_OBTAIN');

-- 章节正文：一段一行，SortIndex 从 1 起。
-- 等级页的「效果」直接用四级描述（与城市等级面板悬停提示同一个 tag），
-- 「如何获得」用名额规则；罗马不走名额，写一句「只属于首都」。
insert or replace into CivilopediaPageChapterParagraphs
  (SectionId,         PageId,                        ChapterId,   Paragraph,                                                 SortIndex)
values
  ('MOMENTS',         'RRW_PEDIA_OVERVIEW',          'ABILITY',   'LOC_TRAIT_CIVILIZATION_ALL_ROADS_TO_ROME_DESCRIPTION',    1),
  ('MOMENTS',         'RRW_PEDIA_OVERVIEW',          'GRANT',     'LOC_RRW_PEDIA_GRANT_1',                                   1),
  ('MOMENTS',         'RRW_PEDIA_OVERVIEW',          'GRANT',     'LOC_RRW_PEDIA_GRANT_2',                                   2),
  ('MOMENTS',         'RRW_PEDIA_OVERVIEW',          'GRANT',     'LOC_RRW_PEDIA_GRANT_3',                                   3),
  ('MOMENTS',         'RRW_PEDIA_OVERVIEW',          'QUOTA',     'LOC_RRW_PEDIA_QUOTA_1',                                   1),
  ('MOMENTS',         'RRW_PEDIA_OVERVIEW',          'QUOTA',     'LOC_RRW_PEDIA_QUOTA_2',                                   2),
  ('MOMENTS',         'RRW_PEDIA_OVERVIEW',          'QUOTA',     'LOC_RRW_PEDIA_QUOTA_3',                                   3),
  ('MOMENTS',         'RRW_PEDIA_OVERVIEW',          'QUOTA',     'LOC_RRW_PEDIA_QUOTA_4',                                   4),
  ('MOMENTS',         'RRW_PEDIA_OVERVIEW',          'LEGES',     'LOC_RRW_PEDIA_LEGES_1',                                   1),
  ('MOMENTS',         'RRW_PEDIA_OVERVIEW',          'LEGES',     'LOC_RRW_PEDIA_LEGES_2',                                   2),
  ('MOMENTS',         'RRW_PEDIA_OVERVIEW',          'LEGES',     'LOC_RRW_PEDIA_LEGES_3',                                   3),
  ('MOMENTS',         'RRW_PEDIA_RANK_MUNICIPIUM',   'EFFECT',    'LOC_ROME_TIER_MUNICIPIUM_DESCRIPTION',                    1),
  ('MOMENTS',         'RRW_PEDIA_RANK_MUNICIPIUM',   'OBTAIN',    'LOC_ROME_TIER_MUNICIPIUM_QUOTA_RULE',                     1),
  ('MOMENTS',         'RRW_PEDIA_RANK_COLONIA',      'EFFECT',    'LOC_ROME_TIER_COLONIA_DESCRIPTION',                       1),
  ('MOMENTS',         'RRW_PEDIA_RANK_COLONIA',      'OBTAIN',    'LOC_ROME_TIER_COLONIA_QUOTA_RULE',                        1),
  ('MOMENTS',         'RRW_PEDIA_RANK_COLONIA',      'OBTAIN',    'LOC_RRW_PEDIA_SEE_OVERVIEW',                              2),
  ('MOMENTS',         'RRW_PEDIA_RANK_METROPOLIS',   'EFFECT',    'LOC_ROME_TIER_METROPOLIS_DESCRIPTION',                    1),
  ('MOMENTS',         'RRW_PEDIA_RANK_METROPOLIS',   'OBTAIN',    'LOC_ROME_TIER_METROPOLIS_QUOTA_RULE',                     1),
  ('MOMENTS',         'RRW_PEDIA_RANK_METROPOLIS',   'OBTAIN',    'LOC_RRW_PEDIA_SEE_OVERVIEW',                              2),
  ('MOMENTS',         'RRW_PEDIA_RANK_URBS',         'EFFECT',    'LOC_ROME_TIER_URBS_DESCRIPTION',                          1),
  ('MOMENTS',         'RRW_PEDIA_RANK_URBS',         'OBTAIN',    'LOC_RRW_PEDIA_URBS_OBTAIN',                               1);

-- 搜索词。页名之外再喂拉丁名，两种叫法都搜得到；罗马法页把两部法律的中文名与拉丁名都挂上，
-- 搜「晋升阶梯」「Pax Romana」能直接落到所在那一阶。Term 列是 LocalizedText，放 tag。
insert or replace into CivilopediaPageSearchTerms
  (SectionId,         PageId,                        Term)
values
  ('MOMENTS',         'RRW_PEDIA_OVERVIEW',          'LOC_ROME_RANK_PANEL_TITLE_LATIN'),
  ('MOMENTS',         'RRW_PEDIA_OVERVIEW',          'LOC_TRAIT_CIVILIZATION_ALL_ROADS_TO_ROME_NAME'),
  ('MOMENTS',         'RRW_PEDIA_RANK_MUNICIPIUM',   'LOC_ROME_TIER_MUNICIPIUM_LATIN'),
  ('MOMENTS',         'RRW_PEDIA_RANK_COLONIA',      'LOC_ROME_TIER_COLONIA_LATIN'),
  ('MOMENTS',         'RRW_PEDIA_RANK_METROPOLIS',   'LOC_ROME_TIER_METROPOLIS_LATIN'),
  ('MOMENTS',         'RRW_PEDIA_RANK_URBS',         'LOC_ROME_TIER_URBS_LATIN');

insert or replace into CivilopediaPageSearchTerms (SectionId, PageId, Term)
select 'MOMENTS',       'RRW_PEDIA_LEGES_' || Stage, NameTag  from RRW_Laws;
insert or replace into CivilopediaPageSearchTerms (SectionId, PageId, Term)
select 'MOMENTS',       'RRW_PEDIA_LEGES_' || Stage, LatinTag from RRW_Laws;
