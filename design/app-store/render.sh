#!/bin/sh
# 把真實 App 截圖、角色與標題合成商店宣傳圖、頁首圖與搜尋結果圖。需要 macOS、Google Chrome 與網路（載入 Google Fonts）。
set -eu
cd "$(dirname "$0")"
chrome=${CHROME_BIN:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

run() {
  "$chrome" --headless=new --disable-gpu --hide-scrollbars --allow-file-access-from-files \
    --user-data-dir="$tmp/profile" --force-device-scale-factor=1 --virtual-time-budget=20000 "$@" 2>>"$tmp/chrome.log"
}

render() { # 尺寸 寬 高
  mkdir -p "$tmp/$1"
  index=0
  for name in 01-coach 02-quick-entry 03-spending 04-subscriptions 05-lessons 06-future; do
    index=$((index + 1))
    url="file://$PWD/compose.html?shot=$index&size=$1"
    if ! run --window-size="$2,$3" --dump-dom "$url" | grep -q 'data-ready="true"'; then
      echo "$1 ${name}：字型或圖片沒有載入，未輸出任何檔案。" >&2
      tail -5 "$tmp/chrome.log" >&2
      exit 1
    fi
    run --window-size="$2,$3" --screenshot="$tmp/$1/$name.png" "$url" >/dev/null
    sips -s format jpeg -s formatOptions 95 "$tmp/$1/$name.png" --out "$tmp/$1/$name.jpg" >/dev/null
    size=$(sips -g pixelWidth -g pixelHeight "$tmp/$1/$name.jpg" | awk '/pixel/{printf "%s ", $2}')
    if [ "$size" != "$2 $3 " ]; then
      echo "$1 ${name}：尺寸是 ${size}，應為 $2 ${3}。" >&2
      exit 1
    fi
  done
}

creative() { # 名稱 寬 高
  url="file://$PWD/creative.html?asset=$1"
  if ! run --window-size="$2,$3" --dump-dom "$url" | grep -q 'data-ready="true"'; then
    echo "${1}：字型或圖片沒有載入，未輸出任何檔案。" >&2
    tail -5 "$tmp/chrome.log" >&2
    exit 1
  fi
  run --window-size="$2,$3" --screenshot="$tmp/$1.png" "$url" >/dev/null
  size=$(sips -g pixelWidth -g pixelHeight -g hasAlpha "$tmp/$1.png" | awk '/pixel|Alpha/{printf "%s ", $2}')
  if [ "$size" != "$2 $3 no " ]; then
    echo "${1}：尺寸與透明通道是 ${size}，應為 $2 $3 no。" >&2
    exit 1
  fi
}

render 6.9 1320 2868
render 6.3 1206 2622
creative header 3840 1646
creative search 3840 2560
for size in 6.9 6.3; do
  mkdir -p "zh-Hant/iphone-$size/upload"
  cp "$tmp/$size"/*.jpg "zh-Hant/iphone-$size/upload/"
done
mkdir -p zh-Hant/creative
cp "$tmp/header.png" "$tmp/search.png" zh-Hant/creative/
