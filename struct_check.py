import glob
import re
import sys

files = sorted(glob.glob('Xiaoya/*.swift'))
errors = []

BS = chr(92)  # 反斜杠
QUOTE = chr(34)


def lex(s):
    """去掉注释与字符串，返回纯代码"""
    out = []
    i = 0
    n = len(s)
    st = 'code'
    while i < n:
        c = s[i]
        nx = s[i + 1] if i + 1 < n else ''
        if st == 'code':
            if c == '/' and nx == '/':
                st = 'lc'; i += 2; continue
            if c == '/' and nx == '*':
                st = 'bc'; i += 2; continue
            if c == QUOTE:
                st = 'str'; i += 1; continue
            out.append(c); i += 1; continue
        if st == 'lc':
            if c == '\n':
                st = 'code'; out.append('\n')
            i += 1; continue
        if st == 'bc':
            if c == '*' and nx == '/':
                st = 'code'; i += 2; continue
            i += 1; continue
        if st == 'str':
            if c == BS:
                i += 2; continue
            if c == QUOTE:
                st = 'code'
            i += 1; continue
    return ''.join(out)


# 1) 括号配对
for f in files:
    code = lex(open(f, encoding='utf-8').read())
    for o, c, name in [('{', '}', '花括号'), ('(', ')', '圆括号'), ('[', ']', '方括号')]:
        if code.count(o) != code.count(c):
            errors.append(f'{f}: {name}不配对 {o}={code.count(o)} {c}={code.count(c)}')

# 2) 顶层声明重复（只比对行首无缩进的声明；嵌套在 enum 内的同名不冲突）
decls = {}
for f in files:
    for line in lex(open(f, encoding='utf-8').read()).split('\n'):
        m = re.match(
            r'^(?:public |internal |private |fileprivate )?(?:struct|class|enum|actor)\s+(\w+)',
            line)
        if m:
            decls.setdefault(m.group(1), []).append(f)
for name, fs in decls.items():
    if len(fs) > 1:
        errors.append(f'顶层类型 {name} 重复定义: {fs}')

# 3) token 引用
theme = open('Xiaoya/Theme.swift', encoding='utf-8').read()
defined = set(re.findall(r'static (?:let|var) (\w+)\s*[:={]', theme))
used = set()
for f in files:
    used |= set(re.findall(r'\b[ATS]\.(\w+)', lex(open(f, encoding='utf-8').read())))
# A.apply 等是方法，不是颜色 token
used.discard('apply')
for u in sorted(used - defined):
    errors.append(f'token 未定义: {u}')

print(f'文件 {len(files)} 个')
if errors:
    print(f'❌ {len(errors)} 个问题:')
    for e in errors[:40]:
        print('  ', e)
    sys.exit(1)
print('✅ 结构检查通过')
