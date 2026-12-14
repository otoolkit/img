#!/usr/bin/env bash
# 设施冒烟：入口可用、退出码基本语义
set -u
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/test_helper.sh"

ENTRY="$TEST_ROOT/bin/imgtoolbox"

# CASE: version rc=0 且带版本号
out=$("$ENTRY" version 2>/dev/null)
assert_contains "$out" "imgtoolbox" "version prints name"

# CASE: 坏命令 rc=2
assert_exit_code 2 "$ENTRY" nosuchcmd

# CASE: 非 TTY 无参 rc=3
assert_exit_code 3 env -u TERM "$ENTRY" </dev/null
