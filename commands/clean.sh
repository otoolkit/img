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
        log_warn "演练模式：以下未被任何容器引用的镜像将被清理"
        img_unused_images
        log_warn "加 --apply 真正执行"
        return 0
      fi
      clean_unused
      return $?
      ;;
    volumes)
      if [ -z "$__apply" ]; then
        log_warn "演练模式：以下未被任何容器引用的卷将被清理"
        img_dangling_volumes
        log_warn "加 --apply 真正执行"
        return 0
      fi
      clean_volumes
      return $?
      ;;
    all)
      if [ -z "$__apply" ]; then
        log_warn "演练模式：将清理悬空镜像 + 未使用卷（不含 unused 镜像）"
        img_dangling
        img_dangling_volumes
        log_warn "加 --apply 真正执行"
        return 0
      fi
      clean_dangling
      clean_volumes
      return $?
      ;;
    *)
      log_error "未知动作: ${__action}（可用: dangling|unused|volumes|all）"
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
  unused     清理未使用镜像（没有任何容器引用；谨慎）
  volumes    清理未使用卷
  all        清理悬空镜像 + 未使用卷（不含 unused 镜像）

示例:
  imgtoolbox clean dangling
  imgtoolbox clean dangling --apply
退出码: 0 成功 / 1 一般错误（批量含部分失败） / 2 用法错 / 3 前置不满足 / 124 网络超时
HEOF
}

itb_cmd clean "清理镜像/卷（默认演练）" "clean <动作> [--apply]" \
  --group "清理" --requires "docker" --risk high
