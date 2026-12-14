#!/usr/bin/env bash
# 回归 issue#5：网络操作（push/pull/search/login）必须有硬超时，不许永久挂起
set -u
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/test_helper.sh"

ENTRY="$TEST_ROOT/bin/imgtoolbox"

STUB="$TEST_TMP_ROOT/stubbin"
mkdir -p "$STUB"
cat >"$STUB/docker" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${DOCKER_LOG:?}"
case "${1:-}" in
  push|pull|search|login)
    # 模拟网络黑洞：PUSH_SLEEP 指定时长才睡（默认不睡=正常路径）
    [ -n "${NET_SLEEP:-}" ] && sleep "$NET_SLEEP"
    exit 0
    ;;
  images) printf 'foo-repo:tag1 aaa111 1GB\n' ;;
  *) exit 0 ;;
esac
EOF
chmod +x "$STUB/docker"
export DOCKER_LOG="$TEST_TMP_ROOT/docker.log"
export PATH="$STUB:$PATH"

# CASE: 网络黑洞 + IMG_NET_TIMEOUT=1 → 约 1 秒返回 rc=124，且给出超时错误
: >"$DOCKER_LOG"
_start=$(date +%s)
NET_SLEEP=30 IMG_NET_TIMEOUT=1 "$ENTRY" img push foo-repo:tag1 >/tmp/to.out 2>&1
_rc=$?
_elapsed=$(( $(date +%s) - _start ))
assert_eq "124" "$_rc" "hung push must return 124 after timeout"
assert_contains "$(cat /tmp/to.out)" "超时" "timeout must be reported"
if [ "$_elapsed" -gt 10 ]; then
  _fail "timeout took ${_elapsed}s (期望 ≤10s)"
fi

# CASE: 正常快速 push 不受影响（无超时误杀）
: >"$DOCKER_LOG"
"$ENTRY" img push foo-repo:tag1 >/tmp/ok.out 2>&1
assert_eq "0" "$?" "fast push must succeed"
assert_contains "$(cat /DOCKER_LOG 2>/dev/null || cat "$DOCKER_LOG")" "push foo-repo:tag1" "push was invoked"
