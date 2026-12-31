#!/bin/sh
set -eu
mkdir -p public
base64 -d site.tar.xz.b64 > /tmp/warp-site.tar.xz
printf '%s\n' 'ead108385150c85fb3a6f8b8fd49410f69d9b40d99661115348bb0565bd2a0b9  /tmp/warp-site.tar.xz' | sha256sum -c -
tar -xJf /tmp/warp-site.tar.xz -C public
origin=${RENDER_EXTERNAL_URL:-https://warpdigitalking.onrender.com}
origin=${origin%/}
for f in public/index.html public/en/index.html public/robots.txt public/sitemap.xml; do
  sed -i "s|https://warpdigitalking.pages.dev|$origin|g" "$f"
done
test -s public/index.html
test -s public/en/index.html
test -s public/google73a29a8ee3329290.html
