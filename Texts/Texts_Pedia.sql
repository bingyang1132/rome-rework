-- 罗马重做：罗马共同体 —— 百科（Civilopedia）页面组「罗马城市等级与罗马法」的新文案
-- UpdateText LoadOrder 20008，只在游戏内加载（页面数据 Database/Civilopedia.sql 也只在游戏内）。
-- 只放页名、章节标题、概览正文和百科脚本里的几个短标签；等级效果、名额规则、罗马法效果
-- 都直接引用已有 tag，不在这里重抄数字。
-- 概览里写的授予与名额规则按 Gameplay 代码核对过（12-19）：
--   RRW_Ranks.lua（自动授予自治市、首都自动罗马、逐级晋升、只在城市易主时清空）
--   RRW_GP_Utils.lua GetColoniaQuota / GetMetropolisQuota（特许市 = 城市数一半向上取整；
--   都会按「当前」政体层级查 RRW_MetropolisQuota：0..4 级 = 1..5 个）
--   RRW_Leges.lua（铜表看市政「法典」，一至四阶看「曾经达到过的最高政体层级」）
-- 名字与描述先讲效果；中英逐行同序同集合（Tools/verify.py check_text_parity）。
-- EnglishText 是视图，只能 insert or replace（playbook §1.4）。

insert or replace into EnglishText (Tag, Text) values
  -- 页面组与页名
  ("LOC_RRW_PEDIA_GROUP_NAME",                    "Rome: City Ranks and Roman Law"),
  ("LOC_RRW_PEDIA_OVERVIEW_NAME",                 "Overview"),
  ("LOC_RRW_PEDIA_LEGES_0_NAME",                  "Roman Law: {LOC_RRW_LEGES_STAGE_0_NAME}"),
  ("LOC_RRW_PEDIA_LEGES_1_NAME",                  "Roman Law: {LOC_RRW_LEGES_STAGE_1_NAME}"),
  ("LOC_RRW_PEDIA_LEGES_2_NAME",                  "Roman Law: {LOC_RRW_LEGES_STAGE_2_NAME}"),
  ("LOC_RRW_PEDIA_LEGES_3_NAME",                  "Roman Law: {LOC_RRW_LEGES_STAGE_3_NAME}"),
  ("LOC_RRW_PEDIA_LEGES_4_NAME",                  "Roman Law: {LOC_RRW_LEGES_STAGE_4_NAME}"),

  -- 章节标题
  ("LOC_RRW_PEDIA_CH_ABILITY",                    "Civilization Ability"),
  ("LOC_RRW_PEDIA_CH_GRANT",                      "How Cities Gain Ranks"),
  ("LOC_RRW_PEDIA_CH_QUOTA",                      "Grants"),
  ("LOC_RRW_PEDIA_CH_EFFECT",                     "Effects"),
  ("LOC_RRW_PEDIA_CH_OBTAIN",                     "How to Obtain"),

  -- 概览：等级怎么来
  ("LOC_RRW_PEDIA_GRANT_1",                       "Every Roman city holds a city rank. From lowest to highest: {LOC_ROME_TIER_MUNICIPIUM_NAME}, {LOC_ROME_TIER_COLONIA_NAME}, {LOC_ROME_TIER_METROPOLIS_NAME} and {LOC_ROME_TIER_URBS_NAME}. A higher rank keeps all the effects of the ranks below it."),
  ("LOC_RRW_PEDIA_GRANT_2",                       "Every city you found or capture automatically becomes a {LOC_ROME_TIER_MUNICIPIUM_NAME}. Your [ICON_Capital] Capital automatically becomes {LOC_ROME_TIER_URBS_NAME}: it holds all three ranks below and uses one {LOC_ROME_TIER_COLONIA_NAME} grant and one {LOC_ROME_TIER_METROPOLIS_NAME} grant."),
  ("LOC_RRW_PEDIA_GRANT_3",                       "Other cities are promoted by you, one rank at a time, from the city panel ({LOC_ROME_GRANT_RANK_BUTTON}) or from the Orbis Romanus overview. Each promotion uses one grant of the new rank. A rank cannot be taken back; a city only loses its ranks when it leaves your empire."),

  -- 概览：名额
  ("LOC_RRW_PEDIA_QUOTA_1",                       "{LOC_ROME_TIER_COLONIA_NAME} grants: half the number of cities you own, rounded up."),
  ("LOC_RRW_PEDIA_QUOTA_2",                       "{LOC_ROME_TIER_METROPOLIS_NAME} grants depend on the tier of your current government: 1 before a tiered government, then 2, 3, 4 and 5 for Tier 1 to Tier 4."),
  ("LOC_RRW_PEDIA_QUOTA_3",                       "Cities with a higher rank also count against the grants of every rank below it. If your grants drop (fewer cities, or a lower-tier government), ranks already granted are kept; you just cannot promote more until grants free up again. You are notified whenever new grants become available."),
  ("LOC_RRW_PEDIA_QUOTA_4",                       "Some Roman laws change these rules. Each law's page says what it rewrites."),

  -- 概览：罗马法
  ("LOC_RRW_PEDIA_LEGES_1",                       "Roman Law comes in five stages. Each stage opens when you:[NEWLINE]{LOC_RRW_LEGES_STAGE_0_NAME}: {LOC_RRW_LEGES_STAGE_0_CONDITION}[NEWLINE]{LOC_RRW_LEGES_STAGE_1_NAME}: {LOC_RRW_LEGES_STAGE_1_CONDITION}[NEWLINE]{LOC_RRW_LEGES_STAGE_2_NAME}: {LOC_RRW_LEGES_STAGE_2_CONDITION}[NEWLINE]{LOC_RRW_LEGES_STAGE_3_NAME}: {LOC_RRW_LEGES_STAGE_3_CONDITION}[NEWLINE]{LOC_RRW_LEGES_STAGE_4_NAME}: {LOC_RRW_LEGES_STAGE_4_CONDITION}"),
  ("LOC_RRW_PEDIA_LEGES_2",                       "The highest government tier you have ever reached counts: adopting a higher tier directly also opens the lower stages, and switching back to a lower government does not close them."),
  ("LOC_RRW_PEDIA_LEGES_3",                       "At each stage you choose one of two laws, and the choice is permanent. You may pick {LOC_RRW_LEGES_BUTTON_LATER} and decide later from the bronze tablets in the Orbis Romanus overview. The laws of each stage have their own page in this group."),

  -- 等级页
  ("LOC_RRW_PEDIA_URBS_OBTAIN",                   "Only the [ICON_Capital] Capital can be {LOC_ROME_TIER_URBS_NAME}, and it becomes one automatically. It also holds the three ranks below and uses one {LOC_ROME_TIER_COLONIA_NAME} grant and one {LOC_ROME_TIER_METROPOLIS_NAME} grant."),
  ("LOC_RRW_PEDIA_SEE_OVERVIEW",                  "See the Overview page for how grants are counted, and the Roman Law pages for the laws that change them."),

  -- 百科脚本（UI/Civilopedia/CivilopediaPage_RRW_OrbisRomanus.lua）右栏
  ("LOC_RRW_PEDIA_RANK_BOX",                      "City Ranks"),
  ("LOC_RRW_PEDIA_LAW_BOX",                       "Enactment"),
  ("LOC_RRW_PEDIA_LAW_OPENS",                     "Opens when you {1_Condition}."),

  -- 入口：总览面板列头（左键）、铜表格（右键）、颁布弹窗左下角的链接
  ("LOC_RRW_PEDIA_HINT_CLICK",                    "Click to open this rank's Civilopedia page."),
  ("LOC_RRW_PEDIA_HINT_RCLICK",                   "Right-click to open this stage's Civilopedia page."),
  ("LOC_RRW_PEDIA_LINK",                          "View in Civilopedia");

insert or replace into LocalizedText (Language, Tag, Text) values
  -- 页面组与页名
  ("zh_Hans_CN",  "LOC_RRW_PEDIA_GROUP_NAME",                    "罗马城市等级与罗马法"),
  ("zh_Hans_CN",  "LOC_RRW_PEDIA_OVERVIEW_NAME",                 "概览"),
  ("zh_Hans_CN",  "LOC_RRW_PEDIA_LEGES_0_NAME",                  "罗马法：{LOC_RRW_LEGES_STAGE_0_NAME}"),
  ("zh_Hans_CN",  "LOC_RRW_PEDIA_LEGES_1_NAME",                  "罗马法：{LOC_RRW_LEGES_STAGE_1_NAME}"),
  ("zh_Hans_CN",  "LOC_RRW_PEDIA_LEGES_2_NAME",                  "罗马法：{LOC_RRW_LEGES_STAGE_2_NAME}"),
  ("zh_Hans_CN",  "LOC_RRW_PEDIA_LEGES_3_NAME",                  "罗马法：{LOC_RRW_LEGES_STAGE_3_NAME}"),
  ("zh_Hans_CN",  "LOC_RRW_PEDIA_LEGES_4_NAME",                  "罗马法：{LOC_RRW_LEGES_STAGE_4_NAME}"),

  -- 章节标题
  ("zh_Hans_CN",  "LOC_RRW_PEDIA_CH_ABILITY",                    "文明特性"),
  ("zh_Hans_CN",  "LOC_RRW_PEDIA_CH_GRANT",                      "城市如何获得等级"),
  ("zh_Hans_CN",  "LOC_RRW_PEDIA_CH_QUOTA",                      "名额"),
  ("zh_Hans_CN",  "LOC_RRW_PEDIA_CH_EFFECT",                     "效果"),
  ("zh_Hans_CN",  "LOC_RRW_PEDIA_CH_OBTAIN",                     "如何获得"),

  -- 概览：等级怎么来
  ("zh_Hans_CN",  "LOC_RRW_PEDIA_GRANT_1",                       "每座罗马城市都有一个城市等级，从低到高依次是「{LOC_ROME_TIER_MUNICIPIUM_NAME}」「{LOC_ROME_TIER_COLONIA_NAME}」「{LOC_ROME_TIER_METROPOLIS_NAME}」「{LOC_ROME_TIER_URBS_NAME}」。高等级保留其下所有等级的效果。"),
  ("zh_Hans_CN",  "LOC_RRW_PEDIA_GRANT_2",                       "你建立或占领的每座城市自动成为「{LOC_ROME_TIER_MUNICIPIUM_NAME}」。[ICON_Capital] 首都自动成为「{LOC_ROME_TIER_URBS_NAME}」：同时拥有其下三个等级，并占用一个「{LOC_ROME_TIER_COLONIA_NAME}」名额和一个「{LOC_ROME_TIER_METROPOLIS_NAME}」名额。"),
  ("zh_Hans_CN",  "LOC_RRW_PEDIA_GRANT_3",                       "其余城市由你手动晋升，每次升一级：在城市面板点「{LOC_ROME_GRANT_RANK_BUTTON}」，或在「罗马共同体」总览面板里操作。每次晋升消耗一个新等级的名额。等级授予后不能收回；只有城市离开你的帝国时才会失去等级。"),

  -- 概览：名额
  ("zh_Hans_CN",  "LOC_RRW_PEDIA_QUOTA_1",                       "「{LOC_ROME_TIER_COLONIA_NAME}」名额：拥有城市数的一半，向上取整。"),
  ("zh_Hans_CN",  "LOC_RRW_PEDIA_QUOTA_2",                       "「{LOC_ROME_TIER_METROPOLIS_NAME}」名额看当前政体的级别：采用分级政体之前 1 个，一级至四级政体分别 2、3、4、5 个。"),
  ("zh_Hans_CN",  "LOC_RRW_PEDIA_QUOTA_3",                       "高等级的城市同时占用其下每个等级的名额。名额变少时（城市减少，或换成较低级的政体），已授予的等级照样保留，只是要等名额空出来才能继续晋升。获得新名额时会收到通知。"),
  ("zh_Hans_CN",  "LOC_RRW_PEDIA_QUOTA_4",                       "部分罗马法会改写这些规则，改写了什么见各条法律所在的页面。"),

  -- 概览：罗马法
  ("zh_Hans_CN",  "LOC_RRW_PEDIA_LEGES_1",                       "罗马法共五阶，各在以下时机开放：[NEWLINE]{LOC_RRW_LEGES_STAGE_0_NAME}：{LOC_RRW_LEGES_STAGE_0_CONDITION}[NEWLINE]{LOC_RRW_LEGES_STAGE_1_NAME}：{LOC_RRW_LEGES_STAGE_1_CONDITION}[NEWLINE]{LOC_RRW_LEGES_STAGE_2_NAME}：{LOC_RRW_LEGES_STAGE_2_CONDITION}[NEWLINE]{LOC_RRW_LEGES_STAGE_3_NAME}：{LOC_RRW_LEGES_STAGE_3_CONDITION}[NEWLINE]{LOC_RRW_LEGES_STAGE_4_NAME}：{LOC_RRW_LEGES_STAGE_4_CONDITION}"),
  ("zh_Hans_CN",  "LOC_RRW_PEDIA_LEGES_2",                       "政体级别按你曾经达到过的最高级算：直接采用更高级的政体，较低的几阶也一并开放；之后换回较低级的政体，已开放的阶不会关闭。"),
  ("zh_Hans_CN",  "LOC_RRW_PEDIA_LEGES_3",                       "每阶在两部法律中选一部颁布，选定后不可更改。可以先点「{LOC_RRW_LEGES_BUTTON_LATER}」，之后在「罗马共同体」总览面板的铜表上再做决定。每阶的两部法律在本组里各有一页。"),

  -- 等级页
  ("zh_Hans_CN",  "LOC_RRW_PEDIA_URBS_OBTAIN",                   "只有 [ICON_Capital] 首都能成为「{LOC_ROME_TIER_URBS_NAME}」，且自动获得。它同时拥有其下三个等级，并占用一个「{LOC_ROME_TIER_COLONIA_NAME}」名额和一个「{LOC_ROME_TIER_METROPOLIS_NAME}」名额。"),
  ("zh_Hans_CN",  "LOC_RRW_PEDIA_SEE_OVERVIEW",                  "名额怎么算见「概览」页；会改写名额规则的法律见各阶罗马法页面。"),

  -- 百科脚本（UI/Civilopedia/CivilopediaPage_RRW_OrbisRomanus.lua）右栏
  ("zh_Hans_CN",  "LOC_RRW_PEDIA_RANK_BOX",                      "城市等级"),
  ("zh_Hans_CN",  "LOC_RRW_PEDIA_LAW_BOX",                       "颁布"),
  ("zh_Hans_CN",  "LOC_RRW_PEDIA_LAW_OPENS",                     "{1_Condition}后开放。"),

  -- 入口：总览面板列头（左键）、铜表格（右键）、颁布弹窗左下角的链接
  ("zh_Hans_CN",  "LOC_RRW_PEDIA_HINT_CLICK",                    "点击查看该等级的百科页面。"),
  ("zh_Hans_CN",  "LOC_RRW_PEDIA_HINT_RCLICK",                   "右键查看这一阶的百科页面。"),
  ("zh_Hans_CN",  "LOC_RRW_PEDIA_LINK",                          "在百科中查看");
