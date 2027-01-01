# dotfiles-zsh

Zshシェルの設定ファイルとカスタム関数が格納されています。

## 管理と共存関係

> [!IMPORTANT]
> 本リポジトリは [dotfiles-core](https://github.com/yohi/dotfiles-core) によって管理されるコンポーネントの一つです。

> [!WARNING]
> **使用時の注意点**
> 本リポジトリは `dotfiles-core` の共通 Makefile ルール（`common-mk`）に依存しており、実行時には `common-mk` へのシンボリックリンクが必要です。そのため、**本リポジトリ単体での使用（クローンしての利用）はサポートされていません。**
>
> 推奨される使用方法は、`dotfiles-core` リポジトリから `make setup` を実行し、適切なディレクトリ構造とシンボリックリンクが構成された状態で利用することです。

## 特徴と機能

- **コンポーネント間連携 (`zsh-functions/`)**:
  `components/dotfiles-*/zsh-functions/` 配下のシェル関数ファイルを `zshrc` が自動検出して動的に読み込みます。
- **予測補完 & fzf インテグレーション**:
  `zsh-autosuggestions` による即時予測入力と、`fzf` による2枠浮動カード（Floating Window）形式のリッチな `Ctrl + R` 履歴検索 TUI が利用可能です。
- **プロンプトテーマ**:
  `starship/starship.toml` による軽量かつカスタマイズされた Starship プロンプトを採用しています。

## セットアップ

初回利用時は、テンプレートから設定ファイルを作成してください。
特に、**`config/config.example.zsh` から `config/config.zsh` を作成**し、
**`.zsh_secrets` を用意**することが必須です。

```bash
# 設定ファイルの作成
cp config/config.example.zsh config/config.zsh

# 秘匿情報ファイルの作成
touch .zsh_secrets
# またはテンプレートをコピー
# cp zsh_secrets.example .zsh_secrets
```

## カスタマイズ

- **環境変数を追加したい場合**: `.zsh_env` を編集してください。
- **特定の関数ファイルを読み込みたくない場合**: ファイル拡張子を `.disabled` に変更するか、`config.zsh` の `FUNCTIONS_SKIP_PATTERNS` にパターンを追加してください。
- **デバッグ**: 関数が正しく読み込まれない場合は、`config.zsh` で `FUNCTIONS_DEBUG=true` に設定して詳細を確認してください。

## Lazygit の Worktree 切り替え

`lg` は、同じ `components/` 配下の dotfiles-git が提供する
`lazygit/_shell/lazygit-worktree.zsh` を Zsh 起動時に読み込みます。
Lazygit 内で Worktree を切り替えて正常終了すると、親シェルも選択したディレクトリへ移動します。
dotfiles-git が未導入、または関数ファイルが存在しない・読み取れない場合は、従来の `alias lg=lazygit` のまま動作します。
直接 `lazygit` を実行した場合は親シェルのディレクトリは変わりません。

両コンポーネントを更新した後、新しい Zsh を起動してください。

## キャッシュ削除

`cache-clean` は Linux の `$HOME/.cache` 内の明示的な許可リストだけを対象にします。

| コマンド | 動作 |
| --- | --- |
| `cache-clean` | 用途・正確なパス・個別容量・合計を表示し、確認後に削除 |
| `cache-clean --dry-run` | 削除候補の表示のみ |
| `cache-clean --downloads` | 再ダウンロードが必要な開発用キャッシュも対象 |
| `cache-clean --downloads --dry-run` | 拡張候補の表示のみ |
| `cache-clean --help` | ヘルプ |

削除前に対象アプリを終了してください。端末で y または Y を入力した場合のみ削除します。
未分類の領域、AI エージェントの認証・ランタイム・モデル、検証データ、ブラウザのプロファイル全体は削除しません。
root 実行、非対話削除、シンボリックリンク、対象内のマウント、計測不能な対象を拒否します。
確認後に対象の識別情報と容量を再確認しますが、並行書き込みを完全に防止する仕組みではありません。
表示容量は割当済み容量の推定値で、実際に解放されたファイルシステム容量とは異なる場合があります。
GNU coreutils と Linux の /proc が必要です。XDG_CACHE_HOME の変更先は対象外です。

隔離テスト（Zsh、Python 3、非 root の Linux が必要）:

```bash
python3 tests/test_cache_clean.py
```

## システムパッケージの更新

```zsh
system-update
```

Ubuntu/Debian の APT 更新、通常アップグレード、dist-upgrade、autoremove を順に実行し、
Homebrew がインストールされている場合は brew update、brew upgrade を実行します。
各コマンドが失敗した時点で停止します。Homebrew がない場合は明示的にスキップします。
APT の upgrade、dist-upgrade、autoremove は -y を使用するため、パッケージの削除が発生する場合があります。
通常ユーザーで実行してください。APT のみ sudo を使用します。
