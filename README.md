# Mac Profile Switch

Slack や Discord でクリックしたリンクを、その都度選んだ Google Chrome プロファイルで開く個人用 macOS アプリです。

## ビルドとインストール

macOS 14 以降、Google Chrome Stable、Swift 6 を含む Xcode Command Line Tools が必要です。リポジトリのルートで実行します。

```sh
/bin/sh scripts/check-environment.sh
/bin/sh scripts/build.sh
mkdir -p "$HOME/Applications"
ditto "$PWD/.build/Mac Profile Switch.app" "$HOME/Applications/Mac Profile Switch.app"
open "$HOME/Applications/Mac Profile Switch.app"
```

## 使い方

1. **Mac Profile Switch** を開き、**既定のブラウザに設定**を押します。macOS の確認画面で **Mac Profile Switch** を使用する選択肢を選びます。
2. Slack または Discord で外部リンクをクリックします。
3. カーソル横の一覧で、使いたい Chrome プロファイル名をクリックします。キャンセルするには Esc を押すか、一覧の外をクリックします。

一覧の **プロファイル設定…** から、プロファイルごとの表示名・アイコン・色を変更できます。設定はこの Mac のアプリ内に保存され、次のリンクから反映されます。**Chrome の色を使う** がオンの場合は Chrome のプロファイル色を表示し、Chrome 側に色が記録されていない場合はグレーを使います。

一覧の表示順を変えるには、移動したいプロファイルを選んで **上へ** または **下へ** を押します。新しいプロファイルは並べ替え済みの一覧の末尾に追加されます。

macOS が Chrome のデータへのアクセスを求めたら、ファイル選択画面で **Chrome フォルダを許可** を押します。選択画面は Chrome のデータフォルダから開きます。アプリの再起動後などに、もう一度選択が必要になる場合があります。

対象は macOS に渡された HTTP / HTTPS リンクです。Slack や Discord 以外から開いた外部リンクにもプロファイル選択が表示されます。以前の動作に戻すには、同じ設定で **Google Chrome** を選んでください。[Apple の既定ブラウザ設定手順](https://support.apple.com/ja-jp/102362)

アプリは Chrome のプロファイル一覧をローカルで読み取り、選んだプロファイルと URL を Chrome に渡します。表示名・アイコン・色の設定は Mac 内だけに保存します。リンクの URL は履歴に残しません。

詳細は [要件定義](docs/requirements.md) を参照してください。
