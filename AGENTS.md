# 这个工程：imgToolbox

这是一个 shellkit 工程。库通常在 `vendor/shellkit/`，随工程走，不改全局环境；
也可由 `lib/find_shellkit.sh` 的查找链落到组装根共享副本 / 同级检出 / 用户·系统安装
（多工程组装成一个新工程时只留一份 shellkit）。

## 结构

    bin/imgtoolbox         入口：定位自身 -> 加载库与应用 -> 帮助拦截 -> cli_run（无参数进菜单）
    lib/bootstrap.sh       基础层入口（给别人引用的就是这层）
    lib/find_shellkit.sh   shellkit 查找与加载（进程内只载一次）
    lib/app.sh             装配层：配置路径 + fd9（--verbose 用）+ 加载 lib/*.sh 与 commands/*.sh
    lib/img.sh             核心库：运行时探测、img_cmd（带超时/debug）、镜像与批量原语（公开 img_* API）
    lib/registry.sh        命令注册表（itb_cmd / itb_cmd_get：分组、依赖、风险、用法）
    lib/interactive.sh     交互菜单引擎（menu 式主循环；EOF 必须透传非 0）
    commands/*.sh          每个子命令一个文件，末尾 itb_cmd 注册自己；help_<cmd> 是它的单命令帮助
    vendor/shellkit/       库副本（版本见 vendor/shellkit/VERSION；可剥离）
    tests/                 断言库 + 逐文件执行器（make test）
    docs/llms.txt          AI 自包含参考（`imgtoolbox llms` 打印同一份）
    config.example         配置模板（IMG_NET_TIMEOUT 等）

## 加一个子命令：改两处，分发器不用动

1. 新建 `commands/<cmd>.sh`，复制 `commands/cheat.sh` 改名，改函数名 `cmd_<cmd>`、
   `help_<cmd>` 与末尾 `itb_cmd <cmd> "描述" "<用法>"`。
2. 同步三处计数：`docs/llms.txt` 标题「命令速览（N 个）」+ 表行、`README.md` 命令表
   （CI 有守卫，忘了会红）。
3. `make test`。

## 改行为之前先看这里

- 运行时调用**一律走 `img_cmd`**：`--verbose` 的 debug（fd9）与网络超时
  （push/pull/search/login → `IMG_NET_TIMEOUT`，超时 rc=124）都挂在它上面，
  直接调 `docker` 会绕过这两件事。
- 危险动作（`batch *`、`img prune`、`clean`）**默认演练**，`--apply` 才真动手；
  执行失败要逐条 `log_error` 并以非 0 收尾，不许无条件 `log_ok` 假成功。
- 日志一律 `log_*`（stderr），stdout 只给数据；出参用 `_itb_out`/注册表现有约定，
  不要用保留前缀。
- 交互菜单 EOF 必须透传失败码（`ask … || return $?`），不要写
  `if ! ask …; then return 0`（`!` 后 `$?` 恒为 0，EOF 会被当成正常退出）。
- 想改 `vendor/shellkit/`？它是镜像，会被下一次 vendor 覆盖，升级库版本而不是就地改。
- shellkit 的落点统一走 `lib/find_shellkit.sh`（`load_shellkit`），不要在
  各处硬编码 `vendor/shellkit` 路径。同一进程里只允许 source 一次 shellkit ——
  二次加载会重置 `SK_CLI_NAMES` 等全局，冲掉先注册的子命令。
- 组合复用：借同族其它 toolbox 的 API 用 `use_toolbox <NAME> [BASE]`（同在
  `lib/find_shellkit.sh`），如 `use_toolbox linuxtoolbox "$PWD"` 拿到 `lin_*`。
  只 source 目标的 `lib/bootstrap.sh`，它自带的 `vendor/shellkit` 不会被引用。

## 退出码（全工具箱统一）

| 码 | 含义 |
|---|---|
| 0 | 成功 |
| 1 | 一般错误（含批量操作部分失败） |
| 2 | 用法错（未知命令/动作、缺参数） |
| 3 | 前置不满足（缺运行时、非 TTY 进交互） |
| 124 | 网络操作超时 |

## 验证

    make test          # 必须绿（含 docs 一致性守卫：徽章==VERSION、llms 计数==--help）
    make lint          # shellcheck（装了才跑）
    ./bin/imgtoolbox --help
