#!/usr/bin/env bash
# 回归：只有容器运行时命令行、但 daemon 不可用时，旧逻辑会选 docker/ctr 把失败吞成空列表。
set -u
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/test_helper.sh"

ENTRY="$TEST_ROOT/bin/imgtoolbox"
WORK=$(mktemp -d "${TEST_TMP_ROOT}/img-runtime.XXXXXX")
export HOME="$WORK/home"
mkdir -p "$HOME"

# docker daemon 不可用，但 podman 可用 => 必须跳过 docker 选 podman
STUB="$WORK/bin"
mkdir -p "$STUB"
cat >"$STUB/docker" <<'EOF'
#!/usr/bin/env bash
[ "${1:-}" = info ] && exit 1
exit 1
EOF
cat >"$STUB/podman" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in
  info) exit 0 ;;
  images) printf 'repo/app:v1 abcdef 12MB\n' ;;
  *) exit 0 ;;
esac
EOF
cat >"$STUB/nerdctl" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
cat >"$STUB/ctr" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
chmod +x "$STUB/docker" "$STUB/podman" "$STUB/nerdctl" "$STUB/ctr"
export PATH="$STUB:$PATH"

# CASE: doctor 报告真正可用的 podman
out=$("$ENTRY" doctor 2>/dev/null) || true
assert_contains "$out" "运行时: podman" "doctor picks usable podman, not dead docker"

# CASE: img list 返回 podman 镜像
out=$("$ENTRY" img list 2>/dev/null)
assert_contains "$out" "repo/app:v1" "img list lists podman images"

# CASE: img list --json runtime 字段与实际运行时一致
out=$("$ENTRY" img list --json 2>/dev/null)
assert_contains "$out" '"runtime":"podman"' "json runtime is podman"
assert_contains "$out" '"repository":"repo/app"' "json lists image"

# CASE: 所有运行时都不可用 => 明确失败，不输出空成功
STUB2="$WORK/bin-dead"
mkdir -p "$STUB2"
for rt in docker podman nerdctl ctr; do
  printf '#!/usr/bin/env bash\nexit 1\n' >"$STUB2/$rt"
  chmod +x "$STUB2/$rt"
done
rc=0
out=$(PATH="$STUB2:$PATH" "$ENTRY" img list --json 2>"$WORK/dead.err") || rc=$?
assert_eq "3" "$rc" "no usable runtime exits 3"
assert_contains "$(cat "$WORK/dead.err")" "没有可用的容器运行时" "no usable runtime logs clear error"
