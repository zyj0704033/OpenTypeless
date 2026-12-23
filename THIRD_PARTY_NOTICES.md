# Third-party notices

OpenTypeless itself is released under the MIT License (see `LICENSE`). The app also contains the components below.
Full license texts are in the `licenses` folder, which is included in the app under `Contents/Resources`.

## Included in the app

| Component | License | Text |
| --- | --- | --- |
| [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx) | Apache-2.0 | `Apache-2.0.txt` |
| [kaldi-native-fbank](https://github.com/csukuangfj/kaldi-native-fbank), [kaldi-native-io](https://github.com/csukuangfj/kaldi-native-io), [kaldi-decoder](https://github.com/k2-fsa/kaldi-decoder), [kaldifst](https://github.com/k2-fsa/kaldifst), [simple-sentencepiece](https://github.com/pkufool/simple-sentencepiece) | Apache-2.0 | `Apache-2.0.txt` |
| [OpenFst](https://github.com/csukuangfj/openfst), Copyright 2005-2026 Google LLC | Apache-2.0 | `Apache-2.0.txt` |
| [ONNX Runtime](https://github.com/microsoft/onnxruntime) and the software it contains | MIT and others | `onnxruntime.txt`, `onnxruntime-third-party.txt` |
| [Eigen](https://gitlab.com/libeigen/eigen) (source code at this link) | MPL-2.0 | `MPL-2.0.txt` |
| [KISS FFT](https://github.com/mborgerding/kissfft) | BSD-3-Clause | `kissfft.txt` |
| [utf8proc](https://github.com/JuliaStrings/utf8proc) | MIT | `utf8proc.txt` |
| [llama.cpp / ggml](https://github.com/ggml-org/llama.cpp) | MIT | `llama.cpp.txt` |
| [nlohmann/json](https://github.com/nlohmann/json) | MIT | `nlohmann-json.txt` |
| [miniaudio](https://github.com/mackron/miniaudio) | Public domain or MIT-0 | `miniaudio.txt` |
| [stb](https://github.com/nothings/stb) | Public domain or MIT | `stb.txt` |

The headers in `Sources/CSherpaOnnx` and `Sources/CLlama/llama` are copied unchanged from sherpa-onnx and llama.cpp.

## Speech models

Models are not part of the app. The app downloads the one the user picks.

| Model | Author | License |
| --- | --- | --- |
| [SenseVoiceSmall](https://huggingface.co/FunAudioLLM/SenseVoiceSmall), converted by sherpa-onnx | FunAudioLLM, Alibaba Group | [FunASR Model License 1.1](https://github.com/modelscope/FunASR/blob/main/MODEL_LICENSE) (`SenseVoice-model.txt`) |
| [Qwen3-ASR-0.6B](https://huggingface.co/Qwen/Qwen3-ASR-0.6B), converted by sherpa-onnx | Qwen, Alibaba Cloud | Apache-2.0 |
| [Qwen3-ASR-1.7B](https://huggingface.co/Qwen/Qwen3-ASR-1.7B), converted by ggml-org | Qwen, Alibaba Cloud | Apache-2.0 |
