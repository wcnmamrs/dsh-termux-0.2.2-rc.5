# DSH Termux 自包含版 · 0.2.2-rc.5

> Unofficial, self-contained Termux/Android build of [DSH](https://github.com/deepseek-ai/dsh) `0.2.2-rc.5`.
> No symlinks, no external paths, arm64 only. Unpack and run.

基于 DeepSeek 官方 `@deepseek-ai/dsh@0.2.2-rc.5` 的 Termux 重打包版本，带 Android 适配补丁，**完全自包含**：依赖全部内联在包内，没有任何指向安装目录之外的软链，也没有硬编码的机器路径。解压即可用，不需要 `npm install`。

---

## 特性

- **自包含**：0 个外部软链、0 处硬编码绝对路径，整棵树可放在任意目录
- **已打 Android 补丁**：文件锁、会话硬链接、附件写盘、权限档 UI、Firefox 菜单定位（见 [docs/PATCHES.md](docs/PATCHES.md)）
- **已裁剪**：1189M → 708M（去掉 sourcemap、类型声明、测试夹具、各包 README、非 Android 预编译件）
- **Office 组件齐备**：`libreoffice-kit-wasm`（xlsx/docx/pptx/pdf 渲染与转换）随包提供，首次调用才解压
- **离线可启动**：首次运行自动建 profile，不联网也能起 Web UI（装插件才需要网络）
- **无第三方插件**：干净官方默认 profile

## 环境要求

| 项 | 要求 |
|---|---|
| 系统 | Termux（F-Droid / GitHub 版均可） |
| 架构 | **aarch64 / arm64-v8a**（x86_64 模拟器不支持） |
| Node.js | **>= 24.9.0**（`pkg install nodejs`） |
| 磁盘 | 约 780 MB（解包后 708 MB，压缩包另计） |
| 其他 | `curl`、`tar`、`zstd` |

原生模块（`require_builtin.node`、`koffi`、`node-pty`）只有 Android arm64 版本，这是架构限制。

## 安装

一条命令（自动下载、校验、安装，并自动修复不完整安装）：

```sh
pkg install -y nodejs curl zstd
curl -fsSL https://raw.githubusercontent.com/wcnmamrs/dsh-termux-0.2.2-rc.5/main/install.sh | sh
```

下载缓慢时可先取得脚本再执行，脚本会依次尝试多个加速源：

```sh
curl -fsSL -o install.sh https://raw.githubusercontent.com/wcnmamrs/dsh-termux-0.2.2-rc.5/main/install.sh
sh install.sh
```

脚本行为：

- 检测已安装且完整时直接退出，不重复下载
- 检测到不完整安装时自动清理重装
- 强制重装：`sh install.sh --force`
- 已下载的包会校验 SHA-256 后复用，中断后再次执行可续传

手动安装：

```sh
curl -fL -O https://github.com/wcnmamrs/dsh-termux-0.2.2-rc.5/releases/download/v0.2.2-rc.5/dsh-portable.tar.zst
tar --zstd -xf dsh-portable.tar.zst               # 解出 dsh-portable/dsh/
curl -fsSL -o dsh-portable/install.sh \
  https://raw.githubusercontent.com/wcnmamrs/dsh-termux-0.2.2-rc.5/main/install.sh
sh dsh-portable/install.sh                        # 检测到同目录 dsh/ 时直接用本地文件
```

安装位置：`$PREFIX/lib/node_modules/dsh-portable`，并在 `$PREFIX/bin/dsh` 建立命令链接。

校验：安装脚本会从 [`SHA256SUMS`](SHA256SUMS) 取得官方校验值并与下载包比对，不匹配则丢弃重下。手动安装时可执行 `sha256sum dsh-portable.tar.zst` 与该文件对照。

## 首次运行

```sh
dsh web
```

终端会打印形如 `http://127.0.0.1:3080/?token=...` 的地址，用手机浏览器打开，在设置里填入 DeepSeek API Key 即可。

也可以用环境变量（适合脚本 / 无 UI 场景）：

```sh
export DEEPSEEK_API_KEY=sk-xxxxxxxx
export DEEPSEEK_BASE_URL=https://api.deepseek.com   # 可选，自建网关时改这里
dsh web --port 3080 --no-open
```

配置与会话都保存在 `~/.dsh/` 下，升级或重装不影响。

## 常用命令

```sh
dsh --version                      # 0.2.2-rc.5
dsh web                            # 启动 Web UI（默认 3080）
dsh web --port 8080 --no-open      # 指定端口、不自动开浏览器
dsh web --host 127.0.0.1           # 绑定地址
dsh plugin --profile web add <包名> # 装插件（需要 pnpm）
```

装插件前需要：`pkg install -y pnpm`。

## 与官方 0.2.2-rc.5 的差异

| 方面 | 官方 | 本包 |
|---|---|---|
| 依赖形式 | 声明 90 个依赖，联网 `npm install` 拉取闭包 | 完整 `node_modules` 内联，离线可用 |
| 包体 | 需联网安装 | 708M（解包后） |
| Android 补丁 | 无 | 6 项（见 docs/PATCHES.md） |
| 非 Android 预编译件 | 有 | 已剔除 |
| 第三方插件 | 无 | 无 |

核心功能（Agent、Web UI、ACP、Bash、文件工具、会话、子代理、目标、定时任务、Office 文档处理等）与官方一致。

## 从 0.2.2-rc.1 升级到 0.2.2-rc.5

`0.2.2-rc.5` 相对 `rc.1` 的变化（对本包有影响的）：

- 新增 30 个包：forge / liveshare 系、推荐与动作卡、`libreoffice-kit-wasm`（Office）、`dsh-agent-team`、ripgrep 等
- 菜单定位改为 CSS 锚点定位：**Firefox 不支持该特性**，本包内置 `anchor-fallback` 垫片兜底（Chrome 下自动不生效）
- 附件写盘改用硬链接发布：Android 上 `link(2)` 返回 `EACCES`，本包改为 copy+fsync+rename（否则发图片/附件失败）

重装直接跑安装脚本即可，`~/.dsh` 里的配置与会话会被保留。

## 卸载

```sh
rm -rf $PREFIX/lib/node_modules/dsh-portable
rm -f  $PREFIX/bin/dsh
rm -rf ~/.dsh        # 可选：连同配置和会话一起删除
```

## 许可

上游 DSH 为 MIT 许可，版权归 DeepSeek（`LICENSE`）。本仓库仅为 Termux/Android 适配的重打包，**非官方发布**，与 DeepSeek 无隶属关系。使用前请遵守上游许可与 DeepSeek 服务条款。
