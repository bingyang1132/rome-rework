-- 罗马重做：罗马共同体 —— Modifier 类型注册 + 公共 Requirement
-- 归属任务：T0（骨架）。后续任务要用新的 MODIFIER_* 时，先在本文件登记再使用。
-- criteria = Expansion2，LoadOrder 20000（与主体 SQL 同批，排在最前）。
-- 对应 localization-plan §4.5。

-- ---------------------------------------------------------------------------
-- 1) 非原版 Modifier 必须先注册（localization-plan §4.5）
--    漏掉这一步的症状是外键校验失败 + 整段修饰符被静默丢弃。
--    下面四条在 GS 全量库里实测都已存在（值取自本机 DebugGameplay.sqlite），
--    所以用 insert or ignore：原版已有就自动跳过，将来版本没有就由我们补上。
-- ---------------------------------------------------------------------------
insert or ignore into Types (Type, Kind) values
  ('MODIFIER_SINGLE_CITY_EXTRA_DISTRICT',                          'KIND_MODIFIER'),
  ('MODIFIER_SINGLE_CITY_ADJUST_PROPERTY',                         'KIND_MODIFIER'),
  ('MODIFIER_SINGLE_CITY_ADJUST_TRADE_ROUTE_YIELD_TO_OTHERS',      'KIND_MODIFIER'),
  ('MODIFIER_SINGLE_CITY_ADJUST_GREAT_PERSON_POINT',               'KIND_MODIFIER');

insert or ignore into DynamicModifiers (ModifierType, CollectionType, EffectType) values
  ('MODIFIER_SINGLE_CITY_EXTRA_DISTRICT',                          'COLLECTION_OWNER',   'EFFECT_ADJUST_CITY_EXTRA_DISTRICTS'),
  ('MODIFIER_SINGLE_CITY_ADJUST_PROPERTY',                         'COLLECTION_OWNER',   'EFFECT_ADJUST_CITY_PROPERTY'),
  ('MODIFIER_SINGLE_CITY_ADJUST_TRADE_ROUTE_YIELD_TO_OTHERS',      'COLLECTION_OWNER',   'EFFECT_ADJUST_TRADE_ROUTE_YIELD_TO_OTHERS'),
  ('MODIFIER_SINGLE_CITY_ADJUST_GREAT_PERSON_POINT',               'COLLECTION_OWNER',   'EFFECT_ADJUST_GREAT_PERSON_POINTS');

-- ---------------------------------------------------------------------------
-- 2) 「玩家是罗马」自建 requirement
--    纪律：不引用 HD 的 PLAYER_IS_CIVILIZATION_ROME（那是 HD 符号，
--    在没装 HD 的环境里会静默丢行）。这里自建一套同名不同 id 的等价物。
--
--    注意（偏离任务书）：任务书指定的 REQUIREMENT_PLAYER_HAS_CIVILIZATION_TYPE_MATCHES
--    在本机 GS 全量库的 Types(KIND_REQUIREMENT) 里**不存在**（已用 DebugGameplay.sqlite 核过，
--    325 个 KIND_REQUIREMENT 里没有它）。原版的等价物是
--    REQUIREMENT_PLAYER_TYPE_MATCHES + 参数 CivilizationType，
--    HD 的 HD_REQUIRES_PLAYER_IS_CIVILIZATION_ROME_RAW 用的也正是它。故改用这个。
--
--    HD 的「占领城市窃取能力」机制会另查 player property <trait>_CAPTURED；
--    那一段只能写在 HD_Adapt.sql 里（localization-plan 落差表第 16 条）。
-- ---------------------------------------------------------------------------
insert or ignore into Requirements (RequirementId, RequirementType) values
  ('RRW_REQUIRES_PLAYER_IS_ROME',   'REQUIREMENT_PLAYER_TYPE_MATCHES');

insert or ignore into RequirementArguments (RequirementId, Name, Value) values
  ('RRW_REQUIRES_PLAYER_IS_ROME',   'CivilizationType',   'CIVILIZATION_ROME');

insert or ignore into RequirementSets (RequirementSetId, RequirementSetType) values
  ('RRW_PLAYER_IS_ROME',            'REQUIREMENTSET_TEST_ANY');

insert or ignore into RequirementSetRequirements (RequirementSetId, RequirementId) values
  ('RRW_PLAYER_IS_ROME',            'RRW_REQUIRES_PLAYER_IS_ROME');

-- 反向：玩家不是罗马。TEST_ALL + Inverse 的 requirement。
insert or ignore into Requirements (RequirementId, RequirementType, Inverse) values
  ('RRW_REQUIRES_PLAYER_IS_NOT_ROME',   'REQUIREMENT_PLAYER_TYPE_MATCHES',   1);

insert or ignore into RequirementArguments (RequirementId, Name, Value) values
  ('RRW_REQUIRES_PLAYER_IS_NOT_ROME',   'CivilizationType',   'CIVILIZATION_ROME');

insert or ignore into RequirementSets (RequirementSetId, RequirementSetType) values
  ('RRW_PLAYER_IS_NOT_ROME',            'REQUIREMENTSET_TEST_ALL');

insert or ignore into RequirementSetRequirements (RequirementSetId, RequirementId) values
  ('RRW_PLAYER_IS_NOT_ROME',            'RRW_REQUIRES_PLAYER_IS_NOT_ROME');

-- ---------------------------------------------------------------------------
-- 3) T1 追加：等级体系用到的 Modifier 类型
--    以下五条在本机 GS 全量库（DebugGameplay.sqlite）里**实测都已存在**，
--    DynamicModifiers 的 CollectionType / EffectType 也照实库原样抄，
--    所以用 insert or ignore：原版已有就跳过，将来版本没有就由我们补上。
--
--    实测依据（Types + DynamicModifiers 两张表）：
--      MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_PER_POPULATION
--          COLLECTION_OWNER / EFFECT_ADJUST_CITY_YIELD_PER_POPULATION
--          现成用例：LIBRARY_POP_SCIENCE_MODIFIER（Amount = 0.3，挂 BuildingModifiers）
--      MODIFIER_PLAYER_ADJUST_TRADE_ROUTE_CAPACITY
--          COLLECTION_OWNER / EFFECT_ADJUST_TRADE_ROUTE_CAPACITY
--          现成用例：MARKET_TRADE_ROUTE_CAPACITY（挂 BUILDING_MARKET）
--      MODIFIER_CITY_INCREASE_GREAT_PERSON_POINT_BONUS
--          COLLECTION_OWNER / EFFECT_ADJUST_CITY_GREAT_PERSON_POINTS_MODIFIER
--          现成用例：GARDEN_ADJUST_GREAT_PERSON_POINT_BONUS（Amount = 20，挂花园）
--      MODIFIER_PLAYER_UNIT_ADJUST_MOVEMENT
--          COLLECTION_OWNER / EFFECT_ADJUST_UNIT_MOVEMENT
--          现成用例：HD_CITY_HAS_LUXURY_TRAIN_UNIT_MOVEMENT（挂 UnitAbilityModifiers）
--      MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_CHANGE
--          COLLECTION_OWNER_CITY / EFFECT_ADJUST_CITY_YIELD_CHANGE
--          （未使用，留作小数被截断时的退化方案，见 UA_Ranks.sql 的说明）
-- ---------------------------------------------------------------------------
insert or ignore into Types (Type, Kind) values
  ('MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_PER_POPULATION',        'KIND_MODIFIER'),
  ('MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_CHANGE',                'KIND_MODIFIER'),
  ('MODIFIER_PLAYER_ADJUST_TRADE_ROUTE_CAPACITY',                  'KIND_MODIFIER'),
  ('MODIFIER_CITY_INCREASE_GREAT_PERSON_POINT_BONUS',              'KIND_MODIFIER'),
  ('MODIFIER_PLAYER_UNIT_ADJUST_MOVEMENT',                         'KIND_MODIFIER');

insert or ignore into DynamicModifiers (ModifierType, CollectionType, EffectType) values
  ('MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_PER_POPULATION',        'COLLECTION_OWNER',        'EFFECT_ADJUST_CITY_YIELD_PER_POPULATION'),
  ('MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_CHANGE',                'COLLECTION_OWNER_CITY',   'EFFECT_ADJUST_CITY_YIELD_CHANGE'),
  ('MODIFIER_PLAYER_ADJUST_TRADE_ROUTE_CAPACITY',                  'COLLECTION_OWNER',        'EFFECT_ADJUST_TRADE_ROUTE_CAPACITY'),
  ('MODIFIER_CITY_INCREASE_GREAT_PERSON_POINT_BONUS',              'COLLECTION_OWNER',        'EFFECT_ADJUST_CITY_GREAT_PERSON_POINTS_MODIFIER'),
  ('MODIFIER_PLAYER_UNIT_ADJUST_MOVEMENT',                         'COLLECTION_OWNER',        'EFFECT_ADJUST_UNIT_MOVEMENT');

-- ---------------------------------------------------------------------------
-- 1b) 两个**其实是 HD 定义的**修饰符类型，自己补注册（0.2.15）
-- ---------------------------------------------------------------------------
-- 都会的专家 dummy（逐区域 attach）与相邻加成用到它们。当初以为是原版，
-- 核对原版安装目录的数据文件后发现**原版没有**，定义在
--     Civ6HarmonyInDiversity/UpdateDataBase/DL_Modifiers.sql:150 / :158
-- 不补的话，**没装 HD 时**引用它们的修饰符照样能插进库（Modifiers.ModifierType 没有外键），
-- 但类型没定义，**运行时静默不生效** ——
-- 都会专家产出与相邻加成在纯风云变幻下静默失效。
-- 定义逐字照抄 HD（Collection / Effect 两个名字都是原版引擎自带的），
-- insert or ignore：装了 HD 时 HD 先加载（12000~16001），这里自动跳过。
insert or ignore into Types (Type, Kind) values
  ('MODIFIER_CITY_DISTRICTS_ATTACH_MODIFIER',                      'KIND_MODIFIER'),
  ('MODIFIER_SINGLE_CITY_DISTRICT_ADJACENCY',                      'KIND_MODIFIER');

insert or ignore into DynamicModifiers (ModifierType, CollectionType, EffectType) values
  ('MODIFIER_CITY_DISTRICTS_ATTACH_MODIFIER',                      'COLLECTION_CITY_DISTRICTS', 'EFFECT_ATTACH_MODIFIER'),
  ('MODIFIER_SINGLE_CITY_DISTRICT_ADJACENCY',                      'COLLECTION_OWNER',          'EFFECT_DISTRICT_ADJACENCY');

-- ---------------------------------------------------------------------------
-- 4) T1 追加：「本城区域数 >= 3」—— 自治市每人口产出翻倍的门槛（spec §2.1 第 2 条）
--
--    **实现与规格书之间有一处语义落差，已在报告里单列，请设计方确认。**
--    当初 spec §2.1 括注要求「包括市中心和非专业化区域」；12-19 玩家改为**不算市中心**
--    （仍含非专业化区域，数值不动）。无论哪种口径，实库里 325 个
--    KIND_REQUIREMENT 中**没有任何一个能数「全部区域」**：
--      REQUIREMENT_CITY_HAS_X_SPECIALTY_DISTRICTS  只数专业化区域（RequiresPopulation = 1）
--      REQUIREMENT_CITY_HAS_DISTRICT               只能点名某一种区域
--      REQUIREMENT_PLAYER_DISTRICT_THRESHOLD       是玩家级，不是城市级
--      REQUIREMENT_CITY_PROPERTY_MATCHES           **不存在**（只有 PLOT 版本）
--    **裁定（汇总方）：门控改走 Lua，本 requirement set 因此改为「不使用」。**
--    实际门控走 Lua 数 city:GetDistricts():GetNumDistricts()（不含市中心，含非专业化）
--    + 一栋辅助虚拟建筑 BUILDING_RRW_MUNI_DISTRICTS_3，见 Database/UA_Ranks.sql §3.1
--    与 Gameplay/RRW_Ranks.lua 的 RRW.RefreshMunicipiumDoubling。
--    下面这几行**保留但不再被任何修饰符引用**，作为「若 Lua 方案实机出问题」的
--    现成退路（把两条 _BONUS 修饰符的 SubjectRequirementSetId 改回它即可）。
--
--    结构照抄原版 RESEARCH_LAB_6_DISTRICTS_PERCENTAGE：
--      单城修饰符挂 BuildingModifiers，门槛走 **SubjectRequirementSetId**，
--      requirement 是 REQUIREMENT_CITY_HAS_X_SPECIALTY_DISTRICTS + Amount。
-- ---------------------------------------------------------------------------
insert or ignore into Requirements (RequirementId, RequirementType) values
  ('RRW_REQUIRES_CITY_HAS_3_DISTRICTS',   'REQUIREMENT_CITY_HAS_X_SPECIALTY_DISTRICTS');

insert or ignore into RequirementArguments (RequirementId, Name, Value) values
  ('RRW_REQUIRES_CITY_HAS_3_DISTRICTS',   'Amount',   3);

insert or ignore into RequirementSets (RequirementSetId, RequirementSetType) values
  ('RRW_CITY_HAS_3_DISTRICTS',            'REQUIREMENTSET_TEST_ALL');

insert or ignore into RequirementSetRequirements (RequirementSetId, RequirementId) values
  ('RRW_CITY_HAS_3_DISTRICTS',            'RRW_REQUIRES_CITY_HAS_3_DISTRICTS');

-- 本 mod 还会用到的 requirement 在各自任务的文件里补，不要都堆在这里
--   （0.3.0：T7 的四个项目已删除，罗马法自己的 requirement 在 Database/Leges.sql）。

-- ---------------------------------------------------------------------------
-- 5) T2 说明：都会系数用到的 requirement **没有**写在本文件里
--
--    就地实现在 Database/UA_Metropolis.sql（本文件之后、同一个 LoadOrder 20000
--    的 UpdateDatabase 动作里，外键在整库构建结束时才校验，顺序无碍）：
--      - 14 条 REQUIREMENT_PLOT_PROPERTY_MATCHES
--        （RRW_PLOT_BC_METRO_SCIENCE_<i> / RRW_PLOT_BC_METRO_CULTURE_<i>，i = 0..7）
--        与其 14 个 REQUIREMENTSET_TEST_ANY。
--        放在位修饰符旁边，是为了让「位号 <-> Amount <-> PropertyName」三者
--        能在同一屏里逐行对读；拆成两个文件反而更容易写错位号。
--      - 每区域一条 REQUIREMENT_CITY_HAS_DISTRICT（生成式，随 District_TradeRouteYields
--        的行数变化，写死在这里会漂）。
--
--    T2 用到的 Modifier 类型：
--      MODIFIER_SINGLE_CITY_ADJUST_TRADE_ROUTE_YIELD_TO_OTHERS  已在上面 1) 登记。
--      MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_MODIFIER          原版类型，无需登记。
--        实库已核：Types 有；DynamicModifiers = COLLECTION_OWNER /
--        EFFECT_ADJUST_CITY_YIELD_MODIFIER；参数名是 **Amount**（百分比整数）+ YieldType，
--        不是 Percent。现成用例 BROADWAY_ADDCULTUREYIELD（Amount = 30 即 +30% 文化）。
-- ---------------------------------------------------------------------------
