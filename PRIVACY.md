# 隐私说明 · Privacy

[English](#english)

OpenTypeless 没有服务器，也没有账号、统计或遥测。它只在下面几种情况下联网。

| 什么时候 | 发给谁 | 发送什么 |
| --- | --- | --- |
| 下载语音模型 | GitHub 或 Hugging Face（连不上时用镜像站 hf-mirror.com） | 普通的下载请求 |
| 每天检查一次更新（默认开启，可在“通用”里关闭） | GitHub | 普通的查询请求，不带任何个人内容 |
| 开启“AI 润色”并填写 API Key 后，每次听写（很短的句子除外） | 你设置的接口，默认是 DeepSeek | 这次识别出的文字和你的常用词 |
| 同时开启“自动学习常用词”（默认开启），约每听写 20 次 | 同上 | 上次学习之后新增的历史文字（约 20 条）；手动点“现在学习”时最多 80 条 |
| 开启“把当前应用的名称告诉 AI”（默认关闭） | 同上 | 当前应用的名称，例如“微信” |

**录音**只在内存里处理，不保存，也不上传。

**历史记录**只保存文字，存在本机的 `~/Library/Application Support/OpenTypeless`，30 天后自动删除，也可以在设置里关闭或逐条删除。

**API Key** 保存在 macOS 钥匙串里，只发送给你设置的接口。

**想完全离线使用**：在“AI 润色”里关掉“用 AI 整理识别结果”，或者不填 API Key；再到“通用”里关掉“每天自动检查更新”。模型下载完成后就不再需要网络。

发给 DeepSeek 的内容如何处理，由 DeepSeek 自己的隐私政策决定。请不要在开启润色时口述密码等敏感内容。

## 应用需要的权限

- **麦克风**：录下你说的话。
- **辅助功能**：监听快捷键，并把文字粘贴到光标处。

## English

OpenTypeless has no server, no account, no analytics and no telemetry. It uses the network only in these cases:

| When | Sent to | What |
| --- | --- | --- |
| Downloading a speech model | GitHub or Hugging Face (or the mirror hf-mirror.com if unreachable) | An ordinary download request |
| Checking for a new version once a day (on by default) | GitHub | An ordinary request without personal content |
| Each dictation, except very short ones, if AI polishing is on and an API key is set | The API you configured, DeepSeek by default | The recognized text and your dictionary words |
| About every 20 dictations, if learning words is also on (default) | Same | The text of history entries added since the last time (about 20); up to 80 if you press the learn button |
| If "tell the AI the current app" is on (off by default) | Same | The name of the current app |

**Audio** is processed in memory, and is never saved or uploaded. **History** is text only, stays on your Mac in
`~/Library/Application Support/OpenTypeless`, and is deleted after 30 days. The **API key** is kept in the macOS Keychain.

**To stay fully offline**, turn AI polishing off or leave the API key empty, and turn off the daily update check. After the model download, no network is needed.

What happens to text sent to DeepSeek is governed by DeepSeek's own privacy policy. Do not dictate passwords while polishing is on.

The app needs **Microphone** access to record you, and **Accessibility** access for the hotkey and for pasting text at the cursor.
