-- 罗马重做：罗马共同体 —— 城市等级体系的数据侧
-- 归属任务：T1（等级体系）。
-- criteria = Expansion2，LoadOrder 20000（在 Database/Requirements.sql 之后）。
--
-- 本文件内容（localization-plan §5.1 / §5.3 / §5.4 / §5.5 第三行）：
--   1) 四栋虚拟建筑 BUILDING_RRW_RANK_MUNICIPIUM / _COLONIA / _METROPOLIS / _URBS
--   2) 删除罗马旧 UA 的三条原版修饰符
--   3) 自治市：每人口 +0.4 食物/生产力（3 区域后翻倍）、ABILITY_RRW_MUNICIPIUM_MOVEMENT
--   4) 特许市：+1 贸易路线容量、建筑建成返还金币（25% / 50% / 100% 三档）
--   5) 都会：+1 区域位、专家 +1 对应产出（10 人口后翻倍）、
--      解锁「行政部门」后专业化区域每相邻区域 +1 相邻加成
--
-- 纪律：
--   - 结构性给予（区域位）一旦给出永久保留，绝不因晋升回收（spec 设计原则第 2 条）。
--     继承制 = 晋升时不撤销低级虚拟建筑，所以区域位天然保留，这里不需要任何特判。
--   - 自治市三条里没有任何逐城挂载的百分比产出修饰符（spec §7.3 性能红线）：
--     区域进度加成是 Lua 一次性加锤；每人口产出是 PER_POPULATION 定额；移动力是单位能力。
--   - 用到的每一个 MODIFIER_* 都已在 Database/Requirements.sql 登记 Types + DynamicModifiers。
--   - 本文件不引用任何 HD 符号。HD 侧的虚拟建筑注册在 Database/HD_Adapt_Early.sql。


-- ===========================================================================
-- 1) 四栋虚拟建筑
-- ===========================================================================
-- 全部 InternalOnly = 1、Cost = 0、无 CitizenSlots、无巨作槽位、无总督头衔。
-- PrereqDistrict 留 NULL —— 照抄 HD 的 BUILDING_WALLS_EARLY 与
-- BUILDING_HD_YUNSHAO_MANSION_INTERNAL_ONLY（实库已核：两者 PrereqDistrict 均为 NULL，
-- 且都由 Lua 的 BuildQueue:CreateBuilding 授予）。不绑区域就不会因为
-- 「这座城还没建市中心以外的东西」而授予失败。
--
-- MaxPlayerInstances 一律留默认 -1（不写）。罗马那一栋的唯一性由 Lua 保证：
-- 写成 1 会在「首都被占 -> 迁都 -> 原首都收复」这类流程里把 CreateBuilding 顶掉。
--
-- Name / Description 复用 Texts/Texts.sql 里已经落地的四级 tag（T0 已写全量文本）。
insert or ignore into Types
  (Type,                                Kind)
values
  ('BUILDING_RRW_RANK_MUNICIPIUM',      'KIND_BUILDING'),
  ('BUILDING_RRW_RANK_COLONIA',         'KIND_BUILDING'),
  ('BUILDING_RRW_RANK_METROPOLIS',      'KIND_BUILDING'),
  ('BUILDING_RRW_RANK_URBS',            'KIND_BUILDING'),
  -- 第五栋不是等级，是自治市「3 区域后翻倍」的门控载体，见 §3.1。
  ('BUILDING_RRW_MUNI_DISTRICTS_3',     'KIND_BUILDING');

insert or replace into Buildings
  (BuildingType,                     Name,                                 Description,                                 Cost,  PrereqDistrict, InternalOnly, MustPurchase, Maintenance, Housing, Entertainment, CitizenSlots, RegionalRange, IsWonder, TraitType, AdvisorType)
values
  ('BUILDING_RRW_RANK_MUNICIPIUM',   'LOC_ROME_TIER_MUNICIPIUM_NAME',      'LOC_ROME_TIER_MUNICIPIUM_DESCRIPTION',      0,     NULL,           1,            0,            0,           0,       0,             NULL,         0,             0,        NULL,      NULL),
  ('BUILDING_RRW_RANK_COLONIA',      'LOC_ROME_TIER_COLONIA_NAME',         'LOC_ROME_TIER_COLONIA_DESCRIPTION',         0,     NULL,           1,            0,            0,           0,       0,             NULL,         0,             0,        NULL,      NULL),
  ('BUILDING_RRW_RANK_METROPOLIS',   'LOC_ROME_TIER_METROPOLIS_NAME',      'LOC_ROME_TIER_METROPOLIS_DESCRIPTION',      0,     NULL,           1,            0,            0,           0,       0,             NULL,         0,             0,        NULL,      NULL),
  ('BUILDING_RRW_RANK_URBS',         'LOC_ROME_TIER_URBS_NAME',            'LOC_ROME_TIER_URBS_DESCRIPTION',            0,     NULL,           1,            0,            0,           0,       0,             NULL,         0,             0,        NULL,      NULL),
  ('BUILDING_RRW_MUNI_DISTRICTS_3',  'LOC_ROME_TIER_MUNICIPIUM_NAME',      'LOC_ROME_TIER_MUNICIPIUM_DESCRIPTION',      0,     NULL,           1,            0,            0,           0,       0,             NULL,         0,             0,        NULL,      NULL);


-- ===========================================================================
-- 2) 删掉罗马旧 UA 的三条修饰符
-- ===========================================================================
-- 实库已核（DebugGameplay.sqlite / TraitModifiers）：
--   TRAIT_CIVILIZATION_ALL_ROADS_TO_ROME 现挂且只挂这三条。
-- 新 UA「罗马共同体」完全取代旧四件套，三条一并摘掉。
--
-- **只删挂载关系，不删 TraitType 本身**（spec §12.1：沿用现有 TraitType，只替换文本）。
-- 删 TraitType 会连带 CivilizationTraits 的行被级联清掉，Texts/Texts.sql 重写的
-- LOC_TRAIT_CIVILIZATION_ALL_ROADS_TO_ROME_* 就没有载体了。
--
-- 也不删 Modifiers 表里那三条修饰符本身：它们可能被别的 Trait 共用
-- （TRAIT_FREE_TRADING_POSTS 这类命名一看就不专属罗马），删了会误伤。
delete from TraitModifiers
 where TraitType = 'TRAIT_CIVILIZATION_ALL_ROADS_TO_ROME'
   and ModifierId in (
       'TRAIT_FREE_ROADS_TO_CAPITAL',
       'TRAIT_FREE_TRADING_POSTS',
       'TRAIT_GOLD_FROM_DOMESTIC_TRADING_POSTS');


-- ===========================================================================
-- 3) 自治市（BUILDING_RRW_RANK_MUNICIPIUM）
-- ===========================================================================
-- 三条效果里：
--   第 1 条「区域建造立即完成一定比例」纯 Lua，在 Gameplay/RRW_Ranks.lua。
--       **比例只活在 RRW.MUNICIPIUM_DISTRICT_BOOST_PERCENT 一个地方，这里不复述数字。**
--   第 2 条「每人口 +0.4 食物/生产力，3 区域后翻倍」在下面。
--   第 3 条「领土内单位 +1 移动力」= 下面的 Inactive 能力 + Lua 动态增删。

-- ---------------------------------------------------------------------------
-- 3.1 每人口 +0.4 食物 / 生产力
-- ---------------------------------------------------------------------------
-- **当前值 0.4**（0.2.9 从 0.3 上调）。下面这段是当初在 0.3 上做的验证，
-- 结论「引擎不截断小数，走 SQL 直挂即可，不需要退化方案」对 0.4 同样成立，
-- 所以原样留着 —— 它证的是**小数能不能用**，不是某个具体数值。
--
-- 证据（本机 DebugGameplay.sqlite，ModifierArguments 表）：
--   - 带小数点的 Amount 共 15 种取值、约 230 行，其中 '0.3' 有 26 行；
--   - 同一个 ModifierType（MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_PER_POPULATION）
--     的现成原版用例就用 0.3：
--         LIBRARY_POP_SCIENCE_MODIFIER            Amount = 0.3   （图书馆，挂 BuildingModifiers）
--         FERTILITY_POPULATION_FOOD_MODIFIER      Amount = 0.3   （万物有灵信条）
--         UNIVERSITY_ADD_POPULATION_SCIENCE       Amount = 0.5
--     图书馆的 +0.3 科技/人口在实机上是公认生效的，所以小数在这个 Effect
--     （EFFECT_ADJUST_CITY_YIELD_PER_POPULATION）上是被支持的。
--   - ModifierArguments.Value 是 TEXT 列，SQL 侧不会发生数值截断。
--
-- **实机已验证小数全额生效，产出面板的「少了一点」纯粹是显示取整。
--   结论：不要因为面板显示不好看就去改这个数。**
--
-- 一度以为引擎把 Amount 量化到了 1/4（现象：「来自全体人民」一行，1 人口显示 0.2、
-- 2 人口显示 0.5）。把 Amount 临时改成 0.4 复测后真相是：
--   食物「来自人口」显示 0.3，**同时「人口消耗」那一行从 -3 变成了 -2.9**，
--   两行加起来正好是 0.4。
-- 回看 0.3 时的截图也对得上：「来自全体人民 +0.5」配「人口消耗 -5.9」（而不是整的 -6.0），
--   0.5 + 0.1 = 0.6 = 2 人口 × 0.3。
--
-- 也就是说：**产出面板每一行各自四舍五入，小数的零头被摊到了相邻那一行上**，
-- 城市的实际总产出是准确的。只盯着「来自全体人民」一行看会误判成数值被吃掉。
-- 这个坑值得记住：Civ6 的产出 tooltip 是分行取整的，验证小数产出时必须看总和。
--
-- 因此**不采用** localization-plan §5.3 写的退化方案（Lua 每回合按人口算整数写
-- city property + MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_CHANGE 读）。那个方案
-- 会引入一条每回合逐城的 Lua 扫描，且整数化会把 1..3 人口的城市直接抹成 0。
-- 退化方案要用到的 MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_CHANGE 已在
-- Requirements.sql 登记好，万一实机发现被截断，改这里即可，不用再动注册。
--
-- 「3 区域后翻倍」的落地方式：不是把 0.4 改写成 0.8，而是**再挂一份 0.4**。
-- 满足条件时两条同时生效 = 0.8，即翻倍；未达成时那两条直接不产出，行为干净。
--
-- **门控载体是第五栋虚拟建筑 BUILDING_RRW_MUNI_DISTRICTS_3，不是 requirement set。**
-- 原因：「3 个区域」要算上**非专业化区域**（spec §2.1 括注原本还要求包括市中心，
-- 12-19 玩家改为**不算市中心**，数值不动），而实库 325 个 KIND_REQUIREMENT 里
-- 没有任何一个能数「专业化 + 非专业化」全部区域 ——
--   REQUIREMENT_CITY_HAS_X_SPECIALTY_DISTRICTS  只数专业化区域（RequiresPopulation = 1）
--   REQUIREMENT_CITY_PROPERTY_MATCHES           不存在（只有 PLOT 版）
-- 用专业化口径会比设计意图严：水渠/浴场这类非专业化区域也该算。
-- 所以改由 Lua 数 city:GetDistricts():GetNumDistricts()（不含市中心，含非专业化），
-- 够 3 个就授予这栋建筑、不够就摘掉，两条 BONUS 修饰符挂在它身上。
-- Lua 侧见 Gameplay/RRW_Ranks.lua 的 RRW.RefreshMunicipiumDoubling。
insert or replace into BuildingModifiers
  (BuildingType,                     ModifierId)
values
  ('BUILDING_RRW_RANK_MUNICIPIUM',   'RRW_MUNICIPIUM_POP_FOOD'),
  ('BUILDING_RRW_RANK_MUNICIPIUM',   'RRW_MUNICIPIUM_POP_PRODUCTION'),
  ('BUILDING_RRW_MUNI_DISTRICTS_3',  'RRW_MUNICIPIUM_POP_FOOD_BONUS'),
  ('BUILDING_RRW_MUNI_DISTRICTS_3',  'RRW_MUNICIPIUM_POP_PRODUCTION_BONUS');

insert or replace into Modifiers
  (ModifierId,                             ModifierType,                                              SubjectRequirementSetId)
values
  ('RRW_MUNICIPIUM_POP_FOOD',              'MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_PER_POPULATION',   NULL),
  ('RRW_MUNICIPIUM_POP_PRODUCTION',        'MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_PER_POPULATION',   NULL),
  -- 门控已经由「这栋建筑在不在」表达，这里不再挂 requirement set。
  ('RRW_MUNICIPIUM_POP_FOOD_BONUS',        'MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_PER_POPULATION',   NULL),
  ('RRW_MUNICIPIUM_POP_PRODUCTION_BONUS',  'MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_PER_POPULATION',   NULL);

insert or replace into ModifierArguments
  (ModifierId,                             Name,          Value)
values
  ('RRW_MUNICIPIUM_POP_FOOD',              'YieldType',   'YIELD_FOOD'),
  ('RRW_MUNICIPIUM_POP_FOOD',              'Amount',      0.4),
  ('RRW_MUNICIPIUM_POP_PRODUCTION',        'YieldType',   'YIELD_PRODUCTION'),
  ('RRW_MUNICIPIUM_POP_PRODUCTION',        'Amount',      0.4),
  ('RRW_MUNICIPIUM_POP_FOOD_BONUS',        'YieldType',   'YIELD_FOOD'),
  ('RRW_MUNICIPIUM_POP_FOOD_BONUS',        'Amount',      0.4),
  ('RRW_MUNICIPIUM_POP_PRODUCTION_BONUS',  'YieldType',   'YIELD_PRODUCTION'),
  ('RRW_MUNICIPIUM_POP_PRODUCTION_BONUS',  'Amount',      0.4);

-- ---------------------------------------------------------------------------
-- 3.2 领土内单位 +1 移动力（动态能力）
-- ---------------------------------------------------------------------------
-- 单城作用域的修饰符覆盖不到「在该城领土内的单位」，所以走动态能力：
-- SQL 定义 Inactive = 1 的能力，Lua 在回合开始按单位所在地块的归属城市增删。
-- 写法照 Mod接口整理.md 样例 2，结构照原版/HD 的
-- ABILITY_CITY_HAS_LUXURY_TRAIN_UNIT_MOVEMENT（实库已核：Inactive = 1、
-- TypeTags = CLASS_ALL_UNITS、挂一条 MODIFIER_PLAYER_UNIT_ADJUST_MOVEMENT Amount = 1）。
--
-- TODO(T0/设计方)：能力自己的 LOC_ABILITY_RRW_MUNICIPIUM_MOVEMENT_NAME /
--   _DESCRIPTION 在 spec §12 里没有给文本，Texts/Texts.sql 也没有。
--   这里暂时复用四级的 tag（LOC_ROME_TIER_MUNICIPIUM_NAME / _DESCRIPTION），
--   保证单位面板上不出现空白或裸 tag；拿到正式文案后换掉这两个值即可。
insert or ignore into Types
  (Type,                                Kind)
values
  ('ABILITY_RRW_MUNICIPIUM_MOVEMENT',   'KIND_ABILITY');

insert or replace into UnitAbilities
  (UnitAbilityType,                     Name,                              Description,                              Inactive, ShowFloatTextWhenEarned, Permanent)
values
  ('ABILITY_RRW_MUNICIPIUM_MOVEMENT',   'LOC_ROME_TIER_MUNICIPIUM_NAME',   'LOC_ROME_TIER_MUNICIPIUM_DESCRIPTION',   1,        0,                       0);

-- CLASS_ALL_UNITS：能力对所有单位类别可用。
-- Inactive = 1 意味着它不会被自动授予，只有 Lua 的 AddAbilityCount 会挂上去。
insert or ignore into TypeTags
  (Type,                                Tag)
values
  ('ABILITY_RRW_MUNICIPIUM_MOVEMENT',   'CLASS_ALL_UNITS');

insert or replace into UnitAbilityModifiers
  (UnitAbilityType,                     ModifierId)
values
  ('ABILITY_RRW_MUNICIPIUM_MOVEMENT',   'RRW_MUNICIPIUM_UNIT_MOVEMENT');

insert or replace into Modifiers
  (ModifierId,                          ModifierType)
values
  ('RRW_MUNICIPIUM_UNIT_MOVEMENT',      'MODIFIER_PLAYER_UNIT_ADJUST_MOVEMENT');

insert or replace into ModifierArguments
  (ModifierId,                          Name,       Value)
values
  ('RRW_MUNICIPIUM_UNIT_MOVEMENT',      'Amount',   1);


-- ===========================================================================
-- 4) 特许市（BUILDING_RRW_RANK_COLONIA）
-- ===========================================================================
-- 主题：建筑与商路。**+1 区域位已于 0.2.9 上移到都会**（见第 5 节的理由）。
--
--   +1 商路容量       MODIFIER_PLAYER_ADJUST_TRADE_ROUTE_CAPACITY（BUILDING_MARKET 同款）
--   建筑完成返还金币  MODIFIER_SINGLE_CITY_GRANT_YIELD_PER_BUILDING_COST
--
-- 返金这条的现成先例是红衣主教的 CARDINAL_CITADEL_OF_GOD_FAITH_FINISH_BUILDINGS
-- （BuildingProductionPercent = 25 / IncludeWonder = 0 / YieldType = YIELD_FAITH），
-- 我们把产出换成金币。IncludeWonder = 0：奇观不返金，否则奇观城会滚雪球。
--
-- ###########################################################################
-- 返金是**三档**：25% / 50% / 100%（0.2.11）
-- ###########################################################################
-- 落地方式和自治市的「3 区域翻倍」一致：**不是改 25 这个数，而是再挂一份**，
-- 条件写在后挂那几份的 SubjectRequirementSetId 上。三份各自独立，
-- 以后单独调哪一档都不会动到别的档。
--
-- ---------------------------------------------------------------------------
-- **两个条件的先后是不定的，所以不能简单按「第一次 +25、第二次 +50」拆。**
-- ---------------------------------------------------------------------------
-- 「分别在 A 和 B 后翻倍」的真实语义是 25 x 2^(满足的条件数)：
--     都没有 -> 25     只有 A -> 50     只有 B -> 50     A 且 B -> 100
-- 加法要还原这张表，必须为「A 且 B」单独再挂一份，四份各 25：
--
--   RRW_COLONIA_BUILDING_REFUND           25   无条件（直接挂等级建筑）
--   RRW_COLONIA_BUILDING_REFUND_BONUS     25   A = 本城有 3 个专业化区域
--   RRW_COLONIA_BUILDING_REFUND_BONUS_2   25   B = 玩家解锁「公会」
--   RRW_COLONIA_BUILDING_REFUND_BONUS_AB  25   A 且 B
--
-- ###########################################################################
-- 后三份的门槛挂在外层 attach 上，返金本体**一律不带条件**
-- ###########################################################################
--   BUILDING_RRW_RANK_COLONIA
--     └ RRW_COLONIA_REFUND_ATTACH_<X>   MODIFIER_SINGLE_CITY_ATTACH_MODIFIER
--         OwnerRequirementSetId = 该档门槛
--         └ RRW_COLONIA_BUILDING_REFUND_<X>   GRANT_YIELD_PER_BUILDING_COST，无条件
--
-- 0.2.11 把门槛直接挂在返金本体的 SubjectRequirementSetId 上，实机**三档全都不生效**
-- （只剩无条件那 25%）。EFFECT_GRANT_CITY_YIELD_PERCENT_BUILDING_CREATED_COST
-- 不能在本体上带条件：全库所有非我方用例本体都没有条件；唯一带条件的原版用例
-- ——大城府 MINOR_CIV_AYUTTHAYA_CULTURE_COMPLETE_BUILDING——把条件
-- （PLAYER_IS_SUZERAIN，随时变化的宗主身份）放在外层 ALL_PLAYERS_ATTACH_MODIFIER 上，
-- 内层返金无条件。与都会相邻加成（0.2.12）是同一类问题，只是表现相反：
-- 那边是条件被无视、提前生效；这边是带了条件就干脆不生效。
--
-- 只满足其中一个就是 25 + 25 = 50，两个都满足是 25 x 4 = 100，**与先后无关**。
--
-- 0.2.11 的第一版把第三份写成了 50，那等于默认「A 已经吃上了」——
-- 公会先于 3 个专业化区域解锁时会直接跳到 75%。**这类分档只要有两个及以上
-- 互相独立的条件，就必须把交叉项单独拆出来。**
--
-- 0.2.11 之前第二档的门槛是「本城 7 人口」，已按设计方定稿改成
-- 「本城 3 个专业化区域」，原来那两条 RRW_*_7_POPULATION 随之删除（无人再引用）。

-- 第二档：本城 3 个专业化区域。
-- 注意别和 Database/Requirements.sql 里的 RRW_CITY_HAS_3_DISTRICTS 混淆 ——
-- 那一套是自治市「3 个区域（不含市中心，含非专业化）」的退路，语义不同、现未启用。
insert or ignore into Requirements
  (RequirementId,                               RequirementType)
values
  ('RRW_REQ_CITY_HAS_3_SPECIALTY_DISTRICTS',    'REQUIREMENT_CITY_HAS_X_SPECIALTY_DISTRICTS');

insert or ignore into RequirementArguments
  (RequirementId,                               Name,       Value)
values
  ('RRW_REQ_CITY_HAS_3_SPECIALTY_DISTRICTS',    'Amount',   3);

insert or ignore into RequirementSets
  (RequirementSetId,                            RequirementSetType)
values
  ('RRW_REQUIRES_CITY_HAS_3_SPECIALTY',         'REQUIREMENTSET_TEST_ALL');

insert or ignore into RequirementSetRequirements
  (RequirementSetId,                            RequirementId)
values
  ('RRW_REQUIRES_CITY_HAS_3_SPECIALTY',         'RRW_REQ_CITY_HAS_3_SPECIALTY_DISTRICTS');
-- ★ 0.3.0：罗马法「晋升阶梯」会在 Database/Leges.sql 里把这一条（以及下面 AB 档那条）
--   换成「3 个专业化区域 **或** 特许市资历满 10 回合」的嵌套需求 RRW_REQ_3_SPECIALTY_OR_SENIOR。
--   这里改需求时记得那边是 delete + insert，requirement id 不要改名。

-- 第三档：玩家解锁「公会」。**自建**，不用 HD 的 PLAYER_HAS_CIVIC_GUILDS_REQUIREMENTS。
-- 0.2.11 以为那个集合是原版（字面 grep 在 HD 里找不到定义），其实是 HD 用
-- 'PLAYER_HAS_' || ... 拼接生成的，**原版安装目录的数据文件里没有**。
-- 引用它的话，没装 HD 时公会那两档返金的门槛指向不存在的需求集（外键违例，
-- 而且是 DEFERRED 的外键，逐条执行时不报错，只在提交时才暴露）。
-- （行政部门那个 PLAYER_HAS_CIVIL_SERVICE_REQUIREMENTS 核过是真原版，继续用。）
-- ★ 0.3.0：罗马法「晋升阶梯」第二级在 Database/Leges.sql §3.5 把下面两个集合里的
--   RRW_REQ_PLAYER_HAS_CIVIC_GUILDS 换成「公会 **或** 特许市资历满 20 回合」，
--   并把都会相邻加成的外层门槛改指「行政部门 **或** 都会资历满 20 回合」。requirement id 不要改名。
insert or ignore into Requirements
  (RequirementId,                               RequirementType)
values
  ('RRW_REQ_PLAYER_HAS_CIVIC_GUILDS',           'REQUIREMENT_PLAYER_HAS_CIVIC');

insert or ignore into RequirementArguments
  (RequirementId,                               Name,         Value)
values
  ('RRW_REQ_PLAYER_HAS_CIVIC_GUILDS',           'CivicType',  'CIVIC_GUILDS');

insert or ignore into RequirementSets
  (RequirementSetId,                            RequirementSetType)
values
  ('RRW_PLAYER_HAS_CIVIC_GUILDS',               'REQUIREMENTSET_TEST_ALL');

insert or ignore into RequirementSetRequirements
  (RequirementSetId,                            RequirementId)
values
  ('RRW_PLAYER_HAS_CIVIC_GUILDS',               'RRW_REQ_PLAYER_HAS_CIVIC_GUILDS');

-- 交叉项：A 且 B。两条自建需求合成一个 TEST_ALL。
-- 「同一个 TEST_ALL 里混放城市级与玩家级需求」的原版先例：
-- DISTRICT_IS_HOLY_SITE_PRASAT_10_POP（城市有建筑 + 区域类型 + 玩家有科技 + 城市人口）。
insert or ignore into RequirementSets
  (RequirementSetId,                            RequirementSetType)
values
  ('RRW_REQUIRES_3_SPECIALTY_AND_GUILDS',       'REQUIREMENTSET_TEST_ALL');

insert or ignore into RequirementSetRequirements
  (RequirementSetId,                            RequirementId)
values
  ('RRW_REQUIRES_3_SPECIALTY_AND_GUILDS',       'RRW_REQ_CITY_HAS_3_SPECIALTY_DISTRICTS'),
  ('RRW_REQUIRES_3_SPECIALTY_AND_GUILDS',       'RRW_REQ_PLAYER_HAS_CIVIC_GUILDS');

insert or replace into BuildingModifiers
  (BuildingType,                     ModifierId)
values
  ('BUILDING_RRW_RANK_COLONIA',      'RRW_COLONIA_TRADE_ROUTE_CAPACITY'),
  ('BUILDING_RRW_RANK_COLONIA',      'RRW_COLONIA_BUILDING_REFUND'),
  ('BUILDING_RRW_RANK_COLONIA',      'RRW_COLONIA_REFUND_ATTACH_BONUS'),
  ('BUILDING_RRW_RANK_COLONIA',      'RRW_COLONIA_REFUND_ATTACH_BONUS_2'),
  ('BUILDING_RRW_RANK_COLONIA',      'RRW_COLONIA_REFUND_ATTACH_BONUS_AB');

insert or replace into Modifiers
  (ModifierId,                             ModifierType,                                            SubjectRequirementSetId)
values
  ('RRW_COLONIA_TRADE_ROUTE_CAPACITY',     'MODIFIER_PLAYER_ADJUST_TRADE_ROUTE_CAPACITY',            NULL),
  ('RRW_COLONIA_BUILDING_REFUND',          'MODIFIER_SINGLE_CITY_GRANT_YIELD_PER_BUILDING_COST',     NULL),
  ('RRW_COLONIA_BUILDING_REFUND_BONUS',    'MODIFIER_SINGLE_CITY_GRANT_YIELD_PER_BUILDING_COST',     NULL),
  ('RRW_COLONIA_BUILDING_REFUND_BONUS_2',  'MODIFIER_SINGLE_CITY_GRANT_YIELD_PER_BUILDING_COST',     NULL),
  ('RRW_COLONIA_BUILDING_REFUND_BONUS_AB', 'MODIFIER_SINGLE_CITY_GRANT_YIELD_PER_BUILDING_COST',     NULL);

-- 外层：三档的门槛在这里，**不能挂在返金本体上**（理由见本节抬头）。
-- SINGLE_CITY_ATTACH_MODIFIER 是 COLLECTION_OWNER，挂在等级建筑上时 owner = subject = 本城，
-- 门槛写 Owner 列，与都会相邻加成（0.2.12，已实机确认）同构。
insert or replace into Modifiers
  (ModifierId,                             ModifierType,                             OwnerRequirementSetId)
values
  ('RRW_COLONIA_REFUND_ATTACH_BONUS',      'MODIFIER_SINGLE_CITY_ATTACH_MODIFIER',   'RRW_REQUIRES_CITY_HAS_3_SPECIALTY'),
  ('RRW_COLONIA_REFUND_ATTACH_BONUS_2',    'MODIFIER_SINGLE_CITY_ATTACH_MODIFIER',   'RRW_PLAYER_HAS_CIVIC_GUILDS'),
  ('RRW_COLONIA_REFUND_ATTACH_BONUS_AB',   'MODIFIER_SINGLE_CITY_ATTACH_MODIFIER',   'RRW_REQUIRES_3_SPECIALTY_AND_GUILDS');

insert or replace into ModifierArguments
  (ModifierId,                             Name,           Value)
values
  ('RRW_COLONIA_REFUND_ATTACH_BONUS',      'ModifierId',   'RRW_COLONIA_BUILDING_REFUND_BONUS'),
  ('RRW_COLONIA_REFUND_ATTACH_BONUS_2',    'ModifierId',   'RRW_COLONIA_BUILDING_REFUND_BONUS_2'),
  ('RRW_COLONIA_REFUND_ATTACH_BONUS_AB',   'ModifierId',   'RRW_COLONIA_BUILDING_REFUND_BONUS_AB');

insert or replace into ModifierArguments
  (ModifierId,                             Name,                          Value)
values
  ('RRW_COLONIA_TRADE_ROUTE_CAPACITY',     'Amount',                      1),
  ('RRW_COLONIA_BUILDING_REFUND',          'YieldType',                   'YIELD_GOLD'),
  ('RRW_COLONIA_BUILDING_REFUND',          'BuildingProductionPercent',   25),
  ('RRW_COLONIA_BUILDING_REFUND',          'IncludeWonder',               0),
  ('RRW_COLONIA_BUILDING_REFUND_BONUS',    'YieldType',                   'YIELD_GOLD'),
  ('RRW_COLONIA_BUILDING_REFUND_BONUS',    'BuildingProductionPercent',   25),
  ('RRW_COLONIA_BUILDING_REFUND_BONUS',    'IncludeWonder',               0),
  ('RRW_COLONIA_BUILDING_REFUND_BONUS_2',  'YieldType',                   'YIELD_GOLD'),
  ('RRW_COLONIA_BUILDING_REFUND_BONUS_2',  'BuildingProductionPercent',   25),
  ('RRW_COLONIA_BUILDING_REFUND_BONUS_2',  'IncludeWonder',               0),
  ('RRW_COLONIA_BUILDING_REFUND_BONUS_AB', 'YieldType',                   'YIELD_GOLD'),
  ('RRW_COLONIA_BUILDING_REFUND_BONUS_AB', 'BuildingProductionPercent',   25),
  ('RRW_COLONIA_BUILDING_REFUND_BONUS_AB', 'IncludeWonder',               0);



-- ===========================================================================
-- 5) 都会（BUILDING_RRW_RANK_METROPOLIS）
-- ===========================================================================
-- 0.2.9 定稿后本级的主题是「区域位与相邻加成」，三条效果：
--   5.1  +1 区域位（从特许市上移）
--   5.2  本城专家额外 +1 对应产出，10 人口后再 +1
--   5.3  解锁「行政部门」后，本城专业化区域每个相邻区域 +1 相邻加成
--
-- 原来的商路两条（系数二进制折叠、国内商路额外吃国际目的地产出）**已整体移交罗马**，
-- 见 Database/UA_Metropolis.sql —— 那边现在挂在 BUILDING_RRW_RANK_URBS 上。
-- 移交的理由：继承制下罗马本来就有都会的一切，「给罗马」是空操作；
-- 要让罗马成为**唯一**的商路中心，只能让都会**不再**有。

-- ---------------------------------------------------------------------------
-- 5.1 +1 区域位
-- ---------------------------------------------------------------------------
-- 从特许市上移的理由（设计方）：HD 环境下区域位远比原版金贵，不能像原版那样随便发。
-- 上移之后削的是**整个文明的中层**（特许市名额是 ceil(城市数/2)，发得早且多），
-- 罗马因为继承制仍然拿得到；同时把小城推向非专业化区域与单位。
insert or replace into BuildingModifiers
  (BuildingType,                     ModifierId)
values
  ('BUILDING_RRW_RANK_METROPOLIS',   'RRW_METROPOLIS_EXTRA_DISTRICT');

insert or replace into Modifiers
  (ModifierId,                        ModifierType)
values
  ('RRW_METROPOLIS_EXTRA_DISTRICT',   'MODIFIER_SINGLE_CITY_EXTRA_DISTRICT');

insert or replace into ModifierArguments
  (ModifierId,                        Name,       Value)
values
  ('RRW_METROPOLIS_EXTRA_DISTRICT',   'Amount',   1);


-- ---------------------------------------------------------------------------
-- 5.2 专家额外 +1 对应产出（10 人口后再 +1）
-- ---------------------------------------------------------------------------
-- **专家产出没有任何修饰符能改。** 实库确认：它只活在两张表里 ——
--   District_CitizenYieldChanges（按区域类型，全局，27 行）
--   Building_CitizenYieldChanges（按建筑，225 行）
-- 全库没有一个 Effect 能调整它们，别再去找了。
--
-- 走 HD 的办法（湿婆神庙 / 马拉卡纳，DL_Wonders.sql；**不是原版**，HD 用拼接生成 ID）：
-- 给每个专业化区域造一栋**绑定该区域**的 0 成本建筑，
-- 上面挂 Building_CitizenYieldChanges，再授予城市。建筑绑了区域，
-- 它的专家产出就只作用于该区域的专家。
--
-- 原型用**湿婆神庙**（MEENAKSHI_DISTRICT_*_EXPERT）而不是马拉卡纳：两者做的是同一件事，
-- 但湿婆是**单城**作用域，正是我们要的。马拉卡纳只是它的玩家作用域版本。
--
-- ###########################################################################
-- 结构必须是两层。这里踩过一次，别再拆掉中间那层。
-- ###########################################################################
--   BUILDING_RRW_RANK_METROPOLIS
--     └ MODIFIER_CITY_DISTRICTS_ATTACH_MODIFIER   （COLLECTION_CITY_DISTRICTS）
--         └ MODIFIER_SINGLE_CITY_GRANT_BUILDING_IN_CITY_IGNORE
--             OwnerRequirementSetId = RRW_DISTRICT_IS_<X>（区域类型判定，自建）
--
-- 0.2.9 第一版**省掉了中间那层**，把 7 条授予直接挂在等级建筑上，实机结果是
-- **基础那一份从来没生效**：10 人口以下毫无变化，10 人口之后只有 +1 而不是 +2。
--
-- 原因：`GRANT_BUILDING_IN_CITY` 把建筑放进它 PrereqDistrict 指定的区域里，
-- 那个区域**当时必须已经存在**。挂在等级建筑上、且 SubjectRequirementSetId 为 NULL 的
-- 修饰符**只在附加的那一瞬间求值一次** —— 也就是城市晋升都会的那一刻，
-- 城里通常一个专业化区域都还没有，授予直接落空，而且永远不会再试。
-- `_2` 那七条因为带了 10 人口需求集会被反复求值，等到 10 人口时区域已经建好了，
-- 所以偏偏只有它们生效 —— 症状里那个「+1 而不是 +2」就是这么来的。
--
-- 换成 attach 到 COLLECTION_CITY_DISTRICTS 之后，**每建一个新区域，
-- 内层授予就对这个新成员跑一次**，时序问题从根上消失。
--
-- 另：区域类型的筛选**在内层的 OwnerRequirementSetId 上**，不是「绑定区域本身就够了」。
-- （此前误以为不需要判定，是因为只看了 Subject 那一列没看 Owner。绑定确实决定了
--   产出作用于谁，但不筛选的话，每个区域都会被塞进全部 7 栋 dummy。）
--
-- `_2` 的 10 人口判定也挪到内层 Owner，与区域类型合成一个 TEST_ALL 集合。
-- **依据**：PRASAT_TOURISM_10_POPULATION 的 DISTRICT_IS_HOLY_SITE_PRASAT_10_POP
-- 就是这么写的 —— 一个 TEST_ALL 里同时放 REQUIREMENT_DISTRICT_TYPE_MATCHES 与
-- REQUIREMENT_CITY_HAS_X_POPULATION，作用在区域主体上。可见城市级需求
-- 能从区域反查到它所属的城市。
--
-- 数值 +1（10 人口后 +2）；湿婆是 +2、马拉卡纳是 +4。
--
-- **字段照抄马拉卡纳，逐列比对过，不要自作主张改**：
--   Cost = 0、PrereqDistrict = 对应区域、InternalOnly = 0、**MustPurchase = 1**。
--   MustPurchase = 1 才是它不进生产列表的原因（ProductionPanel.lua:2037 的过滤条件
--   是 `not row.MustPurchase`），**不是 InternalOnly**。再挂一条永远拿不到的前置
--   建筑，把「用信仰/金币购买」也堵死。
--
-- 局限（照抄马拉卡纳的取舍）：只覆盖 7 个基础专业化区域，各文明 UD 区域
-- （书院、卫城等）不在内。罗马自己没有专业化 UD，够用。
insert or ignore into Types
  (Type,                              Kind)
values
  ('BUILDING_RRW_EXPERT_GATE',        'KIND_BUILDING'),
  ('BUILDING_RRW_EXPERT_CAMPUS',                   'KIND_BUILDING'),
  ('BUILDING_RRW_EXPERT_COMMERCIAL_HUB',           'KIND_BUILDING'),
  ('BUILDING_RRW_EXPERT_ENCAMPMENT',               'KIND_BUILDING'),
  ('BUILDING_RRW_EXPERT_HARBOR',                   'KIND_BUILDING'),
  ('BUILDING_RRW_EXPERT_HOLY_SITE',                'KIND_BUILDING'),
  ('BUILDING_RRW_EXPERT_INDUSTRIAL_ZONE',          'KIND_BUILDING'),
  ('BUILDING_RRW_EXPERT_THEATER',                  'KIND_BUILDING'),
  ('BUILDING_RRW_EXPERT_CAMPUS_2',                 'KIND_BUILDING'),
  ('BUILDING_RRW_EXPERT_COMMERCIAL_HUB_2',         'KIND_BUILDING'),
  ('BUILDING_RRW_EXPERT_ENCAMPMENT_2',             'KIND_BUILDING'),
  ('BUILDING_RRW_EXPERT_HARBOR_2',                 'KIND_BUILDING'),
  ('BUILDING_RRW_EXPERT_HOLY_SITE_2',              'KIND_BUILDING'),
  ('BUILDING_RRW_EXPERT_INDUSTRIAL_ZONE_2',        'KIND_BUILDING'),
  ('BUILDING_RRW_EXPERT_THEATER_2',                'KIND_BUILDING');


-- 门禁建筑 BUILDING_RRW_EXPERT_GATE：谁也拿不到，只用来当前置堵死购买路径。
insert or replace into Buildings
  (BuildingType,                    Name,                              Cost, PrereqDistrict,              InternalOnly, MustPurchase)
values
  ('BUILDING_RRW_EXPERT_GATE',       'LOC_ROME_TIER_METROPOLIS_NAME',   0,    NULL,                        1,            0),
  ('BUILDING_RRW_EXPERT_CAMPUS',                  'LOC_ROME_TIER_METROPOLIS_NAME',   0,    'DISTRICT_CAMPUS',            0,            1),
  ('BUILDING_RRW_EXPERT_COMMERCIAL_HUB',          'LOC_ROME_TIER_METROPOLIS_NAME',   0,    'DISTRICT_COMMERCIAL_HUB',    0,            1),
  ('BUILDING_RRW_EXPERT_ENCAMPMENT',              'LOC_ROME_TIER_METROPOLIS_NAME',   0,    'DISTRICT_ENCAMPMENT',        0,            1),
  ('BUILDING_RRW_EXPERT_HARBOR',                  'LOC_ROME_TIER_METROPOLIS_NAME',   0,    'DISTRICT_HARBOR',            0,            1),
  ('BUILDING_RRW_EXPERT_HOLY_SITE',               'LOC_ROME_TIER_METROPOLIS_NAME',   0,    'DISTRICT_HOLY_SITE',         0,            1),
  ('BUILDING_RRW_EXPERT_INDUSTRIAL_ZONE',         'LOC_ROME_TIER_METROPOLIS_NAME',   0,    'DISTRICT_INDUSTRIAL_ZONE',   0,            1),
  ('BUILDING_RRW_EXPERT_THEATER',                 'LOC_ROME_TIER_METROPOLIS_NAME',   0,    'DISTRICT_THEATER',           0,            1),
  ('BUILDING_RRW_EXPERT_CAMPUS_2',                'LOC_ROME_TIER_METROPOLIS_NAME',   0,    'DISTRICT_CAMPUS',            0,            1),
  ('BUILDING_RRW_EXPERT_COMMERCIAL_HUB_2',        'LOC_ROME_TIER_METROPOLIS_NAME',   0,    'DISTRICT_COMMERCIAL_HUB',    0,            1),
  ('BUILDING_RRW_EXPERT_ENCAMPMENT_2',            'LOC_ROME_TIER_METROPOLIS_NAME',   0,    'DISTRICT_ENCAMPMENT',        0,            1),
  ('BUILDING_RRW_EXPERT_HARBOR_2',                'LOC_ROME_TIER_METROPOLIS_NAME',   0,    'DISTRICT_HARBOR',            0,            1),
  ('BUILDING_RRW_EXPERT_HOLY_SITE_2',             'LOC_ROME_TIER_METROPOLIS_NAME',   0,    'DISTRICT_HOLY_SITE',         0,            1),
  ('BUILDING_RRW_EXPERT_INDUSTRIAL_ZONE_2',       'LOC_ROME_TIER_METROPOLIS_NAME',   0,    'DISTRICT_INDUSTRIAL_ZONE',   0,            1),
  ('BUILDING_RRW_EXPERT_THEATER_2',               'LOC_ROME_TIER_METROPOLIS_NAME',   0,    'DISTRICT_THEATER',           0,            1);


-- ---------------------------------------------------------------------------
-- 显示名与说明：照 HD 给马拉卡纳 / 湿婆神庙 dummy 的写法
-- ---------------------------------------------------------------------------
-- 这 14 栋必须绑定区域（专家产出只作用于建筑所在区域），所以它们一定落在
-- 区域格上，一定会出现在城市总览的「建筑」页 —— 那张列表由 CitySupport.lua 的
-- GetBuildingsAtLocation(区域格) 组装，原版与 HD 都不做任何过滤。
-- HD 对自己同类 dummy 的处理不是藏，而是**起一个一看就懂的名字**：
--     名字  [COLOR:Res<产出>LabelCS]专家产出已提升[ENDCOLOR]（按产出着色）
--     说明  马拉卡纳体育场：专家额外+4 [ICON_Science] 科技值。
-- （Civ6HarmonyInDiversity/Texts/HD_Text_Wonders.sql，LOC_BUILDING_MARACANA_DUMMY_*）
-- 我们照抄。_2 与基础那栋共用名字，说明里多标一句「10 人口」。
--
-- 说明里的数值写死为「1 份对应产出」的现值（商业中心 / 港口 3 金，其余 1）。
-- 本地化库与 gameplay 库不能跨库联查，没法从 HD 的表派生；
-- **HD 若改了 DistrictCorrespondingYieldType_HD，这里的文案要跟着改。**
update Buildings set Name = 'LOC_BUILDING_RRW_EXPERT_CAMPUS_NAME', Description = 'LOC_BUILDING_RRW_EXPERT_CAMPUS_DESCRIPTION' where BuildingType = 'BUILDING_RRW_EXPERT_CAMPUS';
update Buildings set Name = 'LOC_BUILDING_RRW_EXPERT_CAMPUS_NAME', Description = 'LOC_BUILDING_RRW_EXPERT_CAMPUS_2_DESCRIPTION' where BuildingType = 'BUILDING_RRW_EXPERT_CAMPUS_2';
update Buildings set Name = 'LOC_BUILDING_RRW_EXPERT_COMMERCIAL_HUB_NAME', Description = 'LOC_BUILDING_RRW_EXPERT_COMMERCIAL_HUB_DESCRIPTION' where BuildingType = 'BUILDING_RRW_EXPERT_COMMERCIAL_HUB';
update Buildings set Name = 'LOC_BUILDING_RRW_EXPERT_COMMERCIAL_HUB_NAME', Description = 'LOC_BUILDING_RRW_EXPERT_COMMERCIAL_HUB_2_DESCRIPTION' where BuildingType = 'BUILDING_RRW_EXPERT_COMMERCIAL_HUB_2';
update Buildings set Name = 'LOC_BUILDING_RRW_EXPERT_ENCAMPMENT_NAME', Description = 'LOC_BUILDING_RRW_EXPERT_ENCAMPMENT_DESCRIPTION' where BuildingType = 'BUILDING_RRW_EXPERT_ENCAMPMENT';
update Buildings set Name = 'LOC_BUILDING_RRW_EXPERT_ENCAMPMENT_NAME', Description = 'LOC_BUILDING_RRW_EXPERT_ENCAMPMENT_2_DESCRIPTION' where BuildingType = 'BUILDING_RRW_EXPERT_ENCAMPMENT_2';
update Buildings set Name = 'LOC_BUILDING_RRW_EXPERT_HARBOR_NAME', Description = 'LOC_BUILDING_RRW_EXPERT_HARBOR_DESCRIPTION' where BuildingType = 'BUILDING_RRW_EXPERT_HARBOR';
update Buildings set Name = 'LOC_BUILDING_RRW_EXPERT_HARBOR_NAME', Description = 'LOC_BUILDING_RRW_EXPERT_HARBOR_2_DESCRIPTION' where BuildingType = 'BUILDING_RRW_EXPERT_HARBOR_2';
update Buildings set Name = 'LOC_BUILDING_RRW_EXPERT_HOLY_SITE_NAME', Description = 'LOC_BUILDING_RRW_EXPERT_HOLY_SITE_DESCRIPTION' where BuildingType = 'BUILDING_RRW_EXPERT_HOLY_SITE';
update Buildings set Name = 'LOC_BUILDING_RRW_EXPERT_HOLY_SITE_NAME', Description = 'LOC_BUILDING_RRW_EXPERT_HOLY_SITE_2_DESCRIPTION' where BuildingType = 'BUILDING_RRW_EXPERT_HOLY_SITE_2';
update Buildings set Name = 'LOC_BUILDING_RRW_EXPERT_INDUSTRIAL_ZONE_NAME', Description = 'LOC_BUILDING_RRW_EXPERT_INDUSTRIAL_ZONE_DESCRIPTION' where BuildingType = 'BUILDING_RRW_EXPERT_INDUSTRIAL_ZONE';
update Buildings set Name = 'LOC_BUILDING_RRW_EXPERT_INDUSTRIAL_ZONE_NAME', Description = 'LOC_BUILDING_RRW_EXPERT_INDUSTRIAL_ZONE_2_DESCRIPTION' where BuildingType = 'BUILDING_RRW_EXPERT_INDUSTRIAL_ZONE_2';
update Buildings set Name = 'LOC_BUILDING_RRW_EXPERT_THEATER_NAME', Description = 'LOC_BUILDING_RRW_EXPERT_THEATER_DESCRIPTION' where BuildingType = 'BUILDING_RRW_EXPERT_THEATER';
update Buildings set Name = 'LOC_BUILDING_RRW_EXPERT_THEATER_NAME', Description = 'LOC_BUILDING_RRW_EXPERT_THEATER_2_DESCRIPTION' where BuildingType = 'BUILDING_RRW_EXPERT_THEATER_2';

-- 百科排除：与 HD 对湿婆神庙、马拉卡纳 dummy 的做法相同（CivilopediaPageExcludes，
-- 原版表，不装 HD 也在）。原版 BUILDINGS 页的查询只挡 InternalOnly = 1，
-- 而这 14 栋照 HD 湿婆神庙 / 马拉卡纳的写法是 InternalOnly = 0，不排除就会各占一页。
-- 门禁那栋 InternalOnly = 1，本来就进不了百科，不用管。
-- 已知局限（与湿婆神庙、马拉卡纳相同）：区域百科页的「建筑」清单另走一条
-- InternalOnly ~= true 的过滤（CivilopediaPage_District.lua），不看这张排除表。
insert or ignore into CivilopediaPageExcludes (SectionId, PageId)
  select 'BUILDINGS', BuildingType from Buildings
   where BuildingType like 'BUILDING_RRW_EXPERT_%' and InternalOnly = 0;


insert or ignore into BuildingPrereqs
  (Building,                        PrereqBuilding)
values
  ('BUILDING_RRW_EXPERT_CAMPUS',                  'BUILDING_RRW_EXPERT_GATE'),
  ('BUILDING_RRW_EXPERT_COMMERCIAL_HUB',          'BUILDING_RRW_EXPERT_GATE'),
  ('BUILDING_RRW_EXPERT_ENCAMPMENT',              'BUILDING_RRW_EXPERT_GATE'),
  ('BUILDING_RRW_EXPERT_HARBOR',                  'BUILDING_RRW_EXPERT_GATE'),
  ('BUILDING_RRW_EXPERT_HOLY_SITE',               'BUILDING_RRW_EXPERT_GATE'),
  ('BUILDING_RRW_EXPERT_INDUSTRIAL_ZONE',         'BUILDING_RRW_EXPERT_GATE'),
  ('BUILDING_RRW_EXPERT_THEATER',                 'BUILDING_RRW_EXPERT_GATE'),
  ('BUILDING_RRW_EXPERT_CAMPUS_2',                'BUILDING_RRW_EXPERT_GATE'),
  ('BUILDING_RRW_EXPERT_COMMERCIAL_HUB_2',        'BUILDING_RRW_EXPERT_GATE'),
  ('BUILDING_RRW_EXPERT_ENCAMPMENT_2',            'BUILDING_RRW_EXPERT_GATE'),
  ('BUILDING_RRW_EXPERT_HARBOR_2',                'BUILDING_RRW_EXPERT_GATE'),
  ('BUILDING_RRW_EXPERT_HOLY_SITE_2',             'BUILDING_RRW_EXPERT_GATE'),
  ('BUILDING_RRW_EXPERT_INDUSTRIAL_ZONE_2',       'BUILDING_RRW_EXPERT_GATE'),
  ('BUILDING_RRW_EXPERT_THEATER_2',               'BUILDING_RRW_EXPERT_GATE');


-- 专家产出本体。基础一份；_2 那一套是 10 人口后的第二份。
--
-- ###########################################################################
-- 「+1 对应产出」是 **1 份对应产出**，不是「数值为 1 的产出」
-- ###########################################################################
-- 「对应产出」是 HD 的术语，定义在 HD 的 DistrictCorrespondingYieldType_HD 表
-- （Civ6HarmonyInDiversity/UpdateDataBase/HD_CorrespondingYields.sql，LoadOrder 16001），
-- 百科「区域对应产出」一章逐条列出。1 份 =
--     学院 1 科技 / 圣地 1 信仰 / 剧院广场 1 文化 / 军营 1 生产力 / 工业区 1 生产力
--     **商业中心 3 金币 / 港口 3 金币**
-- HD 自己凡是写「N 份对应产出」的效果（公交站、警署……）都是从这张表生成的。
--
-- 0.2.12 之前这里给的是字面上的 1：商业中心只有 1 金；港口更是给了 1 **食物**
-- （当时按原版「港口专家产食物」推的，但那是专家的本体产出，不是「对应产出」）。
--
-- 这里写的是**原版兜底值**，数值抄 HD 的定义，保证两种环境文案一致。
-- HD 态下 Database/HD_Adapt.sql 会从 HD 的表**重新派生**这 14 行，
-- HD 以后调整对应产出，我们自动跟随，不用回来改。
--
-- 另：别拿马拉卡纳当口径。它那几栋 dummy 是 HD 自己生成的，但数值没走对应产出表，
-- 商业中心 / 港口是 +4 金币，和 HD 自己的「+4 对应产出」文案其实对不上。
insert or replace into Building_CitizenYieldChanges
  (BuildingType,                    YieldType,            YieldChange)
values
  ('BUILDING_RRW_EXPERT_CAMPUS',                  'YIELD_SCIENCE',       1),
  ('BUILDING_RRW_EXPERT_COMMERCIAL_HUB',          'YIELD_GOLD',          3),
  ('BUILDING_RRW_EXPERT_ENCAMPMENT',              'YIELD_PRODUCTION',    1),
  ('BUILDING_RRW_EXPERT_HARBOR',                  'YIELD_GOLD',          3),
  ('BUILDING_RRW_EXPERT_HOLY_SITE',               'YIELD_FAITH',         1),
  ('BUILDING_RRW_EXPERT_INDUSTRIAL_ZONE',         'YIELD_PRODUCTION',    1),
  ('BUILDING_RRW_EXPERT_THEATER',                 'YIELD_CULTURE',       1),
  ('BUILDING_RRW_EXPERT_CAMPUS_2',                'YIELD_SCIENCE',       1),
  ('BUILDING_RRW_EXPERT_COMMERCIAL_HUB_2',        'YIELD_GOLD',          3),
  ('BUILDING_RRW_EXPERT_ENCAMPMENT_2',            'YIELD_PRODUCTION',    1),
  ('BUILDING_RRW_EXPERT_HARBOR_2',                'YIELD_GOLD',          3),
  ('BUILDING_RRW_EXPERT_HOLY_SITE_2',             'YIELD_FAITH',         1),
  ('BUILDING_RRW_EXPERT_INDUSTRIAL_ZONE_2',       'YIELD_PRODUCTION',    1),
  ('BUILDING_RRW_EXPERT_THEATER_2',               'YIELD_CULTURE',       1);


-- 10 人口的需求（必须建在引用它的 Modifiers 之前，否则外键失败）。
insert or ignore into Requirements
  (RequirementId,                            RequirementType)
values
  ('RRW_REQ_CITY_HAS_10_POPULATION',         'REQUIREMENT_CITY_HAS_X_POPULATION');

insert or ignore into RequirementArguments
  (RequirementId,                            Name,       Value)
values
  ('RRW_REQ_CITY_HAS_10_POPULATION',         'Amount',   10);

insert or ignore into RequirementSets
  (RequirementSetId,                         RequirementSetType)
values
  ('RRW_REQUIRES_CITY_HAS_10_POPULATION',    'REQUIREMENTSET_TEST_ALL');

insert or ignore into RequirementSetRequirements
  (RequirementSetId,                         RequirementId)
values
  ('RRW_REQUIRES_CITY_HAS_10_POPULATION',    'RRW_REQ_CITY_HAS_10_POPULATION');

-- 授予：挂在都会的等级建筑上，COLLECTION_OWNER 就是这座城。
-- **已知取舍**：EFFECT_GRANT_BUILDING_IN_CITY_IGNORE 是单向的 —— 人口掉回 10 以下
-- 不会把第二份收走。这是棘轮不是 bug；掉人口本来就是惩罚，不再叠一层。

insert or replace into BuildingModifiers
  (BuildingType,                     ModifierId)
values
  ('BUILDING_RRW_RANK_METROPOLIS',   'RRW_METRO_EXPERT_ATTACH_CAMPUS'),
  ('BUILDING_RRW_RANK_METROPOLIS',   'RRW_METRO_EXPERT_ATTACH_COMMERCIAL_HUB'),
  ('BUILDING_RRW_RANK_METROPOLIS',   'RRW_METRO_EXPERT_ATTACH_ENCAMPMENT'),
  ('BUILDING_RRW_RANK_METROPOLIS',   'RRW_METRO_EXPERT_ATTACH_HARBOR'),
  ('BUILDING_RRW_RANK_METROPOLIS',   'RRW_METRO_EXPERT_ATTACH_HOLY_SITE'),
  ('BUILDING_RRW_RANK_METROPOLIS',   'RRW_METRO_EXPERT_ATTACH_INDUSTRIAL_ZONE'),
  ('BUILDING_RRW_RANK_METROPOLIS',   'RRW_METRO_EXPERT_ATTACH_THEATER'),
  ('BUILDING_RRW_RANK_METROPOLIS',   'RRW_METRO_EXPERT_ATTACH_CAMPUS_2'),
  ('BUILDING_RRW_RANK_METROPOLIS',   'RRW_METRO_EXPERT_ATTACH_COMMERCIAL_HUB_2'),
  ('BUILDING_RRW_RANK_METROPOLIS',   'RRW_METRO_EXPERT_ATTACH_ENCAMPMENT_2'),
  ('BUILDING_RRW_RANK_METROPOLIS',   'RRW_METRO_EXPERT_ATTACH_HARBOR_2'),
  ('BUILDING_RRW_RANK_METROPOLIS',   'RRW_METRO_EXPERT_ATTACH_HOLY_SITE_2'),
  ('BUILDING_RRW_RANK_METROPOLIS',   'RRW_METRO_EXPERT_ATTACH_INDUSTRIAL_ZONE_2'),
  ('BUILDING_RRW_RANK_METROPOLIS',   'RRW_METRO_EXPERT_ATTACH_THEATER_2');


-- 内层授予的门槛，**全部自建**：
--   基础那份  RRW_DISTRICT_IS_<X>                只判区域类型
--   _2 那份   RRW_DISTRICT_IS_<X>_AND_CITY_10_POP  区域类型 AND 本城 10 人口
-- 0.2.15 之前基础那份用的是 DISTRICT_IS_DISTRICT_<X>_REQUIREMENTS —— 当初以为是原版，
-- 其实是 HD 用 'DISTRICT_IS_' || DistrictType || '_REQUIREMENTS' 拼接生成的，
-- 原版安装目录的数据文件里没有。没装 HD 时七条授予的门槛指向不存在的需求集（外键违例）。
-- 「TEST_ALL 里混放区域判定与城市判定」的原版先例：DISTRICT_IS_HOLY_SITE_PRASAT_10_POP。
insert or ignore into RequirementSets
  (RequirementSetId,                                 RequirementSetType)
values
  ('RRW_DISTRICT_IS_CAMPUS',                        'REQUIREMENTSET_TEST_ALL'),
  ('RRW_DISTRICT_IS_COMMERCIAL_HUB',                'REQUIREMENTSET_TEST_ALL'),
  ('RRW_DISTRICT_IS_ENCAMPMENT',                    'REQUIREMENTSET_TEST_ALL'),
  ('RRW_DISTRICT_IS_HARBOR',                        'REQUIREMENTSET_TEST_ALL'),
  ('RRW_DISTRICT_IS_HOLY_SITE',                     'REQUIREMENTSET_TEST_ALL'),
  ('RRW_DISTRICT_IS_INDUSTRIAL_ZONE',               'REQUIREMENTSET_TEST_ALL'),
  ('RRW_DISTRICT_IS_THEATER',                       'REQUIREMENTSET_TEST_ALL'),
  ('RRW_DISTRICT_IS_CAMPUS_AND_CITY_10_POP',                            'REQUIREMENTSET_TEST_ALL'),
  ('RRW_DISTRICT_IS_COMMERCIAL_HUB_AND_CITY_10_POP',                    'REQUIREMENTSET_TEST_ALL'),
  ('RRW_DISTRICT_IS_ENCAMPMENT_AND_CITY_10_POP',                        'REQUIREMENTSET_TEST_ALL'),
  ('RRW_DISTRICT_IS_HARBOR_AND_CITY_10_POP',                            'REQUIREMENTSET_TEST_ALL'),
  ('RRW_DISTRICT_IS_HOLY_SITE_AND_CITY_10_POP',                         'REQUIREMENTSET_TEST_ALL'),
  ('RRW_DISTRICT_IS_INDUSTRIAL_ZONE_AND_CITY_10_POP',                   'REQUIREMENTSET_TEST_ALL'),
  ('RRW_DISTRICT_IS_THEATER_AND_CITY_10_POP',                           'REQUIREMENTSET_TEST_ALL');

insert or ignore into Requirements
  (RequirementId,                          RequirementType)
values
  ('RRW_REQ_DISTRICT_IS_CAMPUS',            'REQUIREMENT_DISTRICT_TYPE_MATCHES'),
  ('RRW_REQ_DISTRICT_IS_COMMERCIAL_HUB',    'REQUIREMENT_DISTRICT_TYPE_MATCHES'),
  ('RRW_REQ_DISTRICT_IS_ENCAMPMENT',        'REQUIREMENT_DISTRICT_TYPE_MATCHES'),
  ('RRW_REQ_DISTRICT_IS_HARBOR',            'REQUIREMENT_DISTRICT_TYPE_MATCHES'),
  ('RRW_REQ_DISTRICT_IS_HOLY_SITE',         'REQUIREMENT_DISTRICT_TYPE_MATCHES'),
  ('RRW_REQ_DISTRICT_IS_INDUSTRIAL_ZONE',   'REQUIREMENT_DISTRICT_TYPE_MATCHES'),
  ('RRW_REQ_DISTRICT_IS_THEATER',           'REQUIREMENT_DISTRICT_TYPE_MATCHES');

insert or ignore into RequirementArguments
  (RequirementId,                          Name,             Value)
values
  ('RRW_REQ_DISTRICT_IS_CAMPUS',            'DistrictType',   'DISTRICT_CAMPUS'),
  ('RRW_REQ_DISTRICT_IS_COMMERCIAL_HUB',    'DistrictType',   'DISTRICT_COMMERCIAL_HUB'),
  ('RRW_REQ_DISTRICT_IS_ENCAMPMENT',        'DistrictType',   'DISTRICT_ENCAMPMENT'),
  ('RRW_REQ_DISTRICT_IS_HARBOR',            'DistrictType',   'DISTRICT_HARBOR'),
  ('RRW_REQ_DISTRICT_IS_HOLY_SITE',         'DistrictType',   'DISTRICT_HOLY_SITE'),
  ('RRW_REQ_DISTRICT_IS_INDUSTRIAL_ZONE',   'DistrictType',   'DISTRICT_INDUSTRIAL_ZONE'),
  ('RRW_REQ_DISTRICT_IS_THEATER',           'DistrictType',   'DISTRICT_THEATER');

insert or ignore into RequirementSetRequirements
  (RequirementSetId,                                 RequirementId)
values
  ('RRW_DISTRICT_IS_CAMPUS_AND_CITY_10_POP', 'RRW_REQ_DISTRICT_IS_CAMPUS'),
  ('RRW_DISTRICT_IS_CAMPUS_AND_CITY_10_POP', 'RRW_REQ_CITY_HAS_10_POPULATION'),
  ('RRW_DISTRICT_IS_COMMERCIAL_HUB_AND_CITY_10_POP', 'RRW_REQ_DISTRICT_IS_COMMERCIAL_HUB'),
  ('RRW_DISTRICT_IS_COMMERCIAL_HUB_AND_CITY_10_POP', 'RRW_REQ_CITY_HAS_10_POPULATION'),
  ('RRW_DISTRICT_IS_ENCAMPMENT_AND_CITY_10_POP', 'RRW_REQ_DISTRICT_IS_ENCAMPMENT'),
  ('RRW_DISTRICT_IS_ENCAMPMENT_AND_CITY_10_POP', 'RRW_REQ_CITY_HAS_10_POPULATION'),
  ('RRW_DISTRICT_IS_HARBOR_AND_CITY_10_POP', 'RRW_REQ_DISTRICT_IS_HARBOR'),
  ('RRW_DISTRICT_IS_HARBOR_AND_CITY_10_POP', 'RRW_REQ_CITY_HAS_10_POPULATION'),
  ('RRW_DISTRICT_IS_HOLY_SITE_AND_CITY_10_POP', 'RRW_REQ_DISTRICT_IS_HOLY_SITE'),
  ('RRW_DISTRICT_IS_HOLY_SITE_AND_CITY_10_POP', 'RRW_REQ_CITY_HAS_10_POPULATION'),
  ('RRW_DISTRICT_IS_INDUSTRIAL_ZONE_AND_CITY_10_POP', 'RRW_REQ_DISTRICT_IS_INDUSTRIAL_ZONE'),
  ('RRW_DISTRICT_IS_INDUSTRIAL_ZONE_AND_CITY_10_POP', 'RRW_REQ_CITY_HAS_10_POPULATION'),
  ('RRW_DISTRICT_IS_THEATER_AND_CITY_10_POP', 'RRW_REQ_DISTRICT_IS_THEATER'),
  ('RRW_DISTRICT_IS_THEATER_AND_CITY_10_POP', 'RRW_REQ_CITY_HAS_10_POPULATION'),
  ('RRW_DISTRICT_IS_CAMPUS', 'RRW_REQ_DISTRICT_IS_CAMPUS'),
  ('RRW_DISTRICT_IS_COMMERCIAL_HUB', 'RRW_REQ_DISTRICT_IS_COMMERCIAL_HUB'),
  ('RRW_DISTRICT_IS_ENCAMPMENT', 'RRW_REQ_DISTRICT_IS_ENCAMPMENT'),
  ('RRW_DISTRICT_IS_HARBOR', 'RRW_REQ_DISTRICT_IS_HARBOR'),
  ('RRW_DISTRICT_IS_HOLY_SITE', 'RRW_REQ_DISTRICT_IS_HOLY_SITE'),
  ('RRW_DISTRICT_IS_INDUSTRIAL_ZONE', 'RRW_REQ_DISTRICT_IS_INDUSTRIAL_ZONE'),
  ('RRW_DISTRICT_IS_THEATER', 'RRW_REQ_DISTRICT_IS_THEATER');


-- 内层：授予 dummy。attach 到区域之后，Owner 就是那个区域，所以门槛写在 Owner 侧。
insert or replace into Modifiers
  (ModifierId,                             ModifierType,                                          OwnerRequirementSetId,                              SubjectRequirementSetId)
values
  ('RRW_METRO_EXPERT_CAMPUS',               'MODIFIER_SINGLE_CITY_GRANT_BUILDING_IN_CITY_IGNORE',   'RRW_DISTRICT_IS_CAMPUS',                               NULL),
  ('RRW_METRO_EXPERT_COMMERCIAL_HUB',       'MODIFIER_SINGLE_CITY_GRANT_BUILDING_IN_CITY_IGNORE',   'RRW_DISTRICT_IS_COMMERCIAL_HUB',                       NULL),
  ('RRW_METRO_EXPERT_ENCAMPMENT',           'MODIFIER_SINGLE_CITY_GRANT_BUILDING_IN_CITY_IGNORE',   'RRW_DISTRICT_IS_ENCAMPMENT',                           NULL),
  ('RRW_METRO_EXPERT_HARBOR',               'MODIFIER_SINGLE_CITY_GRANT_BUILDING_IN_CITY_IGNORE',   'RRW_DISTRICT_IS_HARBOR',                               NULL),
  ('RRW_METRO_EXPERT_HOLY_SITE',            'MODIFIER_SINGLE_CITY_GRANT_BUILDING_IN_CITY_IGNORE',   'RRW_DISTRICT_IS_HOLY_SITE',                            NULL),
  ('RRW_METRO_EXPERT_INDUSTRIAL_ZONE',      'MODIFIER_SINGLE_CITY_GRANT_BUILDING_IN_CITY_IGNORE',   'RRW_DISTRICT_IS_INDUSTRIAL_ZONE',                      NULL),
  ('RRW_METRO_EXPERT_THEATER',              'MODIFIER_SINGLE_CITY_GRANT_BUILDING_IN_CITY_IGNORE',   'RRW_DISTRICT_IS_THEATER',                              NULL),
  ('RRW_METRO_EXPERT_CAMPUS_2',             'MODIFIER_SINGLE_CITY_GRANT_BUILDING_IN_CITY_IGNORE',   'RRW_DISTRICT_IS_CAMPUS_AND_CITY_10_POP',               NULL),
  ('RRW_METRO_EXPERT_COMMERCIAL_HUB_2',     'MODIFIER_SINGLE_CITY_GRANT_BUILDING_IN_CITY_IGNORE',   'RRW_DISTRICT_IS_COMMERCIAL_HUB_AND_CITY_10_POP',       NULL),
  ('RRW_METRO_EXPERT_ENCAMPMENT_2',         'MODIFIER_SINGLE_CITY_GRANT_BUILDING_IN_CITY_IGNORE',   'RRW_DISTRICT_IS_ENCAMPMENT_AND_CITY_10_POP',           NULL),
  ('RRW_METRO_EXPERT_HARBOR_2',             'MODIFIER_SINGLE_CITY_GRANT_BUILDING_IN_CITY_IGNORE',   'RRW_DISTRICT_IS_HARBOR_AND_CITY_10_POP',               NULL),
  ('RRW_METRO_EXPERT_HOLY_SITE_2',          'MODIFIER_SINGLE_CITY_GRANT_BUILDING_IN_CITY_IGNORE',   'RRW_DISTRICT_IS_HOLY_SITE_AND_CITY_10_POP',            NULL),
  ('RRW_METRO_EXPERT_INDUSTRIAL_ZONE_2',    'MODIFIER_SINGLE_CITY_GRANT_BUILDING_IN_CITY_IGNORE',   'RRW_DISTRICT_IS_INDUSTRIAL_ZONE_AND_CITY_10_POP',      NULL),
  ('RRW_METRO_EXPERT_THEATER_2',            'MODIFIER_SINGLE_CITY_GRANT_BUILDING_IN_CITY_IGNORE',   'RRW_DISTRICT_IS_THEATER_AND_CITY_10_POP',              NULL);

insert or replace into ModifierArguments
  (ModifierId,                             Name,             Value)
values
  ('RRW_METRO_EXPERT_CAMPUS',               'BuildingType',   'BUILDING_RRW_EXPERT_CAMPUS'),
  ('RRW_METRO_EXPERT_COMMERCIAL_HUB',       'BuildingType',   'BUILDING_RRW_EXPERT_COMMERCIAL_HUB'),
  ('RRW_METRO_EXPERT_ENCAMPMENT',           'BuildingType',   'BUILDING_RRW_EXPERT_ENCAMPMENT'),
  ('RRW_METRO_EXPERT_HARBOR',               'BuildingType',   'BUILDING_RRW_EXPERT_HARBOR'),
  ('RRW_METRO_EXPERT_HOLY_SITE',            'BuildingType',   'BUILDING_RRW_EXPERT_HOLY_SITE'),
  ('RRW_METRO_EXPERT_INDUSTRIAL_ZONE',      'BuildingType',   'BUILDING_RRW_EXPERT_INDUSTRIAL_ZONE'),
  ('RRW_METRO_EXPERT_THEATER',              'BuildingType',   'BUILDING_RRW_EXPERT_THEATER'),
  ('RRW_METRO_EXPERT_CAMPUS_2',             'BuildingType',   'BUILDING_RRW_EXPERT_CAMPUS_2'),
  ('RRW_METRO_EXPERT_COMMERCIAL_HUB_2',     'BuildingType',   'BUILDING_RRW_EXPERT_COMMERCIAL_HUB_2'),
  ('RRW_METRO_EXPERT_ENCAMPMENT_2',         'BuildingType',   'BUILDING_RRW_EXPERT_ENCAMPMENT_2'),
  ('RRW_METRO_EXPERT_HARBOR_2',             'BuildingType',   'BUILDING_RRW_EXPERT_HARBOR_2'),
  ('RRW_METRO_EXPERT_HOLY_SITE_2',          'BuildingType',   'BUILDING_RRW_EXPERT_HOLY_SITE_2'),
  ('RRW_METRO_EXPERT_INDUSTRIAL_ZONE_2',    'BuildingType',   'BUILDING_RRW_EXPERT_INDUSTRIAL_ZONE_2'),
  ('RRW_METRO_EXPERT_THEATER_2',            'BuildingType',   'BUILDING_RRW_EXPERT_THEATER_2');


-- 外层：逐区域 attach。**这一层不能省**，理由见本节抬头。
-- SubjectRequirementSetId 留空 —— 筛选全在内层 Owner 上，和湿婆神庙一致。
insert or replace into Modifiers
  (ModifierId,                                    ModifierType)
values
  ('RRW_METRO_EXPERT_ATTACH_CAMPUS',               'MODIFIER_CITY_DISTRICTS_ATTACH_MODIFIER'),
  ('RRW_METRO_EXPERT_ATTACH_COMMERCIAL_HUB',       'MODIFIER_CITY_DISTRICTS_ATTACH_MODIFIER'),
  ('RRW_METRO_EXPERT_ATTACH_ENCAMPMENT',           'MODIFIER_CITY_DISTRICTS_ATTACH_MODIFIER'),
  ('RRW_METRO_EXPERT_ATTACH_HARBOR',               'MODIFIER_CITY_DISTRICTS_ATTACH_MODIFIER'),
  ('RRW_METRO_EXPERT_ATTACH_HOLY_SITE',            'MODIFIER_CITY_DISTRICTS_ATTACH_MODIFIER'),
  ('RRW_METRO_EXPERT_ATTACH_INDUSTRIAL_ZONE',      'MODIFIER_CITY_DISTRICTS_ATTACH_MODIFIER'),
  ('RRW_METRO_EXPERT_ATTACH_THEATER',              'MODIFIER_CITY_DISTRICTS_ATTACH_MODIFIER'),
  ('RRW_METRO_EXPERT_ATTACH_CAMPUS_2',             'MODIFIER_CITY_DISTRICTS_ATTACH_MODIFIER'),
  ('RRW_METRO_EXPERT_ATTACH_COMMERCIAL_HUB_2',     'MODIFIER_CITY_DISTRICTS_ATTACH_MODIFIER'),
  ('RRW_METRO_EXPERT_ATTACH_ENCAMPMENT_2',         'MODIFIER_CITY_DISTRICTS_ATTACH_MODIFIER'),
  ('RRW_METRO_EXPERT_ATTACH_HARBOR_2',             'MODIFIER_CITY_DISTRICTS_ATTACH_MODIFIER'),
  ('RRW_METRO_EXPERT_ATTACH_HOLY_SITE_2',          'MODIFIER_CITY_DISTRICTS_ATTACH_MODIFIER'),
  ('RRW_METRO_EXPERT_ATTACH_INDUSTRIAL_ZONE_2',    'MODIFIER_CITY_DISTRICTS_ATTACH_MODIFIER'),
  ('RRW_METRO_EXPERT_ATTACH_THEATER_2',            'MODIFIER_CITY_DISTRICTS_ATTACH_MODIFIER');

insert or replace into ModifierArguments
  (ModifierId,                                    Name,           Value)
values
  ('RRW_METRO_EXPERT_ATTACH_CAMPUS',               'ModifierId',   'RRW_METRO_EXPERT_CAMPUS'),
  ('RRW_METRO_EXPERT_ATTACH_COMMERCIAL_HUB',       'ModifierId',   'RRW_METRO_EXPERT_COMMERCIAL_HUB'),
  ('RRW_METRO_EXPERT_ATTACH_ENCAMPMENT',           'ModifierId',   'RRW_METRO_EXPERT_ENCAMPMENT'),
  ('RRW_METRO_EXPERT_ATTACH_HARBOR',               'ModifierId',   'RRW_METRO_EXPERT_HARBOR'),
  ('RRW_METRO_EXPERT_ATTACH_HOLY_SITE',            'ModifierId',   'RRW_METRO_EXPERT_HOLY_SITE'),
  ('RRW_METRO_EXPERT_ATTACH_INDUSTRIAL_ZONE',      'ModifierId',   'RRW_METRO_EXPERT_INDUSTRIAL_ZONE'),
  ('RRW_METRO_EXPERT_ATTACH_THEATER',              'ModifierId',   'RRW_METRO_EXPERT_THEATER'),
  ('RRW_METRO_EXPERT_ATTACH_CAMPUS_2',             'ModifierId',   'RRW_METRO_EXPERT_CAMPUS_2'),
  ('RRW_METRO_EXPERT_ATTACH_COMMERCIAL_HUB_2',     'ModifierId',   'RRW_METRO_EXPERT_COMMERCIAL_HUB_2'),
  ('RRW_METRO_EXPERT_ATTACH_ENCAMPMENT_2',         'ModifierId',   'RRW_METRO_EXPERT_ENCAMPMENT_2'),
  ('RRW_METRO_EXPERT_ATTACH_HARBOR_2',             'ModifierId',   'RRW_METRO_EXPERT_HARBOR_2'),
  ('RRW_METRO_EXPERT_ATTACH_HOLY_SITE_2',          'ModifierId',   'RRW_METRO_EXPERT_HOLY_SITE_2'),
  ('RRW_METRO_EXPERT_ATTACH_INDUSTRIAL_ZONE_2',    'ModifierId',   'RRW_METRO_EXPERT_INDUSTRIAL_ZONE_2'),
  ('RRW_METRO_EXPERT_ATTACH_THEATER_2',            'ModifierId',   'RRW_METRO_EXPERT_THEATER_2');



-- ---------------------------------------------------------------------------
-- 5.3 解锁「行政部门」后：本城专业化区域每个相邻区域 +1 相邻加成
-- ---------------------------------------------------------------------------
-- 本体用 MODIFIER_SINGLE_CITY_DISTRICT_ADJACENCY（COLLECTION_OWNER，EFFECT_DISTRICT_ADJACENCY）。
-- 实库里除了我们只有两个用户：城市学校 CITY_SCHOOL_CAMPUS_DISTRICT_ADJACENCY（JNR）
-- 与比萨斜塔 LEANING_TOWER_HARBOR_DISTRICT_GOLD_CITY —— **都不是原版**。
-- 玩家作用域的同效果版本 MODIFIER_PLAYER_CITIES_DISTRICT_ADJACENCY 才是原版常用的
-- （印度尼西亚 TRAIT_ADJACENT_DISTRICTS_* 等 17 处）。
-- 参数 DistrictType / YieldType / Amount / Description，
-- **必须逐个区域各写一条**（Amount 是按「区域类型 + 产出类型」给的）。
--
-- Description 指向原版现成的 LOC_DISTRICT_DISTRICT_1_<产出>，悬浮提示会显示成
-- 「+1 科技值来自相邻区域」，不需要我们写文案。食物那档原版没有 _1 版本，
-- 用不带 _1 的 LOC_DISTRICT_DISTRICT_FOOD（文本内容一样）。
--
-- **数值 1 = 标准相邻加成。** 原版的「少量相邻加成」是 0.5，靠
-- Adjacency_YieldChanges.TilesRequired = 2 实现（29 行先例），那条路只能全局改表、
-- 做不到单城；而 Amount = 0.5 在相邻类修饰符上全库零先例（只有 1 / 2 / 50 / 100）。
-- 所以定稿选了标准档。
--
-- **0.2.11：门槛从「本城 5 个专业化区域」改为「玩家解锁行政部门」**（设计方定稿）。
-- 三级的第三格因此统一成「某个市政解锁后开启」，与自治市的后勤补给、
-- 特许市的公会同构。原来那两条 RRW_*_5_SPECIALTY_DISTRICTS 随之删除（无人再引用）。
--
-- PLAYER_HAS_CIVIL_SERVICE_REQUIREMENTS 是**原版现成的集合**
-- （已核：HD 与 JNR 都没有定义它）。「行政部门」就是原版的 CIVIC_CIVIL_SERVICE。
--
-- ###########################################################################
-- 门槛必须挂在前面那层 attach 上，**不能挂在相邻加成本体上**
-- ###########################################################################
--   BUILDING_RRW_RANK_METROPOLIS
--     └ RRW_METRO_ADJ_ATTACH_<X>   MODIFIER_SINGLE_CITY_ATTACH_MODIFIER
--         OwnerRequirementSetId = PLAYER_HAS_CIVIL_SERVICE_REQUIREMENTS
--         └ RRW_METRO_ADJ_<X>      MODIFIER_SINGLE_CITY_DISTRICT_ADJACENCY   无任何条件
--
-- 0.2.11 第一版把门槛直接挂在相邻加成本体的 OwnerRequirementSetId 上，
-- 实机结果是**开局就生效**，完全没等行政部门。
--
-- 需求集本身没问题：它和 HD 马格努斯「横向一体化」用的
-- PLAYER_HAS_CIVIC_CIVIL_SERVICE_REQUIREMENTS **逐字段相同**（同一个
-- REQUIREMENT_PLAYER_HAS_CIVIC / CivicType = CIVIC_CIVIL_SERVICE，各标志位全 0）。
-- 所以问题出在效果：**EFFECT_DISTRICT_ADJACENCY 不理会挂在它自己身上的 Owner 条件**。
-- 旁证 —— 全库所有 EFFECT_DISTRICT_ADJACENCY 用例里，没有一个原版用例
-- 把条件挂在本体 Owner 列上；唯一带条件的非我方用例（比萨斜塔）也是
-- 「前面一层 attach，本体只带 Subject 条件」。
-- （由此推断 0.2.9 的「5 个专业化区域」门槛多半也从没真正拦住过它。）
--
-- 抄马格努斯：HD_GOVERNOR_MANAGER_LEFT_3_*_LATE 是 owner = 城市、
-- OwnerRequirementSetId = 玩家有行政部门，解锁前不生效、解锁后自动生效 ——
-- 正是我们要的「中途开启」。门槛挪到 EFFECT_ATTACH_MODIFIER 这一层，
-- 它是标准效果，条件会被正常求值与重估；本体回到无条件形态
-- （也就是它现在「生效太早」时的形态，这一点已经实机证明能用）。
--
-- SINGLE_CITY_ATTACH_MODIFIER 是 COLLECTION_OWNER，挂在等级建筑上时 owner 与
-- subject 都是这座城，所以门槛写 Owner 列与马格努斯同构。

insert or replace into BuildingModifiers
  (BuildingType,                     ModifierId)
values
  ('BUILDING_RRW_RANK_METROPOLIS',   'RRW_METRO_ADJ_ATTACH_CAMPUS'),
  ('BUILDING_RRW_RANK_METROPOLIS',   'RRW_METRO_ADJ_ATTACH_COMMERCIAL_HUB'),
  ('BUILDING_RRW_RANK_METROPOLIS',   'RRW_METRO_ADJ_ATTACH_ENCAMPMENT'),
  ('BUILDING_RRW_RANK_METROPOLIS',   'RRW_METRO_ADJ_ATTACH_HARBOR'),
  ('BUILDING_RRW_RANK_METROPOLIS',   'RRW_METRO_ADJ_ATTACH_HOLY_SITE'),
  ('BUILDING_RRW_RANK_METROPOLIS',   'RRW_METRO_ADJ_ATTACH_INDUSTRIAL_ZONE'),
  ('BUILDING_RRW_RANK_METROPOLIS',   'RRW_METRO_ADJ_ATTACH_THEATER');


-- 外层：门槛在这里。
insert or replace into Modifiers
  (ModifierId,                        ModifierType,                             OwnerRequirementSetId)
values
  ('RRW_METRO_ADJ_ATTACH_CAMPUS',           'MODIFIER_SINGLE_CITY_ATTACH_MODIFIER',   'PLAYER_HAS_CIVIL_SERVICE_REQUIREMENTS'),
  ('RRW_METRO_ADJ_ATTACH_COMMERCIAL_HUB',   'MODIFIER_SINGLE_CITY_ATTACH_MODIFIER',   'PLAYER_HAS_CIVIL_SERVICE_REQUIREMENTS'),
  ('RRW_METRO_ADJ_ATTACH_ENCAMPMENT',       'MODIFIER_SINGLE_CITY_ATTACH_MODIFIER',   'PLAYER_HAS_CIVIL_SERVICE_REQUIREMENTS'),
  ('RRW_METRO_ADJ_ATTACH_HARBOR',           'MODIFIER_SINGLE_CITY_ATTACH_MODIFIER',   'PLAYER_HAS_CIVIL_SERVICE_REQUIREMENTS'),
  ('RRW_METRO_ADJ_ATTACH_HOLY_SITE',        'MODIFIER_SINGLE_CITY_ATTACH_MODIFIER',   'PLAYER_HAS_CIVIL_SERVICE_REQUIREMENTS'),
  ('RRW_METRO_ADJ_ATTACH_INDUSTRIAL_ZONE',  'MODIFIER_SINGLE_CITY_ATTACH_MODIFIER',   'PLAYER_HAS_CIVIL_SERVICE_REQUIREMENTS'),
  ('RRW_METRO_ADJ_ATTACH_THEATER',          'MODIFIER_SINGLE_CITY_ATTACH_MODIFIER',   'PLAYER_HAS_CIVIL_SERVICE_REQUIREMENTS');

insert or replace into ModifierArguments
  (ModifierId,                        Name,           Value)
values
  ('RRW_METRO_ADJ_ATTACH_CAMPUS',           'ModifierId',   'RRW_METRO_ADJ_CAMPUS'),
  ('RRW_METRO_ADJ_ATTACH_COMMERCIAL_HUB',   'ModifierId',   'RRW_METRO_ADJ_COMMERCIAL_HUB'),
  ('RRW_METRO_ADJ_ATTACH_ENCAMPMENT',       'ModifierId',   'RRW_METRO_ADJ_ENCAMPMENT'),
  ('RRW_METRO_ADJ_ATTACH_HARBOR',           'ModifierId',   'RRW_METRO_ADJ_HARBOR'),
  ('RRW_METRO_ADJ_ATTACH_HOLY_SITE',        'ModifierId',   'RRW_METRO_ADJ_HOLY_SITE'),
  ('RRW_METRO_ADJ_ATTACH_INDUSTRIAL_ZONE',  'ModifierId',   'RRW_METRO_ADJ_INDUSTRIAL_ZONE'),
  ('RRW_METRO_ADJ_ATTACH_THEATER',          'ModifierId',   'RRW_METRO_ADJ_THEATER');


-- 本体：**不带任何条件**。门槛只在外层。
insert or replace into Modifiers
  (ModifierId,                     ModifierType)
values
  ('RRW_METRO_ADJ_CAMPUS',              'MODIFIER_SINGLE_CITY_DISTRICT_ADJACENCY'),
  ('RRW_METRO_ADJ_COMMERCIAL_HUB',      'MODIFIER_SINGLE_CITY_DISTRICT_ADJACENCY'),
  ('RRW_METRO_ADJ_ENCAMPMENT',          'MODIFIER_SINGLE_CITY_DISTRICT_ADJACENCY'),
  ('RRW_METRO_ADJ_HARBOR',              'MODIFIER_SINGLE_CITY_DISTRICT_ADJACENCY'),
  ('RRW_METRO_ADJ_HOLY_SITE',           'MODIFIER_SINGLE_CITY_DISTRICT_ADJACENCY'),
  ('RRW_METRO_ADJ_INDUSTRIAL_ZONE',     'MODIFIER_SINGLE_CITY_DISTRICT_ADJACENCY'),
  ('RRW_METRO_ADJ_THEATER',             'MODIFIER_SINGLE_CITY_DISTRICT_ADJACENCY');


insert or replace into ModifierArguments
  (ModifierId,                     Name,            Value)
values
  ('RRW_METRO_ADJ_CAMPUS',            'DistrictType',  'DISTRICT_CAMPUS'),
  ('RRW_METRO_ADJ_CAMPUS',            'YieldType',     'YIELD_SCIENCE'),
  ('RRW_METRO_ADJ_CAMPUS',            'Amount',        '1'),
  ('RRW_METRO_ADJ_CAMPUS',            'Description',   'LOC_DISTRICT_DISTRICT_1_SCIENCE'),
  ('RRW_METRO_ADJ_COMMERCIAL_HUB',    'DistrictType',  'DISTRICT_COMMERCIAL_HUB'),
  ('RRW_METRO_ADJ_COMMERCIAL_HUB',    'YieldType',     'YIELD_GOLD'),
  ('RRW_METRO_ADJ_COMMERCIAL_HUB',    'Amount',        '1'),
  ('RRW_METRO_ADJ_COMMERCIAL_HUB',    'Description',   'LOC_DISTRICT_DISTRICT_1_GOLD'),
  ('RRW_METRO_ADJ_ENCAMPMENT',        'DistrictType',  'DISTRICT_ENCAMPMENT'),
  ('RRW_METRO_ADJ_ENCAMPMENT',        'YieldType',     'YIELD_PRODUCTION'),
  ('RRW_METRO_ADJ_ENCAMPMENT',        'Amount',        '1'),
  ('RRW_METRO_ADJ_ENCAMPMENT',        'Description',   'LOC_DISTRICT_DISTRICT_1_PRODUCTION'),
  ('RRW_METRO_ADJ_HARBOR',            'DistrictType',  'DISTRICT_HARBOR'),
  ('RRW_METRO_ADJ_HARBOR',            'YieldType',     'YIELD_GOLD'),
  ('RRW_METRO_ADJ_HARBOR',            'Amount',        '1'),
  ('RRW_METRO_ADJ_HARBOR',            'Description',   'LOC_DISTRICT_DISTRICT_1_GOLD'),
  ('RRW_METRO_ADJ_HOLY_SITE',         'DistrictType',  'DISTRICT_HOLY_SITE'),
  ('RRW_METRO_ADJ_HOLY_SITE',         'YieldType',     'YIELD_FAITH'),
  ('RRW_METRO_ADJ_HOLY_SITE',         'Amount',        '1'),
  ('RRW_METRO_ADJ_HOLY_SITE',         'Description',   'LOC_DISTRICT_DISTRICT_1_FAITH'),
  ('RRW_METRO_ADJ_INDUSTRIAL_ZONE',   'DistrictType',  'DISTRICT_INDUSTRIAL_ZONE'),
  ('RRW_METRO_ADJ_INDUSTRIAL_ZONE',   'YieldType',     'YIELD_PRODUCTION'),
  ('RRW_METRO_ADJ_INDUSTRIAL_ZONE',   'Amount',        '1'),
  ('RRW_METRO_ADJ_INDUSTRIAL_ZONE',   'Description',   'LOC_DISTRICT_DISTRICT_1_PRODUCTION'),
  ('RRW_METRO_ADJ_THEATER',           'DistrictType',  'DISTRICT_THEATER'),
  ('RRW_METRO_ADJ_THEATER',           'YieldType',     'YIELD_CULTURE'),
  ('RRW_METRO_ADJ_THEATER',           'Amount',        '1'),
  ('RRW_METRO_ADJ_THEATER',           'Description',   'LOC_DISTRICT_DISTRICT_1_CULTURE');



-- ===========================================================================
-- 6) 罗马（BUILDING_RRW_RANK_URBS）
-- ===========================================================================
-- 本级**只给规则例外，不再加数值**（spec §2.4）。两条效果都是 Phase 2：
--   同级建筑特效继承 -> T6，Database/Urbs_Dummies.sql（LoadOrder 20020）
--   四个罗马独有城市项目 -> 0.3.0 已删除，由罗马法取代（Database/Leges.sql）
-- 所以这里一条修饰符都不挂，只留这栋虚拟建筑作为「这座城是罗马」的载体，
-- 供 Lua / UI / Phase 2 的 requirement 判定使用。
