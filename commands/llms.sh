#!/usr/bin/env bash
#
# llms —— 打印 AI 参考文档（同 docs/llms.txt）

cmd_llms() {
  local __f="$IMG_HOME/docs/llms.txt"
  if [ ! -f "$__f" ]; then
    log_error "缺少 docs/llms.txt（安装包不完整）"
    return "$SK_PRECOND"
  fi
  cat "$__f"
}

itb_cmd llms "打印 AI 参考文档（同 docs/llms.txt）" "llms" --group "工具" --risk low
