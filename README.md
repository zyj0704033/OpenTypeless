<p align="center"><img src="docs/images/banner-zh.png" alt="OpenTypeless：开口说话，落笔成文" width="880"></p>

<h1 align="center">OpenTypeless</h1>

<p align="center">
按住 Fn 说话，松开后，整理好的文字就出现在光标处。<br>
免费开源，录音不离开你的 Mac，中英混说也能听懂。
</p>

<p align="center">
<img src="https://img.shields.io/badge/macOS-15%2B-black?logo=apple" alt="macOS 15+">
<img src="https://img.shields.io/badge/Apple_%E8%8A%AF%E7%89%87-%E5%8E%9F%E7%94%9F-black" alt="Apple 芯片原生">
<img src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white" alt="Swift 6">
<a href="LICENSE"><img src="https://img.shields.io/badge/%E8%AE%B8%E5%8F%AF%E8%AF%81-MIT-blue" alt="MIT"></a>
</p>

<p align="center">
<a href="https://github.com/zyj0704033/OpenTypeless/releases/latest"><b>下载</b></a> ·
<a href="#三步开始使用">安装</a> ·
<a href="#常见问题">常见问题</a> ·
<a href="PRIVACY.md">隐私说明</a> ·
<a href="README.en.md">English</a>
</p>

## 说得随意，写得干净

下面是真实的听写结果，用的是 Qwen3-ASR 0.6B 加 DeepSeek 润色：

| 识别到的原话 | 输入到光标处的文字 |
| --- | --- |
| 那个，你帮我艾特一下凯文。哦哦，哦不对，是 Jason。 | 你帮我 @ 一下 Jason。 |
| 发现 convers**ation** rate 掉了有两个点，可能是昨天那个 release 引起的。你帮我查一下 Frontend，呃，Frontend 有没有报 error？ | 发现 convers**ion** rate 掉了两个点，可能是昨天那个 release 引起的。你帮我查一下 frontend 有没有报 error？ |

口头禅去掉了，改口只留最后的说法，听错的英文词也按上下文改了回来。

## 功能

- **在任何应用里都能用**：微信、浏览器、编辑器、终端，光标在哪里就输入到哪里。
- **录音不上传**：语音识别完全在本机运行。不开润色时，下载完模型就能断网使用。
- **为中英混说优化**：内置编程常用词，润色时会把听成中文的英文词还原回来。
- **越用越懂你**：自动从历史里学习人名、产品名和术语并直接生效，学错的删掉就不会再学。
- **边说边识别**：停顿时就开始处理前面的内容，说得长也不用等很久。
- **三种整理程度**：轻度、整理、正式，也可以直接翻译成其他语言。
- **个人词典**：总是听错的词，写一行 `迪普西克 -> DeepSeek` 就能固定改对。
- **提示词随便改**：在设置里直接编辑润色规则，下一次听写就生效；可以保存多个版本，随时切换或恢复内置。
- **原生应用**：用 Swift 编写，常驻菜单栏，不带浏览器内核。

<table>
<tr>
<td width="50%"><img src="docs/images/settings-history.png" alt="历史记录：对照原话和整理后的文字"></td>
<td width="50%"><img src="docs/images/settings-dictionary.png" alt="词典：自动学习的常用词和自己填写的词"></td>
</tr>
<tr>
<td align="center"><sub>历史记录：对照原话和结果，还能看到每一步用了多久</sub></td>
<td align="center"><sub>词典：自动学习，也可以自己填写</sub></td>
</tr>
</table>

## 三步开始使用

需要 Apple 芯片（M 系列）和 macOS 15 或更新版本。

**1. 下载安装**

在 [Releases](https://github.com/zyj0704033/OpenTypeless/releases/latest) 下载 `OpenTypeless-x.y.z.zip`，解压后把应用拖进“应用程序”。

**2. 允许打开**

应用还没有经过 Apple 公证，系统默认会拦截。在终端运行一次下面的命令：

```bash
xattr -dr com.apple.quarantine /Applications/OpenTypeless.app
```

它只移除这个应用的“从网上下载”标记。如果不放心，可以[自己编译](#参与开发)。

**3. 跟着“准备工作”设置**

打开应用后，设置窗口会列出要做的事：授权麦克风和辅助功能，下载语音模型。

想用 AI 润色，再到 [DeepSeek 开放平台](https://platform.deepseek.com/) 创建一个 API Key 填进去，费用由 DeepSeek 按用量收取。不填也能用，会直接输入识别到的文字。

## 怎么用

| 操作 | 效果 |
| --- | --- |
| 按住 <kbd>Fn</kbd> 说话，松开 | 输入文字 |
| 轻点 <kbd>Fn</kbd>，说完再点一下 | 不用一直按住，最长 10 分钟 |
| <kbd>Esc</kbd> | 取消这次输入 |

快捷键可以改成右 Option、右 Command 或右 Control。

## 选哪个模型

| 模型 | 下载大小 | 内存占用 | 识别等待 | 适合 |
| --- | --- | --- | --- | --- |
| SenseVoice | 163 MB | 约 0.7 GB | 0.2–0.3 秒 | 主要说中文，想要最快 |
| **Qwen3-ASR 0.6B**（默认） | 879 MB | 约 2.5 GB | 约 1 秒 | 中英混说，日常使用 |
| Qwen3-ASR 1.7B | 2.5 GB | 约 4.5 GB | 未实测 | 内存充足，想试试更大的模型 |

识别等待是说完后还要等的时间，在一台 Apple 芯片 Mac 上实测，你的电脑可能不同。开启润色通常再加 0.3–0.5 秒。

## 隐私

没有服务器，没有账号，没有统计。录音只在内存里处理，历史记录只存在你的 Mac 上。

开启 AI 润色后，**识别出的文字**和你的常用词会发给你设置的接口（默认是 DeepSeek）；自动学习常用词时，还会发送最近的历史文字。这两项都可以关闭。完整说明见 [PRIVACY.md](PRIVACY.md)。

## 常见问题

<details>
<summary><b>按 Fn 会弹出表情面板或切换输入法</b></summary>

在“系统设置 → 键盘”里，把“按下 🌐 键时”改成“不执行任何操作”。或者在应用里换一个快捷键。
</details>

<details>
<summary><b>某个词总是听错</b></summary>

在“词典”里加一行，例如 `迪普西克 -> DeepSeek`。人名和产品名直接写正确的写法就行。
</details>

<details>
<summary><b>可以用其他大模型吗？</b></summary>

可以。在“AI 润色”里填写任何兼容 OpenAI 格式的接口地址和模型名。目前只实际测试过 DeepSeek。
</details>

<details>
<summary><b>DeepSeek 连不上会丢字吗？</b></summary>

不会。请求失败或超时后，会直接输入识别到的原文，并提示原因。
</details>

<details>
<summary><b>怎么升级？</b></summary>

有新版本时，菜单栏菜单和“通用”页会提醒你。下载后退出应用，用新版本替换“应用程序”里的旧版本，再运行一次[安装第 2 步](#三步开始使用)的命令。权限、设置和模型都会保留。
</details>

<details>
<summary><b>支持 Intel Mac、Windows 或 iPhone 吗？</b></summary>

目前不支持。
</details>

## 工作原理

```mermaid
flowchart LR
    A["按住 Fn 说话"] --> B["本机识别<br>SenseVoice / Qwen3-ASR"]
    B --> C["DeepSeek 润色<br>可关闭"]
    C --> D["输入到光标处"]
    E["个人词典<br>自动学习的词"] -.-> B
    E -.-> C
```

## 参与开发

需要 Apple 芯片的 Mac 和支持 Swift 6 的 Xcode。

```bash
git clone https://github.com/zyj0704033/OpenTypeless.git
cd OpenTypeless
scripts/fetch-sherpa.sh && scripts/fetch-llama.sh   # 下载两个识别引擎
swift test                                          # 运行测试
scripts/build-app.sh                                # 打包到 dist/
```

| 目录 | 内容 |
| --- | --- |
| `Sources/OpenTypeless` | Mac 应用：快捷键、录音、输入、界面 |
| `Sources/OpenTypelessCore` | 与平台无关的逻辑：分段、文字清理、润色、词典 |
| `Sources/SpeechEngine` | sherpa-onnx 和 llama.cpp 的封装 |
| `Sources/otcli` | 用 WAV 文件跑完整流程的命令行工具 |

内置的润色提示词在 [`Polisher.swift`](Sources/OpenTypelessCore/Polisher.swift)。`OpenTypelessCore` 也可以在 Linux 上测试，用 `SHERPA_LIB` 和 `LLAMA_LIB` 指向两个引擎的动态库目录。

这是业余时间维护的项目，欢迎提 issue 和 PR，但不保证每个需求都会做。反馈识别问题时，在历史页勾选相关记录，点“复制所选”，就能把原文和结果一起贴过来。粘贴前请先删掉私人内容。

## 致谢

[sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx) · [llama.cpp](https://github.com/ggml-org/llama.cpp) · [Qwen3-ASR](https://huggingface.co/Qwen/Qwen3-ASR-0.6B) · [SenseVoice](https://github.com/FunAudioLLM/SenseVoice) · [DeepSeek](https://www.deepseek.com/)

灵感来自 [Typeless](https://www.typeless.com/)。本项目与 Typeless 没有任何关联。

## 许可证

代码使用 [MIT 许可证](LICENSE)。应用包含的第三方组件和语音模型各有自己的许可，见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
