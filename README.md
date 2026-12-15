# 孤岛单词 · IsleWord

> **断网也能背，遮住也能想。**

完全离线的安卓背单词 App：7820 个小学 / 初中 / 高中 / 四级 / 六级 / 考研词，无网络权限、无账号、无云端同步。

**下载 APK**：<https://github.com/Janus-eng/isle-word/releases/latest>
（`arm64-v8a`，约 20 MB）

## 功能

- **新学**：emoji 配图（977 个具象词）或首字母色块，释义按词性分组，可读例句。
- **主动回忆**：只给英文和音标，手写中文释义；可点「例句提示」看英文例句，用过提示只记模糊掌握。
- **中写英**：给中文写英文，按编辑距离判分（完全相同或差一两个字母的近拼）；先给中文例句提示（目标释义在句子里加粗），再点才露首字母。
- **判分**：释义 / 近义 / 反义规则优先，未命中用本地 int8 词向量（12143 条短语 × 256 维）兜底；
  设置页有严格 / 中等 / 宽容三档。
- **分表**：首页切换 全部 / 四级 / 六级 / 考研 / 小学 / 初中 / 高中，进度、新学与回忆队列跟随词表。
- **小学到高中词表**：新增 754 个学段词（含 110 个短语）；小学 819、初中 1418、高中 3665 词，
  已存在的词也打上了学段标签。
- **词库页**：搜索英文、音标、中文释义；列表行显示 emoji、词性与释义。
- **错词本**，以及系统 TTS 发音（没有系统英文语音包时使用内置 30 词离线发音）。

## 离线与隐私

App 的 `AndroidManifest.xml` 没有 `INTERNET` 权限。词库、向量表、判分、学习进度和错词本都在本机：
SQLite 约 2.5 MB，安装后用户数据约 3 MB。设置页的「本地数据」会显示数据库大小、各表行数和
超过 1 MB 的文件。

## 数据

- 词库由 [kajweb/dict](https://github.com/kajweb/dict) 的四级 / 六级 / 考研词书，以及 PEP 小学英语、
  中考必备词汇、高中英语词汇词书整理，合并去重 7820 词。
- 近义 / 反义：离线 WordNet 3.0 与中文 Open Wordnet，脚本在 `tools/`。
- 判分阈值在 `assets/config/thresholds.json`，可自行调整。

词库等数据不适用 MIT 许可，见 [DATA.md](DATA.md)。

## 目录

```
lib/
├── main.dart
├── data/{db,models}.dart          # SQLite 与种子词库
├── screens/                       # 首页 / 新学 / 主动回忆 / 词库 / 错词本 / 设置
└── services/                      # 判分、向量表、TTS、设置、emoji 字号
assets/
├── data/words.json                # 7820 词条
├── data/vectors.bin               # 12143 × 256 维 int8 向量
├── config/thresholds.json
├── images/                        # 少量重点词插画
└── audio/word/                    # 30 词离线发音
tools/                             # 数据整理脚本与本机构建说明
test/                              # 判分与阈值测试
```

## 构建

正常电脑（Flutter SDK）：

```bash
flutter pub get
flutter test
flutter build apk --release --split-per-abi
```

本机是在 Android 手机上的 Ubuntu（proot aarch64）里用 x64 Flutter SDK + box64 构建的，
流程与 shim 见 `tools/BUILD_NOTES.md` 和 `tools/aot-bypass.md`；正常电脑不需要这些。

首次启动会把 7820 个词灌进 SQLite，需要几秒。
