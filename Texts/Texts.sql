-- 罗马重做：罗马共同体 —— 全部文本（原版态）
-- 文本来源：rome-rework-spec.md §12，逐字照抄，不要改写。
-- 约定（localization-plan §7.2）：双引号、列对齐、中文块与英文块逐行同序。
-- 只有 en_US（走 EnglishText）与 zh_Hans_CN 两种语言。
-- HD 态的追加文本见 Texts/Text_HD.sql。

insert or replace into EnglishText
  (Tag,                                                     Text)
values
  -- §12.1 文明特色能力（沿用现有 TraitType，只替换文本）
  ("LOC_TRAIT_CIVILIZATION_ALL_ROADS_TO_ROME_NAME",          "Orbis Romanus"),
  -- 0.2.18 起是简版：中文为设计方定稿原文，只讲体系、名额规则与罗马的定位。
  -- 各级的具体数值与翻倍条件都在游戏内悬停提示里（四级描述 + *_QUOTA_RULE），这里不重复。
  -- TODO: 待设计方复核 —— 英文由实现方对齐，非设计方原文。
  ("LOC_TRAIT_CIVILIZATION_ALL_ROADS_TO_ROME_DESCRIPTION",   "You can promote cities from Municipium to Colonia and Metropolis, unlocking powerful effects as their rank rises and the game progresses. You gain one Colonia grant for every two cities you own, and one Metropolis grant for each government tier you unlock. Your [ICON_Capital] Capital holds the unique highest rank, Urbs, which brings special bonuses to domestic [ICON_TradeRoute] Trade Routes and enacts five Roman laws over the course of the game, each a choice between two that rewrites one rule of the ranks."),

  -- §12.2 四个等级
  ("LOC_ROME_TIER_MUNICIPIUM_NAME",                          "Municipium"),
  ("LOC_ROME_TIER_MUNICIPIUM_DESCRIPTION",                   "Districts immediately complete 20% of their production when construction begins.[NEWLINE]+0.4 [ICON_FOOD] Food and [ICON_PRODUCTION] Production per [ICON_CITIZEN] Citizen, doubled once the city has 3 districts (not counting the City Center).[NEWLINE]Once {LOC_CIVIC_DEFENSIVE_TACTICS_NAME} is unlocked, units that begin their turn in this city's territory gain +1 [ICON_Movement] Movement."),
  ("LOC_ROME_TIER_COLONIA_NAME",                             "Colonia"),
  ("LOC_ROME_TIER_COLONIA_DESCRIPTION",                      "+1 [ICON_TradeRoute] Trade Route capacity.[NEWLINE]When a building is completed, gain [ICON_Gold] Gold equal to 25% of its [ICON_PRODUCTION] Production cost, doubled once this city has 3 specialty districts and doubled again once {LOC_CIVIC_GUILDS_NAME} is unlocked."),
  ("LOC_ROME_TIER_METROPOLIS_NAME",                          "Metropolis"),
  ("LOC_ROME_TIER_METROPOLIS_DESCRIPTION",                   "+1 district slot.[NEWLINE]Specialists provide +1 corresponding yield, doubled once the city reaches 10 [ICON_CITIZEN] Citizens.[NEWLINE]Once {LOC_CIVIC_CIVIL_SERVICE_NAME} is unlocked, this city's specialty districts gain an additional standard adjacency bonus from each adjacent district."),
  ("LOC_ROME_TIER_URBS_NAME",                                "Urbs"),
  ("LOC_ROME_TIER_URBS_DESCRIPTION",                         "The [ICON_Capital] Capital only.[NEWLINE]+3% [ICON_SCIENCE] Science and [ICON_CULTURE] Culture in Rome for each domestic [ICON_TradeRoute] Trade Route ending in Rome; those Trade Routes also earn the yields Rome would provide as an international destination."),
  -- 各级的名额规则，只进悬停提示（RRW_UI.BuildRankTooltip）。罗马不列：描述以「仅限首都」开头。
  ("LOC_ROME_TIER_MUNICIPIUM_QUOTA_RULE",                    "Every city automatically becomes a Municipium."),
  ("LOC_ROME_TIER_COLONIA_QUOTA_RULE",                       "You gain one Colonia grant for every two cities you own."),
  ("LOC_ROME_TIER_METROPOLIS_QUOTA_RULE",                    "You gain one Metropolis grant for each government tier you unlock."),
  -- 总览面板单城动态悬停提示（RRW_UI.GetRankProgress），每条前面由 Lua 拼 ✓ / ✗ / 圆点。
  ("LOC_ROME_PROG_MUNI_DISTRICT",                            "Districts immediately complete 20% of their production when construction begins"),
  ("LOC_ROME_PROG_MUNI_YIELD",                               "+0.4 [ICON_FOOD] Food and [ICON_PRODUCTION] Production per [ICON_CITIZEN] Citizen (currently +{1_Value})"),
  ("LOC_ROME_PROG_MUNI_DOUBLE",                              "Once this city has {2_Num} districts (not counting the City Center), the [ICON_FOOD] Food and [ICON_PRODUCTION] Production from Citizens is doubled (currently {1_Num}/{2_Num})"),
  ("LOC_ROME_PROG_MUNI_MOVE",                                "Once {LOC_CIVIC_DEFENSIVE_TACTICS_NAME} is unlocked, units that begin their turn in this city's territory gain +1 [ICON_Movement] Movement"),
  ("LOC_ROME_PROG_COLONIA_TRADE",                            "+1 [ICON_TradeRoute] Trade Route capacity"),
  ("LOC_ROME_PROG_COLONIA_REFUND",                           "When a building is completed, gain [ICON_Gold] Gold equal to 25% of its [ICON_PRODUCTION] Production cost (currently {1_Pct}%)"),
  ("LOC_ROME_PROG_COLONIA_DOUBLE",                           "Once this city has {2_Num} specialty districts, the [ICON_Gold] Gold refund is doubled (currently {1_Num}/{2_Num})"),
  ("LOC_ROME_PROG_COLONIA_GUILDS",                           "Once {LOC_CIVIC_GUILDS_NAME} is unlocked, the [ICON_Gold] Gold refund is doubled"),
  ("LOC_ROME_PROG_METRO_SLOT",                               "+1 district slot"),
  ("LOC_ROME_PROG_METRO_EXPERT",                             "Specialists provide +1 of their district's corresponding yield (currently +{1_Num})"),
  ("LOC_ROME_PROG_METRO_DOUBLE",                             "Once this city reaches {2_Num} [ICON_CITIZEN] Citizens, the specialist bonus is doubled (currently {1_Num}/{2_Num})"),
  ("LOC_ROME_PROG_METRO_ADJ",                                "Once {LOC_CIVIC_CIVIL_SERVICE_NAME} is unlocked, this city's specialty districts gain an additional standard adjacency bonus from each adjacent district"),
  ("LOC_ROME_PROG_URBS_TRADE",                               "+{3_Per}% [ICON_SCIENCE] Science and [ICON_CULTURE] Culture in Rome for each domestic [ICON_TradeRoute] Trade Route ending in Rome; those Trade Routes also earn the yields Rome would provide as an international destination (currently {1_Num}: +{2_Pct}%)"),


  -- §12.5 界面字符串（晋升按钮）
  ("LOC_ROME_GRANT_RANK_BUTTON",                             "Grant Higher City Rank"),
  ("LOC_ROME_GRANT_RANK_NO_SLOTS",                           "No grants available"),
  ("LOC_ROME_GRANT_RANK_MAXED",                              "Already at the highest rank"),

  -- 通知（规格书 §4.4 用到，§12 未给文本，由实现方按 §12 语气暂拟）
  -- TODO: 待设计方复核 —— 下面两条通知文本为实现方自拟，非规格书原文。
  -- SUMMARY 的参数顺序照规格书 §4.4(3)：{1_TierName} = 等级名，{2_Amount} = 新增名额数。
  ("LOC_NOTIFICATION_ROME_RANK_AVAILABLE_MESSAGE",           "New city rank grant available"),
  ("LOC_NOTIFICATION_ROME_RANK_AVAILABLE_SUMMARY",           "+{2_Amount} {1_TierName} grant available. Grant it from the city panel or from the Orbis Romanus overview."),

  -- 总览面板的过滤开关。规格书 §4.4(2) 要求「加一个『仅显示可晋升』过滤」，
  -- 但 §12 没给这条 UI 文案。TODO: 待设计方复核 —— 实现方按 §12 语气自拟。
  ("LOC_ROME_RANK_PANEL_FILTER_PROMOTABLE",                  "Show only promotable"),
  -- 过滤后一座城都不剩时的空状态提示，同样是 §12 未覆盖的 UI 文案。
  ("LOC_ROME_RANK_PANEL_EMPTY",                              "No city can be promoted right now."),

  -- 「罗马共同体」总览面板的界面文案（spec §12 未覆盖，随面板重做一并落地）。
  -- TODO: 待设计方复核 —— 拉丁文原样（两种语言相同），中英为实现方拟稿。
  -- 拉丁文取自设计稿效果图.png 上的字样，保持 V 代 U 的碑铭写法。
  ("LOC_ROME_RANK_PANEL_TITLE_LATIN",                           "Orbis Romanus"),
  ("LOC_ROME_RANK_PANEL_FILTER_PROMOTABLE_SUB",                 "Show only upgradeable cities"),
  ("LOC_ROME_RANK_PANEL_COL_CITY",                              "City"),
  ("LOC_ROME_RANK_PANEL_COL_CITY_LATIN",                        "Civitas"),
  ("LOC_ROME_RANK_PANEL_COL_ACTION_LATIN",                      "Actio"),
  ("LOC_ROME_TIER_MUNICIPIUM_LATIN",                            "Municipium"),
  ("LOC_ROME_TIER_COLONIA_LATIN",                               "Colonia"),
  ("LOC_ROME_TIER_METROPOLIS_LATIN",                            "Metropolis"),
  ("LOC_ROME_TIER_URBS_LATIN",                                  "Urbs"),
  ("LOC_ROME_RANK_PANEL_LEGEND_OWNED",                          "Owned"),
  ("LOC_ROME_RANK_PANEL_LEGEND_OWNED_SUB",                      "Owned"),
  ("LOC_ROME_RANK_PANEL_LEGEND_UPGRADABLE",                     "Upgradeable"),
  ("LOC_ROME_RANK_PANEL_LEGEND_UPGRADABLE_SUB",                 "Upgradeable"),
  ("LOC_ROME_RANK_PANEL_LEGEND_LOCKED",                         "Locked"),
  ("LOC_ROME_RANK_PANEL_LEGEND_LOCKED_SUB",                     "Locked"),
  ("LOC_ROME_RANK_PANEL_URBS_SUBTITLE",                         "The Eternal City · Capital of the World"),
  ("LOC_ROME_RANK_PANEL_URBS_BADGE",                            "Rome"),
  ("LOC_ROME_RANK_PANEL_GRANT_SHORT",                           "Grant");

insert or replace into LocalizedText
  (Language,      Tag,                                                     Text)
values
  -- §12.1 文明特色能力
  ("zh_Hans_CN",  "LOC_TRAIT_CIVILIZATION_ALL_ROADS_TO_ROME_NAME",         "罗马共同体"),
  ("zh_Hans_CN",  "LOC_TRAIT_CIVILIZATION_ALL_ROADS_TO_ROME_DESCRIPTION",  "您可以将城市从「自治市」晋升为「特许市」和「都会」，随等级提高和游戏进程发展逐渐解锁强力效果。每拥有两座城市获得一个「特许市」名额，每解锁一级政体获得一个「都会」名额。[ICON_Capital] 首都拥有唯一最高等级「罗马」，给国内 [ICON_TradeRoute] 贸易路线带来独特加成。整局还会颁布五部罗马法，每部二选一，各自改写一条等级规则。"),

  -- §12.2 四个等级
  ("zh_Hans_CN",  "LOC_ROME_TIER_MUNICIPIUM_NAME",                         "自治市"),
  ("zh_Hans_CN",  "LOC_ROME_TIER_MUNICIPIUM_DESCRIPTION",                  "建造区域时立即完成20%的建造进度。[NEWLINE]每 [ICON_CITIZEN] 人口+0.4 [ICON_FOOD] 食物和 [ICON_PRODUCTION] 生产力，建成3个区域（不含市中心）后翻倍。[NEWLINE]解锁{LOC_CIVIC_DEFENSIVE_TACTICS_NAME}后，在本城领土内开始回合的单位+1 [ICON_Movement] 移动力。"),
  ("zh_Hans_CN",  "LOC_ROME_TIER_COLONIA_NAME",                            "特许市"),
  ("zh_Hans_CN",  "LOC_ROME_TIER_COLONIA_DESCRIPTION",                     "+1 [ICON_TradeRoute] 贸易路线容量。[NEWLINE]建筑建成时，获得相当于其 [ICON_PRODUCTION] 生产力消耗25%的 [ICON_Gold] 金币，分别在本城拥有3个专业化区域和解锁{LOC_CIVIC_GUILDS_NAME}后翻倍。"),
  ("zh_Hans_CN",  "LOC_ROME_TIER_METROPOLIS_NAME",                         "都会"),
  ("zh_Hans_CN",  "LOC_ROME_TIER_METROPOLIS_DESCRIPTION",                  "+1区域位。[NEWLINE]专家额外提供+1所在区域的对应产出，达到10 [ICON_CITIZEN] 人口后翻倍。[NEWLINE]解锁{LOC_CIVIC_CIVIL_SERVICE_NAME}后，本城的专业化区域从每个相邻区域获得额外的标准相邻加成。"),
  ("zh_Hans_CN",  "LOC_ROME_TIER_URBS_NAME",                               "罗马"),
  ("zh_Hans_CN",  "LOC_ROME_TIER_URBS_DESCRIPTION",                        "仅限 [ICON_Capital] 首都。每条以罗马为终点的国内 [ICON_TradeRoute] 贸易路线给罗马提供+3% [ICON_SCIENCE] 科技值和 [ICON_CULTURE] 文化值；这些贸易路线额外获得罗马作为国际目的地时的产出。"),
  -- 各级的名额规则，只进悬停提示（RRW_UI.BuildRankTooltip）。罗马不列：描述以「仅限首都」开头。
  ("zh_Hans_CN",  "LOC_ROME_TIER_MUNICIPIUM_QUOTA_RULE",                  "所有城市自动成为「自治市」。"),
  ("zh_Hans_CN",  "LOC_ROME_TIER_COLONIA_QUOTA_RULE",                     "每拥有两座城市获得一个「特许市」名额。"),
  ("zh_Hans_CN",  "LOC_ROME_TIER_METROPOLIS_QUOTA_RULE",                  "每解锁一级政体获得一个「都会」名额。"),
  -- 总览面板单城动态悬停提示（RRW_UI.GetRankProgress），每条前面由 Lua 拼 ✓ / ✗ / 圆点。
  ("zh_Hans_CN",  "LOC_ROME_PROG_MUNI_DISTRICT",                          "建造区域时立即完成20%的建造进度"),
  ("zh_Hans_CN",  "LOC_ROME_PROG_MUNI_YIELD",                             "每 [ICON_CITIZEN] 人口+0.4 [ICON_FOOD] 食物和 [ICON_PRODUCTION] 生产力（当前：+{1_Value}）"),
  ("zh_Hans_CN",  "LOC_ROME_PROG_MUNI_DOUBLE",                            "本城建成{2_Num}个区域（不含市中心）后，人口提供的 [ICON_FOOD] 食物和 [ICON_PRODUCTION] 生产力翻倍（当前：{1_Num}/{2_Num}）"),
  ("zh_Hans_CN",  "LOC_ROME_PROG_MUNI_MOVE",                              "解锁{LOC_CIVIC_DEFENSIVE_TACTICS_NAME}后，在本城领土内开始回合的单位+1 [ICON_Movement] 移动力"),
  ("zh_Hans_CN",  "LOC_ROME_PROG_COLONIA_TRADE",                          "+1 [ICON_TradeRoute] 贸易路线容量"),
  ("zh_Hans_CN",  "LOC_ROME_PROG_COLONIA_REFUND",                         "建筑建成时，获得数额等同于其 [ICON_PRODUCTION] 生产力消耗25%的 [ICON_Gold] 金币（当前：{1_Pct}%）"),
  ("zh_Hans_CN",  "LOC_ROME_PROG_COLONIA_DOUBLE",                         "本城拥有{2_Num}个专业化区域后，返还的 [ICON_Gold] 金币翻倍（当前：{1_Num}/{2_Num}）"),
  ("zh_Hans_CN",  "LOC_ROME_PROG_COLONIA_GUILDS",                         "解锁{LOC_CIVIC_GUILDS_NAME}后，返还的 [ICON_Gold] 金币翻倍"),
  ("zh_Hans_CN",  "LOC_ROME_PROG_METRO_SLOT",                             "+1区域位"),
  ("zh_Hans_CN",  "LOC_ROME_PROG_METRO_EXPERT",                           "专家额外提供+1所在区域的对应产出（当前：+{1_Num}）"),
  ("zh_Hans_CN",  "LOC_ROME_PROG_METRO_DOUBLE",                           "本城达到{2_Num} [ICON_CITIZEN] 人口后，专家的额外产出翻倍（当前：{1_Num}/{2_Num}）"),
  ("zh_Hans_CN",  "LOC_ROME_PROG_METRO_ADJ",                              "解锁{LOC_CIVIC_CIVIL_SERVICE_NAME}后，本城的专业化区域从每个相邻区域获得额外的标准相邻加成"),
  ("zh_Hans_CN",  "LOC_ROME_PROG_URBS_TRADE",                             "每条以罗马为终点的国内 [ICON_TradeRoute] 贸易路线给罗马提供+{3_Per}% [ICON_SCIENCE] 科技值和 [ICON_CULTURE] 文化值，并额外获得罗马作为国际目的地时的产出（当前：{1_Num}条，+{2_Pct}%）"),


  -- §12.5 界面字符串（晋升按钮）
  ("zh_Hans_CN",  "LOC_ROME_GRANT_RANK_BUTTON",                            "授予更高城市等级"),
  ("zh_Hans_CN",  "LOC_ROME_GRANT_RANK_NO_SLOTS",                          "名额不足"),
  ("zh_Hans_CN",  "LOC_ROME_GRANT_RANK_MAXED",                             "已是最高等级"),

  -- 通知
  -- TODO: 待设计方复核 —— 下面两条通知文本为实现方自拟，非规格书原文。
  ("zh_Hans_CN",  "LOC_NOTIFICATION_ROME_RANK_AVAILABLE_MESSAGE",          "新的城市等级名额可用"),
  ("zh_Hans_CN",  "LOC_NOTIFICATION_ROME_RANK_AVAILABLE_SUMMARY",          "「{1_TierName}」名额+{2_Amount}。可在城市面板或「罗马共同体」总览中授予。"),

  -- 总览面板的过滤开关与空状态（规格书 §4.4(2) 要求，§12 未给文案）
  -- TODO: 待设计方复核 —— 实现方自拟。
  ("zh_Hans_CN",  "LOC_ROME_RANK_PANEL_FILTER_PROMOTABLE",                 "仅显示可晋升"),
  ("zh_Hans_CN",  "LOC_ROME_RANK_PANEL_EMPTY",                             "当前没有可晋升的城市。"),

  -- 「罗马共同体」总览面板的界面文案（spec §12 未覆盖，随面板重做一并落地）。
  -- TODO: 待设计方复核 —— 拉丁文原样（两种语言相同），中英为实现方拟稿。
  -- 拉丁文取自设计稿效果图.png 上的字样，保持 V 代 U 的碑铭写法。
  ("zh_Hans_CN",  "LOC_ROME_RANK_PANEL_TITLE_LATIN",                        "Orbis Romanus"),
  ("zh_Hans_CN",  "LOC_ROME_RANK_PANEL_FILTER_PROMOTABLE_SUB",              "仅列出现在就能晋升的城市"),
  ("zh_Hans_CN",  "LOC_ROME_RANK_PANEL_COL_CITY",                           "城市"),
  ("zh_Hans_CN",  "LOC_ROME_RANK_PANEL_COL_CITY_LATIN",                     "Civitas"),
  ("zh_Hans_CN",  "LOC_ROME_RANK_PANEL_COL_ACTION_LATIN",                   "Actio"),
  ("zh_Hans_CN",  "LOC_ROME_TIER_MUNICIPIUM_LATIN",                         "Municipium"),
  ("zh_Hans_CN",  "LOC_ROME_TIER_COLONIA_LATIN",                            "Colonia"),
  ("zh_Hans_CN",  "LOC_ROME_TIER_METROPOLIS_LATIN",                         "Metropolis"),
  ("zh_Hans_CN",  "LOC_ROME_TIER_URBS_LATIN",                               "Urbs"),
  ("zh_Hans_CN",  "LOC_ROME_RANK_PANEL_LEGEND_OWNED",                       "已拥有"),
  ("zh_Hans_CN",  "LOC_ROME_RANK_PANEL_LEGEND_OWNED_SUB",                   "Owned"),
  ("zh_Hans_CN",  "LOC_ROME_RANK_PANEL_LEGEND_UPGRADABLE",                  "可晋升"),
  ("zh_Hans_CN",  "LOC_ROME_RANK_PANEL_LEGEND_UPGRADABLE_SUB",              "Upgradeable"),
  ("zh_Hans_CN",  "LOC_ROME_RANK_PANEL_LEGEND_LOCKED",                      "未开放"),
  ("zh_Hans_CN",  "LOC_ROME_RANK_PANEL_LEGEND_LOCKED_SUB",                  "Locked"),
  ("zh_Hans_CN",  "LOC_ROME_RANK_PANEL_URBS_SUBTITLE",                      "永恒之城 · 世界之都"),
  ("zh_Hans_CN",  "LOC_ROME_RANK_PANEL_URBS_BADGE",                         "罗马"),
  ("zh_Hans_CN",  "LOC_ROME_RANK_PANEL_GRANT_SHORT",                        "授予");

-- §12.4 水渠：在现有描述里插入「可立即建造完成」。
--
-- **位置是第二句，不是末尾。** 原版水渠的描述本来就长（六七句），
-- 追加到末尾等于把罗马 UD 唯一的特性埋在一大段通用说明后面，玩家扫不到。
-- 所以插在**第一个 [NEWLINE] 之前**：第一句保持「这是什么」（罗马特色区域，
-- 取代蓄水池），紧接着就是「可立即建造完成」，然后才是原有的一堆产出说明。
--
-- 实现：用 instr() 找第一个 [NEWLINE]，把句子夹进去。
--   substr(Text, 1, instr - 1) || '[NEWLINE]<句子>' || substr(Text, instr)
-- 找不到 [NEWLINE] 的退化情况（上游把描述改成单句）才退回末尾追加。
--
-- 幂等护栏 `Text not like '%...%'` 必须留着：前端与游戏内各加载一次，
-- 不加会插两遍。
--
-- **铁律：EnglishText 是视图不是表，不能 update。** 它只有 INSTEAD OF INSERT 触发器
-- （CREATE VIEW EnglishText AS SELECT ... FROM LocalizedText WHERE Language = 'en_US'），
-- 写 `update EnglishText ...` 会直接抛 "cannot modify EnglishText because it is a view"。
-- 所以英文也必须走 LocalizedText + Language = 'en_US'。
-- （`insert or replace into EnglishText` 可以，但那是整行替换，不能用于插入。）
-- 原版态的 tag 是 LOC_DISTRICT_BATH_DESCRIPTION（Districts.Description 的默认值）。
-- HD 态与区域扩展态见 Texts/Text_HD.sql。

update LocalizedText
   set Text = substr(Text, 1, instr(Text, '[NEWLINE]') - 1)
              || '[NEWLINE]Can be completed instantly.'
              || substr(Text, instr(Text, '[NEWLINE]'))
 where Language = 'en_US' and Tag = 'LOC_DISTRICT_BATH_DESCRIPTION'
   and instr(Text, '[NEWLINE]') > 0
   and Text not like '%Can be completed instantly.%';

update LocalizedText set Text = Text || '[NEWLINE]Can be completed instantly.'
 where Language = 'en_US' and Tag = 'LOC_DISTRICT_BATH_DESCRIPTION'
   and instr(Text, '[NEWLINE]') = 0
   and Text not like '%Can be completed instantly.%';

update LocalizedText
   set Text = substr(Text, 1, instr(Text, '[NEWLINE]') - 1)
              || '[NEWLINE]可立即建造完成。'
              || substr(Text, instr(Text, '[NEWLINE]'))
 where Language = 'zh_Hans_CN' and Tag = 'LOC_DISTRICT_BATH_DESCRIPTION'
   and instr(Text, '[NEWLINE]') > 0
   and Text not like '%可立即建造完成%';

update LocalizedText set Text = Text || '[NEWLINE]可立即建造完成。'
 where Language = 'zh_Hans_CN' and Tag = 'LOC_DISTRICT_BATH_DESCRIPTION'
   and instr(Text, '[NEWLINE]') = 0
   and Text not like '%可立即建造完成%';

-- ---------------------------------------------------------------------------
-- 都会专家 dummy 的显示名与说明（Database/UA_Ranks.sql 5.2）
-- ---------------------------------------------------------------------------
-- 照 HD 给马拉卡纳 / 湿婆神庙 dummy 的写法（HD_Text_Wonders.sql）：按产出着色的
-- 「专家产出已提升」/「Specialists yield bonus」，说明写来源与数值。
-- 数值 = 1 份对应产出的现值；HD 若改 DistrictCorrespondingYieldType_HD，这里要跟着改。
insert or replace into EnglishText
  (Tag,                                                      Text)
values
  ("LOC_BUILDING_RRW_EXPERT_CAMPUS_NAME",                        "[COLOR:ResScienceLabelCS]Specialists yield bonus[ENDCOLOR]"),
  ("LOC_BUILDING_RRW_EXPERT_CAMPUS_DESCRIPTION",                 "{LOC_ROME_TIER_METROPOLIS_NAME}: Citizens working in this district provide +1 [ICON_SCIENCE] Science."),
  ("LOC_BUILDING_RRW_EXPERT_CAMPUS_2_DESCRIPTION",               "{LOC_ROME_TIER_METROPOLIS_NAME} (10 [ICON_CITIZEN] Citizens): Citizens working in this district provide +1 [ICON_SCIENCE] Science."),
  ("LOC_BUILDING_RRW_EXPERT_COMMERCIAL_HUB_NAME",                "[COLOR:ResGoldLabelCS]Specialists yield bonus[ENDCOLOR]"),
  ("LOC_BUILDING_RRW_EXPERT_COMMERCIAL_HUB_DESCRIPTION",         "{LOC_ROME_TIER_METROPOLIS_NAME}: Citizens working in this district provide +3 [ICON_Gold] Gold."),
  ("LOC_BUILDING_RRW_EXPERT_COMMERCIAL_HUB_2_DESCRIPTION",       "{LOC_ROME_TIER_METROPOLIS_NAME} (10 [ICON_CITIZEN] Citizens): Citizens working in this district provide +3 [ICON_Gold] Gold."),
  ("LOC_BUILDING_RRW_EXPERT_ENCAMPMENT_NAME",                    "[COLOR:ResProductionLabelCS]Specialists yield bonus[ENDCOLOR]"),
  ("LOC_BUILDING_RRW_EXPERT_ENCAMPMENT_DESCRIPTION",             "{LOC_ROME_TIER_METROPOLIS_NAME}: Citizens working in this district provide +1 [ICON_PRODUCTION] Production."),
  ("LOC_BUILDING_RRW_EXPERT_ENCAMPMENT_2_DESCRIPTION",           "{LOC_ROME_TIER_METROPOLIS_NAME} (10 [ICON_CITIZEN] Citizens): Citizens working in this district provide +1 [ICON_PRODUCTION] Production."),
  ("LOC_BUILDING_RRW_EXPERT_HARBOR_NAME",                        "[COLOR:ResGoldLabelCS]Specialists yield bonus[ENDCOLOR]"),
  ("LOC_BUILDING_RRW_EXPERT_HARBOR_DESCRIPTION",                 "{LOC_ROME_TIER_METROPOLIS_NAME}: Citizens working in this district provide +3 [ICON_Gold] Gold."),
  ("LOC_BUILDING_RRW_EXPERT_HARBOR_2_DESCRIPTION",               "{LOC_ROME_TIER_METROPOLIS_NAME} (10 [ICON_CITIZEN] Citizens): Citizens working in this district provide +3 [ICON_Gold] Gold."),
  ("LOC_BUILDING_RRW_EXPERT_HOLY_SITE_NAME",                     "[COLOR:ResFaithLabelCS]Specialists yield bonus[ENDCOLOR]"),
  ("LOC_BUILDING_RRW_EXPERT_HOLY_SITE_DESCRIPTION",              "{LOC_ROME_TIER_METROPOLIS_NAME}: Citizens working in this district provide +1 [ICON_FAITH] Faith."),
  ("LOC_BUILDING_RRW_EXPERT_HOLY_SITE_2_DESCRIPTION",            "{LOC_ROME_TIER_METROPOLIS_NAME} (10 [ICON_CITIZEN] Citizens): Citizens working in this district provide +1 [ICON_FAITH] Faith."),
  ("LOC_BUILDING_RRW_EXPERT_INDUSTRIAL_ZONE_NAME",               "[COLOR:ResProductionLabelCS]Specialists yield bonus[ENDCOLOR]"),
  ("LOC_BUILDING_RRW_EXPERT_INDUSTRIAL_ZONE_DESCRIPTION",        "{LOC_ROME_TIER_METROPOLIS_NAME}: Citizens working in this district provide +1 [ICON_PRODUCTION] Production."),
  ("LOC_BUILDING_RRW_EXPERT_INDUSTRIAL_ZONE_2_DESCRIPTION",      "{LOC_ROME_TIER_METROPOLIS_NAME} (10 [ICON_CITIZEN] Citizens): Citizens working in this district provide +1 [ICON_PRODUCTION] Production."),
  ("LOC_BUILDING_RRW_EXPERT_THEATER_NAME",                       "[COLOR:ResCultureLabelCS]Specialists yield bonus[ENDCOLOR]"),
  ("LOC_BUILDING_RRW_EXPERT_THEATER_DESCRIPTION",                "{LOC_ROME_TIER_METROPOLIS_NAME}: Citizens working in this district provide +1 [ICON_CULTURE] Culture."),
  ("LOC_BUILDING_RRW_EXPERT_THEATER_2_DESCRIPTION",              "{LOC_ROME_TIER_METROPOLIS_NAME} (10 [ICON_CITIZEN] Citizens): Citizens working in this district provide +1 [ICON_CULTURE] Culture.");

insert or replace into LocalizedText
  (Language,      Tag,                                                      Text)
values
  ("zh_Hans_CN",  "LOC_BUILDING_RRW_EXPERT_CAMPUS_NAME",                        "[COLOR:ResScienceLabelCS]专家产出已提升[ENDCOLOR]"),
  ("zh_Hans_CN",  "LOC_BUILDING_RRW_EXPERT_CAMPUS_DESCRIPTION",                 "{LOC_ROME_TIER_METROPOLIS_NAME}：专家额外+1 [ICON_SCIENCE] 科技值。"),
  ("zh_Hans_CN",  "LOC_BUILDING_RRW_EXPERT_CAMPUS_2_DESCRIPTION",               "{LOC_ROME_TIER_METROPOLIS_NAME}（10 [ICON_CITIZEN] 人口）：专家额外+1 [ICON_SCIENCE] 科技值。"),
  ("zh_Hans_CN",  "LOC_BUILDING_RRW_EXPERT_COMMERCIAL_HUB_NAME",                "[COLOR:ResGoldLabelCS]专家产出已提升[ENDCOLOR]"),
  ("zh_Hans_CN",  "LOC_BUILDING_RRW_EXPERT_COMMERCIAL_HUB_DESCRIPTION",         "{LOC_ROME_TIER_METROPOLIS_NAME}：专家额外+3 [ICON_Gold] 金币。"),
  ("zh_Hans_CN",  "LOC_BUILDING_RRW_EXPERT_COMMERCIAL_HUB_2_DESCRIPTION",       "{LOC_ROME_TIER_METROPOLIS_NAME}（10 [ICON_CITIZEN] 人口）：专家额外+3 [ICON_Gold] 金币。"),
  ("zh_Hans_CN",  "LOC_BUILDING_RRW_EXPERT_ENCAMPMENT_NAME",                    "[COLOR:ResProductionLabelCS]专家产出已提升[ENDCOLOR]"),
  ("zh_Hans_CN",  "LOC_BUILDING_RRW_EXPERT_ENCAMPMENT_DESCRIPTION",             "{LOC_ROME_TIER_METROPOLIS_NAME}：专家额外+1 [ICON_PRODUCTION] 生产力。"),
  ("zh_Hans_CN",  "LOC_BUILDING_RRW_EXPERT_ENCAMPMENT_2_DESCRIPTION",           "{LOC_ROME_TIER_METROPOLIS_NAME}（10 [ICON_CITIZEN] 人口）：专家额外+1 [ICON_PRODUCTION] 生产力。"),
  ("zh_Hans_CN",  "LOC_BUILDING_RRW_EXPERT_HARBOR_NAME",                        "[COLOR:ResGoldLabelCS]专家产出已提升[ENDCOLOR]"),
  ("zh_Hans_CN",  "LOC_BUILDING_RRW_EXPERT_HARBOR_DESCRIPTION",                 "{LOC_ROME_TIER_METROPOLIS_NAME}：专家额外+3 [ICON_Gold] 金币。"),
  ("zh_Hans_CN",  "LOC_BUILDING_RRW_EXPERT_HARBOR_2_DESCRIPTION",               "{LOC_ROME_TIER_METROPOLIS_NAME}（10 [ICON_CITIZEN] 人口）：专家额外+3 [ICON_Gold] 金币。"),
  ("zh_Hans_CN",  "LOC_BUILDING_RRW_EXPERT_HOLY_SITE_NAME",                     "[COLOR:ResFaithLabelCS]专家产出已提升[ENDCOLOR]"),
  ("zh_Hans_CN",  "LOC_BUILDING_RRW_EXPERT_HOLY_SITE_DESCRIPTION",              "{LOC_ROME_TIER_METROPOLIS_NAME}：专家额外+1 [ICON_FAITH] 信仰值。"),
  ("zh_Hans_CN",  "LOC_BUILDING_RRW_EXPERT_HOLY_SITE_2_DESCRIPTION",            "{LOC_ROME_TIER_METROPOLIS_NAME}（10 [ICON_CITIZEN] 人口）：专家额外+1 [ICON_FAITH] 信仰值。"),
  ("zh_Hans_CN",  "LOC_BUILDING_RRW_EXPERT_INDUSTRIAL_ZONE_NAME",               "[COLOR:ResProductionLabelCS]专家产出已提升[ENDCOLOR]"),
  ("zh_Hans_CN",  "LOC_BUILDING_RRW_EXPERT_INDUSTRIAL_ZONE_DESCRIPTION",        "{LOC_ROME_TIER_METROPOLIS_NAME}：专家额外+1 [ICON_PRODUCTION] 生产力。"),
  ("zh_Hans_CN",  "LOC_BUILDING_RRW_EXPERT_INDUSTRIAL_ZONE_2_DESCRIPTION",      "{LOC_ROME_TIER_METROPOLIS_NAME}（10 [ICON_CITIZEN] 人口）：专家额外+1 [ICON_PRODUCTION] 生产力。"),
  ("zh_Hans_CN",  "LOC_BUILDING_RRW_EXPERT_THEATER_NAME",                       "[COLOR:ResCultureLabelCS]专家产出已提升[ENDCOLOR]"),
  ("zh_Hans_CN",  "LOC_BUILDING_RRW_EXPERT_THEATER_DESCRIPTION",                "{LOC_ROME_TIER_METROPOLIS_NAME}：专家额外+1 [ICON_CULTURE] 文化值。"),
  ("zh_Hans_CN",  "LOC_BUILDING_RRW_EXPERT_THEATER_2_DESCRIPTION",              "{LOC_ROME_TIER_METROPOLIS_NAME}（10 [ICON_CITIZEN] 人口）：专家额外+1 [ICON_CULTURE] 文化值。");
