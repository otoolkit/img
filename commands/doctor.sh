#!/usr/bin/env bash
#
# doctor —— 工具链自检

cmd_doctor() {
  local __ok=0 __warn=0 __fail=0 __json=""
  cli_opt_init
  cli_opt __json --json -j
  cli_opts "$@" || return $?

  if [ -n "$__json" ]; then
    _itb_doctor_json
    return $?
  fi

  log_section "工具链自检"

  if img_detect_runtime; then
    printf '[ OK ] 运行时: %s\n' "$IMG_RT"
    __ok=$((__ok + 1))
  else
    printf '[FAIL] 没有可用的容器运行时（docker/podman/nerdctl/ctr）\n'
    __fail=$((__fail + 1))
  fi

  local __t=""
  for __t in tar curl jq; do
    if os_has_cmd "$__t"; then
      printf '[ OK ] %s: %s\n' "$__t" "$(command -v "$__t")"
      __ok=$((__ok + 1))
    else
      printf '[SKIP] %s: 未安装\n' "$__t"
      __warn=$((__warn + 1))
    fi
  done

  # shellkit 库（自带 vendor 或查找链命中的共享副本）
  if [ -n "${SHELLKIT_ROOT:-}" ] && [ -r "$SHELLKIT_ROOT/lib/bootstrap.sh" ]; then
    printf '[ OK ] shellkit: %s (%s)\n' \
      "$(tr -d '[:space:]' <"$SHELLKIT_ROOT/VERSION" 2>/dev/null || echo '?')" \
      "$SHELLKIT_ROOT"
    __ok=$((__ok + 1))
  else
    printf '[FAIL] shellkit 缺失（SHELLKIT_DIR / vendor / 组装根共享副本都没有）\n'
    __fail=$((__fail + 1))
  fi

  printf '[ OK ] 基础层 API v%s，已注册命令 %s 个\n' "$IMG_API_VERSION" "${#IMG_REG_NAME[@]}"
  __ok=$((__ok + 1))

  printf '%s\n' "----- 自检汇总: ok=${__ok} warn=${__warn} fail=${__fail} -----"
  if [ "$__fail" -gt 0 ]; then
    return "$SK_ERR"
  fi
  return 0
}

_itb_doctor_json() {
  local __ok=0 __warn=0 __fail=0 __rt="none" __tools="" __t=""
  img_detect_runtime && __rt="$IMG_RT"
  for __t in tar curl jq; do
    if os_has_cmd "$__t"; then
      __ok=$((__ok + 1))
      __tools="$__tools\"$__t\","
    else
      __warn=$((__warn + 1))
    fi
  done
  __tools="${__tools%,}"
  printf '{"runtime":"%s","ok":%s,"warn":%s,"fail":%s,"commands":%s,"tools":[%s]}\n' \
    "$__rt" "$__ok" "$__warn" "$__fail" "${#IMG_REG_NAME[@]}" "$__tools"
  return 0
}

help_doctor() {
  cat <<'HEOF'
imgtoolbox doctor — 工具链自检

检查项:
  - 容器运行时（docker/podman/nerdctl/ctr）
  - 依赖工具（tar/curl/jq）
  - shellkit 库完整性（查找链命中的那份）
  - 命令注册表

选项:
  -j, --json   机器可读输出

退出码: 0=无失败  1=有 FAIL
HEOF
}

itb_cmd doctor "工具链自检" "doctor" --group "工具" --risk low
