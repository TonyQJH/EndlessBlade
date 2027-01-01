# 三端调试构建

这里只做 **Debug 导出和验包**。没有发布签名、设备安装、商店上传或 Release 步骤。默认 Android APK 未签名；可用 `--installable-apk` 另外生成一次性测试证书签名的可安装副本。导出成功、桌面启动成功、真机试玩通过是三项不同的验收。

## 本地复跑

在仓库根目录用 Python 3.9+（仅标准库）执行。固定使用 [Godot 4.8 stable 标准版及同版模板](https://godotengine.org/download/archive/4.8-stable/)；`godot --version` 应为 `4.8.stable.official.6b1d9928d`。`--templates` 可传官方 `.tpz` 文件或解压后包含 `version.txt` 的 `4.8.stable` 目录，不需要安装到全局。编辑器不在 PATH 时加 `--godot /path/to/godot`。

```sh
TEMPLATES="$HOME/Library/Application Support/Godot/export_templates/4.8.stable"
python3 tools/export_debug.py android --templates "$TEMPLATES" --installable-apk
python3 tools/export_debug.py macos --templates "$TEMPLATES" --smoke metal
python3 tools/export_debug.py windows --templates "$TEMPLATES"
```

在 Mac 上可以一次完成三端构建。`--out` 指定产物父目录，每次新建 `run-*`，不会覆盖上一轮。只以退出码为零且末尾写出 `SHA256SUMS` 的那轮为准；失败时也可能留下文件。

```sh
python3 tools/export_debug.py all --templates "$TEMPLATES" \
  --android-sdk "$HOME/Library/Android/sdk" \
  --java-home "/Applications/Android Studio.app/Contents/jbr/Contents/Home" \
  --installable-apk --smoke metal --out /private/tmp/eb-builds
```

- **Android**：用 macOS 或 Linux 构建。需要完整 JDK（本地使用 Android Studio 自带 JDK 21）、Android SDK Platform 36、Build-Tools 36.0.0、Platform-Tools、`cmdline-tools/latest`（含 `apkanalyzer`）。默认读取 `JAVA_HOME` 和 `ANDROID_HOME` / `ANDROID_SDK_ROOT`，也可像上面一样显式传路径。缺包时由 SDK 所有者自行安装；脚本不改 SDK、不接受许可、不调用设备安装命令。用官方预编译模板，不走 Gradle、NDK 或 AAB。
- **macOS**：在 Mac 上导出，`lipo` 来自 Apple Command Line Tools，不需要完整 Xcode。`--smoke metal` 在单独的临时 HOME 静音启动打包后的程序，核对默认驱动日志为 `Metal … - Forward Mobile`。调试探针 `-- --verify-title` 在 8 帧后检查标题、相机和菜单输入归属，发送正常关窗通知，等声音释放再退出。缺少就绪标记、脚本错误或退出泄漏均判失败。不要直接双击来做隔离测试。单独强制 `--rendering-driver metal` 在 4.8 会变为 Forward+，不能验证项目默认路径。
- **Windows**：可在上述三种宿主上导出 x64 包；Windows 原生验启动时用 `--smoke headless`。若手动指定 Windows 编辑器，传官方 `*_console.exe` 并保留同目录的主程序。Mac 跨导出只验文件，不代表在 Windows 启动过。

没有本地模板时，可把 `--templates ...` 换成 `--fetch-official`。此选项会联网下载对应宿主的官方编辑器和完整模板包（模板约 1.35 GB），核对编辑器及所用模板文件的 SHA-256，仅在临时目录解包。支持 Linux x64、Apple Silicon、Windows x64；不会下载 Android SDK。已有可信本地工具时优先离线复跑。

## 产物和检查

默认目录为 `build/debug/run-*/`。脚本只用 `--export-debug`，按 `project.godot` 的入口、版本和 Mobile 渲染设置导出，不写回工作树的导入缓存。日志打印构建输入摘要；`SHA256SUMS` 记录各文件的实际摘要，用于核对拷贝，不承诺不同系统和时间生成的二进制逐字节相同。

- `android/EndlessBlade-debug-unsigned.apk`：`org.endlessblade.game.debug`，仅 arm64-v8a，横屏、Vulkan 可选、GLES3 后备，只申请震动权限。核对 APK 清单、ABI、ZIP CRC、16 KiB 原生库对齐和未签名状态。Godot 4.8 即使设 `package/signed=false` 也会检查调试密钥库配置，编辑器可在临时 HOME 自动生成临时库，随构建目录清理；不用个人密钥。`apksigner verify` 的预期结果是缺少签名，不是签名验证通过。
- `android/EndlessBlade-debug.apk`：可选的本地测试副本。每次构建用 JDK 在临时目录新建独立测试身份，用 Android Build-Tools 签名并复验签名、对齐及内容；临时证书的私钥不入仓、不归档。不应上架或替代发行签名。**不同批次的测试包不能直接覆盖安装，卸载旧版可能丢失本地存档。** 请在专用测试设备上使用。没有备份时请保留旧包和存档。
- `macos/EndlessBlade.app`：核对包标识、arm64 + x86_64 和 PCK。禁用项目签名和公证；官方引擎可执行文件可能保留其上游签名，不等于应用已签名、公证或可公开分发。
- `windows/EndlessBlade.exe`：连同 `.console.exe`、`.pck` 及同目录依赖一起保留，不能只拷走主程序。验证两个 PE 的 x64 标记及 PCK 目录。项目默认使用 Vulkan，预设启用 D3D12 运行库导出选项；实际后端可用性需要在目标机分别验证。

工具只把 `src/`、运行资产、`.import` / `.uid`、两份模型后处理脚本及必要配置和授权说明复制到临时工程。`tools/import/{fit_gear,grip_pose}.gd` 是 GLB 导入依赖，不进成品。保留动态加载的模型、声音、纹理、字体及其许可和音频 JSON；对 APK/PCK 中的资源名与输入逐项核对。仓库的 `.godot/`、`docs/`（含截图与视频）、`tests/`、工具源码、报告及外部临时目录不打包。若新增资源类型、数据索引或导入脚本，需同步调整 `tools/export_debug.py` 和 `export_presets.cfg`。即使 Godot 返回 0，日志出现 `ERROR:` 或 `SCRIPT ERROR:` 也会判失败。

**Android 复查注意**：用 `apkanalyzer manifest print <APK>` 读取清单。旧版 `aapt dump badging` 对模板写入的字符串型 Vulkan `required` 字段会报类型错误。Build-Tools 36 的 `aapt2` 能解析，但提示未找到 `themed_icon.xml`。Godot 将其内容写入实际引用的 `res/mipmap-anydpi-v26/icon.xml`，仍应在真机核验启动图标及主题图标。

## GitHub Actions 与发布门槛

`build-android.yml`、`build-macos.yml`、`build-windows.yml` 只支持 `workflow_dispatch`，推送代码不会触发。由维护者确认可信提交已包含全部新增资源、导入配置和脚本后，再手动选择远端版本。三个任务只读检出，分别使用 Ubuntu、macOS、Windows 执行同一构建器；桌面端额外做无头启动。手动运行会归档该次调试包 5 天，公开仓库的产物可能公开可读。macOS 先用 `ditto` 封装以保留执行权限。工作流不使用个人签名、不保存密钥、不创建 Release。

发布前仍需独立完成游戏全量回归、开发者自行管理的签名与版本治理，以及真机验收。优先在授权 Android 设备上检查横屏安全区、多指手势、震动和音频、前后台及强杀后的存档、热机帧时间 P95/P99 和内存；桌面另测实际图形驱动、键鼠、窗口适配和存档。短时启动、静态验包及无头 CI 均不能替代这些检查。
