#!/usr/bin/env bash
#
# version —— 版本信息

cmd_version() {
  local __json="" __ver="" __lib="" __rt=""
  cli_opt_init
  cli_opt __json --json -j
  cli_opts "$@" || return $?

  __ver=$(tr -d '[:space:]' <"$IMG_HOME/VERSION" 2>/dev/null || echo "dev")
  __lib=$(tr -d '[:space:]' <"${SHELLKIT_ROOT:-$IMG_HOME/vendor/shellkit}/VERSION" 2>/dev/null || echo "none")
  __rt=$(img_rt)

  if [ -n "$__json" ]; then
    printf '{"imgtoolbox":"%s","shellkit":"%s","runtime":"%s","api_version":%s}\n' \
      "$__ver" "$__lib" "$__rt" "$IMG_API_VERSION"
    return 0
  fi

  printf 'imgtoolbox %s\n' "$__ver"
  printf 'shellkit %s\n' "$__lib"
  printf 'runtime %s\n' "$__rt"
  printf 'api %s\n' "$IMG_API_VERSION"
  return 0
}

help_version() {
  cat <<'HEOF'
imgtoolbox version — 版本信息

用法:
  imgtoolbox version [--json]
退出码: 0 成功 / 1 一般错误（批量含部分失败） / 2 用法错 / 3 前置不满足 / 124 网络超时
HEOF
}

itb_cmd version "版本信息" "version" --group "工具" --risk low
