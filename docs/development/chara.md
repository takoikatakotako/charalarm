# キャラクター

キャラクターの画像は [GoogleDrive](https://drive.google.com/drive/folders/1A4Rrh5q8ufCGUdfPfA4NJAn8838ZtHEx?usp=sharing)
に格納されています。（要アクセス権付与）
テーブルの作り方は `local/createTable.sh`、項目は [DynamoDB](dynamodb.md) にあります。キャラの追加・編集とリソースのアップロードは管理画面から行います。


## キャラリソース

リソースは S3 (`resource.<環境のドメイン>`) に置き、CloudFront で配る。
`storage/resources/` は development の S3 の写しで、`storage/Makefile` で環境のあいだを同期する。
今は管理画面からアップロードするのが基本。

- {CharaID}/
    - **thumbnail.png** (必須)
    - normal.png, smile.png, ... (表情の立ち絵)
    - **self-introduction.caf** (必須)
    - *.caf (アラームのボイス)
    - *.vrm (3D の見た目。`appearanceType` が `vrm` のキャラ)
    - tap-<lineID>-<中身のハッシュ 8 桁>.wav (タップのセリフのボイス。作り直すと名前が変わり、端末が新しい声を取りに行く。前のファイルは残す)

API はファイル名にリソースの URL を付けて返す (`https://<リソース>/<CharaID>/<ファイル名>`)。

話題のニュースは、キャラとは別に `trend-news/ja.json`・`trend-news/en.json` に置く。


## エラー用

エラー用にファイルを用意している

- com.charalarm.error
  - voices
    - error.caf
  

## 3D モデルの口パク・表情の動き方（vrmSettings、#366）

chara-table の `vrmSettings`（省略可）で、3D モデルの口パクと表情の動き方を変えられる。`/chara` の見た目（`appearances` の vrm）に付けて返し、アプリが viewer.js に渡す。
書いていない項目は、viewer.js が読み込んだモデルを見て決めるか、既定値（結衣に合わせた値）を使う。

| 項目 | 既定値 | 書かないとき |
|---|---|---|
| `mouthExpression` | - | モデルの `aa` → `oh` → `ou` → `ih` → `ee` のうち中身（モーフ）があるもの。なければ口パクしない |
| `mouthMaxOpen` | 0.9 | |
| `mouthOpenSpeed` / `mouthCloseSpeed` | 30 / 18 | |
| `smileExpressions` | `["微笑み・口", "リラックス・口"]` | |
| `smileWeight` | 0.6 | |
| `speakingEmotionDamping` | - | 表情が口の動きを打ち消す（`overrideMouth` が `none` 以外の）モデルだけ 0.7、ほかは 0 |

管理画面の API（`PUT /chara/{id}`）でも `vrmSettings` を受ける（数字の範囲を確かめる）。管理画面の入力欄とプレビューはまだ。

## 会話の声（Gemini TTS）

声は chara-table の `geminiVoice` に入れる（管理画面のキャラの設定から変えられる）。空ならサーバの既定（`ja-jp-advisor-5`）。
環境ごとに chara-table が別なので、それぞれに入れる。2026-12-17 に次のとおり決めた。

| キャラ | `geminiVoice` | 声の説明 |
|---|---|---|
| 井上結衣 (`com.charalarm.yui`) | `ja-jp-concierge-7` | 24 歳、落ち着いて安心できる声 |
| 時守しおり | `ja-jp-storyteller-1` | 29 歳、寄り添う声 |
| 紅葉 (`com.senpu-ki-soft.momiji`) | `ja-jp-csagent-8` | 23 歳、温かい声 |

- どれも Google の既製の声（Extended Voice Library）なので、sandbox と shared のどちらのプロジェクトでも同じ ID で使え、期限もない。
- 文章から作る声（Voice Design）と複製した声（Voice Replication）は Preview で、作ったプロジェクトでしか使えず、最後に使ってから 1 年で消える。
- 結衣のチュートリアルの音声（`tutorial-yui-*`）は、この声で前もって作って同梱している。`geminiVoice` を変えるときは、`application/tools/ttspoc` の `synth` で作り直す。

## 会話の声（ElevenLabs）

chara-table に `elevenLabsVoice` があれば、`geminiVoice` より優先して ElevenLabs で声を作る（`/tts` と、`/chat` が一緒に返す最初の声）。
API キーのない環境（`CHARALARM_ELEVENLABS_API_KEY` が空）では、`geminiVoice` の声のまま話す。

```json
"elevenLabsVoice": { "voiceID": "{ElevenLabs の声の ID}", "stability": 0.5, "similarity": 1.0 }
```

- モデルは環境変数 `CHARALARM_ELEVENLABS_MODEL`（既定 `eleven_v4_turbo`）。キーは SSM の SecureString（development は `/charalarm/dev/elevenlabs-api-key`）。
- 2026-12-19 に、結衣の声を Mai さんの声の複製（Instant Voice Clone）にすると決めた。Mai さんの了承は「結衣のみ」で、条件は有料プラン・学習に使う設定をオフ・結衣の声を作るためだけ。
- 2026-12-19 の聞き比べ: `eleven_v4_turbo` は日本語の読み間違いがなく（$0.04 / 1,000 文字）、最初の音まで約 0.3 秒（Gemini は約 3 秒）。`eleven_flash_v2_5` と `eleven_multilingual_v2` は時刻や漢字を読み間違える。似せ具合（similarity）1.0・安定度（stability）0.5 がいちばん Mai さんらしい。
- 2026-12-30 に、しおりを Suzu（`6awt6FKyZGV0HyQEwisX`）、紅葉を Irohauta（`uYwU1hsbnP5viqq9qhob`）にすると決めた（development に反映済み。安定度 0.5・似せ具合 0.75）。どちらも Voice Library の声で、提供をやめるときは 730 日前に知らせがある。ElevenLabs の Default voices（Jessica など）は 2026-12-31 で終わるので使わない。紅葉の声は、あとで変える前提の仮の声。紅葉を本番に出すのは、権利者の了承のあと。
- ひらがな・カタカナを含む文は `language_code=ja` を付けて送る（漢字だけの文を中国語として読まないように）。
- ElevenLabs で作れなかったとき（クレジットの使い切り・障害など）は、`geminiVoice` の声で読み直す。ElevenLabs は 6 秒で打ち切る（Lambda の 30 秒のうちに Gemini で読み直して返すため）。ログに `tts fallback` が出る。Starter には超過分の従量課金がなく、使い切ると次の更新日まで作れない。
- 複製した声を `/tts` で読むのは、サーバが作ったそのキャラの返事と、決まった相づちだけ（了承の範囲）。ほかに、結衣のタップのセリフを、この声で前もって作っている。`/chat` が返事に署名 `voiceToken`（ユーザー・キャラ・言語・返事の全文に HMAC、30 分有効）を付け、アプリは `/tts` に読む文・返事の全文・署名を送る。署名が合い、読む文が返事の一部なら ElevenLabs、そうでなければ `geminiVoice` で読む。署名の鍵は ElevenLabs の API キーから作る（キーを替えると、出したばかりの署名は使えなくなる）。
- 言語は署名に入れた会話の言語を `language_code` に渡す（漢字だけの「明日」なども日本語で読む）。署名のない相づちは文から判断する。
- 古いアプリ（署名を送らない）では、結衣も Gemini の声のまま。
- ElevenLabs は、送った文と作った音声を標準で保存する（米国）。保存しない設定（Zero Retention Mode）は一部の Enterprise だけ。利用者向けの説明は docs/other/privacy-v5 に書いた。API で生成物を消すこともできる（未対応）。

## 動くモデルのプレビュー

キャラの紹介の画面では、3D（VRM）・Live2D のモデル本体（5〜14 MB）を読み込まず、軽いプレビューの動画（数百 KB、透過の HEVC）を出す。
モデル本体は「このキャラにする」を選んだときにダウンロードする。

プレビューはモデルの隣に、決まった名前で置く。DB や管理画面の設定は要らない。

| モデル | プレビュー |
|---|---|
| `{キャラID}/yui.vrm` | `{キャラID}/yui.preview.mov` |
| `{キャラID}/live2d-20261225/Yui.model3.json` | `{キャラID}/live2d-20261225/preview.mov` |

プレビューの読み込み中はキャラのサムネイルを表示する。プレビューがない場合や、取得・再生に失敗した場合は、プレビューの枠に「プレビューを表示できませんでした」と表示する。

```bash
# 作る（モデルの隣にできる。複数まとめて渡せる）
node ios/scripts/make-model-preview.mjs path/to/yui.vrm path/to/live2d-20261225/Yui.model3.json

# 置く
aws s3 cp path/to/yui.preview.mov s3://{リソースのバケット}/com.charalarm.yui/yui.preview.mov \
    --content-type video/quicktime --profile {PROFILE}
```

端末はプレビューもキャッシュするので、モデルを直すときはモデルの名前（Live2D はフォルダの名前）を変えて、プレビューも作り直す。
