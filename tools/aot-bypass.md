# 本机 AOT 旁路（仅说明用途）

Flutter 的 AOT 编译器 `gen_snapshot` 是 x86_64 二进制。在本机（aarch64 proot）里：

- 默认 box64 dynarec：编译到一半 SIGSEGV；
- `BOX64_DYNAREC=0`（纯解释器）：单进程手动执行可以完成，30 词项目约 12 分钟；
- 但放进 Gradle 构建进程里仍会 SIGSEGV（构建时有并行任务与额外内存压力）。

因此最终采用"先手动生成、再让构建旁路"的方式：

```bash
# 1) 用 Flutter 正常构建一次 debug（会生成 app.dill），或直接触发一次 release 让它生成 app.dill
# 2) 手动用解释器模式生成 app.so（参数来自构建日志）
BOX64_DYNAREC=0 /opt/box64-new/usr/bin/box64 \
  <engine>/android-arm64-release/linux-x64/gen_snapshot.real \
  --deterministic --snapshot_kind=app-aot-elf \
  --elf=/tmp/manual-app.so \
  <project>/.dart_tool/flutter_build/<hash>/app.dill

# 3) 用只做 cp 的 gen_snapshot shim 让 Flutter 继续打包
#    （shim 内容见 tools/BUILD_NOTES.md；产物与 app.dill 必须来自同一次构建）
```

产物必须是同一次 `app.dill` 编译出来的，换了源码要重新生成。

正常电脑上不需要这些：直接 `flutter build apk` 即可。
