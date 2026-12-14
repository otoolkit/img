#!/usr/bin/env bash
#
# app.sh —— 应用装配层

APP_CONF="${APP_CONF:-$IMG_HOME/config}"
export APP_CONF

# 保存入口处的 stderr 到 fd9，专供 --verbose 的 debug 日志（issue#3）：
# 调用点常把 stderr 重定向（2>/dev/null、>file 2>&1），log_debug 跟着 fd2
# 会被吞掉或写进产物文件；fd9 只认入口的 stderr，调用点怎么重定向都影响不到它。
# fd9 已被占用时不抢（嵌入别的工程时由对方决定）。
if [ -z "${IMG_DEBUG_FD:-}" ] && ! { true >&9; } 2>/dev/null; then
  exec 9>&2
  IMG_DEBUG_FD=9
fi

app_conf_load() {
  conf_init "$APP_CONF" || return $?
}

app_load_dir() {
  local __dir=${1:-} __kind=${2:-ext} __f="" __name=""
  [ -d "$__dir" ] || return 0
  for __f in "$__dir"/*.sh; do
    [ -r "$__f" ] || continue
    __name=$(basename "$__f" .sh)
    if [ "$__kind" = "ext" ]; then
      IMG_LOADING_EXT="$__name"
      export IMG_LOADING_EXT
    fi
    if ! . "$__f"; then
      log_warn "扩展加载失败（已跳过）: $__f"
    fi
    if [ "$__kind" = "ext" ]; then
      unset IMG_LOADING_EXT
    fi
  done
  return 0
}

app_load_extensions() {
  app_load_dir "$IMG_HOME/ext" ext
  if [ -n "${IMG_EXT_DIR:-}" ]; then
    app_load_dir "$IMG_EXT_DIR" ext
  fi
  app_load_dir "${HOME}/.imgtoolbox/ext" ext
  return 0
}

app_load_dir "$IMG_HOME/commands" core
app_load_extensions
