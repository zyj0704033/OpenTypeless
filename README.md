# OpenTypeless

Mac 上的语音输入工具：按住 Fn 说话，松开后整理好的文字出现在光标处。需要 Apple 芯片和 macOS 15 以上。

- 语音识别在本机完成，录音不上传、不保存。
- 可选用 DeepSeek 整理文字：去口头禅、处理改口、改错字、补标点、翻译。只发送识别出的文字。
- 三种识别模型可选：SenseVoice、Qwen3-ASR 0.6B、Qwen3-ASR 1.7B（用 GPU）。
- 支持个人词典、替换规则和本地历史记录，并能从历史里自动学习常用词，学错的可以删除。

## 安装

1. 在 [Releases](https://github.com/zyj0704033/OpenTypeless/releases) 下载 `OpenTypeless-x.y.z.zip`，解压后把应用拖进“应用程序”。
2. 应用没有经过 Apple 公证，先在终端运行一次：

   ```bash
   xattr -dr com.apple.quarantine /Applications/OpenTypeless.app
   ```

3. 打开应用，按设置窗口里的“准备工作”逐项完成。

升级时先退出，再替换“应用程序”里的旧版本。权限、设置和模型都会保留。

## 使用

| 操作 | 效果 |
| --- | --- |
| 按住 Fn 说话，松开 | 输入文字 |
| 轻点 Fn，说完再点一下 | 免按住说话，最长 10 分钟 |
| Esc | 取消 |

快捷键可以改成右 Option、右 Command 或右 Control。

数据保存在 `~/Library/Application Support/OpenTypeless`，API Key 保存在钥匙串。

## 开发

- `Sources/OpenTypelessCore`：与平台无关的逻辑，可在 Linux 上测试
- `Sources/SpeechEngine`：[sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx) 和 [llama.cpp](https://github.com/ggml-org/llama.cpp) 封装
- `Sources/OpenTypeless`：Mac 应用
- `Sources/otcli`：用 WAV 文件跑完整流程的命令行工具

```bash
scripts/fetch-sherpa.sh && scripts/fetch-llama.sh && swift test   # 测试
scripts/build-app.sh                    # 打包到 dist/
```

Linux 上需要用 `SHERPA_LIB`、`LLAMA_LIB` 指向两个引擎的 Linux 动态库目录。
推送 `v*` 标签会在 GitHub 上编译并发布。
