#!/bin/bash
# Measures mixed Chinese/English recognition on synthetic speech, with and without term hints. Mac only.
#   scripts/eval-mixed.sh <qwen-0.6B-dir> <qwen-1.7B-dir> [real.wav...]
set -euo pipefail
cd "$(dirname "$0")/.."
terms='PR,merge,commit,push,pull,branch,review,rebase,deploy,staging,release,bug,debug,API,token,prompt,agent,frontend,backend,server,Docker,Python,GitHub,issue,feature,demo,deadline,DeepSeek,Qwen,千问,ASR,Claude,张小凡'
small=$1; large=$2; shift 2
out=eval; rm -rf $out; mkdir -p $out
i=0
while IFS= read -r line; do
  i=$((i + 1)); n=$(printf %02d $i)
  echo "$n $line" >> $out/ref.txt
  say -v Tingting -o $out/$n.wav --file-format=WAVE --data-format=LEI16@16000 "$line"
done <<'T'
帮我把这个 PR merge 一下
你先 review 一下这个 PR，没问题就 merge 到 main branch
这个 bug 我已经修好了，刚刚 push 上去
我们下午 deploy 到 staging，明天再 release
你把 commit 拆开，然后 rebase 一下
后端的 API 返回的 token 好像过期了
这个 prompt 需要改一下，agent 总是跑偏
frontend 和 backend 的 deadline 都是周五
外面太冷了，出门记得戴帽子
这个皮鞋穿着不舒服，我想换一双
我用的是千问三 ASR
这个概率大概是千分之三
把音量调低一下
他不是个好人，你要小心
明天早上我们去爬山，记得带水
这个 feature 的 demo 放到 staging 的 server 上
review 完 frontend 的 issue 之后 merge 到 release branch
Please merge this pull request before Friday
这件事你去问一下张小凡
T
cli=$(swift build -c release --show-bin-path)/otcli
cat $out/ref.txt
# MODELS=large skips the small model.
[ "${MODELS:-all}" = large ] || for hints in "" "$terms"; do
  echo "== 0.6B, hints: ${hints:+yes}"; $cli qwen3 "$small" --terms "$hints" $out/*.wav "$@" | grep -E '^load|^raw|seg,'
done
echo "== 1.7B, hints: yes"; $cli qwen3Large "$large" --terms "$terms" $out/*.wav "$@" | grep -E '^load|^raw|seg,'
