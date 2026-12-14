#!/usr/bin/env bash
# 文档一致性：--help / llms 标题 / llms 表 / README 表 四方计数相等
# （数字写死在文档里会随加命令漂移——同族 k8stoolbox 踩过两次）
set -u
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/test_helper.sh"

ENTRY="$TEST_ROOT/bin/imgtoolbox"
cd "$TEST_ROOT" || exit 1

help_count=$("$ENTRY" --help | awk '/^Commands:/{f=1;next} /^Options:/{f=0} f && /^  [a-z]/{print $1}' | wc -l | tr -d ' ')
llms_header=$(sed -n 's/^## 命令速览（\([0-9][0-9]*\) 个）$/\1/p' docs/llms.txt)
llms_rows=$(awk '/^## 命令速览/{f=1;next} /^## /{f=0} f && /^\| `/{c++} END{print c+0}' docs/llms.txt)
readme_rows=$(awk '/^## 命令一览/{f=1;next} /^## /{f=0} f && /^\| `/{c++} END{print c+0}' README.md)

# CASE: llms 标题 == --help 实际数
assert_eq "$help_count" "$llms_header" "llms heading count must match --help"

# CASE: llms 表行数 == --help 实际数
assert_eq "$help_count" "$llms_rows" "llms table row count must match --help"

# CASE: README 命令表行数 == --help 实际数
assert_eq "$help_count" "$readme_rows" "README command table row count must match --help"

# CASE: 站点徽章 == VERSION（写死的版本号发版漏改 = 页面看着没更新）
badge=$(grep -oE '<b>v[0-9]+\.[0-9]+\.[0-9]+</b>' docs/index.html | head -1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+')
ver=$(tr -d '[:space:]' < VERSION)
assert_eq "$ver" "$badge" "site badge must equal VERSION"

# CASE: llms 命令能打印文档且含核心约定
out=$("$ENTRY" llms 2>/dev/null)
assert_contains "$out" "退出码即接口" "llms contains exit-code conventions"
