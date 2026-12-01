#!/bin/sh
set -eu

if [ "$(uname -s)" != Darwin ]; then
    printf '%s\n' 'macOS が必要です。' >&2
    exit 1
fi

sw_vers
uname -m
xcode-select -p
xcrun swift --version
git --version

if [ ! -d '/Applications/Google Chrome.app' ] &&
   [ ! -d "$HOME/Applications/Google Chrome.app" ]; then
    printf '%s\n' 'Google Chrome が Applications に見つかりません。' >&2
    exit 1
fi
printf '%s\n' 'Google Chrome を確認しました。'

if command -v gh >/dev/null 2>&1; then
    gh --version
else
    printf '%s\n' 'GitHub への公開には GitHub CLI を使用できます。'
fi
