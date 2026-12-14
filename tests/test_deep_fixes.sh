#!/usr/bin/env bash
# 回归 0.1.0 深测发现的问题：
#   1) io import/load 必须应用 [tag]
#   2) batch push/tag 的 registry 判定要认 host:port；前缀尾 / 归一化
#   3) batch rename 用字面替换（模式里的 . 不能当正则、替换里的 & 不能展开）
#   4) rename 语义 = 改名（新标签建好后移除旧标签）
#   5) push/pull 的运行时输出走 stderr（stdout 保持 data）
#   6) clean unused/volumes 演练要有预览清单
#   7) 动作级 -h/--help 可用（rc=0）
#   8) io export 失败要清掉半截文件
set -u
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/test_helper.sh"

ENTRY="$TEST_ROOT/bin/imgtoolbox"

# ---- stub docker ----
STUB="$TEST_TMP_ROOT/stubbin"
mkdir -p "$STUB"
cat >"$STUB/docker" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${DOCKER_LOG:?}"
case "${1:-}" in
  images) printf '%s\n' "${DOCKER_IMAGES:-}" ;;
  load) printf 'Loaded image: orig:latest\n' ;;
  save)
    __out=""
    __prev=""
    for __a in "$@"; do
      [ "$__prev" = "-o" ] && __out=$__a
      __prev=$__a
    done
    [ -n "$__out" ] && printf 'partial' >"$__out" 2>/dev/null
    exit 1
    ;;
  ps) printf 'ctr1\n' ;;
  inspect) printf 'sha256:aaa111bbbbcccc\n' ;;
  volume)
    case "$*" in *dangling*) printf 'vol-unused\n' ;; esac
    ;;
  push | pull | login | logout) printf 'raw-runtime-progress\n' ;;
  *) : ;;
esac
exit 0
EOF
chmod +x "$STUB/docker"
export PATH="$STUB:$PATH"
export DOCKER_LOG="$TEST_TMP_ROOT/docker.log"
export IMG_NET_TIMEOUT=10

# ---------- 1) io import/load 应用 [tag] ----------
tar_f="$TEST_TMP_ROOT/fake.tar"
printf 'fake' >"$tar_f"
: >"$DOCKER_LOG"
out=$("$ENTRY" io import "$tar_f" wanted:v1 2>&1)
_rc=$?
assert_eq 0 "$_rc" "io import with tag must succeed"
calls=$(cat "$DOCKER_LOG")
assert_contains "$calls" "load -i $tar_f" "load executed"
assert_contains "$calls" "tag orig:latest wanted:v1" "requested tag must be applied"

: >"$DOCKER_LOG"
"$ENTRY" io load "$tar_f" >/dev/null 2>&1
assert_not_contains "$(cat "$DOCKER_LOG")" "tag " "no tag arg => no tag call"

# ---------- 2) batch push/tag：host:port registry + 尾斜杠 ----------
export DOCKER_IMAGES='local:foo ddd444 1k
localhost:5001/foo:tag eee555 1k
10.10.10.253:50080/dev/app:v1 fff666 1k
tuxbuddy/manage:k3s 111777 1k
registry.example.com/app:v1 222888 1k'
: >"$DOCKER_LOG"
"$ENTRY" batch push "localhost:5001/" --apply >/dev/null 2>&1
calls=$(cat "$DOCKER_LOG")
assert_contains "$calls" "tag local:foo localhost:5001/local:foo" "plain image gets prefix"
assert_contains "$calls" "tag tuxbuddy/manage:k3s localhost:5001/tuxbuddy/manage:k3s" "namespace image gets prefix"
assert_not_contains "$calls" "localhost:5001//" "trailing slash normalized"
assert_not_contains "$calls" "localhost:5001/localhost:5001" "host:port ref must not be re-prefixed"
assert_not_contains "$calls" "localhost:5001/10.10.10.253" "ip:port registry must not be re-prefixed"
assert_not_contains "$calls" "localhost:5001/registry.example.com" "named registry must not be re-prefixed"

: >"$DOCKER_LOG"
"$ENTRY" batch tag "localhost:5001/" --apply >/dev/null 2>&1
calls=$(cat "$DOCKER_LOG")
assert_not_contains "$calls" "localhost:5001//" "tag: trailing slash normalized"
assert_not_contains "$calls" "localhost:5001/localhost:5001" "tag: host:port ref skipped"

# ---------- 3) batch rename 字面替换 + 旧标签移除 ----------
export DOCKER_IMAGES='itb-a.b:v1 aaa111 1k
itb-axb-itb-a.b:v1 bbb222 1k
itb-deep-old:one ccc333 1k'
: >"$DOCKER_LOG"
"$ENTRY" batch rename "itb-a.b" "itb-c.d" --apply >/dev/null 2>&1
calls=$(cat "$DOCKER_LOG")
assert_contains "$calls" "tag itb-a.b:v1 itb-c.d:v1" "literal pattern replaced"
assert_contains "$calls" "tag itb-axb-itb-a.b:v1 itb-axb-itb-c.d:v1" "dot must not match other chars"
assert_not_contains "$calls" "itb-c.d-itb-c.d" "regex overmatch must be gone"
assert_contains "$calls" "rmi itb-a.b:v1" "old tag removed after rename"

: >"$DOCKER_LOG"
"$ENTRY" batch rename "itb-deep-old" "itb-&x" --apply >/dev/null 2>&1
assert_contains "$(cat "$DOCKER_LOG")" "tag itb-deep-old:one itb-&x:one" "ampersand must stay literal"

# ---------- 4) img rename = 改名（旧标签移除） ----------
: >"$DOCKER_LOG"
"$ENTRY" img rename old:tag new:tag >/dev/null 2>&1
calls=$(cat "$DOCKER_LOG")
assert_contains "$calls" "tag old:tag new:tag" "rename tags new ref"
assert_contains "$calls" "rmi old:tag" "rename removes old tag"

# ---------- 5) push/pull 运行时输出进 stderr ----------
: >"$DOCKER_LOG"
payload_out=$("$ENTRY" img push local:foo 2>/tmp/itb-push.err)
assert_not_contains "$payload_out" "raw-runtime-progress" "push progress must not pollute stdout"
assert_contains "$(cat /tmp/itb-push.err)" "raw-runtime-progress" "push progress goes to stderr"

pool_out=$("$ENTRY" img pull local:foo 2>/tmp/itb-pull.err)
assert_not_contains "$pool_out" "raw-runtime-progress" "pull progress must not pollute stdout"
assert_contains "$(cat /tmp/itb-pull.err)" "raw-runtime-progress" "pull progress goes to stderr"
rm -f /tmp/itb-push.err /tmp/itb-pull.err

# ---------- 6) clean unused/volumes 演练预览 ----------
export DOCKER_IMAGES='inuse:img aaa111 1k
orphan:img bbb222 1k'
out=$("$ENTRY" clean unused 2>&1)
assert_contains "$out" "orphan:img" "unused preview lists candidate"
assert_not_contains "$out" "inuse:img" "unused preview excludes in-use image"
out=$("$ENTRY" clean volumes 2>&1)
assert_contains "$out" "vol-unused" "volumes preview lists dangling volume"

# ---------- 7) 动作级 -h ----------
"$ENTRY" img rename -h >/dev/null 2>&1
assert_eq 0 "$?" "action-level -h must succeed"
out=$("$ENTRY" img rename -h 2>/dev/null)
assert_contains "$out" "imgtoolbox img" "action help prints command help"
"$ENTRY" io import --help >/dev/null 2>&1
assert_eq 0 "$?" "io import --help must succeed"

# ---------- 8) io export 失败清掉半截文件 ----------
out_tar="$TEST_TMP_ROOT/half.tar"
"$ENTRY" io export local:foo "$out_tar" >/dev/null 2>&1
_rc=$?
assert_eq 1 "$_rc" "failed export rc=1"
assert_false test -f "$out_tar"
