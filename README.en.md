<p align="center"><img src="docs/images/banner-en.png" alt="OpenTypeless: speak, get clean text" width="880"></p>

<h1 align="center">OpenTypeless</h1>

<p align="center">
Hold Fn, speak, let go. Clean text appears at your cursor.<br>
Free and open source. Your audio never leaves your Mac.
</p>

<p align="center">
<a href="https://github.com/zyj0704033/OpenTypeless/releases/latest"><b>Download</b></a> ·
<a href="#install">Install</a> ·
<a href="PRIVACY.md#english">Privacy</a> ·
<a href="README.md">中文</a>
</p>

> The app's interface is currently in Chinese only.

## What it does

OpenTypeless is a native Mac app for people who mix Chinese and English when they speak.
It recognizes speech on your Mac, then can use DeepSeek to tidy the text. A real example:

| Heard | Typed |
| --- | --- |
| 那个，你帮我艾特一下凯文。哦哦，哦不对，是 Jason。 | 你帮我 @ 一下 Jason。 |

- **Works in any app** that accepts text.
- **On-device recognition.** With polishing off, it works offline once the model is downloaded.
- **Cleans up speech**: removes fillers, keeps only your final wording, fixes misheard words, adds punctuation, and can translate.
- **Learns your words**: names and terms are picked up from your history. Delete a wrong one and it stays gone.
- **Editable prompt**: change the cleanup rules in the settings. They apply from the next dictation, and you can save and switch between versions.
- **Native**: written in Swift, lives in the menu bar.

<p align="center"><img src="docs/images/settings-history.png" alt="History, showing what was heard and what was typed" width="560"></p>

## Install

You need an Apple silicon Mac with macOS 15 or later.

1. Download `OpenTypeless-x.y.z.zip` from [Releases](https://github.com/zyj0704033/OpenTypeless/releases/latest), unzip it, and move the app to Applications.
2. The app is not notarized by Apple yet, so macOS blocks it by default. Run this once in Terminal:

   ```bash
   xattr -dr com.apple.quarantine /Applications/OpenTypeless.app
   ```

3. Open the app and follow the checklist (准备工作): allow Microphone and Accessibility access, then download a speech model.
4. Optional: add a [DeepSeek API key](https://platform.deepseek.com/) to turn on polishing. DeepSeek charges you for usage.

## Use

| Action | Result |
| --- | --- |
| Hold <kbd>Fn</kbd>, speak, release | Types the text |
| Tap <kbd>Fn</kbd>, speak, tap again | Hands-free, up to 10 minutes |
| <kbd>Esc</kbd> | Cancels |

## Models

| Model | Download | Memory | Wait after speaking | Good for |
| --- | --- | --- | --- | --- |
| SenseVoice | 163 MB | about 0.7 GB | 0.2–0.3 s | Mostly Chinese, fastest |
| **Qwen3-ASR 0.6B** (default) | 879 MB | about 2.5 GB | about 1 s | Mixed Chinese and English |
| Qwen3-ASR 1.7B | 2.5 GB | about 4.5 GB | not measured | Trying a larger model |

Waiting times were measured on one Apple silicon Mac. Polishing usually adds 0.3–0.5 s.

## Privacy

There is no server, account or tracking. If polishing is on, the recognized text and your dictionary words go to the API you
configured (DeepSeek by default), and learning new words also sends recent history text. Both can be turned off.
See [PRIVACY.md](PRIVACY.md#english).

## Build

```bash
scripts/fetch-sherpa.sh && scripts/fetch-llama.sh
swift test
scripts/build-app.sh   # output in dist/
```

This is a spare-time project. Issues and pull requests are welcome, but not every request will be built.

## License

The code is under the [MIT License](LICENSE). Bundled components and speech models have their own licenses, listed in
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). Inspired by [Typeless](https://www.typeless.com/), with which this project is not affiliated.
