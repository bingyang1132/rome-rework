# -*- coding: utf-8 -*-
"""罗马重做：罗马共同体 —— 打发布包

    python Tools/package.py            # 产出 dist/RomeRework-<版本>.zip
    python Tools/package.py --with-docs   # 额外带上四份长文档

<版本> 是 CHANGELOG.md 里最后一个「## 主.次.修订」标题的版本号（例如 0.3.0），
不是 modinfo 的整数 version —— 那是给游戏看的加载序号。

**装包内容完全由 RomeRework.modinfo 的 <Files> 清单决定**，不是在这里另列一份。
理由跟文本的单一来源是同一条（playbook §5 规则 6）：另列一份就一定会漂。
漏列的后果也一样——文件在你机器上有、在别人机器上没有，而 Civ6 的
数据库加载不会大声失败，只会静默丢行。

顺手做三件校验，任何一条不过就不出包：
  1. <Files> 清单里的每个文件都存在，且**大小写与磁盘完全一致**
     （你的 NTFS 不区分大小写，Mac / Linux 玩家的不是这样）；
  2. 每个 Action 引用的文件都在 <Files> 清单里；
  3. 先跑一遍 Tools/verify.py。
"""
import io, os, re, sys, zipfile, subprocess

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODINFO = 'RomeRework.modinfo'
FOLDER = 'rome-rework'          # 解压后在 Mods/ 下的目录名
DOCS = ('AGENT_PLAYBOOK.md', 'CHANGELOG.md',
        'rome-rework-spec.md', 'rome-rework-localization-plan.md')
ALWAYS = ('README.md', 'LICENSE', 'LICENSE-ART')

BS = chr(92)


def die(msg):
    print('打包中止：' + msg)
    sys.exit(1)


def main():
    os.chdir(ROOT)
    sys.stdout.reconfigure(encoding='utf-8')
    with_docs = '--with-docs' in sys.argv

    raw = io.open(MODINFO, encoding='utf-8-sig').read()
    # **先去 XML 注释再找 <Files>**：本文件的注释里就写着「必须出现在底部 <Files> 里」，
    # 不去注释的话正则会把那句注释当成开标签，把 AddUserInterfaces 的条目也算进清单。
    s = re.sub(r'<!--.*?-->', '', raw, flags=re.S)
    m = re.search(r'<Files>(.*?)</Files>', s, re.S)
    if not m:
        die('modinfo 里没有 <Files> 块')
    manifest = [f.replace(BS, '/') for f in re.findall(r'<File>([^<]+)</File>', m.group(1))]
    dup = sorted(f for f in set(manifest) if manifest.count(f) > 1)
    if dup:
        die('<Files> 里有重复条目：\n  ' + '\n  '.join(dup))
    actions = set(f.replace(BS, '/') for f in re.findall(r'<File>([^<]+)</File>', s[:m.start()]))

    # --- 校验 1：存在 + 大小写 ---------------------------------------------
    bad = []
    for f in manifest:
        if not os.path.isfile(f):
            bad.append((f, '不存在'))
            continue
        d, n = os.path.split(f)
        if n not in os.listdir(d or '.'):
            bad.append((f, '大小写与磁盘不符'))
    if bad:
        die('清单有问题：\n  ' + '\n  '.join('%s —— %s' % x for x in bad))

    # --- 校验 2：Action 引用都在清单里 --------------------------------------
    missing = sorted(actions - set(manifest))
    if missing:
        die('这些文件被 Action 引用但没进 <Files>，装包会漏：\n  ' + '\n  '.join(missing))

    # --- 校验 3：verify.py -------------------------------------------------
    print('跑 Tools/verify.py ……')
    r = subprocess.run([sys.executable, 'Tools/verify.py'],
                       capture_output=True, text=True, encoding='utf-8', errors='replace')
    tail = (r.stdout or '').strip().splitlines()
    print('  ' + (tail[-1] if tail else '(无输出)'))
    if r.returncode != 0:
        die('verify.py 不过，先修再打包')

    load_ver = re.search(r'<Mod id="[^"]+" version="([^"]+)"', s)
    load_ver = load_ver.group(1) if load_ver else '?'
    vers = re.findall(r'^## (\d+\.\d+\.\d+)', io.open('CHANGELOG.md', encoding='utf-8').read(), re.M)
    if not vers:
        die('CHANGELOG.md 里找不到「## 主.次.修订」形式的版本标题')
    ver = vers[-1]
    print('版本 %s（modinfo version=%s）' % (ver, load_ver))

    os.makedirs('dist', exist_ok=True)
    out = os.path.join('dist', 'RomeRework-%s%s.zip' % (ver, '-docs' if with_docs else ''))
    files = [MODINFO] + manifest + [f for f in ALWAYS if os.path.isfile(f)]
    if with_docs:
        files += [f for f in DOCS if os.path.isfile(f)]

    with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for f in files:
            z.write(f, FOLDER + '/' + f)

    size = os.path.getsize(out) / 1048576.0
    print('已生成 %s —— %d 个文件，%.2f MB' % (out, len(files), size))
    print('解压到 Mods/ 下即可（包内自带 %s/ 顶层目录）。' % FOLDER)


if __name__ == '__main__':
    main()
