#!/usr/bin/env bash
# 回归 issue#2：子命令级帮助（img -h / --help / help <cmd>）
set -u
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/test_helper.sh"

ENTRY="$TEST_ROOT/bin/imgtoolbox"

# CASE: img -h 打印完整用法（rc=0）
out=$("$ENTRY" img -h 2>&1)
assert_exit_code 0 "$ENTRY" img -h
assert_contains "$out" "镜像管理" "img -h prints description"
assert_contains "$out" "rename" "img -h lists actions"

# CASE: img --help 同
assert_exit_code 0 "$ENTRY" img --help

# CASE: help img 形式（AI/脚本习惯）
out=$("$ENTRY" help img 2>&1)
assert_exit_code 0 "$ENTRY" help img
assert_contains "$out" "镜像管理" "help img prints description"

# CASE: 全部 8 个命令的 -h 都可用（help_* 死代码复活）
for c in batch cheat clean doctor img io reg version; do
  _rc=0
  "$ENTRY" "$c" -h >/dev/null 2>&1 || _rc=$?
  assert_eq "0" "$_rc" "$c -h must exit 0"
done

# CASE: batch -h 含真实用法（--apply 说明）
out=$("$ENTRY" batch -h 2>&1)
assert_contains "$out" "--apply" "batch -h documents --apply"
