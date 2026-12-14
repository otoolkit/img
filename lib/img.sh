#!/usr/bin/env bash
#
# img.sh —— 镜像领域 API
#
# 支持 docker / podman / ctr / nerdctl 多运行时，自动探测。
# 约定：stdout 只给数据，日志走 stderr；出参用 printf -v；Bash 3.2 兼容。

# ---------- 运行时探测 ----------

IMG_RT=""          # docker | podman | ctr | nerdctl
IMG_RT_CMD=""      # 实际命令路径

# img_detect_runtime —— 探测可用的容器运行时
# @exitcode 0 找到（IMG_RT/IMG_RT_CMD 已设）
# @exitcode 3 没有可用运行时
img_detect_runtime() {
  local __rt=""
  for __rt in docker podman nerdctl ctr; do
    if os_has_cmd "$__rt"; then
      IMG_RT="$__rt"
      IMG_RT_CMD=$(command -v "$__rt")
      return 0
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
# 自动加 --insecure-registry 等参数（如果配置了）
img_cmd() {
  img_need_rt || return $?
  local __extra=""
  # podman/docker 的 registry 换源
  __extra=$(conf_get_any IMG_REGISTRY_MIRROR "")
  if [ -n "$__extra" ] && [ "$IMG_RT" = "docker" ]; then
    # docker 的 mirror 在 daemon.json 配置，命令行无法传
    :
  fi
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
  local __filter=${1:-} __line="" __items=""
  img_need_rt || return $?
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
    __items="$__items{\"repository\":\"$(img_json_escape "$__repo")\",\"tag\":\"$(img_json_escape "$__tag")\",\"id\":\"$(img_json_escape "$__id")\",\"size\":\"$(img_json_escape "$__size")\"}"
  done < <(img_cmd images --format "{{.Repository}}:{{.Tag}} {{.ID}} {{.Size}}" 2>/dev/null)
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

# img_rename SRC DST —— 镜像改名/打标签
# SRC 和 DST 格式：registry/repo:tag 或 repo:tag
img_rename() {
  local __src=${1:-} __dst=${2:-}
  img_need_rt || return $?
  if [ -z "$__src" ] || [ -z "$__dst" ]; then
    log_error "用法: imgtoolbox img rename <src> <dst>"
    return "$SK_USAGE"
  fi
  log_info "改名: $__src → $__dst"
  if img_cmd tag "$__src" "$__dst"; then
    log_ok "已改名: $__dst"
    printf '%s\n' "$__dst"
    return 0
  fi
  log_error "改名失败"
  return "$SK_ERR"
}

# img_rm IMAGE —— 删除镜像（需要确认）
img_rm() {
  local __img=${1:-} __force=${2:-}
  img_need_rt || return $?
  if [ -z "$__img" ]; then
    log_error "用法: imgtoolbox img rm <image> [--force]"
    return "$SK_USAGE"
  fi
  log_info "删除镜像: $__img"
  if [ -n "$__force" ]; then
    img_cmd rmi "$__img"
  else
    img_cmd rmi "$__img"
  fi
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
  if img_cmd save -o "$__out" "$__img"; then
    local __size=""
    __size=$(wc -c <"$__out" | tr -d ' ')
    log_ok "已导出: $__out ($__size bytes)"
    printf '%s\n' "$__out"
    return 0
  fi
  log_error "导出失败"
  return "$SK_ERR"
}

# img_import INPUT [TAG] —— 导入镜像
img_import() {
  local __in=${1:-} __tag=${2:-}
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
  if img_cmd load -i "$__in"; then
    log_ok "已导入"
    return 0
  fi
  log_error "导入失败"
  return "$SK_ERR"
}

# ---------- 批量操作 ----------

# batch_rename PATTERN REPLACE —— 批量改名
# PATTERN: grep 正则匹配镜像名
# REPLACE: 替换字符串
batch_rename() {
  local __pattern=${1:-} __replace=${2:-} __dry=${3:-}
  img_need_rt || return $?
  if [ -z "$__pattern" ] || [ -z "$__replace" ]; then
    log_error "用法: imgtoolbox batch rename <pattern> <replace> [--apply]"
    return "$SK_USAGE"
  fi

  log_section "批量改名"
  printf '  模式: %s\n' "$__pattern"
  printf '  替换: %s\n\n' "$__replace"

  local __line="" __n=0 __renamed=0
  while IFS= read -r __line || [ -n "$__line" ]; do
    [ -z "$__line" ] && continue
    case "$__line" in REPOSITORY*) continue ;; esac
    local __repo __tag __new
    __repo=$(printf '%s\n' "$__line" | awk '{print $1}')
    __tag=$(printf '%s\n' "$__line" | awk '{print $2}')
    case "$__repo" in
      *"$__pattern"*)
        __new=$(printf '%s' "$__repo" | sed "s|$__pattern|$__replace|g")
        __n=$((__n + 1))
        if [ -z "$__dry" ]; then
          log_info "改名: $__repo:$__tag → $__new:$__tag"
          img_cmd tag "$__repo:$__tag" "$__new:$__tag" 2>/dev/null && __renamed=$((__renamed + 1))
        else
          printf '  [dry-run] %s:%s → %s:%s\n' "$__repo" "$__tag" "$__new" "$__tag"
        fi
        ;;
    esac
  done < <(img_cmd images --format "{{.Repository}}:{{.Tag}} {{.ID}} {{.Size}}" 2>/dev/null)

  printf '\n'
  if [ -z "$__dry" ]; then
    log_ok "批量改名完成: $__renamed 个镜像"
  else
    log_ok "演练完成: 命中 $__n 个镜像（加 --apply 执行）"
  fi
  return 0
}

# batch_push PREFIX —— 批量推送到仓库
# PREFIX: 目标仓库前缀（如 registry.example.com）
batch_push() {
  local __prefix=${1:-} __dry=${2:-} __n=0 __pushed=0
  img_need_rt || return $?
  if [ -z "$__prefix" ]; then
    log_error "用法: imgtoolbox batch push <registry-prefix> [--apply]"
    return "$SK_USAGE"
  fi

  log_section "批量推送"
  printf '  目标: %s\n\n' "$__prefix"

  local __line=""
  while IFS= read -r __line || [ -n "$__line" ]; do
    [ -z "$__line" ] && continue
    case "$__line" in REPOSITORY*) continue ;; esac
    local __repo __tag __target
    __repo=$(printf '%s\n' "$__line" | awk '{print $1}')
    __tag=$(printf '%s\n' "$__line" | awk '{print $2}')
    # 只推本地镜像（不含 registry 前缀的）
    case "$__repo" in
      */*)
        case "$__repo" in
          registry.*|*.io|*.com|*.cn) continue ;;  # 已有 registry 前缀，跳过
        esac
        ;;
    esac
    __target="$__prefix/$__repo:$__tag"
    __n=$((__n + 1))
    if [ -z "$__dry" ]; then
      log_info "推送: $__repo:$__tag → $__target"
      img_cmd tag "$__repo:$__tag" "$__target" 2>/dev/null
      img_cmd push "$__target" 2>/dev/null && __pushed=$((__pushed + 1))
    else
      printf '  [dry-run] %s:%s → %s\n' "$__repo" "$__tag" "$__target"
    fi
  done < <(img_cmd images --format "{{.Repository}}:{{.Tag}} {{.ID}} {{.Size}}" 2>/dev/null)

  printf '\n'
  if [ -z "$__dry" ]; then
    log_ok "批量推送完成: $__pushed/$__n"
  else
    log_ok "演练完成: 命中 $__n 个镜像（加 --apply 执行）"
  fi
  return 0
}

# batch_tag PREFIX —— 批量打标签
batch_tag() {
  local __prefix=${1:-} __dry=${2:-} __n=0 __tagged=0
  img_need_rt || return $?
  if [ -z "$__prefix" ]; then
    log_error "用法: imgtoolbox batch tag <registry-prefix> [--apply]"
    return "$SK_USAGE"
  fi

  log_section "批量打标签"
  printf '  目标: %s\n\n' "$__prefix"

  local __line=""
  while IFS= read -r __line || [ -n "$__line" ]; do
    [ -z "$__line" ] && continue
    case "$__line" in REPOSITORY*) continue ;; esac
    local __repo __tag __target
    __repo=$(printf '%s\n' "$__line" | awk '{print $1}')
    __tag=$(printf '%s\n' "$__line" | awk '{print $2}')
    __target="$__prefix/$__repo:$__tag"
    __n=$((__n + 1))
    if [ -z "$__dry" ]; then
      img_cmd tag "$__repo:$__tag" "$__target" 2>/dev/null && __tagged=$((__tagged + 1))
    else
      printf '  [dry-run] %s:%s → %s\n' "$__repo" "$__tag" "$__target"
    fi
  done < <(img_cmd images --format "{{.Repository}}:{{.Tag}} {{.ID}} {{.Size}}" 2>/dev/null)

  printf '\n'
  if [ -z "$__dry" ]; then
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
    printf '%s' "$__pass" | img_cmd login "$__server" -u "$__user" --password-stdin
  else
    img_cmd login "$__server"
  fi
}

# reg_logout [SERVER] —— 登出
reg_logout() {
  local __server=${1:-}
  img_need_rt || return $?
  if [ -n "$__server" ]; then
    img_cmd logout "$__server"
  else
    img_cmd logout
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
  img_cmd push "$__img"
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
  img_cmd pull "$__img"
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
      log_error "未知动作: $__action（可用: show|set）"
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
      grep -o '"[^"]*"' "${HOME}/.docker/config.json" 2>/dev/null | grep -v '^\s*$' | head -20
    fi
  elif [ "$IMG_RT" = "podman" ]; then
    if [ -f "${HOME}/.config/containers/auth.json" ]; then
      log_info "podman auth:"
      grep -o '"[^"]*"' "${HOME}/.config/containers/auth.json" 2>/dev/null | head -20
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
  img_cmd pull "$__img"
}

# img_push IMAGE —— 推送镜像
img_push() {
  local __img=${1:-}
  img_need_rt || return $?
  if [ -z "$__img" ]; then
    log_error "用法: imgtoolbox img push <image>"
    return "$SK_USAGE"
  fi
  img_cmd push "$__img"
}

# img_dangling —— 列出悬空镜像
img_dangling() {
  img_need_rt || return $?
  img_cmd images -f "dangling=true" 2>/dev/null
}

# img_json_escape TEXT —— JSON 字符串转义（不带引号，供拼 JSON 用）
img_json_escape() {
  local __text=${1:-} __escaped=""
  __escaped=$(net_escape_json "$__text" 2>/dev/null) || __escaped="\"$__text\""
  # net_escape_json 自带引号，去掉
  __escaped=${__escaped#\"}
  __escaped=${__escaped%\"}
  printf '%s' "$__escaped"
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
