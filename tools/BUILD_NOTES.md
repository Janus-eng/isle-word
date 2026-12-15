# 构建说明（本机环境）

本项目在 **Android 手机上的 Ubuntu 24.04 (proot, aarch64)** 里完成构建。
Flutter 官方不提供 Linux ARM64 主机的 SDK（`releases_linux.json` 里只有 `dart_sdk_arch: x64`），
因此这里用 x64 SDK + box64 模拟运行，产物是真实的 arm64 原生 APK。

## 产物

- `build/app/outputs/flutter-apk/app-release.apk`（约 17 MB，arm64-v8a，v2 签名）
- 已复制到 `/sdcard/Download/DSH-Go/安装包/IsleWord-0.1.0-arm64.apk`

## 本机构建的组成

| 组件 | 说明 |
| --- | --- |
| Flutter SDK | 3.50.3 stable，linux-x64 官方包 |
| 模拟层 | box64 0.4.3（Debian 包解出的 arm64 可执行） |
| x86_64 运行库 | `ubuntu-base-24.04.5-base-amd64` 解压到 `/root/fl/x64root` |
| 包装 | `dart` / `dartvm` / AOT `gen_snapshot` / `llvm-strip` / `aapt2` 均为调用 box64 的 shim |
| Android SDK | platform-36 + build-tools-36（`/opt/android-sdk`），NDK 28.2 由 Gradle 自动安装 |
| Gradle | 9.5.0（腾讯镜像），依赖走阿里云 maven 镜像 |

关键点：

1. **box64 dynarec 缺陷**：Dart 前端在默认 dynarec 下会偶发 `Null check operator` 崩溃；
   `BOX64_DYNAREC_BIGBLOCK=0` 可稳定通过。
2. **AOT**：`gen_snapshot` 在 dynarec 下 SIGSEGV；解释器模式 `BOX64_DYNAREC=0` 可以完成
   （30 词项目约 12 分钟/ABI），但在 Gradle 构建进程内仍会崩。最终流程是：
   先在构建外手动跑出 `app.so`，再用一个只做 `cp` 的 `gen_snapshot` shim 让 Flutter 继续打包
   （见 `tools/aot-bypass.md` 的说明）。
3. **aapt2**：AGP 下载的是 x86_64 aapt2，用 box64 包装后通过
   `android.aapt2FromMavenOverride` 指向 `aapt2-shim/aapt2`。
   （为让公开仓库在正常电脑上可直接构建，`android/gradle.properties` 里这一行默认注释掉，
   本机构建前要取消注释。）
4. **strip**：NDK 的 `llvm-strip` 也是 x86_64，包装后 AOT 库从 169 MB 降到 11 MB，
   APK 从 177 MB 降到 17 MB。

## 在正常电脑上构建

```bash
flutter pub get
flutter test
flutter build apk --release --split-per-abi
```

本项目源码不依赖任何上述 shim；shim 只存在于本机 Flutter SDK 缓存里。
