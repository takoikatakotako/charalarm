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
    - tap-<lineID>.wav (タップのセリフのボイス)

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
