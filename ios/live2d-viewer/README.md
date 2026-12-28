# Live2D のビューア

アプリで Live2D のキャラを描くビューア（`Charalarm/Live2DViewer/lib/`）を組み立てる。
描画には Live2D の Cubism SDK for Web を使う。Cubism Core と Framework は Live2D の規約で公開リポジトリに置けないので、
このリポジトリには自分で書いたところ（`src/viewer.ts` と `Charalarm/Live2DViewer/index.html`）だけを置き、SDK は手元で入れる。

## 組み立てる

1. https://www.live2d.com/sdk/download/web/ で規約に同意して、Cubism SDK for Web の zip をダウンロードする
2. `sh build.sh ~/Downloads/CubismSdkForWeb-5-r.6.zip`（2 回目からは `sh build.sh` だけでよい）

`Charalarm/Live2DViewer/lib/` に `viewer.js`、`live2dcubismcore.min.js`、シェーダができる。どれも git に入れない（.gitignore）。
lib/ が無くてもアプリはビルドできるが、Live2D は読み込めず、立ち絵を出す。リリースのビルドの前に必ず組み立てる。

## 呼び方

3D のビューア（`Charalarm/VRMViewer/viewer.js`）と同じ。

- `?model=<model3.json のパス>&framing=<bust|full>` で開く
- `&hiddenBottom=<pt>` に、ビューの下のほうで画面の外にはみ出している高さを渡すと、絵の下の端（結衣はひざ下までしか描かれていない）が画面の中に見えない大きさにする。頭の上の端の位置は変えない
- 読み込めたら `webkit.messageHandlers.live2d` に `{ type: "loaded" }`、だめなら `{ type: "error", message }`
- `setExpression('happy')` は 3D の表情の名前で呼ぶ。モデルの表情（`名前.smile.exp3.json` の smile など）に読み替える
- `startSpeaking([口の開き具合...], コマ数/秒)` で口パク、`stopSpeaking()` で止める

## モデルを置く

リソースのバケットの `{キャラID}/live2d-日付/` に、model3.json と、そこから参照するファイル（moc3・テクスチャ・物理演算・表情・モーション）を
フォルダの形のまま置き、管理画面の Live2D に `live2d-日付/名前.model3.json` を入れる。
端末はフォルダごとキャッシュするので、モデルを直したらフォルダの名前を変える。

キャラの紹介に出すプレビュー（`preview.mov`）も同じフォルダに置く。作り方は [docs/development/chara.md](../../docs/development/chara.md)。
