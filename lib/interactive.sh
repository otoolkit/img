#!/usr/bin/env bash
#
# interactive.sh —— imgtoolbox 交互式前端

# _itb_on_int —— 菜单里的 Ctrl-C
#   - 提示符处：bash 3.2 的 read 带 trap 会被重启（清屏重绘、静默），
#     所以这里回显「已取消」并按 130 退出（与 k8stoolbox#15 的取舍一致）
#   - 命令执行期（_ITB_IN_CMD=1）：只中止当前命令，回菜单
_itb_on_int() {
  if [ "${_ITB_IN_CMD:-0}" = "1" ]; then
    printf '\n'
    log_warn "已取消当前命令（Ctrl-C）"
    return 0
  fi
  printf '\n'
  log_warn "已取消（Ctrl-C），退出"
  exit 130
}

itb_interactive() {
  if [ ! -t 0 ]; then
    log_error "交互模式需要终端。直接执行请指定子命令"
    return "$SK_PRECOND"
  fi

  app_conf_load || true
  trap _itb_on_int INT

  local __choice="" __rc=0
  while :; do
    _itb_banner
    _itb_menu_main
    # EOF/输入流关闭要透传非 0（issue#4）：shellkit 已打 [ERROR]，
    # 退出码就不能是 0——脚本要能分辨「用户按 q」和「输入流断了」。
    # 注意不能写 `if ! ask…; then return 0`（`!` 后 $? 恒为 0）。
    __rc=0
    ask_choice __choice "请选择" "$(_itb_main_choices)" "q" "" || __rc=$?
    if [ "$__rc" -ne 0 ]; then
      return "$__rc"
    fi
    case "$__choice" in
      q | Q) log_info "再见"; return 0 ;;
      *) _itb_menu_group "$(_itb_group_at "$__choice")" ;;
    esac
  done
}

_itb_banner() {
  local __rt=""
  __rt=$(img_rt)
  printf '\n'
  printf '════════════════════════════════════════════════════\n'
  printf '  imgtoolbox  %s   运行时: %s\n' \
    "$(tr -d '[:space:]' <"$IMG_HOME/VERSION" 2>/dev/null || echo dev)" "$__rt"
  printf '  API v%s   命令 %s 个\n' "$IMG_API_VERSION" "${#IMG_REG_NAME[@]}"
  printf '════════════════════════════════════════════════════\n'
}

_itb_main_choices() {
  local __g="" __n=0 __out=""
  while IFS= read -r __g; do
    [ -z "$__g" ] && continue
    if itb_group_has "$__g"; then
      __n=$((__n + 1))
      __out="$__out|$__n"
    fi
  done < <(itb_group_list)
  __out="$__out|q"
  printf '%s' "${__out#|}"
}

_itb_group_at() {
  local __want=${1:-} __g="" __n=0
  while IFS= read -r __g; do
    [ -z "$__g" ] && continue
    if itb_group_has "$__g"; then
      __n=$((__n + 1))
      if [ "$__n" = "$__want" ]; then
        printf '%s\n' "$__g"
        return 0
      fi
    fi
  done < <(itb_group_list)
  return 1
}

_itb_menu_main() {
  local __g="" __n=0
  printf '\n'
  while IFS= read -r __g; do
    [ -z "$__g" ] && continue
    if itb_group_has "$__g"; then
      __n=$((__n + 1))
      printf '  %s) %-12s %s 条\n' "$__n" "$__g" "$(itb_cmd_list "$__g" | img_count_lines 2>/dev/null || echo 0)"
    fi
  done < <(itb_group_list)
  printf '  %s\n' "q) 退出"
}

_itb_menu_group() {
  local __group=${1:-} __choice="" __names="" __name="" __n=0
  [ -z "$__group" ] && return 0

  while :; do
    printf '\n  【%s】\n' "$__group"
    __names=""
    __n=0
    while IFS= read -r __name; do
      [ -z "$__name" ] && continue
      __n=$((__n + 1))
      __names="$__names|$__n"
      printf '  %s) %-12s %s\n' "$__n" "$__name" "$(itb_cmd_get "$__name" desc)"
    done < <(itb_cmd_list "$__group")
    printf '  %s\n' "b) 返回"

    # 子菜单 EOF 同样透传（issue#4）：回主菜单后由主菜单的 EOF 以非 0 收场
    __rc=0
    ask_choice __choice "请选择" "${__names#|}|b|q" "b" "" || __rc=$?
    if [ "$__rc" -ne 0 ]; then
      return "$__rc"
    fi
    case "$__choice" in
      b | B) return 0 ;;
      q | Q) exit 0 ;;
      *)
        if ! img_is_number "$__choice"; then
          continue
        fi
        __name=$(itb_cmd_list "$__group" | sed -n "${__choice}p")
        [ -n "$__name" ] && _itb_run_interactive "$__name"
        ;;
    esac
  done
}

_itb_run_interactive() {
  local __name=${1:-} __usage="" __desc="" __risk="" __args=""
  [ -z "$__name" ] && return "$SK_USAGE"

  __desc=$(itb_cmd_get "$__name" desc) || return $?
  __usage=$(itb_cmd_get "$__name" usage) || return $?
  __risk=$(itb_cmd_get "$__name" risk) || return $?

  printf '\n'
  printf '  ── %s ─────────────────────────────────\n' "$__name"
  printf '  %s\n' "$__desc"
  [ -n "$__usage" ] && printf '  用法: %s\n' "$__usage"
  printf '  风险: %s\n' "$__risk"
  printf '  ──────────────────────────────────────\n'

  # EOF 透传非 0（issue#4）——不能把「输入流断了」当成正常返回
  ask __args "参数（回车=默认）" "" "" || return $?

  case "$__risk" in
    high)
      printf '  %b\n' $'\033[1;31m⚠ 高危操作：可能删除镜像或改动仓库配置\033[0m'
      if ! confirm "确认执行 ${__name}？" n; then
        return 0
      fi
      ;;
    medium)
      if ! confirm "确认执行 ${__name}？" n; then
        return 0
      fi
      ;;
    *)
      if ! confirm "执行 ${__name}？" y; then
        return 0
      fi
      ;;
  esac

  local __drc=0
  # 调用 handler
  local __fn=""
  __fn=$(itb_cmd_get "$__name" handler) || return "$?"
  # 命令执行期标记：Ctrl-C 只中止当前命令（见 _itb_on_int）
  _ITB_IN_CMD=1
  # shellcheck disable=SC2086
  "$__fn" $__args || __drc=$?
  _ITB_IN_CMD=0
  if [ "$__drc" -eq 0 ]; then
    log_ok "$__name 完成"
  else
    log_warn "$__name 结束，退出码 $__drc"
  fi
  return "$__drc"
}
