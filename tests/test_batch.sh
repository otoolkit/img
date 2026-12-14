#!/usr/bin/env bash
# 回归 issue#1：batch rename/push/tag 的安全条件、引用格式、失败传播
set -u
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/test_helper.sh"

ENTRY="$TEST_ROOT/bin/imgtoolbox"

# ---- stub docker：固定 images 输出、记录 tag/push 调用、可注入失败 ----
STUB="$TEST_TMP_ROOT/stubbin"
mkdir -p "$STUB"
cat >"$STUB/docker" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${DOCKER_LOG:?}"
case "${1:-} ${2:-}" in
  "images --format")
    printf 'foo-repo:tag1 aaa111 1GB\n'
    printf 'foo-repo:tag2 bbb222 2GB\n'
    printf 'other-repo:v1 ccc333 3GB\n'
    ;;
  "tag "*)
    [ -n "${DOCKER_TAG_FAIL:-}" ] && { echo "error parsing reference: bad" >&2; exit 1; }
    exit 0
    ;;
  "push "*) exit 0 ;;
  *) exit 0 ;;
esac
EOF
chmod +x "$STUB/docker"
export DOCKER_LOG="$TEST_TMP_ROOT/docker.log"
export PATH="$STUB:$PATH"

# CASE: 默认（无 --apply）必须是演练——不许进执行分支
: >"$DOCKER_LOG"
out=$("$ENTRY" batch rename foo bar 2>&1)
assert_contains "$out" "dry-run" "default must be dry-run"
assert_not_contains "$out" "[ OK ] 批量改名完成" "dry-run must not claim completion"
assert_not_contains "$(cat "$DOCKER_LOG")" "tag " "dry-run must not call docker tag"

# CASE: --apply 才执行，且引用必须是合法 repo:tag（不带镜像 ID）
: >"$DOCKER_LOG"
out=$("$ENTRY" batch rename foo bar --apply 2>&1)
calls=$(cat "$DOCKER_LOG")
assert_contains "$calls" "tag foo-repo:tag1 bar-repo:tag1" "apply tags with valid ref (no :ID)"
assert_contains "$calls" "tag foo-repo:tag2 bar-repo:tag2" "second image tagged too"
assert_not_contains "$calls" "aaa111" "image ID must not appear in refs"

# CASE: 执行失败不许假成功——docker tag 失败 → 非 0 退出、不打 [ OK ] 完成
: >"$DOCKER_LOG"
DOCKER_TAG_FAIL=1 "$ENTRY" batch rename foo bar --apply >/tmp/bf.out 2>&1
_bf=0
DOCKER_TAG_FAIL=1 "$ENTRY" batch rename foo bar --apply >/dev/null 2>&1 || _bf=$?
assert_ne "0" "$_bf" "failed tag must not exit 0"
assert_not_contains "$(cat /tmp/bf.out)" "[ OK ] 批量改名完成: 2" "must not claim 2 renamed on failure"

# CASE: batch 无参 → 打印用法（不是「未知动作: list」——用户没输过 list）
out=$("$ENTRY" batch 2>&1)
_b=0
"$ENTRY" batch >/dev/null 2>&1 || _b=$?
assert_eq "2" "$_b" "batch with no args is usage error"
assert_not_contains "$out" "未知动作: list" "must not invent action 'list'"
assert_contains "$out" "rename" "usage must list real actions"
