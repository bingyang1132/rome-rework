-- 罗马重做：罗马共同体 —— HD 专属：@20000 建出的虚拟建筑登记进 HD 的虚拟建筑名册
-- criteria = HD_Adapt，LoadOrder 20021。
--
-- 0.3.0前叫 HD_Adapt_Tiers.sql，还负责从 RRW_BuildingTiers 里剔掉 HD 的虚拟建筑；
-- 那张表随「罗马竞技会」项目一起删除，这个文件只剩登记这一件事，所以改了名。
--
-- 漏登记的话，HD 会把这些建筑当真建筑：进百科的建筑列表、被算进「城市里的建筑数」
-- （世宗等）、被 25000 的辐射扫描当辐射源处理。它们都由 @20000 的 SQL 建出，
-- 赶不上 12500 的 HD_Adapt_Early.sql，只能在这里登记（早于 25000 / 30000）。
-- 一律写成 select ... like，以后加同类建筑不用改这里。

-- 都会的专家 dummy（Database/UA_Ranks.sql）。
insert or replace into HD_DUMMY_BUILDINGS (BuildingType)
  select BuildingType from Buildings where BuildingType like 'BUILDING_RRW_EXPERT_%';

-- 罗马法的载体（Database/Leges.sql）：BUILDING_RRW_LAW_*（城界、尤利乌斯市政法、新罗马 / 四帝共治的系数座、
-- 0.3.x 拉丁权的旧载体）与 BUILDING_RRW_SENIOR_*（晋升阶梯的四栋资历）。按前缀整批登记，新加的自动跟上。
insert or replace into HD_DUMMY_BUILDINGS (BuildingType)
  select BuildingType from Buildings where BuildingType like 'BUILDING_RRW_LAW_%';
insert or replace into HD_DUMMY_BUILDINGS (BuildingType)
  select BuildingType from Buildings where BuildingType like 'BUILDING_RRW_SENIOR_%';

-- 已删除项目的旗标建筑（旧存档兼容垫片，Database/Legacy_ProjectsShim.sql）。
insert or replace into HD_DUMMY_BUILDINGS (BuildingType)
  select BuildingType from Buildings where BuildingType like 'BUILDING_RRW_PROJ_%';
