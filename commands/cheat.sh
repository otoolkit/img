#!/usr/bin/env bash
#
# cheat —— 速查卡

cmd_cheat() {
  local __topic=""
  cli_opt_init
  cli_opts "$@" || return $?
  __topic=${SK_OPTS_LEFT[0]:-all}

  case "$__topic" in
    all)
      cat <<'HEOF'
## 镜像管理
imgtoolbox img list                        # 列出镜像
imgtoolbox img list nginx                  # 过滤
imgtoolbox img info nginx:latest           # 详情
imgtoolbox img rename old:new registry.com/app:v1  # 改名（旧标签移除）
imgtoolbox img rm old:tag                  # 删除（显式指定即删）
imgtoolbox img dangling                    # 悬空镜像

## 导入导出
imgtoolbox io export nginx:latest /tmp/nginx.tar     # 导出
imgtoolbox io import /tmp/nginx.tar nginx:v1         # 导入

## 批量操作
imgtoolbox batch rename "old-" "new-" --apply        # 批量改名（旧标签移除）
imgtoolbox batch push registry.example.com --apply   # 批量推送
imgtoolbox batch tag registry.example.com --apply    # 批量打标

## 仓库管理
imgtoolbox reg login registry.example.com admin pass # 登录
imgtoolbox reg push registry.com/app:v1              # 推送
imgtoolbox reg pull registry.com/app:v1              # 拉取
imgtoolbox reg mirror show                           # 查看镜像配置

## 清理
imgtoolbox clean dangling --apply                    # 清悬空
imgtoolbox clean unused --apply                      # 清未使用
HEOF
      ;;
    img)
      cat <<'HEOF'
imgtoolbox img list
imgtoolbox img list nginx
imgtoolbox img info nginx:latest
imgtoolbox img rename nginx:latest registry.com/nginx:v1
imgtoolbox img rm nginx:old
imgtoolbox img prune
imgtoolbox img dangling
HEOF
      ;;
    io)
      cat <<'HEOF'
imgtoolbox io export nginx:latest /tmp/nginx.tar
imgtoolbox io import /tmp/nginx.tar nginx:v1
HEOF
      ;;
    batch)
      cat <<'HEOF'
imgtoolbox batch rename "old-" "new-"
imgtoolbox batch rename "old-" "new-" --apply
imgtoolbox batch push registry.example.com
imgtoolbox batch push registry.example.com --apply
HEOF
      ;;
    reg)
      cat <<'HEOF'
imgtoolbox reg login registry.example.com admin pass
imgtoolbox reg push registry.com/app:v1
imgtoolbox reg pull registry.com/app:v1
imgtoolbox reg mirror show
imgtoolbox reg mirror set https://mirror.example.com
HEOF
      ;;
    *)
      log_error "未知主题: ${__topic}（可用: all|img|io|batch|reg）"
      return "$SK_USAGE"
      ;;
  esac
  return 0
}

help_cheat() {
  cat <<'HEOF'
imgtoolbox cheat — 离线命令速查

用法:
  imgtoolbox cheat [主题]

主题:
  all    全部（默认）
  img    镜像管理
  io     导入导出
  batch  批量操作
  reg    仓库管理
退出码: 0 成功 / 1 一般错误（批量含部分失败） / 2 用法错 / 3 前置不满足 / 124 网络超时
HEOF
}

itb_cmd cheat "离线命令速查卡" "cheat [主题]" --group "工具" --risk low
