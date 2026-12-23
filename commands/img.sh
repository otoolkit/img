#!/usr/bin/env bash
#
# img —— 镜像管理

cmd_img() {
  local __action="" __img="" __src="" __dst="" __json="" __apply=""
  cli_opt_init
  cli_opt __json --json -j
  cli_opt __apply --apply
  cli_opts "$@" || return $?
  app_conf_load || return $?
  img_detect_runtime || return $?

  __action=${SK_OPTS_LEFT[0]:-list}
  __img=${SK_OPTS_LEFT[1]:-}

  case "$__action" in
    list)
      if [ -n "$__json" ]; then
        img_list_json "$__img"
      else
        img_list "$__img"
      fi
      return $?
      ;;
    info)
      img_info "$__img"
      return $?
      ;;
    rename)
      __src=${SK_OPTS_LEFT[1]:-}
      __dst=${SK_OPTS_LEFT[2]:-}
      img_rename "$__src" "$__dst"
      return $?
      ;;
    rm)
      img_rm "$__img"
      return $?
      ;;
    prune)
      # 与 clean dangling 同能力同默认（issue#6）：默认演练，--apply 才真删
      if [ -z "$__apply" ]; then
        log_warn "演练模式：以下悬空镜像将被清理；加 --apply 才真删"
        img_dangling || true
        return 0
      fi
      img_prune
      return $?
      ;;
    pull)
      img_pull "$__img"
      return $?
      ;;
    push)
      img_push "$__img"
      return $?
      ;;
    search)
      img_search "$__img"
      return $?
      ;;
    history)
      img_history "$__img"
      return $?
      ;;
    dangling)
      img_dangling
      return $?
      ;;
    *)
      log_error "未知动作: ${__action}（可用: list|info|rename|rm|prune|pull|push|search|history|dangling）"
      return "$SK_USAGE"
      ;;
  esac
}

help_img() {
  cat <<'HEOF'
imgtoolbox img — 镜像管理

用法:
  imgtoolbox img <动作> [参数] [选项]

动作:
  list       列出镜像（可选过滤词）
  info       镜像详情
  rename     镜像改名（建新标签并移除旧标签；rename <src> <dst>）
  rm         删除镜像（显式指定即删，同 docker rmi）
  prune      清理悬空镜像（默认演练，--apply 才删）
  pull       拉取镜像
  push       推送镜像
  search     搜索镜像
  history    镜像构建历史
  dangling   列出悬空镜像

选项:
  -j, --json       机器可读输出（list）

示例:
  imgtoolbox img list                    # 列出所有镜像
  imgtoolbox img list nginx              # 过滤
  imgtoolbox img rename nginx:latest registry.example.com/nginx:v1  # 改名（旧标签移除）
  imgtoolbox img rm nginx:old            # 删除
  imgtoolbox img dangling                # 看悬空镜像
退出码: 0 成功 / 1 一般错误（批量含部分失败） / 2 用法错 / 3 前置不满足 / 124 网络超时
HEOF
}

itb_cmd img "镜像管理（list/info/rename/rm/prune/pull/push）" "img <动作> [参数] [--apply]" \
  --group "镜像管理" --requires "docker" --risk medium
