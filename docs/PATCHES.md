# Android / Termux 适配补丁说明

本包在官方 `@deepseek-ai/dsh@0.2.2-rc.5` 基础上做了 6 处修改，全部位于包内 `node_modules` 或 `lib`，不改变任何业务逻辑，只为让它在 Android（bionic libc、无 flock、硬链接受限）与 Firefox 上能正常工作。

## 1. 文件锁：Android 直接跳过

`node_modules/@deepseek-ai/node-addon-system/lib/flock.js`

```diff
 export async function tryLockExclusive(fd) {
+    if (process.platform === 'android') return;
     const errno = await new Promise((resolve) => {
```

原因：Android 上 `flock(2)` 不可用或被 SELinux 拒绝，原生绑定会抛错导致进程启动失败。单用户单实例场景下跳过无副作用。

## 2. 会话持久化：硬链接改为复制/改名

`node_modules/@deepseek-ai/dsh-session-persistence-jsonl/lib/index.js`
`node_modules/@deepseek-ai/dsh-session-persistence-jsonl/lib/worker.cjs`

```diff
-    await internals.fs.link(staged, currentPath);
+    await internals.fs.copyFile(staged, currentPath, 1);
```

并新增 `linkOrCopyAndroid()`：先尝试 `copyFile(..., COPYFILE_EXCL)`，遇到 `EACCES/EPERM/EOPNOTSUPP/ENOSYS/EXDEV` 时退化为同目录 `rename()`（原子），同时保留 `EEXIST` 语义。

**三处 `link()` 调用都要换**（少一处就会在特定路径上炸）：

| 文件:行 | 函数 | 触发时机 |
|---|---|---|
| `lib/index.js:2039` | `publishLog` 增量落盘 | 每轮会话增量写入 |
| `lib/index.js:3234` | `materializePosix` 首次落盘 | 新建会话写 `session.v4.jsonl.zstd` |
| `lib/worker.cjs:14047` | worker 侧全量落盘 | 压缩/重写日志时 |

原因：Android 的 `/data` 分区（F2FS + SELinux）上 `link(2)` 返回 `EACCES`。0.2.2-rc.5 初版包只改了前两处，新建会话时报
`EACCES: permission denied, link '…session.v4.jsonl.zstd.<hash>.tmp' -> '…session.v4.jsonl.zstd'`，本版已补齐第三处。

## 3. 权限档 UI：隐藏 workspace-write

`node_modules/@deepseek-ai/dsh-client-ui-permission-presets/lib/client.js`

删除 `PRESET_LABEL_KEYS` 与 `permissionGlyphs` 中 `["workspace-write", …]` 两处条目。

原因：该档位依赖 workspace 沙箱能力，在 Termux 下不可用，隐藏以避免用户误选。

## 4. 附件存储：祖先目录 fsync 容错 + 硬链接兜底（否则发不了图片）

`node_modules/@deepseek-ai/dsh-attachment-local/lib/index.js`

**① `syncDirectory()`**：`open(path, O_RDONLY)` 与 `sync()` 都可能 `EACCES/EPERM`（另含 `EINVAL/ENOTSUP`），这些情况跳过，不让整次写盘失败。

原因：`ensureDurableDirectory()` 会把父目录一路 fsync 到文件系统根，Termux 上走到 `/data/data` 时直接 `EACCES`。

**② 硬链接兜底**：`publishStagedObject()` 与 `publishImmutableAlias()` 原本用 `link(2)` 把临时文件发布为内容寻址对象，只把 `EEXIST` 当作可恢复竞态。新增：

```js
function isLinkUnsupported(error) {
  return error instanceof Error && "code" in error && (
    error.code === "EACCES" || error.code === "EPERM" ||
    error.code === "ENOTSUP" || error.code === "EXDEV" || error.code === "EMLINK");
}

async function copyDurable(source, target) {   // copy → fsync → rename，原子
  const temporary = `${target}.copy-${randomUUID()}`;
  let handle;
  try {
    await copyFile(source, temporary);
    handle = await open(temporary, "r");
    await handle.sync();
    await handle.close();
    handle = void 0;
    await rename(temporary, target);
  } catch (error) {
    if (handle !== void 0) await handle.close().catch(() => {});
    await unlink(temporary).catch(() => {});
    throw error;
  }
}
```

`link()` 抛 `EACCES/EPERM/ENOTSUP/EXDEV/EMLINK` 时改走 `copyDurable()`；`EEXIST` 仍按原逻辑校验摘要；其它错误照旧抛出。文件顶部 import 补 `copyFile`。

原因：Android 上 `link(2)` 返回 `EACCES`，图片/附件上传必然失败（`ATTACHMENT_WRITE_FAILED`）。实测：

```console
$ node -e "…link(a,b).catch(e=>console.log(e.code))"
EACCES
```

## 5. 原生模块本地编译

`node_modules/node-addon-require-builtin/build/Release/require_builtin.node`
`node_modules/node-addon-require-builtin/build/napi/napi-v9-android-arm64/`

原因：npm 上该包只有 darwin/linux/win32 预编译件，Android 需自行编译（arm64）。

## 6. Web 前端：Firefox 菜单定位垫片

`node_modules/@deepseek-ai/dsh-web-frontend/dist/assets/anchor-fallback.js`（新增）
`node_modules/@deepseek-ai/dsh-web-frontend/dist/index.html`（新增一行 `<script src="./assets/anchor-fallback.js"></script>`）

原因：`0.2.2-rc.5` 把菜单从「JS 测距」改成 CSS 锚点定位（`anchor-name` / `position-anchor` / `anchor()` / `position-try-fallbacks`）。Firefox 至今未实现这些属性，声明被丢弃后菜单退回静态位置——表现为**权限档子菜单跑到屏幕最顶上**。

垫片做特性检测（`CSS.supports('anchor-name: --x')`），**浏览器支持就立即 return，Chrome 完全不受影响**；不支持时读取应用本来就写在元素上的内联元数据（`position-anchor`、`anchor-name`、`data-anchor-side`、`data-anchor-align`、`data-submenu-layout`、`--dsh-submenu-parent`），用 `getBoundingClientRect()` 计算位置并写回 `left/top/right/bottom`，带上下/左右翻转、视口夹取、`max-height` 收敛，几何稳定后自动停掉 rAF 循环。

---

## 除补丁外的自包含化处理

- 删除 sourcemap（4479 个，约 131M）、`.d.ts`（约 165M）、测试夹具（约 141M）、各包 README（约 9M）。
- 删除 node-pty 的 darwin/win32/linux 预编译件与 conpty（只保留 `prebuilds/android-arm64`）。
- 清理 koffi 编译残渣（只保留 `build/koffi/android_arm64`）。
- 全树复查：0 个指向安装目录外的软链，0 处硬编码 `/data/data/com.termux` 路径。

## 已知限制

- 仅 arm64；x86_64 模拟器无法运行原生模块。
- 终端（node-pty）仅保留 android-arm64 预编译件，未在低版本 Android 上验证。
- 未包含 forge / liveshare / 推荐与动作卡等桌面端组件（移动端用不到），其余与官方包一致。
- Office 组件（`libreoffice-kit-wasm`，约 146M 的 wasm 引擎）随包提供；若只想省空间，可自行删除 `node_modules/@deepseek-ai/libreoffice-kit-wasm/assets/` 下的 `dsoffice.wasm` 与 `dsoffice.data`，代价是 Office 预览/转换不可用。
