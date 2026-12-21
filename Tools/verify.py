#!/usr/bin/env python
# -*- coding: utf-8 -*-
"""
罗马重做：罗马共同体 —— 静态验证

    python Tools/verify.py

AGENT_PLAYBOOK §0 的那句话（「Civ6 的 mod 链路上几乎没有一个环节会大声失败」）
是这个脚本存在的全部理由。**它只能证伪，不能证明**（playbook §5.5），
但它能挡住本项目真的犯过的每一类错。

历史事故 -> 对应的检查（不要删任何一条，每一条背后都有一次实机回归）：

  * 批量改文本的脚本用宽松正则回退匹配，把中文块开头的「文明特色能力」两行
    覆盖成了别的 tag。数据库照常加载，只是选择领袖界面与加载界面的文本
    悄悄变回原版。                                   -> check_text_parity
  * 同一个脚本删两行式 <Label> 只删了首行，留下一行游离的属性文本。
    XML 仍然良构，检查器全绿。                       -> check_xml（游离文本节点）
  * 右锚点的 Offset 写成负数，控件被推到面板外面。
    原版 Base/Assets/UI 的 R/B 锚点偏移压倒性是 0 与小正数。 -> check_anchor_offsets
  * 图集 Filename 漏 .dds、Size 没命中已声明的 IconSize 档位。 -> check_icons
  * .sql/.xml/.lua 带了 BOM。                          -> check_encoding
  * <Files> 与磁盘对不上。                             -> check_modinfo_files
  * Lua 只数括号不真解析。                             -> check_lua（lupa）
  * 代码引用了没定义的 LOC tag / 定义了没人用的。       -> check_loc_refs
  * 在 LoadOrder X 读一张 HD 要到 Y > X 才填的表。读到空表，
    join 匹配 0 行，静默抄 0 行。**离线跑真库快照抓不到这一类**，
    因为快照里 HD 的表早就填满了。            -> check_hd_table_order
  * 把条件直接写在效果本体上，而那个效果不理会 / 不接受本体条件：
    都会相邻加成（EFFECT_DISTRICT_ADJACENCY）条件被无视、开局就生效；
    特许市返金（EFFECT_GRANT_CITY_YIELD_PERCENT_BUILDING_CREATED_COST）
    带了条件就三档全不生效。SQL 全部合法，只有进游戏才看得出来。
                                              -> check_modifier_gates
  * 删代码时把两个 <File> 粘进了别的 UpdateDatabase 动作，装 HD 时
    两个文件各跑两遍、其中一遍早于设计时间点。靠幂等才没出事。
                                              -> check_modinfo_actions
  * 以为某个需求集 / 修饰符类型是「原版」（在 HD 源码里字面 grep 不到定义），
    其实是 HD 用字符串拼接生成的（'DISTRICT_IS_' || DistrictType || ...）。
    我们 criteria = Expansion2 的文件引用了它们 —— 装 HD 时一切正常，
    **不装 HD 时整条修饰符因外键失败被丢掉**：都会专家产出、相邻加成、
    公会那两档返金在纯风云变幻下全部静默失效。离线快照永远是装着 HD 的，抓不到。
                                              -> check_vanilla_deps
  * 前端（选择领袖界面）也会跑 Text_HD.sql，把 UA 里的市政名换成了
    {LOC_CIVIC_DEFENSIVE_TACTICS_HD_NAME}；但 HD 只在游戏内加载那个 tag。
    嵌套引用解析不到，**整串 UA 显示为空**。游戏内一切正常，所以只看游戏内测不出来。
                                              -> check_frontend_text
  * 调了一个不存在的引擎方法（unit:GetAbility():AddAbilityCount —— 真名是
    ChangeAbilityCount）。只在条件成立的分支里才会执行，Lua.log 里也没留下报错，
    自治市的后勤补给移动力于是从来没生效过。     -> check_lua_methods

SQL 不再拿桩表空库跑，改成**灌进游戏自己构建出来的真库的副本**里跑
（playbook §2.1）。列名、外键、视图与触发器全是真的：

    Cache/DebugGameplay.sqlite      Database/*.sql
    Cache/DebugLocalization.sqlite  Texts/*.sql
    Cache/DebugConfiguration.sqlite Configs/*.sql

那份快照是「上次启动启用了哪些 mod」的结果。没装 HD 时 HD_* 那几个文件
必然引用不到 HD 的表，所以它们只报 WARN 不报 FAIL。

**更狠的一种退化**：如果上次启动没进到完整的 Expansion2 对局（在主菜单就退了），
快照会缩成纯基础版（实测 Buildings 只剩 80 行、没有 DISTRICT_DAM），
跑我们的 SQL 会喷一屏假外键错。_snapshot_is_usable 会认出来并整体降级为告警。
"""

from __future__ import annotations

import io
import os
import re
import sqlite3
import sys
import xml.dom.minidom as minidom

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# 三个本机目录。都可以用环境变量覆盖；不设时按常见位置自动探测，
# 找不到就让依赖它的检查降级为告警并跳过（不会误报 FAIL）。
#   RRW_CIV6_CACHE     游戏构建出的数据库快照目录（%LOCALAPPDATA%\Firaxis Games\...\Cache）
#   RRW_CIV6_GAME      游戏安装目录（...\steamapps\common\Sid Meier's Civilization VI）
#   RRW_CIV6_WORKSHOP  创意工坊目录（...\steamapps\workshop\content\289070）
_CIV6 = "Sid Meier's Civilization VI"


def _first_dir(*cands: str | None) -> str:
    for c in cands:
        if c and os.path.isdir(c):
            return c
    return next((c for c in cands if c), "")


def _steam_libraries() -> list[str]:
    """Steam 默认库 + libraryfolders.vdf 里登记的其它库。"""
    roots = [os.path.join(os.environ.get("ProgramFiles(x86)", r"C:\Program Files (x86)"), "Steam"),
             os.path.expanduser("~/.local/share/Steam"),
             os.path.expanduser("~/Library/Application Support/Steam")]
    try:                                    # Windows：Steam 装在别的盘时以注册表为准
        import winreg
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, r"Software\Valve\Steam") as k:
            roots.insert(0, os.path.normpath(winreg.QueryValueEx(k, "SteamPath")[0]))
    except (ImportError, OSError):
        pass
    libs: list[str] = []
    for r in roots:
        vdf = os.path.join(r, "steamapps", "libraryfolders.vdf")
        if os.path.isfile(vdf):
            libs.append(r)
            try:
                txt = io.open(vdf, encoding="utf-8", errors="ignore").read()
                libs += [p.replace("\\\\", "\\") for p in re.findall(r'"path"\s+"([^"]+)"', txt)]
            except OSError:
                pass
    return libs


_LIBS = _steam_libraries()
CACHE = _first_dir(os.environ.get("RRW_CIV6_CACHE"),
                   os.path.join(os.environ.get("LOCALAPPDATA", ""), "Firaxis Games", _CIV6, "Cache"))
# 游戏安装目录。check_modifier_gates 等用它的原版数据文件判断「什么是原版」。
GAME = _first_dir(os.environ.get("RRW_CIV6_GAME"),
                  *[os.path.join(l, "steamapps", "common", _CIV6) for l in _LIBS])
# 创意工坊目录（HD 与其它已装 mod）。check_lua_methods 把这里的 Lua 也算作「有人用过」的证据。
WORKSHOP = _first_dir(os.environ.get("RRW_CIV6_WORKSHOP"),
                      *[os.path.join(l, "steamapps", "workshop", "content", "289070") for l in _LIBS])

FAILS: list[str] = []
WARNS: list[str] = []


def fail(where: str, msg: str) -> None:
    FAILS.append("%s: %s" % (where, msg))


def warn(where: str, msg: str) -> None:
    WARNS.append("%s: %s" % (where, msg))


def rel(p: str) -> str:
    return os.path.relpath(p, ROOT).replace("\\", "/")


def walk(*exts: str) -> list[str]:
    out = []
    for dirpath, dirnames, filenames in os.walk(ROOT):
        dirnames[:] = [d for d in dirnames if d not in (".git", "Art", "Tools", "Textures")]
        for fn in filenames:
            if fn.lower().endswith(exts):
                out.append(os.path.join(dirpath, fn))
    return sorted(out)


def read(p: str) -> str:
    return io.open(p, encoding="utf-8-sig").read()


# ===========================================================================
def check_encoding() -> None:
    """.modinfo 带 BOM，其余一律不带（仓库 debug/ 的 P0 记录）。"""
    for p in walk(".sql", ".xml", ".lua", ".modinfo"):
        head = io.open(p, "rb").read(3)
        has = head == b"\xef\xbb\xbf"
        want = p.lower().endswith(".modinfo")
        if has != want:
            fail(rel(p), "BOM %s，应为 %s" % (has, want))


# ===========================================================================
def check_xml() -> None:
    """良构 + 不许有游离文本节点。

    Civ6 的 UI 解析器直接无视文本节点，所以删标签留下半行属性时它一声不吭。
    这里把 UI/ 与 modinfo 里所有元素的非空白文本子节点都当错误。
    """
    for p in walk(".xml", ".modinfo"):
        try:
            doc = minidom.parse(p)
        except Exception as e:                                    # noqa: BLE001
            fail(rel(p), "XML 解析失败：%s" % e)
            continue

        def visit(node, path):
            for ch in node.childNodes:
                if ch.nodeType == ch.TEXT_NODE:
                    t = ch.data.strip()
                    if t:
                        fail(rel(p), "游离文本节点，位于 <%s> 内：%r" % (path, t[:70]))
                elif ch.nodeType == ch.ELEMENT_NODE:
                    visit(ch, ch.tagName)

        # 只查 UI/：那里的文本节点一定是事故。modinfo 与 Civilopedia.xml 的
        # 叶子节点本来就是数据文本。
        if rel(p).startswith("UI/"):
            visit(doc.documentElement, doc.documentElement.tagName)


# ===========================================================================
_ANCHOR_RE = re.compile(r'Anchor="([LRC]),([TBC])"')
_OFFSET_RE = re.compile(r'Offset="(-?\d+),(-?\d+)"')


def check_anchor_offsets() -> None:
    """R/B 锚点的偏移写负数 = 把控件推到父容器外面。

    原版 Base/Assets/UI 里 R 锚点的 Offset X 压倒性是 0 与小正数，
    B 锚点的 Offset Y 同理。

    两处豁免，都是**故意**要落到父容器外边的：
      * 显式写了 AnchorSide="O,..." 的（角标挂在按钮的外角上）；
      * 关闭按钮 —— 原版的窗口关闭键本来就骑在边框上。
    """
    EXEMPT = ("CloseButton",)
    for p in walk(".xml"):
        if not rel(p).startswith("UI/"):
            continue
        for i, line in enumerate(read(p).split("\n"), 1):
            if any(e in line for e in EXEMPT) or 'AnchorSide="O' in line:
                continue
            a, o = _ANCHOR_RE.search(line), _OFFSET_RE.search(line)
            if not (a and o):
                continue
            if a.group(1) == "R" and int(o.group(1)) < 0:
                fail(rel(p) + ":%d" % i, "R 锚点 Offset X 为负（往面板外推）：%s" % o.group(0))
            if a.group(2) == "B" and int(o.group(2)) < 0:
                fail(rel(p) + ":%d" % i, "B 锚点 Offset Y 为负（往面板外推）：%s" % o.group(0))


# ===========================================================================
def check_lua() -> None:
    """真解析器，不是数括号（playbook §2.2）。"""
    try:
        import lupa
    except ImportError:
        warn("lua", "未安装 lupa，跳过真解析（pip install lupa）")
        return
    L = lupa.LuaRuntime()
    probe = L.eval('function(src,name) local f,e = load(src,name); '
                   'if f then return true,"" else return false,tostring(e) end end')
    for p in walk(".lua"):
        ok, err = probe(read(p), rel(p))
        if not ok:
            fail(rel(p), "Lua 语法错误：%s" % err)


# ===========================================================================
def _load_cache(name: str) -> sqlite3.Connection | None:
    src = os.path.join(CACHE, name)
    if not os.path.exists(src):
        warn("sql", "找不到 %s，跳过针对真库的 SQL 校验" % name)
        return None
    disk = sqlite3.connect("file:" + src.replace("\\", "/") + "?mode=ro", uri=True)
    mem = sqlite3.connect(":memory:")
    disk.backup(mem)
    disk.close()

    # Civ6 给 SQLite 注册了自己的 Make_Hash，库里的触发器（OnKindInsert、
    # Types 的 Hash 维护等）会调它。python 的 sqlite3 没有，不补上的话
    # **每一条 insert into Types 都会以 "no such function" 失败**，
    # 后面所有指向 Types 的外键跟着雪崩，报一屏假错。
    # 算出来的值与游戏里不一样没关系：这里只要求确定、无碰撞。
    def make_hash(s):
        h = 0x811C9DC5
        for b in str(s).encode("utf-8"):
            h = ((h ^ b) * 0x01000193) & 0xFFFFFFFF
        return h - (1 << 32) if h >= (1 << 31) else h

    mem.create_function("Make_Hash", 1, make_hash)
    mem.execute("pragma foreign_keys = on")
    return mem


def _snapshot_is_usable(conn: sqlite3.Connection) -> bool:
    """快照是不是一次**完整的 Expansion2 对局**留下的。

    Cache/Debug*.sqlite 记的是「上次启动游戏」的结果。如果那次没进到完整的
    Expansion2 对局（在主菜单就退了、或者用了别的规则集），快照会退化成纯基础版：
    实测 Buildings 只剩 80 行（正常 500+）、DISTRICT_DAM 这种 XP2 内容整个不在。

    本 mod 的 criteria 是 Expansion2，拿这种库跑 SQL 会喷一屏外键错，**全是假的**。
    所以先探一下，退化了就整体降级成告警，别让人去追鬼。
    """
    try:
        n = conn.execute("select count(*) from Buildings").fetchone()[0]
        xp2 = conn.execute(
            "select 1 from Districts where DistrictType = 'DISTRICT_DAM'").fetchone()
    except Exception:                                            # noqa: BLE001
        return False
    return bool(xp2) and n >= 200


def _statements(sql: str):
    """引号感知地切分（文本里有分号），顺带记住每条语句的起始行号。"""
    buf, line, start = [], 1, 1
    q = None
    i = 0
    while i < len(sql):
        c = sql[i]
        if q:
            buf.append(c)
            if c == q:
                q = None
        elif c in "'\"":
            q = c
            buf.append(c)
        elif c == "-" and sql[i:i + 2] == "--":
            j = sql.find("\n", i)
            j = len(sql) if j < 0 else j
            buf.append(sql[i:j])
            i = j
            continue
        elif c == ";":
            yield start, "".join(buf)
            buf, start = [], line
        else:
            buf.append(c)
        if c == "\n":
            line += 1
            if not "".join(buf).strip():
                start = line
        i += 1
    if "".join(buf).strip():
        yield start, "".join(buf)


_COMMENT_RE = re.compile(r"--[^\n]*")


def _run_sql(conn: sqlite3.Connection, files: list[str], soft: bool) -> None:
    # 外键按文件延迟到末尾再查（12-21）：本 mod 有几处「先引用、同一文件里后定义」
    # （UA_Ranks.sql 的能力修饰符、UA_Metropolis.sql 的区域 requirement set），游戏实机一直正常。
    # 逐条立即检查只在快照里已经有本 mod 的行时才碰巧不报，换一份不含本 mod 的快照就喷假错。
    conn.isolation_level = None
    for p in files:
        soft_file = soft or "HD_" in os.path.basename(p)
        conn.execute("begin")
        conn.execute("pragma defer_foreign_keys = on")
        _run_sql_file(conn, p, soft_file)
        bad = conn.execute("pragma foreign_key_check").fetchall()
        if bad:
            (warn if soft_file else fail)(
                rel(p), "文件末尾外键不一致 %d 处，例如 %s" % (len(bad), bad[:3]))
            conn.execute("rollback")
        else:
            conn.execute("commit")


def _run_sql_file(conn: sqlite3.Connection, p: str, soft_file: bool) -> None:
        for lineno, stmt in _statements(read(p)):
            # **不要写成 `stmt.strip().startswith("--") -> continue`。**
            # 切出来的每一条语句前面都挂着它自己的注释块，那样写会把本文件里
            # 绝大多数语句整条跳过，检查器全绿而实际一条都没执行。（本脚本自己踩过。）
            if not _COMMENT_RE.sub("", stmt).strip():
                continue
            # 报错时指向语句里第一行**真的 SQL**，而不是它前面那坨注释的开头
            head = 0
            for ln in stmt.split("\n"):
                if ln.strip() and not ln.strip().startswith("--"):
                    break
                head += 1
            try:
                conn.execute(stmt)
            except Exception as e:                                # noqa: BLE001
                (warn if soft_file else fail)(
                    rel(p) + ":%d" % (lineno + head),
                    "%s | %s" % (e, " ".join(_COMMENT_RE.sub("", stmt).split())[:110]))


def _load_order() -> list[str]:
    """modinfo 里每个 .sql 的加载顺序（LoadOrder，然后是动作与文件的书写顺序）。

    **必须按这个顺序跑，不能按文件名排序。** Urbs_Dummies.sql(20020) 生成的表
    要到 HD_Adapt_Urbs.sql(20021) 才被读，字母序恰好是反的，按字母序跑会报一堆
    「no such table」假错，真的顺序错误反而看不出来。
    """
    mi = walk(".modinfo")
    if not mi:
        return []
    s = read(mi[0])
    out: list[tuple[int, int, str]] = []
    seq = 0
    for m in re.finditer(r"<UpdateDatabase\b(.*?)</UpdateDatabase>", s, re.S):
        body = m.group(1)
        lo = re.search(r"<LoadOrder>(-?\d+)</LoadOrder>", body)
        for f in re.findall(r"<File>([^<]+)</File>", body):
            seq += 1
            out.append((int(lo.group(1)) if lo else 0, seq, f.strip().replace("\\", "/")))
    out.sort()
    return [f for _, _, f in out]


def check_sql() -> None:
    order = _load_order()

    def ordered(prefix: str) -> list[str]:
        found = {rel(p): p for p in walk(".sql") if rel(p).startswith(prefix)}
        out = [found.pop(f) for f in order if f in found]
        return out + sorted(found.values())      # modinfo 没登记的排在最后

    pairs = [
        ("DebugGameplay.sqlite", ordered("Database/"), False),
        ("DebugLocalization.sqlite", ordered("Texts/"), False),
        ("DebugConfiguration.sqlite", ordered("Configs/"), False),
    ]
    for dbname, files, soft in pairs:
        if not files:
            continue
        conn = _load_cache(dbname)
        if conn is None:
            continue
        # gameplay 库退化成纯基础版时，本 mod 的 Expansion2 内容必然大面积外键失败。
        # 这不是代码的问题，是快照的问题 —— 整体降级为告警。
        if dbname == "DebugGameplay.sqlite" and not _snapshot_is_usable(conn):
            warn("sql", "Cache 快照不是完整的 Expansion2 对局（Buildings 行数过少 / "
                        "缺 DISTRICT_DAM），SQL 校验整体降级为告警。"
                        "**启动一次游戏并真正进入对局**再跑本脚本才作数。")
            soft = True
        _run_sql(conn, files, soft)
        conn.close()


# ===========================================================================
_EN_RE = re.compile(r'^\s*\("(LOC_[A-Z0-9_]+)"\s*,', re.M)
_ZH_RE = re.compile(r'^\s*\("zh_Hans_CN"\s*,\s*"(LOC_[A-Z0-9_]+)"\s*,', re.M)


def check_text_parity() -> None:
    """中英两块必须逐 tag 同集合，且各自无重复。

    这条是 d148fff 那次回归的直接产物：中文块开头的两行 UA 文案被覆盖掉之后，
    英文还在、中文没了，游戏里就是「选择领袖界面的文本退回原版」。
    """
    for p in walk(".sql"):
        if not rel(p).startswith("Texts/"):
            continue
        s = read(p)
        en, zh = _EN_RE.findall(s), _ZH_RE.findall(s)
        for lang, tags in (("en_US", en), ("zh_Hans_CN", zh)):
            dup = {t for t in tags if tags.count(t) > 1}
            if dup:
                fail(rel(p), "%s 内重复定义：%s" % (lang, sorted(dup)))
        only_en, only_zh = set(en) - set(zh), set(zh) - set(en)
        if only_en:
            fail(rel(p), "只有英文没有中文：%s" % sorted(only_en))
        if only_zh:
            fail(rel(p), "只有中文没有英文：%s" % sorted(only_zh))


# ===========================================================================
_LOC_USE_RE = re.compile(r"['\"](LOC_[A-Z0-9_]+)['\"]")


def check_loc_refs() -> None:
    """代码引用的每个 LOC tag 要么本 mod 定义，要么原版已有；反向查孤儿。"""
    defined = set()
    for p in walk(".sql"):
        if rel(p).startswith("Texts/"):
            s = read(p)
            defined |= set(_EN_RE.findall(s)) | set(_ZH_RE.findall(s))
            defined |= set(re.findall(r"Tag\s*=\s*'(LOC_[A-Z0-9_]+)'", s))

    vanilla = set()
    conn = _load_cache("DebugLocalization.sqlite")
    if conn is not None:
        vanilla = {r[0] for r in conn.execute("select distinct Tag from LocalizedText")}
        conn.close()

    def strip_comments(path: str, body: str) -> str:
        """注释里提到的 tag 不算引用。

        否则「我们**有意不用** HD 的 LOC_XXX」这种说明性注释会被当成引用，
        逼着人要么去定义一个根本不用的 tag、要么不敢在注释里写出名字。
        """
        if path.endswith((".lua", ".sql")):
            body = re.sub(r"--\[\[.*?\]\]", "", body, flags=re.S)   # Lua 块注释
            body = re.sub(r"--[^\n]*", "", body)                    # 行注释
        if path.endswith((".xml", ".modinfo")):
            body = re.sub(r"<!--.*?-->", "", body, flags=re.S)
        return body

    used = set()
    for p in walk(".lua", ".xml", ".sql", ".modinfo"):
        if rel(p).startswith("Texts/"):
            continue
        body = strip_comments(p.lower(), read(p))
        used |= set(_LOC_USE_RE.findall(body))
        used |= set(re.findall(r'String="(LOC_[A-Z0-9_]+)"', body))

    # 以下划线结尾的一律不算 tag：那是字符串拼接用的**前缀**
    # （例如 Urbs_Dummies.sql 里的 'LOC_RRW_URBS_' || b.Name），
    # 真 tag 不会以下划线收尾。
    missing = sorted(t for t in used - defined - vanilla
                     if not t.startswith("LOC_RRW_ROME_REWORK_") and not t.endswith("_"))
    if missing:
        fail("LOC", "引用了但哪儿都没定义：%s" % missing)

    # 本 mod 自己定义却没人用的（原版已有的 tag 是覆盖，不算孤儿）。
    #
    # 例外：有一类 tag **引擎按命名约定自己去探**，代码里永远不会出现它的字面量，
    # 所以「没人引用」对它们不成立。目前只有百科页名这一类：
    #   CivilopediaSupport.lua:598 的 FindPageTextKey 依次试
    #   LOC_PEDIA_<SectionId>_PAGE_<PageId>_<TAG> / LOC_PEDIA_PAGE_<PageId>_<TAG> /
    #   LOC_PEDIA_PAGE_<TAG>，用 Locale.HasTextKey 判存在。
    # 把它们算进孤儿只会制造一条永远消不掉的告警，然后大家就开始无视告警了。
    # 本 mod 的百科脚本也按约定拼键：法律页把 <法律>_EFFECT 换成 <法律>_PEDIA_DETAIL 去探
    # （UI/Civilopedia/CivilopediaPage_RRW_OrbisRomanus.lua），同理不算孤儿。
    ENGINE_CONVENTION_PREFIXES = ("LOC_PEDIA_",)
    CONVENTION_SUFFIXES = ("_PEDIA_DETAIL",)
    orphan = sorted(t for t in (defined - used - vanilla)
                    if not t.startswith(ENGINE_CONVENTION_PREFIXES)
                    and not t.endswith(CONVENTION_SUFFIXES))
    if orphan:
        warn("LOC", "定义了但没人引用：%s" % orphan)


# ===========================================================================
def check_modinfo_files() -> None:
    mi = [p for p in walk(".modinfo")]
    if len(mi) != 1:
        fail("modinfo", "应当正好一个 .modinfo，实得 %d" % len(mi))
        return
    doc = minidom.parse(mi[0])
    files_node = [n for n in doc.getElementsByTagName("Files")]
    if not files_node:
        fail("modinfo", "没有 <Files> 段")
        return
    listed = {n.firstChild.data.strip().replace("\\", "/")
              for n in files_node[0].getElementsByTagName("File") if n.firstChild}

    on_disk = set()
    for dirpath, dirnames, filenames in os.walk(ROOT):
        dirnames[:] = [d for d in dirnames if d not in (".git", "Art", "Tools")]
        for fn in filenames:
            r = rel(os.path.join(dirpath, fn))
            if r.split("/")[0] in ("Configs", "Database", "Icons", "Texts",
                                   "Gameplay", "UI", "Textures"):
                on_disk.add(r)

    for miss in sorted(listed - on_disk):
        fail("modinfo", "<Files> 里有、磁盘上没有：%s" % miss)
    for extra in sorted(on_disk - listed):
        fail("modinfo", "磁盘上有、<Files> 里没有：%s" % extra)

    # <File> 引用（动作里的）也要真实存在
    for n in doc.getElementsByTagName("File"):
        if n.parentNode is files_node[0] or not n.firstChild:
            continue
        r = n.firstChild.data.strip().replace("\\", "/")
        if not os.path.exists(os.path.join(ROOT, r)):
            fail("modinfo", "动作引用了不存在的文件：%s" % r)


# ===========================================================================
def check_controls() -> None:
    """Lua 里的 Controls.X 必须在同名 .xml 里有 ID=X。"""
    for lua in walk(".lua"):
        xml = lua[:-4] + ".xml"
        if not os.path.exists(xml):
            continue
        ids = set(re.findall(r'ID="([A-Za-z0-9_]+)"', read(xml)))
        for name in set(re.findall(r"Controls\.([A-Za-z0-9_]+)", read(lua))):
            if name not in ids:
                fail(rel(lua), "Controls.%s 在 %s 里没有对应 ID" % (name, rel(xml)))


# ===========================================================================
def check_icons() -> None:
    """图集 Filename 必须带 .dds；<Image Icon=> 的 Size 必须命中声明过的档位。"""
    icons = os.path.join(ROOT, "Icons", "Icons.xml")
    if not os.path.exists(icons):
        return
    s = read(icons)
    for m in re.finditer(r"<Row[^>]*Filename=\"([^\"]+)\"", s):
        if not m.group(1).lower().endswith(".dds"):
            fail("Icons/Icons.xml", "图集 Filename 漏了 .dds：%s" % m.group(1))

    # 图集名 -> 已声明的档位
    tiers: dict[str, set[int]] = {}
    for m in re.finditer(r"<Row[^>]*Name=\"(ATLAS_[A-Z0-9_]+)\"[^>]*IconSize=\"(\d+)\"", s):
        tiers.setdefault(m.group(1), set()).add(int(m.group(2)))
    icon2atlas = {m.group(1): m.group(2) for m in re.finditer(
        r"<Row[^>]*Name=\"(ICON_[A-Z0-9_]+)\"[^>]*Atlas=\"(ATLAS_[A-Z0-9_]+)\"", s)}

    for p in walk(".xml"):
        if not rel(p).startswith("UI/"):
            continue
        for i, line in enumerate(read(p).split("\n"), 1):
            mi = re.search(r'Icon="(ICON_[A-Z0-9_]+)"', line)
            ms = re.search(r'Size="(\d+),(\d+)"', line)
            if not (mi and ms):
                continue
            atlas = icon2atlas.get(mi.group(1))
            if atlas is None:                       # 原版图标，本脚本不查
                continue
            w, h = int(ms.group(1)), int(ms.group(2))
            if w != h or w not in tiers.get(atlas, set()):
                fail(rel(p) + ":%d" % i, "%s 用了 %dx%d，%s 只声明了 %s"
                     % (mi.group(1), w, h, atlas, sorted(tiers.get(atlas, set()))))


# ===========================================================================
HD_MOD_DIR = os.path.join(os.path.dirname(ROOT), "Civ6HarmonyInDiversity")


def check_hd_table_order() -> None:
    """我们读某张 HD 表的 LoadOrder，必须晚于 HD 往那张表填数据的 LoadOrder。

    这条检查是一次实机事故的直接产物，也是本脚本**唯一**不看我们自己文件内容、
    而要去读 HD 源码的检查：

      HD_Adapt_Urbs.sql 原来在 20021 抄 HD_BuildingRegionalYields /
      HD_BuildingRegionalRange，但 HD 是在 25000 才把这两张表填起来的。
      20021 时它们是空的，join 一行都匹配不上 —— 抄了 0 行，不报错、不进日志，
      Urbs 一条辐射都吃不到。

    **为什么 §2.1 那套离线验证抓不到**：check_sql 是把我们的 SQL 灌进「上一次
    启动构建出来的快照」里跑的，那份快照里 HD 的表早就填满了，所以怎么跑都正常。
    这一类错只能靠比对两边的 LoadOrder 判定，看数据是判不出来的。
    """
    if not os.path.isdir(HD_MOD_DIR):
        warn("hd_order", "找不到 HD 的目录，跳过 LoadOrder 交叉检查")
        return
    mi = [os.path.join(HD_MOD_DIR, f) for f in os.listdir(HD_MOD_DIR)
          if f.lower().endswith(".modinfo")]
    if not mi:
        warn("hd_order", "HD 目录里没有 .modinfo，跳过")
        return

    hd_src = read(mi[0])

    # HD 的每个 .sql 挂在哪个 LoadOrder
    hd_files: list[tuple[int, str]] = []
    for m in re.finditer(r"<UpdateDatabase\b(.*?)</UpdateDatabase>", hd_src, re.S):
        lo = re.search(r"<LoadOrder>(-?\d+)</LoadOrder>", m.group(1))
        order = int(lo.group(1)) if lo else 0
        for f in re.findall(r"<File>([^<]+)</File>", m.group(1)):
            hd_files.append((order, f.strip().replace("\\", "/")))

    # 每张 HD 表最早被「填数据」（insert/update）的 LoadOrder
    fill_at: dict[str, int] = {}
    for order, rel_f in hd_files:
        fp = os.path.join(HD_MOD_DIR, rel_f)
        if not os.path.exists(fp):
            continue
        try:
            body = _COMMENT_RE.sub("", read(fp))
        except Exception:                                         # noqa: BLE001
            continue
        for m in re.finditer(r"(?:insert(?:\s+or\s+\w+)?\s+into|update)\s+([A-Za-z_][A-Za-z0-9_]*)",
                             body, re.I):
            t = m.group(1)
            if not t.upper().startswith("HD_"):
                continue
            if t not in fill_at or order < fill_at[t]:
                fill_at[t] = order

    # 我们的每个 HD 适配文件读了哪些 HD 表
    order_of = {}
    mi_own = walk(".modinfo")
    own = read(mi_own[0]) if mi_own else ""
    for m in re.finditer(r"<UpdateDatabase\b(.*?)</UpdateDatabase>", own, re.S):
        lo = re.search(r"<LoadOrder>(-?\d+)</LoadOrder>", m.group(1))
        o = int(lo.group(1)) if lo else 0
        for f in re.findall(r"<File>([^<]+)</File>", m.group(1)):
            order_of[f.strip().replace("\\", "/")] = o

    for rel_f, our_order in sorted(order_of.items()):
        fp = os.path.join(ROOT, rel_f)
        if not (rel_f.endswith(".sql") and os.path.exists(fp)):
            continue
        body = _COMMENT_RE.sub("", read(fp))
        # 只看「读」：from / join 后面的 HD_ 表
        for m in re.finditer(r"(?:from|join)\s+([A-Za-z_][A-Za-z0-9_]*)", body, re.I):
            t = m.group(1)
            if not t.upper().startswith("HD_"):
                continue
            need = fill_at.get(t)
            if need is not None and our_order <= need:
                fail(rel_f, "在 LoadOrder %d 读 %s，但 HD 要到 %d 才往那张表填数据 —— "
                            "读到的是空表，静默抄 0 行" % (our_order, t, need))

# ===========================================================================
# ===========================================================================
# 本体带条件的修饰符：原版里必须有同效果、同一列的先例
# ===========================================================================
# 「先例」只认原版。**判据是游戏安装目录里的原版数据文件**，不是 ModifierId 的前缀：
#   - 0.2.11 我把 CL_NAT_WONDER_*（某自然奇观 mod）当成过原版先例；
#   - 前缀黑名单漏过 MINOR_CIV_CSD_VIENNA_*（HD_CityStatesDiversity 的，长得像原版城邦），
#     结果都会相邻加成那个真 bug 在反向测试里没被抓到；
#   - 湿婆神庙 / 马拉卡纳的 dummy 模板其实是 HD 用字符串拼接生成的
#     （DL_Wonders.sql：'BUILDING_MARACANA_DUMMY_' || DistrictType），也不是原版。
# 所以：扫一遍原版 Base/Assets/Gameplay 与 DLC 下的 .xml / .sql，
# 出现过的标识符才算原版。拼接生成的 ID 天然不在里面。
# 找不到安装目录时退回前缀黑名单并告警。
_MOD_ID_PREFIXES = ("RRW_", "HD_", "JNR_", "CL_", "CVS_", "SUK_", "BOOM_", "XHH_",
                    "RUIVO_", "PHANTA", "CSE_", "LEANING_", "AL_", "LEU_", "DL_",
                    "CITY_SCHOOL", "MINOR_CIV_CSD_", "MINOR_CIV_CSE_",
                    "MEENAKSHI_", "MARACANA_")

# 已实机确认可用、但原版没有同列先例的（效果，列）组合。
# **只有进过游戏确认过的才能加进来**，并写明是哪一版、确认了什么。
_CONFIRMED_IN_GAME = {
    ("EFFECT_GRANT_BUILDING_IN_CITY_IGNORE", "OwnerRequirementSetId"):
        "0.2.12 实机确认：都会专家 dummy 的区域类型 / 10 人口门槛（照 HD 湿婆神庙的写法）",
}

_VANILLA_IDS: set | None = None


def _vanilla_ids() -> set | None:
    """原版（本体 + 官方 DLC）数据文件里出现过的全部标识符。"""
    global _VANILLA_IDS
    if _VANILLA_IDS is not None:
        return _VANILLA_IDS or None
    ids: set = set()
    for sub in ("Base/Assets/Gameplay", "DLC"):
        top = os.path.join(GAME, sub)
        for dirpath, _dirs, fns in os.walk(top):
            for fn in fns:
                if not fn.lower().endswith((".xml", ".sql")):
                    continue
                try:
                    txt = io.open(os.path.join(dirpath, fn), encoding="utf-8", errors="ignore").read()
                except OSError:
                    continue
                ids.update(re.findall(r"\b[A-Z][A-Z0-9_]{3,}\b", txt))
    _VANILLA_IDS = ids
    return ids or None


def check_modifier_gates() -> None:
    """playbook §4：不是每个效果都能在本体上带条件。

    写条件之前先查原版同效果、同一列（Owner / Subject）有没有先例；
    没有就把条件挂到前面一层 EFFECT_ATTACH_MODIFIER 上，本体不带条件。
    本项目两次实机翻车都是这一类，而且表现相反（一次条件被无视，一次干脆不生效），
    SQL 本身完全合法 —— 所以只能靠这种「有没有人这么写过」的审计提前发现。
    """
    conn = _load_cache("DebugGameplay.sqlite")
    if conn is None:
        return
    if not _snapshot_is_usable(conn):
        warn("gates", "Cache 快照不可用，跳过「本体条件」审计")
        conn.close()
        return

    vanilla = _vanilla_ids()
    if vanilla is None:
        warn("gates", "找不到游戏安装目录（%s），「原版先例」退回按 ModifierId 前缀判断，"
                      "可能把 mod 的写法误当原版" % GAME)

    # 把我们的 Database/*.sql 按真实顺序灌进去；报错由 check_sql 负责，这里只要结果
    src = ""
    for f in _load_order():
        if not f.startswith("Database/") or not f.endswith(".sql"):
            continue
        p = os.path.join(ROOT, f)
        if not os.path.exists(p):
            continue
        body = read(p)
        src += body
        for _, stmt in _statements(body):
            if _COMMENT_RE.sub("", stmt).strip():
                try:
                    conn.execute(stmt)
                except Exception:                                 # noqa: BLE001
                    pass

    rows = conn.execute(
        "select m.ModifierId, dm.EffectType, m.OwnerRequirementSetId, m.SubjectRequirementSetId "
        "  from Modifiers m join DynamicModifiers dm on dm.ModifierType = m.ModifierType "
        " where m.ModifierId like 'RRW_%'").fetchall()
    precedent: dict = {}
    checked = 0
    for mid, eff, own, sub in rows:
        # 快照里有上一次开游戏时我们写进去的旧行；只审源码里真的还在插的
        if ("'%s'" % mid) not in src:
            continue
        for col, val in (("OwnerRequirementSetId", own), ("SubjectRequirementSetId", sub)):
            if not val:
                continue
            checked += 1
            key = (eff, col)
            if key not in precedent:
                ids = conn.execute(
                    "select m.ModifierId from Modifiers m "
                    "  join DynamicModifiers dm on dm.ModifierType = m.ModifierType "
                    " where dm.EffectType = ? and m.%s is not null" % col, (eff,)).fetchall()
                if vanilla is not None:
                    precedent[key] = [i for (i,) in ids if i in vanilla]
                else:
                    precedent[key] = [i for (i,) in ids if not i.startswith(_MOD_ID_PREFIXES)]
            if not precedent[key] and key not in _CONFIRMED_IN_GAME:
                fail("gates", "%s 在 %s 列挂了条件（%s），但 %s 在原版里没有任何同列带条件的先例 —— "
                              "改成外层 MODIFIER_SINGLE_CITY_ATTACH_MODIFIER 带条件、本体不带（playbook §4）"
                     % (mid, col.replace("RequirementSetId", ""), val, eff))
    if checked == 0:
        warn("gates", "没有审到任何带条件的 RRW_ 修饰符 —— 检查器本身可能坏了")
    conn.close()


# ===========================================================================
# 每个 Database/ 文件只属于一个 InGame UpdateDatabase 动作
# ===========================================================================
def check_modinfo_actions() -> None:
    """0.2.13：删代码时把 BuildingTiers.sql / HD_Adapt_Tiers.sql 两行粘进了 20010 的 HD 动作，
    装 HD 时两个文件各跑两遍、其中一遍早于注释要求的时间点。
    Tools/package.py 只查清单与存在性，查不到这一类。

    **先去 XML 注释再匹配** —— 本项目 modinfo 的注释里就写着 <Files> 之类的字样（playbook §4）。
    只看 <InGameActions>：同一个文件同时出现在 FrontEnd 与 InGame 里是正常的（两个库）。
    """
    mi = walk(".modinfo")
    if not mi:
        return
    s = re.sub(r"<!--.*?-->", "", read(mi[0]), flags=re.S)
    m = re.search(r"<InGameActions>(.*?)</InGameActions>", s, re.S)
    if not m:
        fail("modinfo", "没有 <InGameActions> 段")
        return
    owners: dict = {}
    for a in re.finditer(r'<UpdateDatabase\s+id="([^"]+)"[^>]*>(.*?)</UpdateDatabase>', m.group(1), re.S):
        for f in re.findall(r"<File>([^<]+)</File>", a.group(2)):
            owners.setdefault(f.strip().replace("\\", "/"), []).append(a.group(1))
    for f, ids in sorted(owners.items()):
        if len(ids) > 1:
            fail("modinfo", "%s 挂在 %d 个 UpdateDatabase 动作里（%s）—— 会被加载多次"
                 % (f, len(ids), ", ".join(ids)))


# ===========================================================================
# 非 HD 文件只能依赖「原版」或「我们自己定义的」符号
# ===========================================================================
# 只盯引擎命名空间里的名字；RRW_CityRanks 里的枚举值（CAPITAL、MANUAL_QUOTA ……）不算。
_ENGINE_NS = ("MODIFIER_", "REQUIREMENT_", "REQUIRES_", "PLAYER_HAS_", "PLAYER_IS_",
              "DISTRICT_", "BUILDING_", "CIVIC_", "TECH_", "YIELD_", "EFFECT_",
              "COLLECTION_", "TRAIT_", "UNIT_", "PROJECT_", "IMPROVEMENT_",
              "NOTIFICATION_", "CITY_", "ABILITY_", "KIND_", "REQUIREMENTSET_",
              "GREAT_PERSON_", "COMMEMORATION_", "GOVERNOR_")
# 能「定义」一个名字的表：主键列就是那个名字
_DEFINING_TABLES = ("Types", "DynamicModifiers", "Requirements", "RequirementSets",
                    "Modifiers", "Buildings", "Projects", "Notifications", "UnitAbilities")


def _hd_only_files() -> set:
    """只挂在 criteria="HD_Adapt" 动作里的 Database 文件（它们本来就允许引用 HD 符号）。"""
    mi = walk(".modinfo")
    if not mi:
        return set()
    s = re.sub(r"<!--.*?-->", "", read(mi[0]), flags=re.S)
    crit: dict = {}
    for a in re.finditer(r'<UpdateDatabase\s+id="[^"]+"(?:\s+criteria="([^"]+)")?[^>]*>(.*?)</UpdateDatabase>', s, re.S):
        for f in re.findall(r"<File>([^<]+)</File>", a.group(2)):
            crit.setdefault(f.strip().replace("\\", "/"), set()).add(a.group(1) or "")
    return {f for f, cs in crit.items() if cs == {"HD_Adapt"}}


def check_vanilla_deps() -> None:
    """本 mod 承诺「只装风云变幻也能玩」。criteria = Expansion2 的文件里引用的每一个
    引擎命名空间名字，必须要么出现在原版安装目录的数据文件里，要么由我们自己定义。

    典型事故：DISTRICT_IS_DISTRICT_<X>_REQUIREMENTS、PLAYER_HAS_CIVIC_GUILDS_REQUIREMENTS、
    MODIFIER_CITY_DISTRICTS_ATTACH_MODIFIER、MODIFIER_SINGLE_CITY_DISTRICT_ADJACENCY ——
    全是 HD 定义的（多数由字符串拼接生成，字面 grep 找不到），曾被当成原版直接引用。
    离线快照总是装着 HD 的，check_sql 永远是绿的；只有这里能提前发现。
    """
    vanilla = _vanilla_ids()
    if vanilla is None:
        warn("deps", "找不到游戏安装目录（%s），跳过「不装 HD 也能加载」的依赖检查" % GAME)
        return
    hd_only = _hd_only_files()
    refs: dict = {}
    mine: set = set()
    for p in walk(".sql"):
        r = rel(p)
        if not r.startswith("Database/"):
            continue
        body = _COMMENT_RE.sub("", read(p))
        # 我们自己定义的：往「定义表」里插入时每个值元组的第一个值
        for m in re.finditer(r"insert\s+or\s+\w+\s+into\s+(\w+)\s*\([^)]*\)\s*values(.*?);", body, re.S | re.I):
            if m.group(1) in _DEFINING_TABLES:
                mine.update(re.findall(r"\(\s*'([A-Z][A-Z0-9_]+)'", m.group(2)))
        if r in hd_only:
            continue
        for tok in re.findall(r"'([A-Z][A-Z0-9_]{3,})'", body):
            refs.setdefault(tok, set()).add(r)

    for tok in sorted(refs):
        if tok in vanilla or tok in mine:
            continue
        if not (tok.startswith(_ENGINE_NS) or tok.endswith("_REQUIREMENTS")):
            continue
        fail("deps", "%s 被非 HD 文件引用（%s），但它既不在原版数据里、也不是我们定义的 —— "
                     "多半是 HD 符号：没装 HD 时引用它的行会静默丢失。自建一个 RRW_ 等价物，"
                     "或在 Requirements.sql 里 insert or ignore 注册" % (tok, ", ".join(sorted(refs[tok]))))


# ===========================================================================
# 前端（选择领袖界面）：我们每个 tag 的嵌套引用都必须解析得到
# ===========================================================================
_OWN_TAG_PREFIXES = ("LOC_ROME_", "LOC_RRW_", "LOC_PROJECT_ROME_", "LOC_TRAIT_CIVILIZATION_ALL_ROADS_TO_ROME")


def check_frontend_text() -> None:
    """模拟前端：原版本地化快照 + 我们 <FrontEndActions> 里的 UpdateText 文件（含 HD_Adapt 那个，
    装了 HD 时它在前端也会跑），按 LoadOrder 灌进去，再逐个展开我们的 tag。

    **别的 mod 在前端加载了什么，这里看不到** —— 所以只要我们的文案在前端引用了一个
    原版与我们自己都没提供的 tag，就算 FAIL。这正是想要的保守：HD 在前端恰恰不提供它。
    """
    conn = _load_cache("DebugLocalization.sqlite")
    if conn is None:
        return
    mi = walk(".modinfo")
    if not mi:
        return
    s = re.sub(r"<!--.*?-->", "", read(mi[0]), flags=re.S)
    fe = re.search(r"<FrontEndActions>(.*?)</FrontEndActions>", s, re.S)
    if not fe:
        return
    acts = []
    for a in re.finditer(r"<UpdateText\b[^>]*>(.*?)</UpdateText>", fe.group(1), re.S):
        lo = re.search(r"<LoadOrder>(-?\d+)</LoadOrder>", a.group(1))
        for f in re.findall(r"<File>([^<]+)</File>", a.group(1)):
            acts.append((int(lo.group(1)) if lo else 0, f.strip().replace("\\", "/")))
    for _, f in sorted(acts):
        p = os.path.join(ROOT, f)
        if not os.path.exists(p):
            continue
        for _, stmt in _statements(read(p)):
            if _COMMENT_RE.sub("", stmt).strip():
                try:
                    conn.execute(stmt)
                except Exception:                                 # noqa: BLE001
                    pass      # 语法 / 约束错误由 check_sql 负责

    def lookup(tag, lang):
        r = conn.execute("select Text from LocalizedText where Tag = ? and Language = ?", (tag, lang)).fetchone()
        if r is None and lang != "en_US":      # 引擎的回退：缺中文就用英文
            r = conn.execute("select Text from LocalizedText where Tag = ? and Language = 'en_US'", (tag,)).fetchone()
        return r[0] if r else None

    own = [r[0] for r in conn.execute(
        "select distinct Tag from LocalizedText where " +
        " or ".join("Tag like '%s%%'" % p for p in _OWN_TAG_PREFIXES)).fetchall()]
    bad = []
    for tag in own:
        for lang in ("zh_Hans_CN", "en_US"):
            txt = lookup(tag, lang)
            if txt is None:
                continue
            seen = set()
            todo = re.findall(r"\{(LOC_[A-Z0-9_]+)\}", txt)
            while todo:
                t = todo.pop()
                if t in seen:
                    continue
                seen.add(t)
                sub = lookup(t, lang)
                if sub is None:
                    bad.append((tag, lang, t))
                else:
                    todo.extend(re.findall(r"\{(LOC_[A-Z0-9_]+)\}", sub))
    for tag, lang, t in bad:
        fail("frontend", "%s [%s] 在前端引用了解析不到的 {%s} —— 这一整串会显示为空"
                         "（常见于只在游戏内加载的 HD tag）" % (tag, lang, t))
    if not own:
        warn("frontend", "前端模拟里一个我们的 tag 都没有 —— 检查器本身可能坏了")
    conn.close()


# ===========================================================================
# 引擎方法名：我们调用的每个 obj:Method( 都得在别处的 Lua 里出现过
# ===========================================================================
_METHOD_RE = re.compile(r":([A-Za-z_]\w*)\s*\(")


def _methods_in(top: str) -> set:
    found: set = set()
    for dirpath, _dirs, fns in os.walk(top):
        for fn in fns:
            if fn.lower().endswith(".lua"):
                try:
                    found.update(_METHOD_RE.findall(
                        io.open(os.path.join(dirpath, fn), encoding="utf-8", errors="ignore").read()))
                except OSError:
                    pass
    return found


def check_lua_methods() -> None:
    """引擎没有公开的 API 文档，方法名只能靠「别人用过」来证明存在。
    原版 + 官方 DLC + 创意工坊（含 HD）的全部 Lua 里一次都没出现过的方法名 -> FAIL。
    这些调用往往躲在条件分支里，只有条件成立时才炸，而且未必在 Lua.log 留痕。
    真是新发现的合法 API，先在别人的 Lua 里找到用例，再加进 allow 并注明出处。"""
    known = _methods_in(os.path.join(GAME, "Base")) | _methods_in(os.path.join(GAME, "DLC"))
    if not known:
        warn("lua-api", "读不到游戏安装目录的 Lua，跳过方法名核对")
        return
    known |= _methods_in(WORKSHOP)
    allow: set = set()          # {"MethodName"}，每个都要注明在哪里见过
    for p in walk(".lua"):
        src = read(p)
        src = re.sub(r"--\[(=*)\[.*?\]\1\]", "", src, flags=re.S)
        src = re.sub(r"--[^\n]*", "", src)
        for m in _METHOD_RE.finditer(src):
            name = m.group(1)
            if name not in known and name not in allow:
                line = src.count("\n", 0, m.start()) + 1
                fail(rel(p), "第 %d 行附近调用了 :%s(，原版、DLC 与已装 mod 的 Lua 里都没有这个方法名"
                             " —— 很可能不存在（编造 / 记错的 API）" % (line, name))


def main() -> int:
    try:                                    # Windows 控制台默认不是 UTF-8
        sys.stdout.reconfigure(encoding="utf-8")
    except Exception:                                             # noqa: BLE001
        pass
    for fn in (check_encoding, check_xml, check_anchor_offsets, check_lua,
               check_sql, check_text_parity, check_loc_refs,
               check_modinfo_files, check_controls, check_icons,
               check_hd_table_order, check_modifier_gates, check_modinfo_actions,
               check_vanilla_deps, check_frontend_text, check_lua_methods):
        try:
            fn()
        except Exception as e:                                    # noqa: BLE001
            fail(fn.__name__, "检查器自身出错：%r" % e)

    for w in WARNS:
        print("WARN  " + w)
    for f in FAILS:
        print("FAIL  " + f)
    print("\n%d 项失败，%d 项告警。" % (len(FAILS), len(WARNS)))
    return 1 if FAILS else 0


if __name__ == "__main__":
    raise SystemExit(main())
