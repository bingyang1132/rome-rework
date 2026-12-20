-- 罗马重做：罗马共同体 —— HD 适配（早期）
-- 归属任务：T1（等级体系）。
-- criteria = HD_Adapt，LoadOrder 12500 —— **硬约束**。
--   HD 在 12000 定义并填 HD_DUMMY_BUILDINGS；
--   HD 的 tier 扫描在 16001、辐射产出在 25000、HD_Last 在 30000。
--   我们必须卡在 12000 之后、16001 之前。12500 只是为了和自己的 12001 建表分开。
--
-- 注意：本文件是**唯一允许**在 12500 这个时间点引用 HD 符号的地方，
-- 而且只能引用 HD_DUMMY_BUILDINGS 这一张表。其余 HD 适配写 Database/HD_Adapt.sql。

-- ---------------------------------------------------------------------------
-- 把四栋等级虚拟建筑注册进 HD 的虚拟建筑名册
-- ---------------------------------------------------------------------------
-- 漏了这一步，HD 的四套扫描会把它们当真建筑处理：
--   1) 百科排除      —— 四栋会出现在 HD 百科的建筑列表里；
--   2) HD_BuildingTiers（16001）—— 会给它们评 tier，进而污染
--      CITY_HAS_<district>_TIER_<n>_BUILDING_REQUIREMENTS 这一整套 requirement set；
--   3) HD_Regional_Yields（25000）—— 会试图给它们算辐射产出；
--   4) 世宗加成      —— 会把它们计入「城市里的建筑数」。
--
-- 用 insert or replace 而不是 insert or ignore：这张表只有一列主键，
-- 两者语义等价，跟 localization-plan §5.1 给出的写法保持一致。
--
-- **本文件只负责这五栋。** 其余虚拟建筑（专家、罗马法的五栋、已删除项目的旗标垫片）
-- 都由 @20000 的 SQL 建出来，赶不上 16001，登记在 Database/HD_Adapt_Dummies.sql @ 20021。
-- （0.2.9 之前这里还提到 T6 的 BUILDING_RRW_URBS_*，那套已整体移除。）
insert or replace into HD_DUMMY_BUILDINGS
  (BuildingType)
values
  ('BUILDING_RRW_RANK_MUNICIPIUM'),
  ('BUILDING_RRW_RANK_COLONIA'),
  ('BUILDING_RRW_RANK_METROPOLIS'),
  ('BUILDING_RRW_RANK_URBS'),
  -- 第五栋不是等级，是自治市「3 区域后翻倍」的门控载体（UA_Ranks.sql §3.1）。
  -- 同样必须登记，否则 HD 会给它评 tier、算辐射产出、进百科。
  ('BUILDING_RRW_MUNI_DISTRICTS_3');
