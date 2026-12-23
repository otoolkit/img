#!/usr/bin/env bash
#
# batch —— 批量操作

cmd_batch() {
  local __action="" __pattern="" __replace="" __prefix="" __apply=""
  cli_opt_init
  cli_opt __apply --apply -a
  cli_opts "$@" || return $?
  app_conf_load || return $?
  img_detect_runtime || return $?

  # 无参默认不再伪装成不存在的 "list"（issue#1 顺带）：直接打印用法
  __action=${SK_OPTS_LEFT[0]:-}

  case "$__action" in
    rename)
      __pattern=${SK_OPTS_LEFT[1]:-}
      __replace=${SK_OPTS_LEFT[2]:-}
      batch_rename "$__pattern" "$__replace" "$__apply"
      return $?
      ;;
    push)
      __prefix=${SK_OPTS_LEFT[1]:-}
      batch_push "$__prefix" "$__apply"
      return $?
      ;;
    tag)
      __prefix=${SK_OPTS_LEFT[1]:-}
      batch_tag "$__prefix" "$__apply"
      return $?
      ;;
    "")
      help_batch
      return "$SK_USAGE"
      ;;
    *)
      log_error "未知动作: ${__action}（可用: rename|push|tag）"
      return "$SK_USAGE"
      ;;
  esac
}

help_batch() {
  cat <<'HEOF'
imgtoolbox batch — 批量操作（默认演练，--apply 才执行）

用法:
  imgtoolbox batch <动作> [参数] [--apply]

动作:
  rename     批量改名（batch rename <pattern> <replace>，旧标签移除）
  push       批量推送到仓库（batch push <registry-prefix>，只推本地镜像）
  tag        批量打标签（batch tag <registry-prefix>，只打本地镜像）

示例:
  imgtoolbox batch rename "old-" "new-"
  imgtoolbox batch rename "old-" "new-" --apply
  imgtoolbox batch push registry.example.com --apply
退出码: 0 成功 / 1 一般错误（批量含部分失败） / 2 用法错 / 3 前置不满足 / 124 网络超时
HEOF
}

itb_cmd batch "批量改名/推送/打标签（默认演练）" "batch <动作> [参数] [--apply]" \
  --group "批量操作" --requires "docker" --risk high
