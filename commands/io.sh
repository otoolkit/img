#!/usr/bin/env bash
#
# io —— 镜像导入导出

cmd_io() {
  local __action="" __img="" __out="" __tag=""
  cli_opt_init
  cli_opts "$@" || return $?
  app_conf_load || return $?
  img_detect_runtime || return $?

  __action=${SK_OPTS_LEFT[0]:-export}
  __img=${SK_OPTS_LEFT[1]:-}
  __out=${SK_OPTS_LEFT[2]:-}
  __tag=${SK_OPTS_LEFT[3]:-}

  case "$__action" in
    export | save)
      img_export "$__img" "$__out"
      return $?
      ;;
    import | load)
      img_import "$__img" "$__out"
      return $?
      ;;
    *)
      log_error "未知动作: ${__action}（可用: export|import|save|load）"
      return "$SK_USAGE"
      ;;
  esac
}

help_io() {
  cat <<'HEOF'
imgtoolbox io — 镜像导入导出

用法:
  imgtoolbox io <动作> <image> <file> [tag]

动作:
  export     导出镜像为 tar 文件
  import     从 tar 导入镜像
  save       同 export（别名）
  load       同 import（别名）

示例:
  imgtoolbox io export nginx:latest /tmp/nginx.tar
  imgtoolbox io import /tmp/nginx.tar nginx:v1
退出码: 0 成功 / 1 一般错误（批量含部分失败） / 2 用法错 / 3 前置不满足 / 124 网络超时
HEOF
}

itb_cmd io "镜像导入导出（export/import/save/load）" "io <动作> <image> <file>" \
  --group "导入导出" --requires "docker" --risk low
