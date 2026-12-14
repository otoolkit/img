#!/usr/bin/env bash
#
# registry.sh —— 命令注册表（元数据层）
#
# 用法（命令文件末尾）：
#   itb_cmd <name> "描述" "<usage>" [--group G] [--requires T] [--risk R] [--handler FN]

IMG_REG_NAME=()
IMG_REG_DESC=()
IMG_REG_USAGE=()
IMG_REG_GROUP=()
IMG_REG_REQUIRES=()
IMG_REG_RISK=()
IMG_REG_HANDLER=()
IMG_REG_ORIGIN=()

IMG_GROUP_ORDER="镜像管理|导入导出|批量操作|仓库管理|清理|工具|其它"

_img_reg_find() {
  local __want=${1:-} __i=0
  while [ "$__i" -lt "${#IMG_REG_NAME[@]}" ]; do
    if [ "${IMG_REG_NAME[$__i]}" = "$__want" ]; then
      printf '%s\n' "$__i"
      return 0
    fi
    __i=$((__i + 1))
  done
  return 1
}

_img_origin_tag() {
  if [ -n "${IMG_LOADING_EXT:-}" ]; then
    printf 'ext:%s' "${IMG_LOADING_EXT}"
  else
    printf 'core'
  fi
}

# itb_cmd NAME DESC [USAGE] [--group G] [--requires A,B] [--risk R] [--handler FN]
itb_cmd() {
  local __name=${1:-} __desc=${2:-} __usage=""
  local __group="其它" __requires="" __risk="low" __handler="" __origin=""

  if [ -z "$__name" ] || [ -z "$__desc" ]; then
    log_error "用法: itb_cmd NAME DESC [USAGE] [--group G] [--requires A,B] [--risk R] [--handler FN]"
    return "$SK_USAGE"
  fi
  shift 2

  if [ $# -gt 0 ]; then
    case "$1" in
      --*) ;;
      *)
        __usage=$1
        shift
        ;;
    esac
  fi

  if _img_reg_find "$__name" >/dev/null 2>&1; then
    log_error "命令已注册: $__name"
    return "$SK_USAGE"
  fi

  while [ $# -gt 0 ]; do
    case "$1" in
      --group)
        shift
        __group=${1:-其它}
        [ $# -gt 0 ] && shift
        ;;
      --requires)
        shift
        __requires=${1:-}
        [ $# -gt 0 ] && shift
        ;;
      --risk)
        shift
        __risk=${1:-low}
        [ $# -gt 0 ] && shift
        ;;
      --handler)
        shift
        __handler=${1:-}
        [ $# -gt 0 ] && shift
        ;;
      --group=*)
        __group=${1#*=}
        shift
        ;;
      --requires=*)
        __requires=${1#*=}
        shift
        ;;
      --risk=*)
        __risk=${1#*=}
        shift
        ;;
      --handler=*)
        __handler=${1#*=}
        shift
        ;;
      *)
        log_error "itb_cmd: 未知选项 $1"
        return "$SK_USAGE"
        ;;
    esac
  done

  case "$__risk" in
    low | medium | high) ;;
    *)
      log_error "itb_cmd: --risk 只能是 low|medium|high"
      return "$SK_USAGE"
      ;;
  esac

  if [ -z "$__handler" ]; then
    __handler="cmd_$(printf '%s' "$__name" | tr '-' '_')"
  fi

  if ! cli_cmd "$__name" "$__desc" "$__usage"; then
    return "$?"
  fi

  __origin=$(_img_origin_tag)

  IMG_REG_NAME[${#IMG_REG_NAME[@]}]="$__name"
  IMG_REG_DESC[${#IMG_REG_DESC[@]}]="$__desc"
  IMG_REG_USAGE[${#IMG_REG_USAGE[@]}]="$__usage"
  IMG_REG_GROUP[${#IMG_REG_GROUP[@]}]="$__group"
  IMG_REG_REQUIRES[${#IMG_REG_REQUIRES[@]}]="$__requires"
  IMG_REG_RISK[${#IMG_REG_RISK[@]}]="$__risk"
  IMG_REG_HANDLER[${#IMG_REG_HANDLER[@]}]="$__handler"
  IMG_REG_ORIGIN[${#IMG_REG_ORIGIN[@]}]="$__origin"

  case "|$IMG_GROUP_ORDER|" in
    *"|$__group|"*) ;;
    *) IMG_GROUP_ORDER="$IMG_GROUP_ORDER|$__group" ;;
  esac
  return 0
}

# itb_cmd_get NAME FIELD —— 读元数据
itb_cmd_get() {
  local __name=${1:-} __field=${2:-} __idx=""
  __idx=$(_img_reg_find "$__name") || {
    log_error "命令不存在: $__name"
    return "$SK_PRECOND"
  }
  case "$__field" in
    name) printf '%s\n' "${IMG_REG_NAME[$__idx]}" ;;
    desc) printf '%s\n' "${IMG_REG_DESC[$__idx]}" ;;
    usage) printf '%s\n' "${IMG_REG_USAGE[$__idx]}" ;;
    group) printf '%s\n' "${IMG_REG_GROUP[$__idx]}" ;;
    requires) printf '%s\n' "${IMG_REG_REQUIRES[$__idx]}" ;;
    risk) printf '%s\n' "${IMG_REG_RISK[$__idx]}" ;;
    handler) printf '%s\n' "${IMG_REG_HANDLER[$__idx]}" ;;
    origin) printf '%s\n' "${IMG_REG_ORIGIN[$__idx]}" ;;
    *)
      log_error "未知字段: $__field"
      return "$SK_USAGE"
      ;;
  esac
  return 0
}

# itb_cmd_list [GROUP] —— 列命令名
itb_cmd_list() {
  local __group=${1:-} __i=0
  while [ "$__i" -lt "${#IMG_REG_NAME[@]}" ]; do
    if [ -z "$__group" ] || [ "${IMG_REG_GROUP[$__i]}" = "$__group" ]; then
      printf '%s\n' "${IMG_REG_NAME[$__i]}"
    fi
    __i=$((__i + 1))
  done
  return 0
}

# itb_group_list —— 列分组
itb_group_list() {
  local __rest="$IMG_GROUP_ORDER" __g=""
  while [ -n "$__rest" ]; do
    __g=${__rest%%|*}
    if [ "$__g" = "$__rest" ]; then
      __rest=""
    else
      __rest=${__rest#*|}
    fi
    [ -n "$__g" ] && printf '%s\n' "$__g"
  done
  return 0
}

# itb_group_has GROUP —— 分组下有没有命令
itb_group_has() {
  local __group=${1:-} __i=0
  while [ "$__i" -lt "${#IMG_REG_NAME[@]}" ]; do
    if [ "${IMG_REG_GROUP[$__i]}" = "$__group" ]; then
      return 0
    fi
    __i=$((__i + 1))
  done
  return 1
}

# itb_cmd_ready NAME —— 依赖工具齐不齐
itb_cmd_ready() {
  local __name=${1:-} __req="" __miss="" __t=""
  __req=$(itb_cmd_get "$__name" requires) || return "$?"
  [ -z "$__req" ] && return 0
  __req=$(printf '%s' "$__req" | tr ',' ' ')
  for __t in $__req; do
    if ! os_has_cmd "$__t"; then
      __miss="$__miss $__t"
    fi
  done
  if [ -n "$__miss" ]; then
    log_error "命令 $__name 缺工具:$__miss"
    return "$SK_PRECOND"
  fi
  return 0
}
