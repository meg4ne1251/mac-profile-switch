# Mac Profile Switch

Slack や Discord でクリックしたリンクを、この Mac の Google Chrome で好きなプロファイルを選んで開くための個人用 macOS アプリです。

現在は要件定義と開発環境の整備段階です。アプリの実装は次の段階で行います。

## 開発環境

Apple Silicon Mac、Xcode Command Line Tools（Swift を含む）、Google Chrome Stable を使用します。GitHub への公開には GitHub CLI も使用します。

```sh
/bin/sh scripts/check-environment.sh
```

GitHub に公開するのはソースコードと設計資料です。実際の Chrome プロファイル情報、閲覧した URL、個人設定は Mac 内に置きます。

## 要件定義

詳細は [要件定義](docs/requirements.md) を参照してください。
