# Yggdrasil 软件管理

日常 CLI 和桌面软件随 NixOS 的 Home Manager 配置安装。额外应用仍在
`selection/user-packages.nix` 中按设备选择：

- 两台都用的应用放进 `common.packages`。
- 仅台式机使用的应用放进 `byHost.mjolnir.packages`；仅笔记本使用的放进 `byHost.yggdrasil.packages`。把已有应用改为专属时，从共用列表移到对应设备即可。
- 非自由软件在同一范围的 `allowedUnfree` 中显式允许。例如仅台式机需要 QQ 时，把 `"qq"` 加入 `byHost.mjolnir.packages`，再设置 `byHost.mjolnir.allowedUnfree = [ "qq" ];`。需要跨重启保存的应用数据另见用户持久化清单。

新设备默认继承共用应用。Steam、Isaac 等还涉及驱动、服务或运行环境的功能，由
`hosts/<设备>/default.nix` 中的模块开关选择。
Zen 另有固定的上游修订。更新这些软件时走正常的系统构建、验证和部署流程。

| 命令 | 作用 |
| --- | --- |
| `just apps` | 默认安装或同步锁定的 Node.js 24、pnpm 和 Rust 工具链（rustc、cargo、rustfmt、clippy）。菜单另有 build、list、history、rollback。 |
| `just codex` | 首次从 nixos-unstable 安装 Codex，以后只更新该条目到这个分支提供的版本。需要联网。 |
| `./scripts/yggdrasil software-build` | 构建锁定的开发工具并打印离线部署所需的 store 路径。 |

用户 profile 的开发工具在 `package-set.nix` 声明，使用独立的 `flake.lock`。
Node.js、pnpm 与 Rust 工具链由该锁提供；Rust 项目依赖仍由项目自己的
`Cargo.lock` 固定。OMP 已改由 Home Manager 从 `packages/oh-my-pi.nix` 安装（该文件固定上游版本
和哈希），uv 直接使用系统 nixpkgs。Codex 的实际修订由 Nix 记录在用户
profile generation 中。两条安装命令都由 wallyhao 手动执行。项目需要
特定运行时时可以在自己的 devShell 中声明，Python 和 JS 依赖仍用项目锁文件。

## 从旧 profile 迁移

先部署包含日常应用的新系统，登录后运行一次 `just apps`。脚本先构建所有
声明的开发工具，再移除 Yggdrasil 或旧 Hearth 软件 flake 中已迁出的条目；
OMP 与 uv 已移交 Home Manager，下一次 `just apps` 会把它们从 profile 移除。
手动安装的其他软件保留。旧仓库目录名仍需按部署文档保留兼容链接。
应用配置及个人数据沿用原目录。

`just apps` 中的 history 和 rollback 针对整个用户 profile，包括 Codex。
回退旧系统时可选择相应的旧 profile generation。系统和 Home Manager
不会代为安装 profile。

离线安装先复制 `software-build` 的实际输出。仅在核对实际构建结果后更新
`bootstrap/packages` 以及 `bootstrap/fingerprint`。旧 bundle 识别数据保存在
`bootstrap/legacy-workstations.json`。
