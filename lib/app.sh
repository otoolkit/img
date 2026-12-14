#!/usr/bin/env bash
#
# app.sh —— 应用装配层

APP_CONF="${APP_CONF:-$IMG_HOME/config}"
export APP_CONF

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
