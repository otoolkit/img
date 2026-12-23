#!/usr/bin/env bash
#
# reg —— 仓库管理

cmd_reg() {
  local __action="" __server="" __user="" __pass=""
  cli_opt_init
  cli_opts "$@" || return $?
  app_conf_load || return $?
  img_detect_runtime || return $?

  __action=${SK_OPTS_LEFT[0]:-list}

  case "$__action" in
    login)
      __server=${SK_OPTS_LEFT[1]:-}
      __user=${SK_OPTS_LEFT[2]:-}
      __pass=${SK_OPTS_LEFT[3]:-}
      reg_login "$__server" "$__user" "$__pass"
      return $?
      ;;
    logout)
      reg_logout "${SK_OPTS_LEFT[1]:-}"
      return $?
      ;;
    push)
      reg_push "${SK_OPTS_LEFT[1]:-}"
      return $?
      ;;
    pull)
      reg_pull "${SK_OPTS_LEFT[1]:-}"
      return $?
      ;;
    mirror)
      reg_mirror "${SK_OPTS_LEFT[1]:-show}" "${SK_OPTS_LEFT[2]:-}"
      return $?
      ;;
    list)
      reg_list
      return $?
      ;;
    *)
      log_error "未知动作: ${__action}（可用: login|logout|push|pull|mirror|list）"
      return "$SK_USAGE"
      ;;
  esac
}

help_reg() {
  cat <<'HEOF'
imgtoolbox reg — 仓库管理

用法:
  imgtoolbox reg <动作> [参数]

动作:
  login      登录仓库（reg login <server> [user] [pass]）
  logout     登出仓库
  push       推送镜像到仓库
  pull       从仓库拉取镜像
  mirror     查看/设置仓库镜像（reg mirror [show|set <url>]）
  list       列出已配置的仓库

示例:
  imgtoolbox reg login registry.example.com admin secret
  imgtoolbox reg push registry.example.com/myapp:v1
  imgtoolbox reg mirror show
退出码: 0 成功 / 1 一般错误（批量含部分失败） / 2 用法错 / 3 前置不满足 / 124 网络超时
HEOF
}

itb_cmd reg "仓库管理（login/logout/push/pull/mirror/list）" "reg <动作> [参数]" \
  --group "仓库管理" --requires "docker" --risk medium
