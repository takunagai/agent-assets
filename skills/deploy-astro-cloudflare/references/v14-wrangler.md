# adapter v14 + wrangler の手順と、v15 への移行

`@astrojs/cloudflare` 14.x のプロジェクト用。流れ（プリフライト → 配備 → 反映の確認）と注意は SKILL.md と同じで、コマンドと設定だけが違う。v15 への移行が済んだら、このファイルは使わない。

## 構成

- 14 系の最後は 14.4.11。astro `^7.4.0` と wrangler `^4.125.0` を要求する
- astro・`@astrojs/cloudflare`・wrangler は同じコミットで上げる。`@cloudflare/vite-plugin` が起動時に wrangler の版を調べ、合わないと「Unable to load your Astro config」で止まる
- `wrangler.jsonc` の `main` は `"@astrojs/cloudflare/entrypoints/server"`、`assets.directory` は `"./dist"`
- 静的ファイルは `dist/client/` に出るが、`assets.directory` は直さない。ビルドが配備用の設定を作り、`wrangler deploy` は自動でそちらを使う
- ダッシュボードで平文の変数を管理しているなら `"keep_vars": true` が要る。無いと配備のたびに消える

## コマンドの対応

| すること | v14 のコマンド |
|---|---|
| ビルド | `npx astro build` |
| 配備 | `npx wrangler deploy`（先にビルドが要る） |
| 配備の予行 | `npx wrangler deploy --dry-run` |
| 今の本番を見る | `npx wrangler deployments status`（`deployments list` は古い順に並ぶので、新しいものは末尾） |
| 認証の確認・ログイン | `npx wrangler whoami`・`npx wrangler login` |
| ログ | `npx wrangler tail` |
| ロールバック | `npx wrangler rollback <VERSION_ID>`（本人に確認してから） |
| secret の登録 | 本人が `npx wrangler secret put <KEY>`（すぐ本番に反映される） |
| 環境別 | `CLOUDFLARE_ENV=staging npx astro build && npx wrangler deploy`（環境はビルド時に決まる。`--env` は付けない） |

Workers Builds の既定のコマンド（Deploy `npx wrangler deploy`、Preview `npx wrangler preview`）は、そのまま使える。

## プレビュー

```bash
npx wrangler preview --name <名前>
```

- wrangler 4.135.0 以上と、設定ファイルの `previews` ブロック（空でもよい）が要る
- 本番の変数やバインディングは引き継がれない。確認用の値を `previews` に書く
- `workers_dev: false` で `preview_urls` を書いていないと URL が出ない。出すには `"preview_urls": true` を足して 1 回配備する（公開 URL が増えるので、本人に確認する）

## v14 に固有の症状

| 症状 | 原因・対処 |
|---|---|
| 外部の統合（Sentry など）のサーバー側の処理が効かない | v14 で内部の仮想エントリの名前が変わった。統合を v14 対応の版へ上げる |
| `astro dev` がメモリ不足で落ちる | 14.0.1 で直った不具合がある。14 系の最新へ上げる |
| `astro` の版が合わずビルドで落ちる | 14.2.1 以降は astro 7.2 以上、14.4.0 以降は 7.4 以上が要る |

## v15 へ移行する

配備とは別の作業として、本人の了承を得てからブランチで行う。公式の手順は [cf の移行ガイド](https://developers.cloudflare.com/cf/wrangler/migrate/) と [アダプターの「Upgrading to v15」](https://docs.astro.build/en/guides/integrations-guide/cloudflare/#upgrading-to-v15-and-astro-740)。

1. 作業ツリーを空にする（変更があると `cf migrate` は書き込まない）
2. `npx cf@latest migrate --dry-run` で、変わるファイルと宿題を見る。宿題が残る間は終了コードが 1 になるが、失敗ではない
3. `npx cf@latest migrate` を実行する。アダプターのエラーが勧める `--bundler vite` は、cf 1.4.0 には無い
   - 頼んでいない所も書き換わる: `package.json` と `tsconfig.json` の字下げがタブからスペース 2 つになり、`@cloudflare/vite-plugin` と `generate-types` スクリプトが足され、`.gitignore` に追記される。版は `^` 付き。`cloudflare.config.ts` だけを残してほかは `git checkout` で戻し、依存を入れ直すと差分が小さい。`@cloudflare/vite-plugin` は入れなくても `astro build` と `cf deploy --prebuilt --dry-run` が通った（2026-12-25）
   - 既存の D1・R2・KV は引き継がれる。cf は稼働中の Worker の同じ binding を引き継ぎ、無ければ同じ名前のものを探し、それも無いときだけ作る。アダプターが足す KV（`SESSION`）は名前を持たないので、binding の引き継ぎでつながる（本番で前の版と ID まで同じと確認）。`--dry-run` は API を呼ばないので、つながる先は分からない（SKILL.md の「反映の確認」で比べる）
4. astro を 7.5 以上、`@astrojs/cloudflare` を 15 に上げ、wrangler を依存から外す
5. `cloudflare.config.ts` の TODO を直して `throw` を消す。よくある宿題は次のとおり
   - `assets.directory`: 書かない（アダプターが決める）
   - `keep_vars`: 書かない。ダッシュボードの平文の変数を `bindings.text()` で書き写す
   - `compatibilityDate`: `2026-08-04` 以降にする
   - Durable Objects の `migrations`: `worker.exports` に書き直す
6. `package.json` の `wrangler ...` を `cf ...` に、CI の `CLOUDFLARE_ENV` と `--env` を `--mode` に置き換える。`.gitignore` に `.cloudflare/` を足す。型は `.cloudflare/types/index.d.ts` に作られるので、CI で `astro build` より前に型検査をするなら、`check` の最初で `cf workers types` を走らせる
7. `npx cf build` と `npx cf deploy --prebuilt --dry-run` を通す
8. 本番ブランチへ入れる直前に、Workers Builds の 3 つのコマンドを SKILL.md の表の値に変える（本人が行う）。先に変えると v14 のビルドが、後だと v15 のビルドが失敗する
9. 1 回配備して確かめてから、`wrangler.jsonc` を消す
