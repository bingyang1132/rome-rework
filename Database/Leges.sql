-- 罗马重做：罗马共同体 —— 罗马法（Leges V1）数据侧
-- 版本 0.3.0。criteria = Expansion2，LoadOrder 20000（在 UA_Ranks.sql 之后、Notifications.sql 之前）。
-- 罗马法取代了四个罗马项目（整体删除；旧存档兼容垫片在 Database/Legacy_ProjectsShim.sql）。
-- 设计：设计稿 DESIGN_LEGES.md（作者本地，未随仓库公开） §3（V1 铜表四择）+ 设计方 12-18 的定稿：
--   铜表   = 拉丁权 vs 晋升阶梯（殖民法与晋升阶梯互换过位置）
--   第一阶 = 城界 vs 殖民法
--   第二阶 = 百年祭敕令 vs 尤利乌斯公民权法
--   第三阶 = 安东尼努斯敕令 vs 新罗马
--   第四阶 = 罗马和平 vs 四帝共治（推荐的一组，数据驱动，设计方可换）
-- 运行时：Gameplay/RRW_Leges.lua。表结构：Database/RRW_TableDefinations.sql 第 5 节。
-- 本文件**一个 HD 符号都不引用**。HD 的虚拟建筑登记在 Database/HD_Adapt_Dummies.sql。


-- ===========================================================================
-- 1) 五个颁布时刻
-- ===========================================================================
-- CIVIC_CODE_OF_LAWS（法典）是第一个市政。政体阶看「曾经达到的最高层级」，
-- 由 Gameplay/RRW_Leges.lua 记在玩家 property RRW_MAX_GOV_TIER 里。
insert or replace into RRW_LawStages
  (Stage, NameTag,                          LatinTag,                          TriggerType, TriggerCivic,          TriggerTier, ConditionTag)
values
  (0,     'LOC_RRW_LEGES_STAGE_0_NAME',     'LOC_RRW_LEGES_STAGE_0_LATIN',     'CIVIC',     'CIVIC_CODE_OF_LAWS',  NULL,        'LOC_RRW_LEGES_STAGE_0_CONDITION'),
  (1,     'LOC_RRW_LEGES_STAGE_1_NAME',     'LOC_RRW_LEGES_STAGE_1_LATIN',     'GOV_TIER',  NULL,                  1,           'LOC_RRW_LEGES_STAGE_1_CONDITION'),
  (2,     'LOC_RRW_LEGES_STAGE_2_NAME',     'LOC_RRW_LEGES_STAGE_2_LATIN',     'GOV_TIER',  NULL,                  2,           'LOC_RRW_LEGES_STAGE_2_CONDITION'),
  (3,     'LOC_RRW_LEGES_STAGE_3_NAME',     'LOC_RRW_LEGES_STAGE_3_LATIN',     'GOV_TIER',  NULL,                  3,           'LOC_RRW_LEGES_STAGE_3_CONDITION'),
  (4,     'LOC_RRW_LEGES_STAGE_4_NAME',     'LOC_RRW_LEGES_STAGE_4_LATIN',     'GOV_TIER',  NULL,                  4,           'LOC_RRW_LEGES_STAGE_4_CONDITION');


-- ===========================================================================
-- 2) 十部法律
-- ===========================================================================
-- 文本 tag 一律 LOC_RRW_LAW_<KEY>_{NAME,LATIN,YEAR,EFFECT,RULE,HISTORY}，在 Texts/Texts_Leges.sql。
-- 图标 ICON_RRW_LAW_<KEY> 在图集 ATLAS_RRW_LAWS（Icons/Icons.xml），正式图由 Art/rrw_*.py 生成。
insert or replace into RRW_Laws
  (LawType,                       Stage, Slot, NameTag,                            LatinTag,                           YearTag,                           EffectTag,                           RuleTag,                           HistoryTag,                           Icon,                         SeatCount, SeatBuilding)
values
  ('RRW_LAW_IUS_LATII',           0,     1,    'LOC_RRW_LAW_IUS_LATII_NAME',       'LOC_RRW_LAW_IUS_LATII_LATIN',      'LOC_RRW_LAW_IUS_LATII_YEAR',      'LOC_RRW_LAW_IUS_LATII_EFFECT',      'LOC_RRW_LAW_IUS_LATII_RULE',      'LOC_RRW_LAW_IUS_LATII_HISTORY',      'ICON_RRW_LAW_IUS_LATII',     0,         NULL),
  ('RRW_LAW_CURSUS_HONORUM',      0,     2,    'LOC_RRW_LAW_CURSUS_HONORUM_NAME',  'LOC_RRW_LAW_CURSUS_HONORUM_LATIN', 'LOC_RRW_LAW_CURSUS_HONORUM_YEAR', 'LOC_RRW_LAW_CURSUS_HONORUM_EFFECT', 'LOC_RRW_LAW_CURSUS_HONORUM_RULE', 'LOC_RRW_LAW_CURSUS_HONORUM_HISTORY', 'ICON_RRW_LAW_CURSUS_HONORUM',0,         NULL),
  ('RRW_LAW_POMERIUM',            1,     1,    'LOC_RRW_LAW_POMERIUM_NAME',        'LOC_RRW_LAW_POMERIUM_LATIN',       'LOC_RRW_LAW_POMERIUM_YEAR',       'LOC_RRW_LAW_POMERIUM_EFFECT',       'LOC_RRW_LAW_POMERIUM_RULE',       'LOC_RRW_LAW_POMERIUM_HISTORY',       'ICON_RRW_LAW_POMERIUM',      0,         NULL),
  ('RRW_LAW_COLONIAE',            1,     2,    'LOC_RRW_LAW_COLONIAE_NAME',        'LOC_RRW_LAW_COLONIAE_LATIN',       'LOC_RRW_LAW_COLONIAE_YEAR',       'LOC_RRW_LAW_COLONIAE_EFFECT',       'LOC_RRW_LAW_COLONIAE_RULE',       'LOC_RRW_LAW_COLONIAE_HISTORY',       'ICON_RRW_LAW_COLONIAE',      0,         NULL),
  ('RRW_LAW_LUDI_SAECULARES',     2,     1,    'LOC_RRW_LAW_LUDI_SAECULARES_NAME', 'LOC_RRW_LAW_LUDI_SAECULARES_LATIN','LOC_RRW_LAW_LUDI_SAECULARES_YEAR','LOC_RRW_LAW_LUDI_SAECULARES_EFFECT','LOC_RRW_LAW_LUDI_SAECULARES_RULE','LOC_RRW_LAW_LUDI_SAECULARES_HISTORY','ICON_RRW_LAW_LUDI_SAECULARES',0,        NULL),
  ('RRW_LAW_LEX_JULIA',           2,     2,    'LOC_RRW_LAW_LEX_JULIA_NAME',       'LOC_RRW_LAW_LEX_JULIA_LATIN',      'LOC_RRW_LAW_LEX_JULIA_YEAR',      'LOC_RRW_LAW_LEX_JULIA_EFFECT',      'LOC_RRW_LAW_LEX_JULIA_RULE',      'LOC_RRW_LAW_LEX_JULIA_HISTORY',      'ICON_RRW_LAW_LEX_JULIA',     0,         NULL),
  ('RRW_LAW_ANTONINIANA',         3,     1,    'LOC_RRW_LAW_ANTONINIANA_NAME',     'LOC_RRW_LAW_ANTONINIANA_LATIN',    'LOC_RRW_LAW_ANTONINIANA_YEAR',    'LOC_RRW_LAW_ANTONINIANA_EFFECT',    'LOC_RRW_LAW_ANTONINIANA_RULE',    'LOC_RRW_LAW_ANTONINIANA_HISTORY',    'ICON_RRW_LAW_ANTONINIANA',   0,         NULL),
  ('RRW_LAW_NOVA_ROMA',           3,     2,    'LOC_RRW_LAW_NOVA_ROMA_NAME',       'LOC_RRW_LAW_NOVA_ROMA_LATIN',      'LOC_RRW_LAW_NOVA_ROMA_YEAR',      'LOC_RRW_LAW_NOVA_ROMA_EFFECT',      'LOC_RRW_LAW_NOVA_ROMA_RULE',      'LOC_RRW_LAW_NOVA_ROMA_HISTORY',      'ICON_RRW_LAW_NOVA_ROMA',     1,         'BUILDING_RRW_LAW_NOVA_ROMA'),
  -- 第四阶：推荐的一组。另外两组候选见 实现说明 LEGES_IMPL.md（作者本地，未随仓库公开） 第 3 节，
  -- 以及本文件末尾的注释模板。
  ('RRW_LAW_PAX_ROMANA',          4,     1,    'LOC_RRW_LAW_PAX_ROMANA_NAME',      'LOC_RRW_LAW_PAX_ROMANA_LATIN',     'LOC_RRW_LAW_PAX_ROMANA_YEAR',     'LOC_RRW_LAW_PAX_ROMANA_EFFECT',     'LOC_RRW_LAW_PAX_ROMANA_RULE',     'LOC_RRW_LAW_PAX_ROMANA_HISTORY',     'ICON_RRW_LAW_PAX_ROMANA',    0,         NULL),
  ('RRW_LAW_TETRARCHIA',          4,     2,    'LOC_RRW_LAW_TETRARCHIA_NAME',      'LOC_RRW_LAW_TETRARCHIA_LATIN',     'LOC_RRW_LAW_TETRARCHIA_YEAR',     'LOC_RRW_LAW_TETRARCHIA_EFFECT',     'LOC_RRW_LAW_TETRARCHIA_RULE',     'LOC_RRW_LAW_TETRARCHIA_HISTORY',     'ICON_RRW_LAW_TETRARCHIA',    2,         'BUILDING_RRW_LAW_TETRARCHIA');


-- ===========================================================================
-- 3) 法律用到的虚拟建筑
-- ===========================================================================
-- 规格与 UA_Ranks.sql 的虚拟建筑一致：InternalOnly = 1、Cost = 0、
-- PrereqDistrict 留 NULL（不绑区域就不会授予失败）。全部由 Lua 授予 / 摘除。
--   BUILDING_RRW_LAW_LATIN          拉丁权：自治市 + 2 个专业化区域 -> +1 贸易路线容量
--   BUILDING_RRW_SENIOR_COLONIA     晋升阶梯：特许市资历满 10 回合（翻倍要求 3 -> 2 个专业化区域，§3.2）
--   BUILDING_RRW_SENIOR_METROPOLIS  晋升阶梯：都会资历满 10 回合（专家翻倍要求 10 -> 8 人口，§3.3）
--   BUILDING_RRW_SENIOR_COLONIA_FULL     晋升阶梯：特许市资历满 20 回合（公会返金翻倍本城无需公会）
--   BUILDING_RRW_SENIOR_METROPOLIS_FULL  晋升阶梯：都会资历满 20 回合（相邻加成本城无需行政部门）
--   BUILDING_RRW_LAW_NOVA_ROMA      新罗马：罗马同款系数
--   BUILDING_RRW_LAW_TETRARCHIA     四帝共治：罗马同款系数
-- 自治市的资历不需要建筑：那个门槛本来就在 Lua 里数（RRW.RefreshMunicipiumDoubling）。
insert or ignore into Types
  (Type,                               Kind)
values
  ('BUILDING_RRW_LAW_LATIN',           'KIND_BUILDING'),
  ('BUILDING_RRW_SENIOR_COLONIA',      'KIND_BUILDING'),
  ('BUILDING_RRW_SENIOR_METROPOLIS',   'KIND_BUILDING'),
  ('BUILDING_RRW_SENIOR_COLONIA_FULL',     'KIND_BUILDING'),
  ('BUILDING_RRW_SENIOR_METROPOLIS_FULL',  'KIND_BUILDING'),
  ('BUILDING_RRW_LAW_NOVA_ROMA',       'KIND_BUILDING'),
  ('BUILDING_RRW_LAW_TETRARCHIA',      'KIND_BUILDING');

insert or replace into Buildings
  (BuildingType,                       Name,                                Description,                           Cost, PrereqDistrict, InternalOnly, MustPurchase, Maintenance, Housing, Entertainment, CitizenSlots, RegionalRange, IsWonder, TraitType, AdvisorType)
values
  ('BUILDING_RRW_LAW_LATIN',           'LOC_RRW_LAW_IUS_LATII_NAME',        'LOC_RRW_LAW_IUS_LATII_EFFECT',        0,    NULL,           1,            0,            0,           0,       0,             NULL,         0,             0,        NULL,      NULL),
  ('BUILDING_RRW_SENIOR_COLONIA',      'LOC_RRW_LAW_CURSUS_HONORUM_NAME',   'LOC_RRW_LAW_CURSUS_HONORUM_EFFECT',   0,    NULL,           1,            0,            0,           0,       0,             NULL,         0,             0,        NULL,      NULL),
  ('BUILDING_RRW_SENIOR_METROPOLIS',   'LOC_RRW_LAW_CURSUS_HONORUM_NAME',   'LOC_RRW_LAW_CURSUS_HONORUM_EFFECT',   0,    NULL,           1,            0,            0,           0,       0,             NULL,         0,             0,        NULL,      NULL),
  ('BUILDING_RRW_SENIOR_COLONIA_FULL',     'LOC_RRW_LAW_CURSUS_HONORUM_NAME', 'LOC_RRW_LAW_CURSUS_HONORUM_EFFECT', 0, NULL,     1,            0,            0,           0,       0,             NULL,         0,             0,        NULL,      NULL),
  ('BUILDING_RRW_SENIOR_METROPOLIS_FULL',  'LOC_RRW_LAW_CURSUS_HONORUM_NAME', 'LOC_RRW_LAW_CURSUS_HONORUM_EFFECT', 0, NULL,     1,            0,            0,           0,       0,             NULL,         0,             0,        NULL,      NULL),
  ('BUILDING_RRW_LAW_NOVA_ROMA',       'LOC_RRW_LAW_NOVA_ROMA_NAME',        'LOC_RRW_LAW_NOVA_ROMA_EFFECT',        0,    NULL,           1,            0,            0,           0,       0,             NULL,         0,             0,        NULL,      NULL),
  ('BUILDING_RRW_LAW_TETRARCHIA',      'LOC_RRW_LAW_TETRARCHIA_NAME',       'LOC_RRW_LAW_TETRARCHIA_EFFECT',       0,    NULL,           1,            0,            0,           0,       0,             NULL,         0,             0,        NULL,      NULL);


-- ---------------------------------------------------------------------------
-- 3.1 拉丁权：复用特许市第一格的修饰符（+1 贸易路线容量）
-- ---------------------------------------------------------------------------
-- 同一条 ModifierId 挂在两栋建筑上是合法的（BuildingModifiers 的主键是二元组）。
-- Lua 保证这栋只出现在「恰好是自治市」的城里：晋升为特许市后摘掉，不会和特许市叠成 +2。
insert or replace into BuildingModifiers
  (BuildingType,                       ModifierId)
values
  ('BUILDING_RRW_LAW_LATIN',           'RRW_COLONIA_TRADE_ROUTE_CAPACITY');


-- ---------------------------------------------------------------------------
-- 3.2 晋升阶梯 · 特许市：翻倍门槛改成「3 个专业化区域 **或**（资历建筑 **且** 2 个专业化区域）」
-- ---------------------------------------------------------------------------
-- 特许市的返金分四份 25%（UA_Ranks.sql §3.2）：无条件 / 3 专业化区域 / 公会 / 两者都有。
-- 要改的是两个用到「3 专业化区域」的需求集：
--   RRW_REQUIRES_CITY_HAS_3_SPECIALTY      （A）
--   RRW_REQUIRES_3_SPECIALTY_AND_GUILDS    （AB）
-- 把其中那条 RRW_REQ_CITY_HAS_3_SPECIALTY_DISTRICTS 换成一条嵌套需求
-- RRW_REQ_3_SPECIALTY_OR_SENIOR（REQUIREMENT_REQUIREMENTSET_IS_MET -> TEST_ANY）。
-- 这样「既有 3 个专业化区域又有资历」的城市**不会**拿两份：A 只有一条。
-- REQUIREMENT_REQUIREMENTSET_IS_MET 是原版需求类型（Base 的 GreatPeople.xml / Leaders.xml 在用，
-- 参数名 RequirementSetId）。外层仍是 UA_Ranks.sql 的 MODIFIER_SINGLE_CITY_ATTACH_MODIFIER，
-- 条件挂在外层 Owner 上，与 playbook §4 一致。
--
-- 0.3.1（12-20 玩家决定）：资历满 10 回合不再「视为满足」，而是把要求降一档 3 -> 2。
-- 「3 专业化 或（资历 且 2 专业化）」= 「2 专业化 且（3 专业化 或 资历）」（3 个必然含 2 个），
-- 所以 TEST_ANY 集合不动，只在两个外层 TEST_ALL 集合里再加一条「2 个专业化区域」
-- （RRW_REQ_CITY_HAS_2_SPECIALTY_DISTRICTS，与 3 个那条同类型、Amount = 2），不用再套一层集合。
-- 公会那档（AB）同样跟着变成 2。
insert or ignore into Requirements
  (RequirementId,                          RequirementType)
values
  ('RRW_REQ_CITY_HAS_SENIOR_COLONIA',      'REQUIREMENT_CITY_HAS_BUILDING'),
  ('RRW_REQ_3_SPECIALTY_OR_SENIOR',        'REQUIREMENT_REQUIREMENTSET_IS_MET'),
  ('RRW_REQ_CITY_HAS_2_SPECIALTY_DISTRICTS', 'REQUIREMENT_CITY_HAS_X_SPECIALTY_DISTRICTS');

insert or ignore into RequirementArguments
  (RequirementId,                          Name,                 Value)
values
  ('RRW_REQ_CITY_HAS_SENIOR_COLONIA',      'BuildingType',       'BUILDING_RRW_SENIOR_COLONIA'),
  ('RRW_REQ_3_SPECIALTY_OR_SENIOR',        'RequirementSetId',   'RRW_REQUIRES_3_SPECIALTY_OR_SENIOR'),
  ('RRW_REQ_CITY_HAS_2_SPECIALTY_DISTRICTS', 'Amount',           2);

insert or ignore into RequirementSets
  (RequirementSetId,                       RequirementSetType)
values
  ('RRW_REQUIRES_3_SPECIALTY_OR_SENIOR',   'REQUIREMENTSET_TEST_ANY');

insert or ignore into RequirementSetRequirements
  (RequirementSetId,                       RequirementId)
values
  ('RRW_REQUIRES_3_SPECIALTY_OR_SENIOR',   'RRW_REQ_CITY_HAS_3_SPECIALTY_DISTRICTS'),
  ('RRW_REQUIRES_3_SPECIALTY_OR_SENIOR',   'RRW_REQ_CITY_HAS_SENIOR_COLONIA');

delete from RequirementSetRequirements
 where RequirementSetId in ('RRW_REQUIRES_CITY_HAS_3_SPECIALTY', 'RRW_REQUIRES_3_SPECIALTY_AND_GUILDS')
   and RequirementId = 'RRW_REQ_CITY_HAS_3_SPECIALTY_DISTRICTS';

insert or ignore into RequirementSetRequirements
  (RequirementSetId,                       RequirementId)
values
  ('RRW_REQUIRES_CITY_HAS_3_SPECIALTY',    'RRW_REQ_3_SPECIALTY_OR_SENIOR'),
  ('RRW_REQUIRES_3_SPECIALTY_AND_GUILDS',  'RRW_REQ_3_SPECIALTY_OR_SENIOR'),
  ('RRW_REQUIRES_CITY_HAS_3_SPECIALTY',    'RRW_REQ_CITY_HAS_2_SPECIALTY_DISTRICTS'),
  ('RRW_REQUIRES_3_SPECIALTY_AND_GUILDS',  'RRW_REQ_CITY_HAS_2_SPECIALTY_DISTRICTS');


-- ---------------------------------------------------------------------------
-- 3.3 晋升阶梯 · 都会：资历建筑自带一份「8 人口」的 _2 专家授予（0.3.1 起；0.3.0 不看人口）
-- ---------------------------------------------------------------------------
-- 都会专家的 _2（翻倍）授予挂在区域上（外层 MODIFIER_CITY_DISTRICTS_ATTACH_MODIFIER，
-- 内层 Owner 是区域），门槛 RRW_DISTRICT_IS_<X>_AND_CITY_10_POP。
-- 在区域作用域里判「城里有某栋建筑」没有现成先例，所以不改那个需求集，
-- 而是让资历建筑自己再挂一份同构的授予，门槛是「区域类型 且 本城 8 人口」
-- （RRW_DISTRICT_IS_<X>_AND_CITY_8_POP，下面新建，与 UA_Ranks.sql 的 _AND_CITY_10_POP 同构，
-- 只是人口需求换成 RRW_REQ_CITY_HAS_8_POPULATION）：资历满 10 回合，翻倍要求 10 人口降到 8。
-- 授予的是同一栋 BUILDING_RRW_EXPERT_<X>_2：10 人口与资历两条路都满足时也只有一栋，不会翻两次。
-- 与 10 人口那份一样是单向棘轮（GRANT_BUILDING_IN_CITY_IGNORE）：授予后人口掉回去、资历建筑撤掉都不收回。
-- 这栋资历建筑只会出现在都会里（Lua 判 rank >= METROPOLIS）。
insert or ignore into Requirements
  (RequirementId,                            RequirementType)
values
  ('RRW_REQ_CITY_HAS_8_POPULATION',          'REQUIREMENT_CITY_HAS_X_POPULATION');

insert or ignore into RequirementArguments
  (RequirementId,                            Name,       Value)
values
  ('RRW_REQ_CITY_HAS_8_POPULATION',          'Amount',   8);

insert or ignore into RequirementSets
  (RequirementSetId,                                    RequirementSetType)
values
  ('RRW_DISTRICT_IS_CAMPUS_AND_CITY_8_POP',                'REQUIREMENTSET_TEST_ALL'),
  ('RRW_DISTRICT_IS_COMMERCIAL_HUB_AND_CITY_8_POP',        'REQUIREMENTSET_TEST_ALL'),
  ('RRW_DISTRICT_IS_ENCAMPMENT_AND_CITY_8_POP',            'REQUIREMENTSET_TEST_ALL'),
  ('RRW_DISTRICT_IS_HARBOR_AND_CITY_8_POP',                'REQUIREMENTSET_TEST_ALL'),
  ('RRW_DISTRICT_IS_HOLY_SITE_AND_CITY_8_POP',             'REQUIREMENTSET_TEST_ALL'),
  ('RRW_DISTRICT_IS_INDUSTRIAL_ZONE_AND_CITY_8_POP',       'REQUIREMENTSET_TEST_ALL'),
  ('RRW_DISTRICT_IS_THEATER_AND_CITY_8_POP',               'REQUIREMENTSET_TEST_ALL');

insert or ignore into RequirementSetRequirements
  (RequirementSetId,                                    RequirementId)
values
  ('RRW_DISTRICT_IS_CAMPUS_AND_CITY_8_POP', 'RRW_REQ_DISTRICT_IS_CAMPUS'),
  ('RRW_DISTRICT_IS_CAMPUS_AND_CITY_8_POP', 'RRW_REQ_CITY_HAS_8_POPULATION'),
  ('RRW_DISTRICT_IS_COMMERCIAL_HUB_AND_CITY_8_POP', 'RRW_REQ_DISTRICT_IS_COMMERCIAL_HUB'),
  ('RRW_DISTRICT_IS_COMMERCIAL_HUB_AND_CITY_8_POP', 'RRW_REQ_CITY_HAS_8_POPULATION'),
  ('RRW_DISTRICT_IS_ENCAMPMENT_AND_CITY_8_POP', 'RRW_REQ_DISTRICT_IS_ENCAMPMENT'),
  ('RRW_DISTRICT_IS_ENCAMPMENT_AND_CITY_8_POP', 'RRW_REQ_CITY_HAS_8_POPULATION'),
  ('RRW_DISTRICT_IS_HARBOR_AND_CITY_8_POP', 'RRW_REQ_DISTRICT_IS_HARBOR'),
  ('RRW_DISTRICT_IS_HARBOR_AND_CITY_8_POP', 'RRW_REQ_CITY_HAS_8_POPULATION'),
  ('RRW_DISTRICT_IS_HOLY_SITE_AND_CITY_8_POP', 'RRW_REQ_DISTRICT_IS_HOLY_SITE'),
  ('RRW_DISTRICT_IS_HOLY_SITE_AND_CITY_8_POP', 'RRW_REQ_CITY_HAS_8_POPULATION'),
  ('RRW_DISTRICT_IS_INDUSTRIAL_ZONE_AND_CITY_8_POP', 'RRW_REQ_DISTRICT_IS_INDUSTRIAL_ZONE'),
  ('RRW_DISTRICT_IS_INDUSTRIAL_ZONE_AND_CITY_8_POP', 'RRW_REQ_CITY_HAS_8_POPULATION'),
  ('RRW_DISTRICT_IS_THEATER_AND_CITY_8_POP', 'RRW_REQ_DISTRICT_IS_THEATER'),
  ('RRW_DISTRICT_IS_THEATER_AND_CITY_8_POP', 'RRW_REQ_CITY_HAS_8_POPULATION');

insert or replace into BuildingModifiers
  (BuildingType,                       ModifierId)
values
  ('BUILDING_RRW_SENIOR_METROPOLIS',   'RRW_SENIOR_METRO_ATTACH_CAMPUS'),
  ('BUILDING_RRW_SENIOR_METROPOLIS',   'RRW_SENIOR_METRO_ATTACH_COMMERCIAL_HUB'),
  ('BUILDING_RRW_SENIOR_METROPOLIS',   'RRW_SENIOR_METRO_ATTACH_ENCAMPMENT'),
  ('BUILDING_RRW_SENIOR_METROPOLIS',   'RRW_SENIOR_METRO_ATTACH_HARBOR'),
  ('BUILDING_RRW_SENIOR_METROPOLIS',   'RRW_SENIOR_METRO_ATTACH_HOLY_SITE'),
  ('BUILDING_RRW_SENIOR_METROPOLIS',   'RRW_SENIOR_METRO_ATTACH_INDUSTRIAL_ZONE'),
  ('BUILDING_RRW_SENIOR_METROPOLIS',   'RRW_SENIOR_METRO_ATTACH_THEATER');

insert or replace into Modifiers
  (ModifierId,                                ModifierType)
values
  ('RRW_SENIOR_METRO_ATTACH_CAMPUS',          'MODIFIER_CITY_DISTRICTS_ATTACH_MODIFIER'),
  ('RRW_SENIOR_METRO_ATTACH_COMMERCIAL_HUB',  'MODIFIER_CITY_DISTRICTS_ATTACH_MODIFIER'),
  ('RRW_SENIOR_METRO_ATTACH_ENCAMPMENT',      'MODIFIER_CITY_DISTRICTS_ATTACH_MODIFIER'),
  ('RRW_SENIOR_METRO_ATTACH_HARBOR',          'MODIFIER_CITY_DISTRICTS_ATTACH_MODIFIER'),
  ('RRW_SENIOR_METRO_ATTACH_HOLY_SITE',       'MODIFIER_CITY_DISTRICTS_ATTACH_MODIFIER'),
  ('RRW_SENIOR_METRO_ATTACH_INDUSTRIAL_ZONE', 'MODIFIER_CITY_DISTRICTS_ATTACH_MODIFIER'),
  ('RRW_SENIOR_METRO_ATTACH_THEATER',         'MODIFIER_CITY_DISTRICTS_ATTACH_MODIFIER');

insert or replace into ModifierArguments
  (ModifierId,                                Name,           Value)
values
  ('RRW_SENIOR_METRO_ATTACH_CAMPUS',          'ModifierId',   'RRW_SENIOR_METRO_EXPERT_CAMPUS'),
  ('RRW_SENIOR_METRO_ATTACH_COMMERCIAL_HUB',  'ModifierId',   'RRW_SENIOR_METRO_EXPERT_COMMERCIAL_HUB'),
  ('RRW_SENIOR_METRO_ATTACH_ENCAMPMENT',      'ModifierId',   'RRW_SENIOR_METRO_EXPERT_ENCAMPMENT'),
  ('RRW_SENIOR_METRO_ATTACH_HARBOR',          'ModifierId',   'RRW_SENIOR_METRO_EXPERT_HARBOR'),
  ('RRW_SENIOR_METRO_ATTACH_HOLY_SITE',       'ModifierId',   'RRW_SENIOR_METRO_EXPERT_HOLY_SITE'),
  ('RRW_SENIOR_METRO_ATTACH_INDUSTRIAL_ZONE', 'ModifierId',   'RRW_SENIOR_METRO_EXPERT_INDUSTRIAL_ZONE'),
  ('RRW_SENIOR_METRO_ATTACH_THEATER',         'ModifierId',   'RRW_SENIOR_METRO_EXPERT_THEATER');

insert or replace into Modifiers
  (ModifierId,                                ModifierType,                                          OwnerRequirementSetId)
values
  ('RRW_SENIOR_METRO_EXPERT_CAMPUS',          'MODIFIER_SINGLE_CITY_GRANT_BUILDING_IN_CITY_IGNORE',  'RRW_DISTRICT_IS_CAMPUS_AND_CITY_8_POP'),
  ('RRW_SENIOR_METRO_EXPERT_COMMERCIAL_HUB',  'MODIFIER_SINGLE_CITY_GRANT_BUILDING_IN_CITY_IGNORE',  'RRW_DISTRICT_IS_COMMERCIAL_HUB_AND_CITY_8_POP'),
  ('RRW_SENIOR_METRO_EXPERT_ENCAMPMENT',      'MODIFIER_SINGLE_CITY_GRANT_BUILDING_IN_CITY_IGNORE',  'RRW_DISTRICT_IS_ENCAMPMENT_AND_CITY_8_POP'),
  ('RRW_SENIOR_METRO_EXPERT_HARBOR',          'MODIFIER_SINGLE_CITY_GRANT_BUILDING_IN_CITY_IGNORE',  'RRW_DISTRICT_IS_HARBOR_AND_CITY_8_POP'),
  ('RRW_SENIOR_METRO_EXPERT_HOLY_SITE',       'MODIFIER_SINGLE_CITY_GRANT_BUILDING_IN_CITY_IGNORE',  'RRW_DISTRICT_IS_HOLY_SITE_AND_CITY_8_POP'),
  ('RRW_SENIOR_METRO_EXPERT_INDUSTRIAL_ZONE', 'MODIFIER_SINGLE_CITY_GRANT_BUILDING_IN_CITY_IGNORE',  'RRW_DISTRICT_IS_INDUSTRIAL_ZONE_AND_CITY_8_POP'),
  ('RRW_SENIOR_METRO_EXPERT_THEATER',         'MODIFIER_SINGLE_CITY_GRANT_BUILDING_IN_CITY_IGNORE',  'RRW_DISTRICT_IS_THEATER_AND_CITY_8_POP');

insert or replace into ModifierArguments
  (ModifierId,                                Name,             Value)
values
  ('RRW_SENIOR_METRO_EXPERT_CAMPUS',          'BuildingType',   'BUILDING_RRW_EXPERT_CAMPUS_2'),
  ('RRW_SENIOR_METRO_EXPERT_COMMERCIAL_HUB',  'BuildingType',   'BUILDING_RRW_EXPERT_COMMERCIAL_HUB_2'),
  ('RRW_SENIOR_METRO_EXPERT_ENCAMPMENT',      'BuildingType',   'BUILDING_RRW_EXPERT_ENCAMPMENT_2'),
  ('RRW_SENIOR_METRO_EXPERT_HARBOR',          'BuildingType',   'BUILDING_RRW_EXPERT_HARBOR_2'),
  ('RRW_SENIOR_METRO_EXPERT_HOLY_SITE',       'BuildingType',   'BUILDING_RRW_EXPERT_HOLY_SITE_2'),
  ('RRW_SENIOR_METRO_EXPERT_INDUSTRIAL_ZONE', 'BuildingType',   'BUILDING_RRW_EXPERT_INDUSTRIAL_ZONE_2'),
  ('RRW_SENIOR_METRO_EXPERT_THEATER',         'BuildingType',   'BUILDING_RRW_EXPERT_THEATER_2');


-- ---------------------------------------------------------------------------
-- 3.4 新罗马 / 四帝共治：挂上罗马那 16 条系数位修饰符和国际目的地产出修饰符
-- ---------------------------------------------------------------------------
-- 系数的 Lua 侧（Gameplay/RRW_Metropolis.lua）本来就给**每一座**都会及以上的城市写
-- RRW_PLOT_BC_METRO_* 地块属性（pct = 每条抵达的国内商路 × 3），只是位修饰符
-- 只挂在 BUILDING_RRW_RANK_URBS 上。所以「把罗马的系数复制给另一座都会」
-- = 给它一栋挂着同样 16 条修饰符的建筑，计数天然是那座城自己的（单独计数）。
-- 用 select 从罗马那栋抄，UA_Metropolis.sql 以后改位数这里自动跟随。
-- A 块（系数位修饰符）和 B 块（以本城为终点的国内商路额外获得本城作为国际目的地时的产出，
-- RRW_METRO_INTL_DEST_*）都抄：设计方 12-18 确认新罗马 / 共治之都要和罗马「一样」。
-- B 块修饰符是单城作用域（COLLECTION_OWNER）并自带「本城拥有该区域」的 requirement，
-- 挂到载体建筑上即只作用于那座城；座位失效时载体建筑被摘掉，效果一并撤销。
-- 不会和罗马城重复叠加：罗马城 / 首都不能当系数座（RRW_Leges.lua IsSeatCandidate），
-- 一座城也只能当一部法律的座，所以同一座城最多只有一栋带这些修饰符的建筑。
insert or replace into BuildingModifiers (BuildingType, ModifierId)
  select 'BUILDING_RRW_LAW_NOVA_ROMA', ModifierId from BuildingModifiers
   where BuildingType = 'BUILDING_RRW_RANK_URBS'
     and (ModifierId like 'RRW_METRO_SCIENCE_BC_%' or ModifierId like 'RRW_METRO_CULTURE_BC_%'
          or ModifierId like 'RRW_METRO_INTL_DEST_%');

insert or replace into BuildingModifiers (BuildingType, ModifierId)
  select 'BUILDING_RRW_LAW_TETRARCHIA', ModifierId from BuildingModifiers
   where BuildingType = 'BUILDING_RRW_RANK_URBS'
     and (ModifierId like 'RRW_METRO_SCIENCE_BC_%' or ModifierId like 'RRW_METRO_CULTURE_BC_%'
          or ModifierId like 'RRW_METRO_INTL_DEST_%');


-- ---------------------------------------------------------------------------
-- 3.5 晋升阶梯第二级（12-20 玩家决定）：资历满 20 回合，该等级「靠市政解锁的那一格」本城无需市政
-- ---------------------------------------------------------------------------
-- 只对这座城生效；玩家拿到市政后照常全国生效。三格：
--   自治市  后勤补给 -> +1 移动力：在 Lua 里判（RRW_Ranks.lua RefreshMunicipiumMovement），这里不管。
--   特许市  公会 -> 返金翻倍：把「玩家有公会」换成「玩家有公会 **或** 本城有 _FULL 建筑」。
--   都会    行政部门 -> 相邻加成：外层 attach 的门槛换成「玩家有行政部门 **或** 本城有 _FULL 建筑」。
-- 写法同 3.2：嵌套 REQUIREMENT_REQUIREMENTSET_IS_MET -> TEST_ANY，挂在外层 attach 的 Owner 条件上
-- （owner = 本城，城市级与玩家级需求可以同集合求值）。
-- 原版的 PLAYER_HAS_CIVIL_SERVICE_REQUIREMENTS 不动（别人也在用），都会改指我们自建的集合。

insert or ignore into Requirements
  (RequirementId,                               RequirementType)
values
  ('RRW_REQ_CITY_HAS_SENIOR_COLONIA_FULL',      'REQUIREMENT_CITY_HAS_BUILDING'),
  ('RRW_REQ_CITY_HAS_SENIOR_METROPOLIS_FULL',   'REQUIREMENT_CITY_HAS_BUILDING'),
  ('RRW_REQ_PLAYER_HAS_CIVIC_CIVIL_SERVICE',    'REQUIREMENT_PLAYER_HAS_CIVIC'),
  ('RRW_REQ_GUILDS_OR_SENIOR_FULL',             'REQUIREMENT_REQUIREMENTSET_IS_MET');

insert or ignore into RequirementArguments
  (RequirementId,                               Name,                 Value)
values
  ('RRW_REQ_CITY_HAS_SENIOR_COLONIA_FULL',      'BuildingType',       'BUILDING_RRW_SENIOR_COLONIA_FULL'),
  ('RRW_REQ_CITY_HAS_SENIOR_METROPOLIS_FULL',   'BuildingType',       'BUILDING_RRW_SENIOR_METROPOLIS_FULL'),
  ('RRW_REQ_PLAYER_HAS_CIVIC_CIVIL_SERVICE',    'CivicType',          'CIVIC_CIVIL_SERVICE'),
  ('RRW_REQ_GUILDS_OR_SENIOR_FULL',             'RequirementSetId',   'RRW_REQUIRES_GUILDS_OR_SENIOR_FULL');

insert or ignore into RequirementSets
  (RequirementSetId,                            RequirementSetType)
values
  ('RRW_REQUIRES_GUILDS_OR_SENIOR_FULL',        'REQUIREMENTSET_TEST_ANY'),
  ('RRW_REQUIRES_CIVIL_SERVICE_OR_SENIOR_FULL', 'REQUIREMENTSET_TEST_ANY');

insert or ignore into RequirementSetRequirements
  (RequirementSetId,                            RequirementId)
values
  ('RRW_REQUIRES_GUILDS_OR_SENIOR_FULL',        'RRW_REQ_PLAYER_HAS_CIVIC_GUILDS'),
  ('RRW_REQUIRES_GUILDS_OR_SENIOR_FULL',        'RRW_REQ_CITY_HAS_SENIOR_COLONIA_FULL'),
  ('RRW_REQUIRES_CIVIL_SERVICE_OR_SENIOR_FULL', 'RRW_REQ_PLAYER_HAS_CIVIC_CIVIL_SERVICE'),
  ('RRW_REQUIRES_CIVIL_SERVICE_OR_SENIOR_FULL', 'RRW_REQ_CITY_HAS_SENIOR_METROPOLIS_FULL');

-- 特许市：公会那两档（B = 公会；AB = 3 专业化区域且公会）里的「玩家有公会」换成「公会或资历 20」。
-- AB 的 A 在 3.2 已换成「3 专业化区域或资历 10」，所以资历满 20 的城 A、B、AB 三档全开。
delete from RequirementSetRequirements
 where RequirementSetId in ('RRW_PLAYER_HAS_CIVIC_GUILDS', 'RRW_REQUIRES_3_SPECIALTY_AND_GUILDS')
   and RequirementId = 'RRW_REQ_PLAYER_HAS_CIVIC_GUILDS';

insert or ignore into RequirementSetRequirements
  (RequirementSetId,                            RequirementId)
values
  ('RRW_PLAYER_HAS_CIVIC_GUILDS',               'RRW_REQ_GUILDS_OR_SENIOR_FULL'),
  ('RRW_REQUIRES_3_SPECIALTY_AND_GUILDS',       'RRW_REQ_GUILDS_OR_SENIOR_FULL');

-- 都会：七条相邻加成的外层 attach 改指新集合。
update Modifiers
   set OwnerRequirementSetId = 'RRW_REQUIRES_CIVIL_SERVICE_OR_SENIOR_FULL'
 where ModifierId in ('RRW_METRO_ADJ_ATTACH_CAMPUS', 'RRW_METRO_ADJ_ATTACH_COMMERCIAL_HUB',
                      'RRW_METRO_ADJ_ATTACH_ENCAMPMENT', 'RRW_METRO_ADJ_ATTACH_HARBOR',
                      'RRW_METRO_ADJ_ATTACH_HOLY_SITE', 'RRW_METRO_ADJ_ATTACH_INDUSTRIAL_ZONE',
                      'RRW_METRO_ADJ_ATTACH_THEATER');


-- ===========================================================================
-- 4) 百年祭敕令：着力点的「去黄金时代门槛」复制品
-- ===========================================================================
-- 不在这里生成：别的 mod（HD）往 CommemorationModifiers 里插行的时间点可能晚于 20000，
-- 生成器放在 Database/Last.sql（LoadOrder 200000）。


-- ===========================================================================
-- 5) 第四阶的另外两组候选（**未接入**，留作模板）
-- ===========================================================================
-- 换组 = 把上面 Stage 4 的两行换成下面某一组，并在 Gameplay/RRW_Leges.lua 的
-- ApplyLawOnEnact / RefreshLawCity 里补上对应 LawType 的效果分支（目前没有实现）。
-- 文本 tag 与图标名已经预留（图标在 ATLAS_RRW_LAWS 的 Index 10..13，已画好）。
--
-- B 组「非常时期」：
--   ('RRW_LAW_SC_ULTIMUM', 4, 1, ...)  元老院最终决议：颁布时每座特许市及以上的城市，
--                                      当前生产立即推进 50%（不含奇观）
--   ('RRW_LAW_VESPASIANI', 4, 2, ...)  韦斯巴芗授权法：一次性撤回一座城市的等级并改授另一座
-- C 组「行省」：
--   ('RRW_LAW_PROVINCIAE', 4, 1, ...)  行省法：每座都会周围 6 格内的特许市获得都会的第三格
--   ('RRW_LAW_IUS_ITALICUM', 4, 2, ...) 意大利权：人口 >= 10 的特许市不受都会名额限制
