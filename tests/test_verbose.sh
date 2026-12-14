#!/usr/bin/env bash
# 回归 issue#3：--verbose 必须产出 debug（帮助承诺 enable debug output）
set -u
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/test_helper.sh"

ENTRY="$TEST_ROOT/bin/imgtoolbox"

STUB="$TEST_TMP_ROOT/stubbin"
mkdir -p "$STUB"
cat >"$STUB/docker" <<'EOF'
#!/usr/bin/env bash
case "${1:-} ${2:-}" in
  "images --format") printf 'foo-repo:tag1 aaa111 1GB\n' ;;
  *) exit 0 ;;
esac
EOF
chmod +x "$STUB/docker"
export PATH="$STUB:$PATH"

# CASE: --verbose 产出 [DEBUG] 且能看到 docker 调用
err=$("$ENTRY" --verbose img list 2>&1 >/dev/null)
assert_contains "$err" "[DEBUG]" "--verbose must emit DEBUG lines"
assert_contains "$err" "docker" "debug line should show the docker call"

# CASE: 不带 --verbose 无任何 [DEBUG]
err=$("$ENTRY" img list 2>&1 >/dev/null)
assert_not_contains "$err" "[DEBUG]" "no DEBUG without --verbose"

# CASE: stdout 不被污染（img list 的数据行在 stdout）
out=$("$ENTRY" --verbose img list 2>/dev/null)
assert_contains "$out" "foo-repo" "stdout keeps data"
assert_not_contains "$out" "[DEBUG]" "DEBUG must not leak to stdout"
