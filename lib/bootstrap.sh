#!/usr/bin/env bash
#
# bootstrap.sh —— imgtoolbox 基础层入口（给别人引用的唯一入口）
#
#   . /path/to/imgtoolbox/lib/bootstrap.sh
#   img_need_rt || exit $?
#   img_list

# ---- 定位自身 ----
__img_self=${BASH_SOURCE[0]}
while [ -L "$__img_self" ]; do
  __img_linkdir=$(cd -P "$(dirname "$__img_self")" &>/dev/null && pwd)
  __img_self=$(readlink "$__img_self")
  case "$__img_self" in
    /*) ;;
    *) __img_self="$__img_linkdir/$__img_self" ;;
  esac
done
IMG_ROOT="$(cd -P "$(dirname "$__img_self")/.." &>/dev/null && pwd)"
export IMG_ROOT

IMG_HOME="${IMG_HOME:-$IMG_ROOT}"
export IMG_HOME

IMG_API_VERSION=1
export IMG_API_VERSION

# ---- 依赖：shellkit ----
if [ -r "$IMG_ROOT/vendor/shellkit/lib/bootstrap.sh" ]; then
  . "$IMG_ROOT/vendor/shellkit/lib/bootstrap.sh"
elif [ -r "$IMG_HOME/vendor/shellkit/lib/bootstrap.sh" ]; then
  . "$IMG_HOME/vendor/shellkit/lib/bootstrap.sh"
else
  printf '[ERROR] imgtoolbox: 找不到 vendor/shellkit（%s）\n' "$IMG_ROOT" >&2
  return 3 2>/dev/null || exit 3
fi

# ---- 领域层 ----
. "$IMG_ROOT/lib/img.sh"
. "$IMG_ROOT/lib/registry.sh"

# 兜底 _t
if ! declare -F _t >/dev/null 2>&1; then
  _t() { printf '%s' "${1:-}"; }
fi
