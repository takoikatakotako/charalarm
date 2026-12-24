#!/bin/sh
# Live2D のビューアを組み立てて ../Charalarm/Live2DViewer/lib/ に置く。
# Cubism SDK for Web は規約で公開リポジトリに置けないので、Live2D のサイトからダウンロードした zip を渡す。
#   sh build.sh ~/Downloads/CubismSdkForWeb-5-r.6.zip   # zip を sdk/ に展開してから組み立てる
#   sh build.sh                                         # 展開済みの sdk/ で組み立てる
set -eu
cd "$(dirname "$0")"

if [ $# -ge 1 ]; then
  rm -rf sdk sdk-unzip
  mkdir sdk-unzip
  unzip -q "$1" -d sdk-unzip
  mv sdk-unzip/*/ sdk
  rm -rf sdk-unzip
fi
if [ ! -f sdk/Core/live2dcubismcore.min.js ]; then
  echo "sdk/ がありません。Cubism SDK for Web の zip を引数に渡してください" >&2
  exit 1
fi

npm ci --silent
npx tsc --noEmit -p .

out=../Charalarm/Live2DViewer/lib
rm -rf "$out"
mkdir -p "$out/Shaders"
npx esbuild src/viewer.ts --bundle --format=iife --target=safari17 --minify --legal-comments=inline --outfile="$out/viewer.js"
cp sdk/Core/live2dcubismcore.min.js "$out/"
cp -R sdk/Framework/Shaders/WebGL "$out/Shaders/WebGL"
echo "組み立てました: $out"
