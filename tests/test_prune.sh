#!/usr/bin/env bash
# 回归 issue#6：img prune 与 clean dangling 同能力同默认——默认演练，--apply 才删
set -u
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/test_helper.sh"

ENTRY="$TEST_ROOT/bin/imgtoolbox"

STUB="$TEST_TMP_ROOT/stubbin"
mkdir -p "$STUB"
cat >"$STUB/docker" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${DOCKER_LOG:?}"
case "$*" in
  "images -f dangling=true")
    printf 'sha256:deadbeef1234  <none>  <none>  2 weeks ago  100MB\n'
    ;;
  *) exit 0 ;;
esac
EOF
chmod +x "$STUB/docker"
export DOCKER_LOG="$TEST_TMP_ROOT/docker.log"
export PATH="$STUB:$PATH"

# CASE: 默认演练——列悬空清单，绝不调用 image prune
: >"$DOCKER_LOG"
out=$("$ENTRY" img prune 2>&1)
assert_contains "$out" "演练" "prune must be dry-run by default"
assert_not_contains "$(cat "$DOCKER_LOG")" "image prune" "dry-run must not call image prune"

# CASE: --apply 才真删
: >"$DOCKER_LOG"
out=$("$ENTRY" img prune --apply 2>&1)
assert_contains "$(cat "$DOCKER_LOG")" "image prune -f" "apply must call image prune"
assert_not_contains "$out" "演练" "apply must not say dry-run"
