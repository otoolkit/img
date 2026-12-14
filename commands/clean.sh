#!/usr/bin/env bash
#
# clean —— 清理

cmd_clean() {
  local __action="" __apply=""
  cli_opt_init
  cli_opt __apply --apply -a
  cli_opts "$@" || return $?
  app_conf_load || return $?
  img_detect_runtime || return $?

  __action=${SK_OPTS_LEFT[0]:-dangling}

  case "$__action" in
    dangling)
      if [ -z "$__apply" ]; then
        log_warn "演练模式：以下悬空镜像将被清理"
        img_dangling
        log_warn "加 --apply 真正执行"
        return 0
      fi
      clean_dangling
      return $?
      ;;
    unused)
      if [ -z "$__apply" ]; then
        log_warn "演练模式：加 --apply 清理未使用镜像"
        return 0
      fi
      clean_unused
      return $?
      ;;
    volumes)
      if [ -z "$__apply" ]; then
        log_warn "演练模式：加 --apply 清理未使用卷"
        return 0
      fi
      clean_volumes
      return $?
      ;;
    all)
      if [ -z "$__apply" ]; then
        log_warn "演练模式：加 --apply 清理全部"
        return 0
      fi
      clean_dangling
      clean_volumes
      return $?
      ;;
    *)
      log_error "未知动作: $__action（可用: dangling|unused|volumes|all）"
      return "$SK_USAGE"
      ;;
  esac
}

help_clean() {
  cat <<'HEOF'
imgtoolbox clean — 清理（默认演练，--apply 才执行）

用法:
  imgtoolbox clean <动作> [--apply]

动作:
  dangling   清理悬空镜像
  unused     清理未使用镜像（谨慎）
  volumes    清理未使用卷
  all        清理全部

示例:
  imgtoolbox clean dangling
  imgtoolbox clean dangling --apply
HEOF
}

itb_cmd clean "清理镜像/卷（默认演练）" "clean <动作> [--apply]" \
  --group "清理" --requires "docker" --risk high
