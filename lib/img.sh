#!/usr/bin/env bash
#
# img.sh —— 镜像领域 API
#
# 支持 docker / podman / ctr / nerdctl 多运行时，自动探测。
# 约定：stdout 只给数据，日志走 stderr；出参用 printf -v；Bash 3.2 兼容。

# ---------- 运行时探测 ----------

IMG_RT=""          # docker | podman | ctr | nerdctl
IMG_RT_CMD=""      # 实际命令路径

# img_runtime_usable RT CMD —— 运行时命令存在还不够，必须真的能连上守护进程/存储
# （docker CLI 装着但 daemon 没起来时，旧逻辑会选中 docker 然后把失败吞成空列表）。
img_runtime_usable() {
  local __rt=${1:-} __cmd=${2:-} __rc=0
  [ -n "$__rt" ] && [ -n "$__cmd" ] || return 1
  case "$__rt" in
    docker | podman | nerdctl) itb_timeout 5 "$__cmd" info >/dev/null 2>&1 || __rc=$? ;;
    ctr) itb_timeout 5 "$__cmd" version >/dev/null 2>&1 || __rc=$? ;;
    *) return 1 ;;
  esac
  [ "$__rc" -eq 0 ]
}

# img_detect_runtime —— 探测可用的容器运行时
# @exitcode 0 找到（IMG_RT/IMG_RT_CMD 已设）
# @exitcode 3 没有可用运行时
img_detect_runtime() {
  local __rt="" __cmd=""
  for __rt in docker podman nerdctl ctr; do
    if os_has_cmd "$__rt"; then
      __cmd=$(command -v "$__rt")
      if img_runtime_usable "$__rt" "$__cmd"; then
        IMG_RT="$__rt"
        IMG_RT_CMD="$__cmd"
        return 0
      fi
    fi
  done
  return "$SK_PRECOND"
}

# img_rt —— 输出当前运行时名（stdout）
img_rt() {
  if [ -z "$IMG_RT" ]; then
    img_detect_runtime || true
  fi
  printf '%s\n' "${IMG_RT:-none}"
}

# img_need_rt —— 确保有运行时，没有返回 SK_PRECOND
img_need_rt() {
  if [ -z "$IMG_RT" ]; then
    img_detect_runtime || {
      log_error "没有可用的容器运行时（docker/podman/nerdctl/ctr）"
      return "$SK_PRECOND"
    }
  fi
  return 0
}

# img_cmd —— 统一入口跑运行时命令
# 注意：不走 shellkit 的 run（镜像操作需要完整 stdout，不能被日志混入）
# itb_timeout SECS CMD... —— 给命令加硬超时；超时杀掉并返回 124
# 优先 timeout(1)/gtimeout（Linux 有），macOS 默认没有 → bash 看门狗兜底（issue#5）
itb_timeout() {
  local __secs=${1:-60} __rc=0 __pid __wd __flag
  shift
  if command -v timeout >/dev/null 2>&1; then
    timeout "$__secs" "$@"
    return $?
  fi
  if command -v gtimeout >/dev/null 2>&1; then
    gtimeout "$__secs" "$@"
    return $?
  fi
  "$@" &
  __pid=$!
  __flag="${TMPDIR:-/tmp}/itb-timeout-$$"
  ( sleep "$__secs"; : >"$__flag"; kill -9 "$__pid" 2>/dev/null ) &
  __wd=$!
  wait "$__pid" 2>/dev/null || __rc=$?
  kill "$__wd" 2>/dev/null || true
  wait "$__wd" 2>/dev/null || true
  if [ -f "$__flag" ]; then
    rm -f "$__flag"
    return 124
  fi
  return "$__rc"
}

img_cmd() {
  img_need_rt || return $?
  # --verbose 时把每次运行时调用打到**入口 stderr**（fd9，见 lib/app.sh）：
  # 调用点的 2>/dev/null、>file 2>&1 只影响 fd2，既不会吞掉 debug、
  # 也不会把 [DEBUG] 行写进产物（issue#3，同 k8stoolbox#2 方案）
  if [ -n "${IMG_DEBUG_FD:-}" ]; then
    log_debug "$IMG_RT_CMD $*" 2>&"$IMG_DEBUG_FD"
  else
    log_debug "$IMG_RT_CMD $*"
  fi
  # 网络类操作必须有界（issue#5）：网络黑洞时 docker push/pull 会永久挂起，
  # 离线工具箱的网络路径更要给明确超时与报错
  case "${1:-}" in
    push | pull | search | login)
      local __net_t="" __rc=0
      __net_t=$(conf_get_any IMG_NET_TIMEOUT 60)
      itb_timeout "$__net_t" "$IMG_RT_CMD" "$@" || __rc=$?
      if [ "$__rc" -eq 124 ]; then
        log_error "网络操作超时（${__net_t}s）: $IMG_RT_CMD $*"
      fi
      return "$__rc"
      ;;
  esac
  "$IMG_RT_CMD" "$@"
}

# ---------- 镜像操作 ----------

# img_list [FILTER] —— 列出镜像（stdout：REPOSITORY TAG IMAGE_ID SIZE）
img_list() {
  local __filter=${1:-}
  img_need_rt || return $?
  if [ -n "$__filter" ]; then
    img_cmd images --format "{{.Repository}}:{{.Tag}} {{.ID}} {{.Size}}" | grep -i "$__filter" 2>/dev/null
  else
    img_cmd images --format "{{.Repository}}:{{.Tag}} {{.ID}} {{.Size}}" 2>/dev/null
  fi
}

# img_list_json [FILTER] —— 机器可读镜像列表
img_list_json() {
  local __filter=${1:-} __line="" __items="" __raw="" __rc=0
  img_need_rt || return $?
  __raw=$(img_cmd images --format "{{.Repository}}:{{.Tag}} {{.ID}} {{.Size}}" 2>/dev/null) || {
    __rc=$?
    log_error "读取镜像列表失败（运行时: $IMG_RT，rc=$__rc）"
    return "$__rc"
  }
  while IFS= read -r __line || [ -n "$__line" ]; do
    [ -z "$__line" ] && continue
    case "$__line" in IMAGE*|REPOSITORY*) continue ;; esac
    local __full __repo __tag __id __size
    __full=$(printf '%s\n' "$__line" | awk '{print $1}')
    __id=$(printf '%s\n' "$__line" | awk '{print $2}')
    __size=$(printf '%s\n' "$__line" | awk '{print $NF}')
    # repo:tag 格式，拆分
    __tag="${__full##*:}"
    __repo="${__full%:*}"
    # 无 tag 时用 latest
    if [ "$__repo" = "$__full" ]; then
      __tag="latest"
    fi
    if [ -n "$__filter" ]; then
      case "$__full" in
        *"$__filter"*) ;;
        *) continue ;;
      esac
    fi
    [ -n "$__items" ] && __items="$__items,"
    __items="$__items{\"repository\":$(net_escape_json "$__repo"),\"tag\":$(net_escape_json "$__tag"),\"id\":$(net_escape_json "$__id"),\"size\":$(net_escape_json "$__size")}"
  done < <(printf '%s\n' "$__raw")
  printf '{"runtime":"%s","images":[%s]}\n' "$IMG_RT" "$__items"
  return 0
}

# img_info IMAGE —— 镜像详情
img_info() {
  local __img=${1:-}
  img_need_rt || return $?
  if [ -z "$__img" ]; then
    log_error "用法: imgtoolbox img info <image>"
    return "$SK_USAGE"
  fi
  img_cmd inspect "$__img" 2>/dev/null
}

# img_rename SRC DST —— 镜像改名
# SRC 和 DST 格式：registry/repo:tag 或 repo:tag
# 语义是「改名」：新标签建好后移除旧标签；旧标签被容器占用导致 rmi 失败时
# 保留旧标签并告警（镜像内容不受影响），不算改名失败。
img_rename() {
  local __src=${1:-} __dst=${2:-}
  img_need_rt || return $?
  if [ -z "$__src" ] || [ -z "$__dst" ]; then
    log_error "用法: imgtoolbox img rename <src> <dst>"
    return "$SK_USAGE"
  fi
  if [ "$__src" = "$__dst" ]; then
    log_warn "源与目标相同: ${__src}"
    return 0
  fi
  log_info "改名: $__src → $__dst"
  if ! img_cmd tag "$__src" "$__dst"; then
    log_error "改名失败"
    return "$SK_ERR"
  fi
  if ! img_cmd rmi "$__src" >/dev/null 2>&1; then
    log_warn "旧标签未能移除（可能被容器占用）: ${__src}"
  fi
  log_ok "已改名: $__dst"
  printf '%s\n' "$__dst"
  return 0
}

# img_rm IMAGE —— 删除镜像（显式指定即删；与 docker rmi 一致，不需要 --apply）
img_rm() {
  local __img=${1:-}
  img_need_rt || return $?
  if [ -z "$__img" ]; then
    log_error "用法: imgtoolbox img rm <image>"
    return "$SK_USAGE"
  fi
  log_info "删除镜像: $__img"
  img_cmd rmi "$__img"
}

# img_prune —— 清理悬空镜像
img_prune() {
  img_need_rt || return $?
  log_info "清理悬空镜像"
  img_cmd image prune -f
}

# ---------- 导入导出 ----------

# img_export IMAGE OUTPUT —— 导出镜像为 tar
img_export() {
  local __img=${1:-} __out=${2:-}
  img_need_rt || return $?
  if [ -z "$__img" ] || [ -z "$__out" ]; then
    log_error "用法: imgtoolbox io export <image> <output.tar>"
    return "$SK_USAGE"
  fi
  log_info "导出 $__img → $__out"
  # 导出失败时清理残留的不完整文件。这里直接删而不是 trap_push：
  # 本工程从不 trap_install（清理栈没安装 ⇒ 注册的钩子不会执行）。
  if img_cmd save -o "$__out" "$__img"; then
    local __size=""
    __size=$(wc -c <"$__out" | tr -d ' ')
    log_ok "已导出: $__out ($__size bytes)"
    printf '%s\n' "$__out"
    return 0
  fi
  rm -f "$__out" 2>/dev/null || true
  log_error "导出失败"
  return "$SK_ERR"
}

# img_import INPUT [TAG] —— 导入镜像；给了 TAG 就导入后打上该标签
img_import() {
  local __in=${1:-} __tag=${2:-} __out="" __loaded=""
  img_need_rt || return $?
  if [ -z "$__in" ]; then
    log_error "用法: imgtoolbox io import <input.tar> [tag]"
    return "$SK_USAGE"
  fi
  if [ ! -f "$__in" ]; then
    log_error "文件不存在: $__in"
    return "$SK_PRECOND"
  fi
  log_info "导入 $__in"
  # 运行时输出走 stderr（stdout 只留数据）；同时解析 "Loaded image: ref"
  # 以便应用调用方要求的 [tag]（help/示例承诺 io import <tar> <tag>）
  if ! __out=$(img_cmd load -i "$__in" 2>&1); then
    [ -n "$__out" ] && printf '%s\n' "$__out" >&2
    log_error "导入失败"
    return "$SK_ERR"
  fi
  [ -n "$__out" ] && printf '%s\n' "$__out" >&2
  __loaded=$(printf '%s\n' "$__out" | sed -n 's/^Loaded image: //p' | tail -1)
  if [ -n "$__tag" ]; then
    if [ -z "$__loaded" ]; then
      log_error "已导入但无法确定镜像引用，未打标签: ${__tag}（可用 img list 查看后 rename）"
      return "$SK_ERR"
    fi
    if ! img_cmd tag "$__loaded" "$__tag"; then
      log_error "导入成功但打标签失败: ${__loaded} → ${__tag}"
      return "$SK_ERR"
    fi
    log_ok "已导入并打标签: $__tag"
    printf '%s\n' "$__tag"
    return 0
  fi
  log_ok "已导入"
  [ -n "$__loaded" ] && printf '%s\n' "$__loaded"
  return 0
}

# ---------- 批量操作 ----------

# batch_rename PATTERN REPLACE —— 批量改名
# PATTERN: grep 正则匹配镜像名
# REPLACE: 替换字符串
batch_rename() {
  # 第三参是 __apply（调用方传 "$__apply"）：非空才执行——
  # 原先命名成 __dry 导致条件整个反过来（issue#1）
  local __pattern=${1:-} __replace=${2:-} __apply=${3:-}
  img_need_rt || return $?
  if [ -z "$__pattern" ] || [ -z "$__replace" ]; then
    log_error "用法: imgtoolbox batch rename <pattern> <replace> [--apply]"
    return "$SK_USAGE"
  fi

  log_section "批量改名"
  printf '  模式: %s\n' "$__pattern"
  printf '  替换: %s\n\n' "$__replace"

  local __line="" __n=0 __renamed=0 __failed=0
  while IFS= read -r __line || [ -n "$__line" ]; do
    [ -z "$__line" ] && continue
    case "$__line" in REPOSITORY*) continue ;; esac
    # 输入是 "{{.Repository}}:{{.Tag}} {{.ID}} {{.Size}}"：第一列已是完整 repo:tag，
    # 再拼第二列（镜像 ID）会造出 repo:tag:ID 畸形引用（issue#1）
    local __ref __new
    __ref=$(printf '%s\n' "$__line" | awk '{print $1}')
    case "$__ref" in
      *"$__pattern"*)
        # 字面替换（img_replace_all），不走 sed：模式里的 . 会被当正则
        # （itb-axb-itb-a.b 被改成 itb-c.d-itb-c.d），替换里的 & 会被展开。
        __new=$(img_replace_all "$__ref" "$__pattern" "$__replace")
        __n=$((__n + 1))
        if [ -n "$__apply" ]; then
          if img_cmd tag "$__ref" "$__new"; then
            # 改名语义：旧标签移除；旧标签被容器占用时保留并告警
            if ! img_cmd rmi "$__ref" >/dev/null 2>&1; then
              log_warn "旧标签未能移除（可能被容器占用）: ${__ref}"
            fi
            __renamed=$((__renamed + 1))
            log_info "改名: $__ref → $__new"
          else
            __failed=$((__failed + 1))
            log_error "改名失败: $__ref → $__new"
          fi
        else
          printf '  [dry-run] %s → %s\n' "$__ref" "$__new"
        fi
        ;;
    esac
  done < <(img_cmd images --format "{{.Repository}}:{{.Tag}} {{.ID}} {{.Size}}" 2>/dev/null)

  printf '\n'
  if [ -n "$__apply" ]; then
    if [ "$__failed" -gt 0 ]; then
      log_error "批量改名失败 $__failed/$__n 个（成功 ${__renamed}）"
      return "$SK_ERR"
    fi
    log_ok "批量改名完成: $__renamed 个镜像"
  else
    log_ok "演练完成: 命中 $__n 个镜像（加 --apply 执行）"
  fi
  return 0
}

# batch_push PREFIX —— 批量推送到仓库
# PREFIX: 目标仓库前缀（如 registry.example.com）
batch_push() {
  local __prefix=${1:-} __apply=${2:-} __n=0 __pushed=0 __failed=0
  img_need_rt || return $?
  if [ -z "$__prefix" ]; then
    log_error "用法: imgtoolbox batch push <registry-prefix> [--apply]"
    return "$SK_USAGE"
  fi
  __prefix=${__prefix%/} # 尾斜杠归一化（否则拼出 registry//repo 目标）

  log_section "批量推送"
  printf '  目标: %s\n\n' "$__prefix"

  local __line=""
  while IFS= read -r __line || [ -n "$__line" ]; do
    [ -z "$__line" ] && continue
    case "$__line" in REPOSITORY*) continue ;; esac
    # 第一列已是 repo:tag（issue#1：字段错位 + __apply/__dry 反接）
    local __ref __target
    __ref=$(printf '%s\n' "$__line" | awk '{print $1}')
    # 已带 registry 前缀（含 host:port 形式）的引用跳过：再拼前缀会造出
    # localhost:5001/localhost:5001/... 这种双重前缀（10.10.10.253:50080 同样）
    if img_ref_has_registry "$__ref"; then
      continue
    fi
    __target="$__prefix/$__ref"
    __n=$((__n + 1))
    if [ -n "$__apply" ]; then
      if img_cmd tag "$__ref" "$__target" && img_cmd push "$__target" >&2; then
        __pushed=$((__pushed + 1))
        log_info "推送: $__ref → $__target"
      else
        __failed=$((__failed + 1))
        log_error "推送失败: $__ref → $__target"
      fi
    else
      printf '  [dry-run] %s → %s\n' "$__ref" "$__target"
    fi
  done < <(img_cmd images --format "{{.Repository}}:{{.Tag}} {{.ID}} {{.Size}}" 2>/dev/null)

  printf '\n'
  if [ -n "$__apply" ]; then
    if [ "$__failed" -gt 0 ]; then
      log_error "批量推送失败 $__failed/$__n 个（成功 ${__pushed}）"
      return "$SK_ERR"
    fi
    log_ok "批量推送完成: $__pushed/$__n"
  else
    log_ok "演练完成: 命中 $__n 个镜像（加 --apply 执行）"
  fi
  return 0
}

# batch_tag PREFIX —— 批量打标签
batch_tag() {
  local __prefix=${1:-} __apply=${2:-} __n=0 __tagged=0 __failed=0
  img_need_rt || return $?
  if [ -z "$__prefix" ]; then
    log_error "用法: imgtoolbox batch tag <registry-prefix> [--apply]"
    return "$SK_USAGE"
  fi
  __prefix=${__prefix%/} # 尾斜杠归一化

  log_section "批量打标签"
  printf '  目标: %s\n\n' "$__prefix"

  local __line=""
  while IFS= read -r __line || [ -n "$__line" ]; do
    [ -z "$__line" ] && continue
    case "$__line" in REPOSITORY*) continue ;; esac
    # 第一列已是 repo:tag（issue#1：字段错位 + __apply/__dry 反接）
    local __ref __target
    __ref=$(printf '%s\n' "$__line" | awk '{print $1}')
    # 同 batch push：已带 registry 前缀（含 host:port）的引用不再重复拼前缀
    if img_ref_has_registry "$__ref"; then
      continue
    fi
    __target="$__prefix/$__ref"
    __n=$((__n + 1))
    if [ -n "$__apply" ]; then
      if img_cmd tag "$__ref" "$__target"; then
        __tagged=$((__tagged + 1))
      else
        __failed=$((__failed + 1))
        log_error "打标失败: $__ref → $__target"
      fi
    else
      printf '  [dry-run] %s → %s\n' "$__ref" "$__target"
    fi
  done < <(img_cmd images --format "{{.Repository}}:{{.Tag}} {{.ID}} {{.Size}}" 2>/dev/null)

  printf '\n'
  if [ -n "$__apply" ]; then
    if [ "$__failed" -gt 0 ]; then
      log_error "批量打标签失败 $__failed/$__n 个（成功 ${__tagged}）"
      return "$SK_ERR"
    fi
    log_ok "批量打标签完成: $__tagged/$__n"
  else
    log_ok "演练完成: 命中 $__n 个镜像（加 --apply 执行）"
  fi
  return 0
}

# ---------- 仓库操作 ----------

# reg_login [SERVER] [USERNAME] [PASSWORD] —— 登录仓库
reg_login() {
  local __server=${1:-} __user=${2:-} __pass=${3:-}
  img_need_rt || return $?
  if [ -z "$__server" ]; then
    log_error "用法: imgtoolbox reg login <server> [username] [password]"
    return "$SK_USAGE"
  fi
  log_info "登录: $__server"
  if [ -n "$__user" ] && [ -n "$__pass" ]; then
    printf '%s' "$__pass" | img_cmd login "$__server" -u "$__user" --password-stdin >&2
  else
    img_cmd login "$__server" >&2
  fi
}

# reg_logout [SERVER] —— 登出
reg_logout() {
  local __server=${1:-}
  img_need_rt || return $?
  if [ -n "$__server" ]; then
    img_cmd logout "$__server" >&2
  else
    img_cmd logout >&2
  fi
}

# reg_push IMAGE —— 推送镜像
reg_push() {
  local __img=${1:-}
  img_need_rt || return $?
  if [ -z "$__img" ]; then
    log_error "用法: imgtoolbox reg push <image>"
    return "$SK_USAGE"
  fi
  log_info "推送: $__img"
  # 网络操作，失败重试 3 次；运行时进度走 stderr（stdout 保持 data）
  retry 3 img_cmd push "$__img" >&2
}

# reg_pull IMAGE —— 拉取镜像
reg_pull() {
  local __img=${1:-}
  img_need_rt || return $?
  if [ -z "$__img" ]; then
    log_error "用法: imgtoolbox reg pull <image>"
    return "$SK_USAGE"
  fi
  log_info "拉取: $__img"
  # 网络操作，失败重试 3 次；运行时进度走 stderr（stdout 保持 data）
  retry 3 img_cmd pull "$__img" >&2
}

# reg_mirror [ACTION] [URL] —— 仓库镜像/换源
reg_mirror() {
  local __action=${1:-show} __url=${2:-}
  img_need_rt || return $?

  case "$__action" in
    show)
      log_section "仓库镜像配置"
      if [ "$IMG_RT" = "docker" ]; then
        if [ -f /etc/docker/daemon.json ]; then
          log_info "docker daemon.json:"
          cat /etc/docker/daemon.json 2>/dev/null
        else
          log_warn "无 /etc/docker/daemon.json"
        fi
      elif [ "$IMG_RT" = "podman" ]; then
        if [ -f /etc/containers/registries.conf ]; then
          log_info "podman registries.conf:"
          grep -v '^\s*#' /etc/containers/registries.conf 2>/dev/null | grep -v '^$'
        else
          log_warn "无 /etc/containers/registries.conf"
        fi
      fi
      # 显示配置的 mirror
      local __mirror=""
      __mirror=$(conf_get_any IMG_REGISTRY_MIRROR "")
      if [ -n "$__mirror" ]; then
        log_info "工具箱配置的 mirror: $__mirror"
      fi
      ;;
    set)
      if [ -z "$__url" ]; then
        log_error "用法: imgtoolbox reg mirror set <url>"
        return "$SK_USAGE"
      fi
      log_info "设置 mirror: $__url"
      conf_set IMG_REGISTRY_MIRROR "$__url"
      log_ok "已保存到配置（实际生效需修改 daemon.json / registries.conf）"
      printf '%s\n' "  # docker: /etc/docker/daemon.json"
      printf '%s\n' "  {\"registry-mirrors\": [\"$__url\"]}"
      printf '%s\n' "  # podman: /etc/containers/registries.conf"
      printf '%s\n' "  [[registry]]"
      printf '%s\n' "  prefix = \"docker.io\""
      printf '%s\n' "  location = \"$__url\""
      ;;
    *)
      log_error "未知动作: ${__action}（可用: show|set）"
      return "$SK_USAGE"
      ;;
  esac
}

# reg_list —— 列出已配置的仓库
reg_list() {
  img_need_rt || return $?
  log_section "仓库列表"
  if [ "$IMG_RT" = "docker" ]; then
    # 从 docker config 读
    if [ -f "${HOME}/.docker/config.json" ]; then
      log_info "docker config:"
      grep -o '"[^"]*"' "${HOME}/.docker/config.json" 2>/dev/null | tr -d '"' | head -20
    fi
  elif [ "$IMG_RT" = "podman" ]; then
    if [ -f "${HOME}/.config/containers/auth.json" ]; then
      log_info "podman auth:"
      grep -o '"[^"]*"' "${HOME}/.config/containers/auth.json" 2>/dev/null | tr -d '"' | head -20
    fi
  fi
  local __mirror=""
  __mirror=$(conf_get_any IMG_REGISTRY_MIRROR "")
  [ -n "$__mirror" ] && log_info "配置的 mirror: $__mirror"
  return 0
}

# ---------- 清理 ----------

# clean_dangling —— 清理悬空镜像
clean_dangling() {
  img_need_rt || return $?
  log_info "清理悬空镜像"
  img_cmd image prune -f
}

# clean_unused —— 清理未使用镜像
clean_unused() {
  img_need_rt || return $?
  log_info "清理未使用镜像"
  img_cmd image prune -a -f
}

# clean_volumes —— 清理未使用卷
clean_volumes() {
  img_need_rt || return $?
  log_info "清理未使用卷"
  img_cmd volume prune -f
}

# ---------- 工具 ----------

# img_ref_has_registry REF —— 引用首段是否 registry（docker 判定规则：
# 含 . 或 : 或等于 localhost）。tuxbuddy/manage 这种 Hub 命名空间不算。
img_ref_has_registry() {
  local __ref=${1:-} __first=""
  case "$__ref" in
    */*) ;;
    *) return 1 ;;
  esac
  __first=${__ref%%/*}
  case "$__first" in
    localhost | *.* | *:*) return 0 ;;
  esac
  return 1
}

# img_replace_all STR PATTERN REPLACE —— 字面（非正则）全局替换，stdout
# bash 3.2 兼容：模式加引号后按字面匹配，${s%%pat*} 取首个匹配前的前缀。
img_replace_all() {
  local __s=${1:-} __p=${2:-} __r=${3:-} __out="" __head=""
  if [ -z "$__p" ]; then
    printf '%s' "$__s"
    return 0
  fi
  while :; do
    case "$__s" in
      *"$__p"*)
        __head=${__s%%"$__p"*}
        __out="$__out$__head$__r"
        __s=${__s#*"$__p"}
        ;;
      *)
        __out="$__out$__s"
        break
        ;;
    esac
  done
  printf '%s' "$__out"
}

# img_unused_images —— 未被任何容器（含已停止）引用的镜像（预览用）
# 输出格式同 img_list（REPOSITORY:TAG ID SIZE，无表头）
img_unused_images() {
  local __used="" __line="" __id=""
  img_need_rt || return $?
  __used=$(img_cmd ps -aq 2>/dev/null | while IFS= read -r __c; do
    [ -n "$__c" ] || continue
    img_cmd inspect --format '{{.Image}}' "$__c" 2>/dev/null
  done | sed 's/^sha256://')
  while IFS= read -r __line || [ -n "$__line" ]; do
    [ -z "$__line" ] && continue
    case "$__line" in IMAGE*|REPOSITORY*) continue ;; esac
    __id=$(printf '%s\n' "$__line" | awk '{print $2}')
    case "$__used" in
      *"$__id"*) continue ;; # 在用途（容器 Image 是完整 ID，短 ID 是子串）
    esac
    printf '%s\n' "$__line"
  done < <(img_cmd images --format "{{.Repository}}:{{.Tag}} {{.ID}} {{.Size}}" 2>/dev/null)
}

# img_dangling_volumes —— 无容器引用的卷（预览用，一行一个）
img_dangling_volumes() {
  img_need_rt || return $?
  img_cmd volume ls -f dangling=true -q 2>/dev/null
}

# img_search IMAGE —— 搜索镜像
img_search() {
  local __img=${1:-}
  img_need_rt || return $?
  if [ -z "$__img" ]; then
    log_error "用法: imgtoolbox img search <keyword>"
    return "$SK_USAGE"
  fi
  img_cmd search "$__img"
}

# img_history IMAGE —— 镜像构建历史
img_history() {
  local __img=${1:-}
  img_need_rt || return $?
  if [ -z "$__img" ]; then
    log_error "用法: imgtoolbox img history <image>"
    return "$SK_USAGE"
  fi
  img_cmd history "$__img"
}

# img_pull IMAGE —— 拉取镜像
img_pull() {
  local __img=${1:-}
  img_need_rt || return $?
  if [ -z "$__img" ]; then
    log_error "用法: imgtoolbox img pull <image>"
    return "$SK_USAGE"
  fi
  img_cmd pull "$__img" >&2
}

# img_push IMAGE —— 推送镜像
img_push() {
  local __img=${1:-}
  img_need_rt || return $?
  if [ -z "$__img" ]; then
    log_error "用法: imgtoolbox img push <image>"
    return "$SK_USAGE"
  fi
  img_cmd push "$__img" >&2
}

# img_dangling —— 列出悬空镜像
img_dangling() {
  img_need_rt || return $?
  img_cmd images -f "dangling=true" 2>/dev/null
}

# img_count_lines —— stdin 行数
img_count_lines() {
  local __n=0 __l=""
  while IFS= read -r __l || [ -n "$__l" ]; do
    __n=$((__n + 1))
  done
  printf '%s\n' "$__n"
  return 0
}

# img_is_number V —— 十进制数字判断
img_is_number() {
  case "${1:-}" in
    '' | *[!0-9]*) return 1 ;;
    *) return 0 ;;
  esac
}
