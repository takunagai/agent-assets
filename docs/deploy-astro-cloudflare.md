# deploy-astro-cloudflare

Astro を Cloudflare Workers へ配備するスキルです。`@astrojs/cloudflare` v15 と新しい CLI `cf` を基準にし、v14 + wrangler のプロジェクトは互換手順で扱います。プリフライト → 配備 → 反映の確認までを行い、ロールバックも扱います。

---

## 対応環境

| 項目 | v15（本則） | v14（互換） |
|------|------|------|
| Astro | 7.5 以降 | 7.4 以降（14.4 系） |
| 設定ファイル | `cloudflare.config.ts` | `wrangler.jsonc` など |
| CLI | `cf` | `wrangler` |
| Node.js | 22.23.4 以上（奇数メジャーは非対応） | 同じ |

`astro < 7`、またはアダプター 13 以下のときは、配備せずに止まり、公式の移行ガイドを案内します。アダプターだけ v15 に上げて wrangler の設定が残っているときも、ビルドが通らない構成なので止まります。

> Next.js + OpenNext 構成には、別スキル `deploy-nextjs-cloudflare` を使ってください。

---

## インストール

このリポジトリを clone し、スキル本体（`skills/deploy-astro-cloudflare`）を各エージェントのスキルディレクトリへ symlink します。当環境では「実体 → `~/.agents` → `~/.claude`」の 2 段です。

```bash
git clone git@github.com:takunagai/agent-assets.git ~/Projects/agent-assets
ln -s ~/Projects/agent-assets/skills/deploy-astro-cloudflare ~/.agents/skills/deploy-astro-cloudflare
ln -s ../../.agents/skills/deploy-astro-cloudflare ~/.claude/skills/deploy-astro-cloudflare
```

```
skills/deploy-astro-cloudflare/
├── SKILL.md                         # スキル定義
└── references/
    ├── preflight-checklist.md       # プリフライトのコマンド・期待結果・失敗時の対処
    ├── secrets-and-env.md           # 変数と secret の置き場所・読み取り方・環境別の配備
    ├── troubleshooting.md           # エラー対応表
    └── v14-wrangler.md              # v14 + wrangler の手順と、v15 への移行
```

---

## 使い方

Claude Code では、コマンドを入力したときだけ動きます（自然文では発動しません）。

| 入力 | 動き | 使いどころ |
|------|------|-----------|
| `/deploy-astro-cloudflare` | 本番ブランチへ push し、Workers Builds に配備させる（モード A） | 普段の配備 |
| `/deploy-astro-cloudflare --local` | 手元でビルドして `cf deploy`（モード B） | Workers Builds が未接続のとき、緊急時 |
| `/deploy-astro-cloudflare --preview` | 確認用の URL を出す（モード C） | 本番に載せる前の確認、共有 |
| `--skip-build` を足す | 直前に作ったビルド出力をそのまま載せる（モード B と併用） | ビルドを済ませた直後 |

GitHub と接続していないプロジェクトでは、指定が無くてもモード B になります。

### モード A の前提

v15 にしたら、Workers Builds の設定（Worker の Settings → Build）を次の値に変えてください。既定は wrangler 用です。

| 項目 | 値 |
|------|------|
| Build command | `npx cf build` |
| Deploy command | `npx cf deploy --prebuilt` |
| Preview command | `npx cf previews deploy` |

`astro build` を呼ぶ `pnpm build` のままでも配備できます。アダプター 15 + cf 1.4.0 の実ビルドと Workers Builds からの本番の配備は、2026-12-25 に確認しました。v14 からの移行では、`cf migrate` が頼んでいないファイルも書き換えるので、差分を確かめてください（`references/v14-wrangler.md`）。

### モード B の注意

- 初回は `npx cf auth login` でサインインします。wrangler のログインは引き継がれません
- ビルドの直前に作業ツリーを見直し、身に覚えのない変更があれば止まります。別のセッションの編集が本番に混ざるのを防ぐためです
- GitHub と接続済みのリポジトリで使うと、後の push でもう一度配備が走ります

### モード C の注意

- カスタムドメインを使っている Worker は、既定ではプレビューの URL が出ません。`previewUrls: true` を足して一度配備します
- 設定に本番の D1・KV・R2 の ID を固定で書いていると、プレビューも本番のデータを使います。`isPreview` で分けてください
- URL は誰でも見られます。非公開の内容は `cf-access-share` で保護してから共有します

---

## 変数と secret

- 公開してよい値は `cloudflare.config.ts` に書きます。**ダッシュボードだけで足した平文の変数は、`cf` の配備で上書きされます**（wrangler の `keep_vars` に当たる設定はありません）
- secret の値は、本人が `npx cf workers secrets update <KEY> --worker <名前>` で入力します。スキルは実行しません。先に `npx cf auth login` が要ります。新しい値は、その場で本番に出ます
- サーバー側で `import.meta.env` を使うと、値がビルド時に固定されます。`cloudflare:workers` の `env` か `astro:env/server` を使います

---

## よくあるトラブル

| こんなとき | やること |
|-----------|---------|
| `Found wrangler.jsonc but no cloudflare.config.ts` でビルドが止まる | v15 への移行が途中です。`references/v14-wrangler.md` の「v15 へ移行する」へ |
| 配備の直後に新しいページが 404 になる | 反映まで数十秒かかります。1 分ほど置いて見直します |
| 配備の後に変数が消えた | ダッシュボードだけにあった変数です。`cloudflare.config.ts` へ移します |
| ビルドは通るが本番で 500 になる | サーバー側で `import.meta.env` を使っていないか確かめます |
| Workers Builds が失敗する | Worker の Deployments → View build history でログを見ます |
| 前の状態に戻したい | スキルに頼むか、ダッシュボードの Deployments から戻します。D1 や KV のデータは戻りません |

---

## deploy-nextjs-cloudflare との使い分け

| | deploy-astro-cloudflare（本スキル） | deploy-nextjs-cloudflare |
|---|---|---|
| 対象 | Astro 7 以降 | Next.js |
| アダプター | `@astrojs/cloudflare` | `@opennextjs/cloudflare`（OpenNext） |
| 見分け方 | `astro.config.*` がある | `next.config.*` がある |

---

## 外部リファレンス

- [Cloudflare Adapter（Astro）](https://docs.astro.build/en/guides/integrations-guide/cloudflare/)
- [Astro を Cloudflare へ配備する](https://docs.astro.build/en/guides/deploy/cloudflare/)
- [cf で開発・ビルド・配備する](https://developers.cloudflare.com/cf/projects/)
- [wrangler から cf への移行](https://developers.cloudflare.com/cf/wrangler/migrate/)
- [Workers Builds ─ ブランチの設定](https://developers.cloudflare.com/workers/ci-cd/builds/build-branches/)
- [Worker Previews](https://developers.cloudflare.com/workers/previews/)
