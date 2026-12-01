# 要件定義

## 対象

この Mac 上の Slack・Discord デスクトップアプリと Google Chrome Stable を使う個人が対象。Apple Silicon と現行の利用環境で動作を確認する。

macOS が既定のブラウザへ渡す HTTP / HTTPS リンクを処理する。Slack・Discord 以外から OS に渡されたリンクにも同じ動作が適用される。アプリ内で完結するリンクは OS 経由で受信できる場合のみ対象にする。

## 初版の動作

1. セットアップ時に、ユーザーが本アプリから既定のブラウザへの変更を要求し、macOS の確認画面で承認する。
2. 外部アプリでリンクをクリックすると、Chrome の既存プロファイルがカーソル横に表示名で一覧に出る。
3. 一覧のプロファイル名をクリックすると、そのプロファイルでリンクを開く。Chrome を起動済みの場合も、最後に操作したプロファイルに左右されず選択を反映する。
4. キャンセル時はリンクを開かない。Chrome が見つからない場合や選んだプロファイルが削除された場合は理由を表示する。
5. 利用をやめるときは、macOS の設定で既定のブラウザを Chrome に戻せる。

個人用の初版はリンクごとに選択する。固定プロファイル、アプリ別・ドメイン別ルール、他ブラウザ、他の Mac への配布は初版の範囲外とする。

## 実装方針と事前検証

- Swift と AppKit でネイティブアプリを作る。外部ライブラリを使わず、Command Line Tools で開発できる構成を第一候補とする。
- アプリバンドルで HTTP / HTTPS を宣言し、AppKit で URL を受け取る。初回設定では macOS の確認画面から既定アプリを変更する。[Apple の既定アプリ変更 API](https://developer.apple.com/documentation/appkit/nsworkspace/setdefaultapplication(at:toopenurlswithscheme:completion:))
- Chrome のローカル設定から既存プロファイルの表示名とディレクトリ名を取得する。Chrome の設定ファイルは読み取り専用で扱う。[Chromium のユーザーデータディレクトリ資料](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/docs/user_data_dir.md)
- Chrome のプロファイル指定引数を候補にする。起動済みの Chrome に別プロファイルの指定が反映されることを、UI 実装に先立って実測する。指定を無視する経路は採用しない。[Chromium のコマンドライン引数定義](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/chrome/common/chrome_switches.h)
- 実リンクとプロファイル情報を外部送信・永続ログに記録しない。公開リポジトリの動作例には仮のプロファイル名と URL を使う。

## 受け入れ条件

| 操作 | 期待結果 |
| --- | --- |
| Slack と Discord でそれぞれ外部リンクをクリック | カーソル横にプロファイル一覧が出る |
| 一覧のプロファイル名をクリック | そのクリックで選択したプロファイルにリンクが開く |
| Chrome が終了している状態でプロファイルを選択 | 選択したプロファイルで元の URL が開く |
| Chrome で別プロファイルを最後に操作し、選択画面から別のプロファイルを選ぶ | 選択したプロファイルで元の URL が開く |
| 短時間に複数のリンクをクリック | 各リンクを選択またはキャンセルできる |
| クエリ文字列とフラグメント付き URL を選択 | URL がそのまま選択したプロファイルに渡る |
| 選択をキャンセル、または選択直前にプロファイルが削除される | 意図しないプロファイルでリンクが開かない |
| macOS で既定のブラウザを Chrome に戻す | 次の外部リンクが Chrome に直接渡る |
