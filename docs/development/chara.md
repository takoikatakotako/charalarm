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
