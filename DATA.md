# 数据说明

本仓库的代码以 MIT 许可发布，见 [LICENSE](LICENSE)。

以下内容**不属于** MIT 许可的授权范围：

- **`assets/data/words.json`**：7820 个词条、音标、释义、例句、近义 / 反义与 emoji 映射。
  词条整理自 [kajweb/dict](https://github.com/kajweb/dict)（其 README 说明内容抓取自一款背单词 App）
  的四级 / 六级 / 考研词书，以及 PEP 小学英语、中考必备词汇、高中英语词汇词书，
  上游仓库没有声明许可证，版权归原权利人。本项目仅用于个人学习、研究；
  商用或再分发前请自行确认授权。如权利人认为使用不当，会将其移除。
- **`assets/data/vectors.bin`**：由中文向量模型 bge-small-zh-v1.5（BAAI，经 Xenova 的 int8 ONNX
  版本）离线导出的静态向量表，模型许可遵循其原仓库，导出脚本见 `tools/export_vectors.py`。
- **`assets/data/example_bold.json`**：中文例句里要加粗的目标词片段，由
  `tools/build_example_bold.py` 结合 words.json、WordNet/COW 与 jieba 分词生成；
  随 words.json 属同一数据部分。
- **近义 / 反义关系**：由 WordNet 3.0（© 2006 Princeton University，WordNet License）与
  中文 Open Wordnet（COW）派生，派生结果同样受原数据集许可约束。
- **`assets/audio/word/*.mp3`**：用 edge-tts（Microsoft Edge 在线语音）生成的 30 个单词发音。

`lib/`、`test/`、`tools/`、`assets/images/`（由 `tools/gen_images.py` 生成）及各构建配置为本项目原创代码。
