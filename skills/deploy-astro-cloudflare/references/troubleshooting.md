# トラブルシューティング（v15 + cf）

v14 + wrangler 構成に固有の症状は `v14-wrangler.md`。

## 配備

| 症状 | 原因・対処 |
|---|---|
| ``Found `wrangler.jsonc` but no `cloudflare.config.ts` `` でビルドが止まる | adapter 15 は wrangler の設定を読まない。`v14-wrangler.md` の「v15 へ移行する」に従う。メッセージが勧める `--bundler vite` は cf 1.4.0 の `migrate` に無いので、付けずに実行する |
| `cf can't run this project until its Wrangler config is migrated` | 同上。端末の無い実行では、`cf` は移行せずに止まる |
| `Migration incomplete. Resolve every cf migrate TODO` | `cloudflare.config.ts` の TODO を直し、先頭の `throw` を消す |
| `no root config found at .../.cloudflare/output/v1/config.json` | `--prebuilt` の対象が無い。先に `npx cf build` |
| `This build output is for a Preview` | プレビュー用の出力が残っている。本番へ出すなら `npx cf build` をやり直す |
| `More than one account available` | `CLOUDFLARE_ACCOUNT_ID` か `accountId` でアカウントを決める |
| `wrangler.jsonc` を消した後、`wrangler` のコマンドが対象の Worker を見つけない | `--name <Worker名>` を付ける |
| 認証エラー | 本人が `npx cf auth login`。CI は `CLOUDFLARE_API_TOKEN` |
| 配備の後に変数が消えた | ダッシュボードだけにあった平文の変数。`cloudflare.config.ts` へ移す（`secrets-and-env.md`） |
| Workers Builds が失敗する | Worker の Deployments → View build history を見る。v15 にした直後なら、Build・Deploy・Preview の各コマンドが wrangler のままでないかを先に見る |
| プレビューの URL が出ない・PR に「No Preview URL」と出る | `previewUrls` が無効か、`cf` が 1.0 より古い |
| 同じ内容が 2 回配備される | Workers Builds に接続済みのリポジトリで `--local` の後に push した。普段はモード A だけを使う |
| 本番のログを見たい | `npx cf observability tail --worker <名前>`。先に Workers Logs を有効にする（`worker.observability: { enabled: true }`） |
| Node の版が合わない | Node.js 22.23.4 以上。奇数メジャーは非対応 |

## 実行時（環境変数・バインディング）

| 症状 | 原因・対処 |
|---|---|
| `Astro.locals.runtime` が undefined | 削除された API。`import { env } from 'cloudflare:workers'` へ移す |
| サーバーで `import.meta.env` の値が undefined | ビルド時に固定される。`cloudflare:workers` の `env` を使う |
| ビルドは通るが本番で 500 | 上の 2 つのどちらかが最有力 |
| Sessions が効かない・KV のエラー | KV は名前 `SESSION` で自動で用意される。`sessionKVBindingName` を変えたなら、同じ名前のバインディングがあるかを見る |
| 画像の変換が失敗する | `imageService` の既定は `'cloudflare-binding'`（Images のバインディングを自動で用意）。`'cloudflare'`・`'compile'`・`'custom'`・`'passthrough'` も選べる |
| プリレンダーで `node:fs` などが使えない | 既定では workerd で動く。`prerenderEnvironment: 'node'` にする |

## Astro 7 に上げた後にビルドが落ちる

| 症状 | 原因・対処 |
|---|---|
| HTML の構文エラー | Rust 製コンパイラで厳しくなった。閉じ忘れや不正な入れ子を直す |
| remark / rehype のプラグインが動かない | Markdown の処理が Sätteri に変わった。プラグインを移すか、`@astrojs/markdown-remark` に戻す |
| `src/fetch.ts` の衝突 | advanced routing の予約名になった。ファイル名を変えるか、`astro.config` の `fetchFile` で別名にする（`null` で無効）。アダプターではなく Astro 本体の設定 |
| Vite のプラグインが動かない | Vite 8（Rolldown）への対応を確かめる |
| 改行に由来する空白で表示が崩れる | `compressHTML` の既定が JSX 方式に変わった。表示の差を見る |

## 古い構成の残骸

| 症状 | 原因・対処 |
|---|---|
| `_worker.js as an asset` のエラー | Astro 5 時代の構成の名残。`dist/_worker.js` を指す設定を消す |
| `platformProxy`・`configPath` の警告やエラー | 削除された設定。`astro.config` から消す |
| Cloudflare Pages 前提の設定（`_routes.json` など） | アダプターの Pages 対応は廃止。Workers へ移す |
