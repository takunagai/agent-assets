# EmDash CLI

基準: emdash 1.8.0（2026-12-24 確認）。`pnpm exec emdash <command>` で実行する。オプションの正本は `--help` と [CLI リファレンス](https://docs.emdashcms.com/reference/cli/)。ここには、選び方と間違えやすい所だけを書く。

開発サーバーは CLI ではなく `pnpm dev`（`astro dev`）で起動する。0.x にあった `dev`・`auth`・`plugin` のサブコマンドは、1.0 の時点で無くなった。プラグインの開発と公開は、別パッケージの `emdash-plugin`（`plugin-development.md`）。

## どこに効くコマンドか

| 対象 | コマンド | 注意 |
|---|---|---|
| ローカルの SQLite ファイル | `init` / `seed` / `doctor` / `export-seed` | 既定は `./data.db`。Cloudflare 構成の `pnpm dev` が使うローカル D1 とは別のファイル |
| 稼働中のサイト（ローカルか `--url`） | `types` / `content` / `schema` / `media` / `search` / `taxonomy` / `menu` / `cache` / `site` / `login` / `logout` / `whoami` | 既定は `http://localhost:4321`。`EMDASH_URL` でも指定できる |
| デプロイ先の DB | `migrate` | EmDash 自身のテーブルだけ。D1 は対象の指定が必須 |
| ファイルの変換 | `import wordpress` | サイトには取り込まない。JSON に変換するだけ |
| 鍵 | `secrets` | 値を画面や引数に出すので、エージェントは実行しない（`cloudflare-deploy.md` の「秘密の扱い」） |

Cloudflare 構成での違い:

- `doctor` は `./data.db` を探すので `database` の項目が失敗する。`scheduler wiring`（Cron と `scheduled` ハンドラ）の結果だけを見る
- `export-seed` は `data.db` が無ければ、`.cloudflare/state/` か `.wrangler/state/` のローカル D1 を探す。先に `pnpm dev` で 1 度サイトを開いておく
- 初期データは、`pnpm dev` の最初のリクエストで `seed/seed.json` のスキーマが入り、見本の記事はセットアップ画面で選んだときだけ入る。`emdash seed` は要らない

## 認証

`--token`、`EMDASH_TOKEN`、保存済みのログイン（`emdash login`）、localhost の開発用の自動ログイン、の順に使われる。トークンを引数に書くと履歴とログに残るので、`emdash login` を使う（ブラウザでの承認はユーザーが行う）。

- 開発用の自動ログインは、セットアップが済むまで使えない（`409 SETUP_REQUIRED`）
- 別のホストへ転送される URL は失敗する。転送先の URL を `--url` に渡す

## よく使う操作

```bash
# 記事。更新には、直前の get が返す _rev が要る
pnpm exec emdash content list posts --status published --limit 10
pnpm exec emdash content get posts <id>
pnpm exec emdash content update posts <id> --rev <_rev> --data '{"title":"..."}' --draft

# スキーマ
pnpm exec emdash schema list
pnpm exec emdash schema add-field posts subtitle --type string --label "Subtitle"

# キャッシュ。DB を直接変えた後に使う
pnpm exec emdash cache invalidate --entry posts/hello-world --url https://example.com

# リモートのスキーマから型を作る（ローカルの開発では emdash-env.d.ts が自動で作られる）
pnpm exec emdash types --url https://example.com
```

- **`content create` と `content update` は、`--draft` を付けないとそのまま公開される**。公開の指示が無いときは `--draft` を付ける
- 409 は 2 種類ある。版の食い違いは `get` からやり直す。`ENTRY_LOCKED` は誰かが編集中なので待つ。`--override-lock` は、ユーザーの指示があるときだけ使う
- slug で指定して `AMBIGUOUS_LOCALE` が出たら、`--locale` を付けるか ID で指定する
- `emdash types` の出力は `ContentBylineCredit` と `TaxonomyTerm` の import が抜けている（1.8.0）。型検査に入れるなら足す
- `export-seed > seed.json` は、失敗しても元のファイルを空にする。別名に書き出してから置き換える

## サイトの引っ越し

`emdash site export --output site.emdash` で、サイト全体を 1 ファイルにできる。取り込みは空のサイトにだけできる。`site import <file> --analyze` で計画を見て、`--plan <digest> --confirm` で実行する。書き出したファイルには全コンテンツが入るので、リポジトリに置かない。詳細は [Site transfer](https://docs.emdashcms.com/guides/site-transfer/)。

## 終了コード

`0` は成功、`1` はエラー。CI で見るときの例外: `migrate --check` は適用待ちで `2`、未知の記録で `3`。`site import` は計画に障害があると `2`。`media repair-usage` は、一部だけの結果（`partial` / `stale`）でも `0` を返すので `--json` の `status` を見る。
