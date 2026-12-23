# imgToolbox

[![OToolkit 官网](https://img.shields.io/badge/🌐-OToolkit%20官网-0d7a5f)](https://otoolkit.github.io/)

[![CI](https://github.com/otoolkit/img/actions/workflows/ci.yml/badge.svg)](https://github.com/otoolkit/img/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/otoolkit/img)](https://github.com/otoolkit/img/releases)
[![Pages](https://img.shields.io/badge/🌐-使用网站-otoolkit.github.io/img-3fb950)](https://otoolkit.github.io/img/)
[![License](https://img.shields.io/badge/license-Apache--2.0-blue)](https://github.com/otoolkit/img/blob/main/LICENSE)
[![Bash](https://img.shields.io/badge/bash-3.2%2B-4EAA25)](https://github.com/yi-nology/shellkit)
[![shellkit](https://img.shields.io/badge/built%20on-shellkit-8A8A8A)](https://github.com/yi-nology/shellkit)

Docker/Podman/ctr **镜像管理工具箱**：镜像改名、导入导出、批量改名/推送/打标、仓库登录/换源、清理。基于 [shellkit](https://github.com/yi-nology/shellkit)，Bash 3.2+，离线可用。

**OToolkit 家族**（同一套 ShellKit 架构的离线运维工具，覆盖操作系统 / 集群 / 虚拟机 / 镜像 / 数据库 / 中间件 / 可观测性）：

[统一官网](https://otoolkit.github.io/toolboxes/) · [K8sToolbox](https://otoolkit.github.io/k8s/) · [LinuxToolbox](https://otoolkit.github.io/linux/) · [vmToolbox](https://otoolkit.github.io/vm/) · [imgToolbox](https://otoolkit.github.io/img/) · [离线使用指南](https://otoolkit.github.io/usage/) · [AI 使用指南（可选）](https://otoolkit.github.io/ai-guide/) · [站点 llms.txt](https://otoolkit.github.io/llms.txt)

> 离线、无 AI 也能完整使用：直接运行 `imgtoolbox` 进入交互菜单，`imgtoolbox --help` / `doctor` / `cheat` 均随包提供。

- 站点：https://otoolkit.github.io/img/
- AI 参考：`./bin/imgtoolbox llms`（同 `docs/llms.txt`）

## 快速开始

```bash
./bin/imgtoolbox doctor        # 运行时与工具链自检
./bin/imgtoolbox --help        # 9 个子命令
./bin/imgtoolbox               # 无参数 = 交互菜单（需要终端）
./bin/imgtoolbox img -h        # 单命令帮助（help <cmd> 同义）
```

## 命令一览

| 命令 | 作用 | 常用动作 |
|---|---|---|
| `img` | 镜像管理 | `list` `info` `rename` `rm` `prune` `pull` `push` `search` `history` `dangling`（`rename` 建新标签并移除旧标签；`rm` 显式指定即删；`prune` 默认演练，`--apply` 才删） |
| `io` | 导入导出 | `export` `import` `save` `load`（`import` 可带目标 tag） |
| `batch` | 批量操作（默认演练） | `rename`（旧标签移除） `push` `tag`（跳过已带 registry 前缀的引用；`--apply` 才执行） |
| `reg` | 仓库管理 | `login` `logout` `push` `pull` `mirror` `list` |
| `clean` | 清理（默认演练） | `dangling` `unused` `volumes` `all`（演练会给预览清单；`--apply` 才删） |
| `related` | OToolkit 生态相关工具箱与联动提示 | `--json` |
| `cheat` | 离线速查卡 | `all` `img` `io` `batch` `reg` |
| `doctor` | 运行时/工具链自检 | |
| `llms` | 打印 AI 参考文档 | |
| `version` | 版本信息 | |

## 约定

- **退出码**：`0` 成功 / `1` 一般错误 / `2` 用法错 / `3` 前置不满足（缺运行时、非 TTY）/ `124` 网络超时。
- **stdout 只给数据**，日志（`[INFO] [OK] [WARN] [ERROR]`）一律走 stderr。
- **危险动作默认演练**：`batch`、`img prune`、`clean` 需要 `--apply` 才真执行。
- **网络操作有界**：`push/pull/search/login` 受 `IMG_NET_TIMEOUT`（默认 60s）约束，超时 rc=124。
- **Bash 3.2+** 兼容；改代码前读 `AGENTS.md` 与 `docs/llms.txt`。

## 共享一份 shellkit（多工程组装）

同族多个 toolbox 可以组装进同一个新工程，**只需要一份 shellkit**。
查找链（先命中先用，见 `lib/find_shellkit.sh`）：

1. `$SHELLKIT_DIR` —— 显式指定
2. `<项目>/../vendor/shellkit` —— 组装根共享副本
3. `<项目>/../shellkit` —— 开发时同级检出
4. `<项目>/vendor/shellkit` —— 工程自带副本（独立发布 / 离线）
5. `$IMG_HOME/vendor/shellkit` / `~/.local/share/shellkit` / `/usr/local/share/shellkit`

组装布局：

```
newproject/
  vendor/shellkit/      ← 全局只留这一份
  imgtoolbox/           ← 可以剥掉自带的 vendor/
  k8stoolbox/
  ...
```

同一 bash 进程里 source 多个工程的 `bootstrap.sh` 是安全的：`load_shellkit`
有加载守卫，第二次不会再 source shellkit，也就不会冲掉先注册的子命令。

## 组合复用（借同族其它 toolbox）

`use_toolbox` 是借同族其它 toolbox 能力的标准入口（`lib/find_shellkit.sh` 里，
四个 toolbox 通用）：

```bash
. /path/to/imgtoolbox/lib/bootstrap.sh       # 先装好 shellkit 与 img_*
use_toolbox linuxtoolbox "$PWD" || exit $?   # 借来 lin_*
use_toolbox k8stoolbox "$PWD" || exit $?     # 借来 k8s_*
img_list && lin_need_tools tar               # 多套 API 同时可用
```

解析顺序：`../<NAME>` → `vendor/<NAME>` → `~/.local/share/<NAME>` → `/usr/local/share/<NAME>`。
只 source 目标的 `lib/bootstrap.sh`（基础层，不带它的命令与界面）；
shellkit 只用调用方已加载的那一份 —— 目标自带的 `vendor/shellkit` **不会被引用**。
同一 NAME 一个进程只加载一次（记在 `SK_TOOLBOX_LOADED`），出参 `TOOLBOX_ROOT`。
退出码：0 成功（含已借过）/ 2 借不到 / 3 找不到。

同级检出、上面的组装布局都在第一级 `../<NAME>` 命中；独立安装走
`~/.local/share/<NAME>`。

## 开发

```bash
make test    # tests/run.sh：断言式回归测试
make lint    # shellcheck（装了才跑）
```

## 许可

Apache-2.0，见 [LICENSE](LICENSE)。© 2026 yi-nology · 把复杂运维变简单。
