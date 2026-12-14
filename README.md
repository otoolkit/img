# imgToolbox

Docker/Podman/ctr **镜像管理工具箱**：镜像改名、导入导出、批量改名/推送/打标、仓库登录/换源、清理。基于 [shellkit](https://github.com/yi-nology/shellkit)，Bash 3.2+，离线可用。

- 站点：https://yi-nology.github.io/imgtoolbox/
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
| `cheat` | 离线速查卡 | `all` `img` `io` `batch` `reg` |
| `doctor` | 运行时/工具链自检 | |
| `llms` | 打印 AI 参考文档 | |
| `version` | 版本信息 | |

## 约定

- **退出码**：`0` 成功 / `1` 一般错误 / `2` 用法错 / `3` 前置不满足（缺运行时、非 TTY）/ `124` 网络超时。
- **stdout 只给数据**，日志（`[INFO] [OK] [WARN] [ERROR]`）一律走 stderr。
- **危险动作默认演练**：`batch`、`img prune`、`clean` 需要 `--apply` 才真执行。
- **网络操作有界**：`push/pull/search/login` 受 `IMG_NET_TIMEOUT`（默认 60s）约束，超时 rc=124。
- **Bash 3.2+** 兼容；改代码前读 `AGENTS.md`（待补）与 `docs/llms.txt`。

## 开发

```bash
make test    # tests/run.sh：断言式回归测试
make lint    # shellcheck（装了才跑）
```
