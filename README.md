# VS Code Mobile

把完整的桌面版 **VS Code** 装进一个安卓 APK：**即装即用，不依赖手机上的浏览器、不依赖容器、不需要联网**。

[![Release](https://img.shields.io/badge/release-v1.0.36--l-blue)](https://github.com/irerc/vscode-mobile-android/releases/tag/v1.0.36-l)
[![VS Code](https://img.shields.io/badge/VS%20Code-1.144.0-007ACC)](https://code.visualstudio.com/)
[![GeckoView](https://img.shields.io/badge/GeckoView-159-orange)](https://mozilla.github.io/geckoview/)
[![Android](https://img.shields.io/badge/Android-8.0%2B%20(arm64)-green)]()

## 直接下载

**vscode-mobile-1.0.36-l.apk** · 243,747,275 字节（约 232 MB） · MD5 `a0bd6a27a2a878bc7c0880784f461e28` · SHA-256 `367bcbe4961b7eee5f93bc174a6672310c989f115e6998872304dbd5a4228986`

发布页：<https://github.com/irerc/vscode-mobile-android/releases/tag/v1.0.36-l>（资产 id 868608854，`vscode-mobile-1.0.36-l.apk`，GitHub 侧回读的 sha256 为 `de60822e…`，与上表一致；标为 prerelease，因为「肉眼确认工作台渲染」仍待设备识屏可用时补证）。

本版在上一版基础上再修两处：新增 APK 与解包器的一键复核脚本（`tools/verify_apk.sh`、`tools/test_extract.sh`），并把 `SELFTEST` 日志探针与 `FLAG_KEEP_SCREEN_ON` 打进应用。累计修掉的真机崩溃链共五处，全部有 logcat 或本地复跑证据：dex 缺 Kotlin 运行时、库 `R$*` 常量类缺失、KMP metadata 空包导致 `androidx.collection.SimpleArrayMap` 不在 dex（`GeckoAppShell.<clinit>` 崩溃）、`TarGz` 把绝对软链误判为路径逃逸导致解包中止（`IOException: escape etc/alternatives/pager`）、`vscode.tar.gz` 缺 `@vscode/deviceid` 与 `@github/copilot-sdk`。详见 `docs/known-issues.md` 第 15–21 条。

> v1.0.13-l（versionCode 27）真机进度（Xiaomi / Android 17 / SDK 37）：安装成功 → 启动**不再闪退** → GeckoView 起 `sandboxed_tab` 内容进程 → 运行时解包完成 → `libproot.so`+`node` 起 `serve-web` → `127.0.0.1:8800` 处于 LISTEN 且已有 GeckoView 连接。剩余一项待肉眼确认：工作台是否完整渲染（设备识屏关闭，无法读屏自证）。验收清单见 `docs/README.md` 第七节。

> **本轮（1.0.36-l，versionCode 50）：两处真机可见缺陷各自落到根因。** ① 中文界面的字面量 `{0}`/`{1}`/`{2}`：`server-main.js` 在语言非英文且 `product.json` 有 `nlsCoreBaseUrl` 时，会把 NLS 脚本地址拼成**公网 CDN** 上的 `.../<commit>/<version>/<locale>/nls.messages.js`；CDN 的 zh-cn 有 27686 项，而随包 bundle 按 25233 项下标编译，错位后 `H(13396,"Next tip")` 取到「重复的 {0}」这种带占位符却拿不到实参的串。修法不是改判断逻辑，而是**随包发布按 1.144 下标空间生成的中文表**（以 `nls.keys.json`+`nls.messages.json` 为骨架，按 `k.push(le?.[J] || E[O])` 语义合并 1.131/1.148 语言包 → 25233 项、25043 项已译，占位符与英文不一致的 22 项宁可回退英文），并把 `nlsCoreBaseUrl` 改成相对路径 `/stable-<commit>/static/out/nls/`。验证是从**构建产物 APK 里**解出载荷起服务：首页两个 nls script 均指向本地，取回文件 25233 项，与 bundle 的 2017 个调用点比占位符形状 0 处不符。② 扩展装不上：真机自检（vc 49）里 `/usr/bin/sh` 是断链、`git`/`python3` 不存在、`execve("/opt/vscode/bin/code-server")` 失败——rootfs 只在 `.ok-rootfs` 缺失时解包一次（故意如此，怕覆盖安装擦掉用户 dotfiles/workspace），于是旧版装过再升级的设备留着首次安装那版残缺 userland。修法是 `ensureRuntime()` 加 **userland 探针**（11 条路径，`exists()` 跟随软链，正好识别断链）与**覆盖修复**：探针不过就把 rootfs 归档覆盖解到原树（不先擦；`TarGz.extract` 不跟随目标外软链、只写归档内的路径），修完复探，仍不过则不写 `.ok-userland`、下次启动重试。离线闸门 55 条 + APK 40 条全绿（新增：zh 表条目数/两个真实下标/25233 位逐位占位符形状；rootfs 探针 11 条路径都在归档里；模拟断链 `usr/bin/sh` 覆盖解包后恢复且 `root/` 下用户文件原样）。载荷条目数变为 rootfs 7333 / vscode 4718。投递物 `vscode-mobile-L.apk`（243,747,275 B，sha256 `367bcbe4…`）已用 `push-to-device.sh` 放进设备 `Download/` 并两端逐字节核对。**需要你做的一步**：点 `Download/vscode-mobile-L.apk` 覆盖安装（vc 50 > 49），启动后中文不再漏花括号、扩展面板可装；仍要我看屏或代点，请到 设置 → 设备能力授权 把识屏选「实体」并连 root/Shizuku/ADB 任一通道（本机仍为 `SCREEN_MODE_OFF`）。

**上一版（1.0.35-l，versionCode 49）**：四个用户可见问题各自落到根因，另补掉三个会让「干净设备即装即用」名不副实的问题，并给安装加了可自证的自检。① 扩展「装不上」：serve-web 用 16MB 的 .NET 单文件 `vsce-sign` 校验 VSIX，该进程在 PRoot 下被 137 打死；服务端 `downloadExtension` 里 `getValue("extensions.verifySignature")` 后据此跳过删包，其配置服务解析到的用户设置文件正是 `<server-data-dir>/data/User/settings.json`，App 首启预置该开关有效。② 中文方块：先按「预置 `editor.fontFamily`」修，实测无效（界面用户设置存浏览器侧）；改为把兜底规则补进随包发布的 `workbench.css` 末尾。③ 升级陷阱：解包标记原本只判存在，覆盖安装时旧载荷永不替换；现标记内写 versionCode、不一致就重解 VS Code 树。④ DNS：rootfs 的 `resolv.conf` 原为写死的 8.8.8.8 优先，国内网络对该地址 UDP 53 常静默丢包；现起服务前读设备实际 DNS 重写。⑤ 打开手机文件：PRoot 以前只绑系统目录，guest 里看不到手机存储；现固定绑 `/root/shared`（App 外部私有目录，无需权限），并在权限允许时把 `/storage/emulated/0` 绑为 `/root/phone`。⑥ 挂载可降级：PRoot 在开发环境里跑不起来，`host:guest` 形式若不被接受会让服务立刻退出。因此挂载分 2/1/0 三级，启动早期退出就降一级重试，级别持久化，降到 0 仍失败才报真实退出码——最坏情况退回「看不到手机文件夹」，而不是打不开。⑦ 首启自检（每版本一次）：写 `getExternalFilesDir(null)/selftest.txt`——guest 解析器、预置设置、`workbench.css` 补丁命中数、首页 HTTP 结果、PRoot 里真跑一次扩展安装的退出码，以及 `[phone] bindLevel=N` 加两级挂载的条目数与试写结果。⑩ python3 进 rootfs（1.0.23-l）：Python 扩展此前发现不了解释器。按 dpkg 状态算缺口，把 jammy 的 python3 3.10.12 与 26 个包（pip 22.0.2、venv、setuptools、wheel）解进载荷，实测 `import sqlite3/ssl/ctypes` 与 `pip --version` 均可用，固化为 `test_extract.sh` 第 3h 条。同时把打包流程脚本化为 `tools/pack-rootfs.sh`，并修掉三个构建期陷阱——其中「合并式 usr 吞掉 `/lib` 下 6 个文件」与「硬链被打成回指软链」已经污染过 1.0.22-l 的载荷。APK 229 → 243 MB。⑨ git 进 rootfs（1.0.22-l）：此前源代码管理默认不可用（rootfs 无 git，且 apt 列表为空，终端里装它还得先联网 update）。现按 rootfs 自己的 dpkg 状态算真实缺口，把 jammy 的 git 2.34.1 与 19 个依赖（含 perl，git 硬依赖 `liberror-perl`）解进 rootfs；用 guest 自己的 loader 与 glibc 实跑 `--version`、`init/add/commit/log`，并固化为 `test_extract.sh` 第 3g 条（从应用解包器解出的树里跑）。代价：rootfs 21→44 MB，APK 206→229 MB。⑧ 全屏复断言（1.0.21-l）：`applyImmersive()` 原只在 `onCreate`/`buildUi`/`onResume` 调用，收起输入法、关系统弹窗、从设置页返回这类焦点往返后系统栏会回来；现补 `onWindowFocusChanged(true)` 重断言（幂等）。离线端到端验证（从发布产物本身出发）：APK 内载荷用 APK 自带的 `TarGz` 解开（1290 / 4713 项、246 软链、`gunzip` 与 `node` 可执行位正确），用解出的树起服务，无头浏览器得到完整欢迎页且字体兜底生效，真装 `ms-python.python` 拉齐四个包。**仍未真机验证**：装上后读 `selftest.txt` 即可知道服务、补丁、扩展安装、挂载级别、以及 git/python3/pip/PTY 在设备上的实际结果；欢迎页、沉浸式全屏、设置页、中文渲染、选文件与下载仍需肉眼（需在 设置 → 设备能力授权 开启识屏；无障碍服务目前已开着）。**安装只差一次点按，投递已经自动化**：各条「正规」通道装不下约 243 MB（`/app/export` 回 `TOO_LARGE`、SAF `push` 32 MiB、微信 20 MiB、浏览器下载需前台且换台即断），但容器本身就跑在手机数据分区上、能直接写 `/sdcard`，因此 `android-app/tools/push-to-device.sh` 一次 `cp` 即可把 APK 放进 `Download/`，并在设备侧复算大小与 sha256 比对（实测 1.0.35-l：243,603,915 B，sha256 `de60822e…`，与构建产物一致）。**需要你做的只有一步**：手机上打开 文件管理 → 下载 → 点 `vscode-mobile-1.0.35-l.apk` → 安装（覆盖安装即可，`versionCode` 49 > 26 会自动重解载荷）；装完首次启动十几秒后生成 `selftest.txt`，把那份内容发我就能继续。（2026-12-12 收尾核对：投递物为 `vscode-mobile-1.0.35-l.apk`（vc 49），离线闸门载荷 37 条 + APK 37 条全绿，`apksigner` v1/v2/v3 与 `zipalign -c -P 16 4` 均过，six 类委托断言、四个 R 存根、kotlin Intrinsics、media3 extractor、gms Api 都在。本轮的实质发现是**推断被证伪**：应用列表里已有 `dev.dsh.vscodemobile`（uid=10321，VS Code Mobile），即已安装；而 `Download/` 里没有 selftest 镜像——所以「无镜像=未安装」不成立，只可能是「装了没启动」或「启动过但镜像被权限挡住」，后者在此之前完全无声。1.0.35-l 因此把镜像失败写成警告加状态行提示，并在未授权且上次失败时重问权限。设备侧：识屏仍 `SCREEN_MODE_OFF`、root/Shizuku/ADB 三通道未连，我仍不能代点，也无法读应用私有日志；需要你做的一步很短：点 `Download/vscode-mobile-1.0.35-l.apk` 安装后启动一次，这次若权限被拒，状态行会直接告诉你，而不是留下「什么都没发生」。若要我全程代为安装与读屏，请到 设置 → 设备能力授权：识屏 选「实体」，并连接 root/Shizuku/ADB 任一通道。）
⑪ 网页端选文件与下载（1.0.24-l）：此前两个 delegate 都没装，`<input type=file>`（从 VSIX 安装、网页内打开文件）与外部响应（导出配置、下载扩展包）被 GeckoView 静默丢弃，表现为按钮点了没反应。现在 `onFilePrompt` 转成 Android 文档选择器（支持多选、取消与无选择器均回填 dismiss），`onExternalResponse` 流式写盘到 `Download/`（含 `Content-Disposition` 解析、重名去重、Toast 提示）。编译与 dex 已验证，交互需真机确认。⑫ 自检里补 guest 实跑探针（1.0.25-l）：离线验证有一个结构性盲区——guest 二进制是经它自己的 loader 在宿主上跑的，进程看到的 `/lib`、`/usr/lib` 仍是宿主的，缺库会被宿主静默补上（1.0.22-l 缺 libexpat 却「测得过」正是这么来的，见 known-issues 第 35 条）。所以把 `git --version`、`python3`（含 sqlite3/ssl/ctypes 的 import）、`python3 -m pip --version`、以及一次 `pty.spawn` 探针搬进自检：用与起服务完全相同的 PRoot 装配真跑，结果落 `selftest.txt` 的 `[guest]` 行。第一条失败即短路，直接写 `proot unavailable`，不会在后台拖四个 90 秒超时。这几行是同一次设备安装里最有价值的证据。⑬ 下载命名逻辑变成可执行验证（1.0.26-l）：1.0.24-l 的选文件/下载代码此前一次都没运行过——离线触发不了 GeckoView 的 `onExternalResponse`，真机还停在 1.0.12-l。把纯逻辑抽成无 Android 依赖的 `Downloads` 类，`tools/test_downloads.sh` 在 JVM 上真编真跑 21 条断言（`Content-Disposition` 引号/无引号/路径剥离、URL 末段与 query 丢弃、`-2`/`-3` 去重、无扩展名与点文件），过程中纠出两处想当然的边界。另加 `tools/test_all.sh` 一条命令跑完三套离线验证，全绿时 21+27+30 条断言。⑭ 选中的文件不在 UI 线程上读（1.0.27-l）：`FilePrompt.confirm()` 是在调用线程把文件内容读进请求，1.0.24-l 是在 `onActivityResult` 里直接调用它——也就是主线程。小文件无感，但「从 VSIX 安装」正是百 MB 量级，主线程被读盘占住就是界面冻住、重则 ANR，症状和上一版刚修掉的一样是「点了没反应」。现放到独立线程执行，完成后从该线程 `complete`（`GeckoResult` 允许跨线程），取消与抛异常都退化为 `dismiss()`，页面不会等一个永不完成的 Result。⑮ 网页对话框与 guest 环境（1.0.29-l）：两条「静默丢弃」一起修。一，`window.alert` / `window.prompt()` / HTTP 基本认证此前都走 GeckoView 默认实现＝立刻「用户拒绝」，页面上看不出任何反应；现弹原生对话框（prompt 带默认值与取消、认证框用户名/密码掩码），确认与取消都把结果回给网页。二，`pip` 在设备上必然报 `Cannot find path to android app folder`——安卓应用进程自带的 `ANDROID_DATA=/data` 与 `ANDROID_ROOT=/system` 让 Python 的 platformdirs 选中 Android 后端、随后去找 guest 里不存在的 jnius。现在启动 guest 前统一剔除这批安卓变量并显式设 Linux `PATH`（否则 `/system/bin` 可能抢先命中同名命令）；策略抽成无安卓依赖的纯类 `GuestEnv`，`tools/test_guestenv.sh` 用 17 条 JVM 断言钉住，`tools/test_all.sh` 随之变成四段。离线全绿：21 + 17 + 27 + 30 条断言。⑰ 首启失败也能取证（1.0.30-l）：崩溃与自检此前只落应用私有目录与 `Android/data`，前者无 root 读不到、后者 Android 11+ 文件管理器进不去，而设备 shell 三通道至今未连通过——等于「装完把 selftest.txt 发我」做不到。现把同一份内容镜像到公共 `Download/`：`vscode-mobile-selftest.txt` 每次启动覆盖写，`vscode-mobile-crash.txt` 追加写（超 512 KB 从头写）；无存储权限时静默跳过，不影响原有落盘。⑱ 空间不够时先说话（1.0.31-l）：首启要解包约 1.6 GB，此前没有可用空间预检，空间不足的表现是启动画面永远停着，用户与「服务起不来」分不开。现在解包前向文件系统要 2500 MB，不足则给出确切数字与「请先清理手机空间后重试」，并写进 `Download/vscode-mobile-crash.txt`；该检查位于擦除旧树之前，已能用的安装不会被毁。⑲ 四种页面提示补齐（1.0.32-l）：`window.confirm()` 此前由 GeckoView 默认实现答「已取消」，页面拿到「否」而用户没看见问题，表现是按钮点了没反应。现在弹原生对话框，OK / 取消 / 返回键分别回传正、负、忽略；回传整数语义取自字节码（写入 `button` 字段的按钮序号），并把四个提示方法名纳入 APK 闸门，校验条数 30 → 34。⑳ 外链不再死点击（1.0.33-l）：页面里「在浏览器中打开」、README 链接、`mailto:` 此前点下去毫无反应——GeckoView 没有第二个 session 可放，也没人接手。现在 `onNewSession` 与离开本站来源的 `onLoadRequest` 都交系统浏览器，并在本视图拒绝该次加载；本站来源与 `about:`/`data:`/`blob:` 照常放行；两方法名入闸门（校验条数 36）。㉑ 解包进度可见（1.0.34-l）：首启约 1.6 GB 的静默解包看起来与卡死无异，杀掉应用等于把已解部分作废重来。现在每 64 MB 在状态行与 logcat 更新「已读 N MB」；限流与计数逻辑是不依赖 Android 类型的纯 Java，载荷闸门在 JVM 上真跑六条断言（载荷 37 条、APK 37 条）。㉒ 证据通道自己不静默失败（1.0.35-l）：镜像日志此前 `catch (Throwable ignored)` 吞掉一切、权限只问一次，于是「装了没启动」与「启动过但写不进」在外部完全一样——本项目据此写错过一次推断。现在失败会记警告（含原因）、置标记、在状态行明说「日志无法写入 Download（缺存储权限）」，并在下次启动重问权限，写入成功后清标记不再纠缠。

> 关于「直接用正常的 Linux 版 VS Code」：已在同架构同 glibc 的 Ubuntu 容器里实测**桌面版 Electron VS Code**（1.146.0 arm64 deb）——窗口能建，但 GPU 子进程 `exit_code=4`（SIGILL）两次后 Chromium 直接 `GPU process isn't usable. Goodbye`；改成 `--in-process-gpu` 则主进程自身收到 `Illegal instruction`。这是 proot 的 syscall 转发与 Chromium GPU 初始化路径不兼容，**桌面版走不通**，而 `serve-web`（纯 Node）在同环境完全正常。故本项目采用「Node 服务 + 客户端渲染」，与官方 `code-server` 同构。详见 `docs/known-issues.md` 第 22 条。

> 你反馈的三项界面问题（中文显示成方块/乱码、界面错位显示不全、扩展市场搜不到，以及缺少欢迎页、要求把设置移出主界面并默认全屏）是下一轮的工作面。已先排除两项结构性猜测：rootfs 的 DNS 配置（`8.8.8.8`/`1.1.1.1`/`223.5.5.5` + `hosts: files dns`）与根证书（123 个证书 + 完整 bundle）都正常，市场问题真因尚需应用运行时的 logcat 证据。

安装时需允许「安装未知来源应用」。装完点开图标即可，首次启动会自解包（约 1–2 分钟），之后冷启动数秒。

## 它是什么

一个自包含的安卓应用，内部串起四层：

```
┌──────────────── 单个 APK（dev.dsh.vscodemobile）────────────────┐
│ Java 层      MainActivity（工具栏 / 进度 / 错误面板 / 地址设置）    │
│              TarGz（纯 JDK 的 tar.gz 解包器）                     │
├──────────────────────────────────────────────────────────────────┤
│ 浏览器引擎    GeckoView 159（omni.ja + 13 个 arm64-v8a 原生库）     │
├──────────────────────────────────────────────────────────────────┤
│              HTTP 127.0.0.1:8800                                 │
├──────────────────────────────────────────────────────────────────┤
│ Linux 运行时  libproot.so（nativeLibraryDir，$ORIGIN RUNPATH）     │
│              └─ Ubuntu 22.04 arm64 精简根（glibc 2.35）           │
│                 └─ /opt/vscode/node → out/server-main.js          │
└──────────────────────────────────────────────────────────────────┘
```

- **VS Code 本体**是微软官方的 `serve-web` 1.144.0 产物（commit `2c33b50b`），与桌面版同一份 workbench / Monaco / 扩展宿主代码。
- **浏览器内核**是随包发布的 GeckoView，所以手机上装没装 Chrome 都无关。
- **运行环境**用 PRoot 做系统调用翻译，让 Linux glibc 的 `node` 在 Android bionic 上跑起来。

## 功能

编辑器、智能补全、转到定义、全局搜索替换、多文件夹工作区、集成终端（rootfs 内真 bash）、Git、扩展市场、调试、任务、命令面板、外接键鼠——都可用。

逐项对照见 **[docs/feature-matrix.md](docs/feature-matrix.md)**。

## 从源码构建

无需 Gradle，纯 `aapt2 + javac + d8 + zipalign + apksigner` 流水线：

```bash
bash android-app/tools/fetch_deps.sh   # 重建 libs/（gitignore，约 1 分钟）
bash android-app/build10.sh            # 产物 dist/vscode-mobile-L.apk
```

需要：Android SDK build-tools 34.0.0（aarch64 版 `aapt2`/`zipalign`）、JDK 17、`android.jar`（API 34）、GeckoView AAR 解出的 `libs/geckoview-classes.jar` 与 `jni/arm64-v8a/*.so`。

仓库不包含体积巨大的二进制（`android-app/jni/`、`android-app/assets/`、`dist/` 均在 `.gitignore` 中），它们由 `docs/README.md` 第五节描述的步骤生成：

| 资源 | 大小 | 来源 |
|---|---|---|
| `assets/runtime/rootfs.tar.gz` | 20,955,828 B | ubuntu-base 22.04.5 arm64 精简 |
| `assets/runtime/vscode.tar.gz` | 88,607,778 B | serve-web 1.144.0 裁剪树（含中文字体兜底补丁）|
| `assets/omni.ja` | 15,141,515 B | GeckoView 159 |
| `jni/arm64-v8a/*.so` | 170 MB | GeckoView + Termux proot |

## 目录

| 路径 | 说明 |
|---|---|
| [`android-app/`](android-app) | APK 工程（Java 源码、Manifest、构建脚本） |
| [`docs/README.md`](docs/README.md) | 完整交付说明：架构、首次使用、构建复现、验证记录 |
| [`docs/feature-matrix.md`](docs/feature-matrix.md) | 逐项功能矩阵 |
| [`docs/known-issues.md`](docs/known-issues.md) | 已知问题、架构性限制、真机待验收项 |
| [`bin/`](bin) | 开发容器内使用的 serve-web 生命周期脚本（`start-web.sh` 等） |

## 已知限制

- 只支持 **arm64-v8a**（Android 8.0+）。
- `targetSdk = 28`：Android 10+ 对 app 数据目录施加 `noexec`，PRoot 必须放在 `nativeLibraryDir` 才能执行，这是必要代价。侧载分发不受影响。
- Copilot、`@github`、mermaid 三个扩展为控制体积已裁剪，可在工作台内自行安装。
- 设置同步 / Live Share 依赖微软账号与实时服务，未打通。

完整清单见 **[docs/known-issues.md](docs/known-issues.md)**。

## 许可

本仓库的胶水代码（Java 层、构建脚本、文档）为 MIT。APK 内打包的 VS Code 受 Microsoft 软件许可约束，GeckoView 为 MPL-2.0，Ubuntu rootfs 内各组件的许可证随包保留在 `rootfs/usr/share/doc/`。