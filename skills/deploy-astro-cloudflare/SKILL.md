---
name: deploy-astro-cloudflare
disable-model-invocation: true
description: "Astro 7.5+ と @astrojs/cloudflare v15（cf CLI・cloudflare.config.ts）構成の Cloudflare Workers デプロイスキル。Workers Builds（GitHub 連携）・ローカル cf deploy・プレビュー（Worker Previews）の 3 モード。プリフライト検証、デプロイ完了確認、ロールバックに対応。v14 + wrangler 構成は互換手順で扱う。『デプロイして』『本番に反映』『Cloudflare にデプロイ』『プレビューにデプロイ』などの依頼で、対象プロジェクトが Astro のとき使う。Next.js + OpenNext 構成は deploy-nextjs-cloudflare を使用。"
---

# Astro + Cloudflare Workers デプロイ Skill

`@astrojs/cloudflare` を使う Astro プロジェクトを Cloudflare Workers へ配備する。プリフライト、配備、反映の確認、ロールバックまでを扱う。

基準の版（2026-12-24 確認）: astro 7.5.3 / `@astrojs/cloudflare` 15.0.0 / cf 1.4.0。v15 で設定ファイルと CLI が変わった。2026-12-25 に、アダプター 15 + cf 1.4.0 の実ビルドと Workers Builds からの本番の配備を確認した。

| | v15（本則） | v14（互換） |
|---|---|---|
| 設定ファイル | `cloudflare.config.ts` | `wrangler.jsonc` / `.json` / `.toml` |
| CLI | `cf` | `wrangler` |
| ビルド出力 | `.cloudflare/output/v1/` | `dist/`（静的ファイルは `dist/client/`） |
| 手順 | このファイル | `references/v14-wrangler.md` |

Next.js + OpenNext 構成は別スキル `deploy-nextjs-cloudflare` を使う。`astro.config.*` があり `@astrojs/cloudflare` を使うときに本スキルを選ぶ。

## 使い方

- `/deploy-astro-cloudflare` → Workers Builds 経由（モード A。既定）
- `/deploy-astro-cloudflare --local` → 手元から `cf deploy`（モード B）
- `/deploy-astro-cloudflare --preview` → プレビュー（モード C。本番に載せない）
- `/deploy-astro-cloudflare --skip-build` → 既存のビルド出力をそのまま配備する（モード B と併用。同じ作業ツリーで `cf build` を済ませた直後だけ）

Claude Code では手動起動専用（`disable-model-invocation: true`）で、自然文では発動しない。

モードの指定が無いときは、`git remote` と Workers Builds の接続を見て決める。remote が無い、または未接続ならモード B にし、そう判断したことを一言伝える。

---

## Step 0: プリフライト（全モード共通）

コマンドと失敗時の対処は `references/preflight-checklist.md`。

1. **構成の判定** ─ 次の表で進み方を決める。

   | 検出した構成 | 進み方 |
   |---|---|
   | adapter 15 以上 + `cloudflare.config.ts` あり | このファイルの手順で進む |
   | adapter 15 以上 + wrangler の設定だけ | 停止。ビルドがエラーで止まる構成なので、`references/v14-wrangler.md` の「v15 へ移行する」を案内する |
   | adapter 15 以上 + どちらの設定も無い | 停止。`cf` は端末の無い実行では確認なしにパッケージを入れ、設定ファイルを書き換える。先に `npx cf init .` を実行して差分を見てもらい、コミットしてから進む |
   | adapter 14.x | `references/v14-wrangler.md` の手順で進む。v15 への移行は完了報告で一言提案する |
   | `astro < 7` または adapter 13 以下 | 停止。[v7 への移行ガイド](https://docs.astro.build/en/guides/upgrade-to/v7/)（Astro 5 系は先に [v6](https://docs.astro.build/en/guides/upgrade-to/v6/)）を案内する |

2. **パッケージマネージャ** ─ lockfile で決め、以降の `npx` を読み替える。
3. **設定の検証** ─ `worker.name`、`compatibilityDate`（`2026-08-04` 以降）、バインディング。
4. **ダッシュボードだけにある変数** ─ 平文の変数をダッシュボードで管理しているなら、配備の前に `cloudflare.config.ts` へ移す。`cf` には `keep_vars` に当たる設定が無く、配備で上書きされる。
5. **Node と認証** ─ Node.js 22.23.4 以上（奇数メジャーは非対応）。モード B・C は `npx cf auth whoami`。

最小の `cloudflare.config.ts`:

```ts
import { defineConfig } from 'cf/config';

export default defineConfig({
  worker: {
    name: 'my-astro-app',
    compatibilityDate: '2026-12-01',
  },
});
```

`entrypoint` と、`ASSETS`・`SESSION`（KV）・`IMAGES` のバインディングは、書かなければアダプターが補う。

---

## モード A: Workers Builds（既定）

本番ブランチへの push で Cloudflare がビルドと配備を行う。

1. プリフライト
2. `git status` と未 push のコミットを確認する
3. 未コミットの変更があれば、内容を本人に示して確認し、`git-workflow` スキルの手順でコミットする
4. 本番ブランチへ push する（`git push origin <本番ブランチ>`）
5. 反映を確認してから報告する（下の「反映の確認」）。push は配備の開始にすぎず、この時点では完了していない

Workers Builds 側のコマンドが構成と合っていることを、v15 にして最初の push の前に確かめる。既定の配備コマンドは wrangler 用なので、変えないと配備が失敗する。設定は Worker の Settings → Build にある（変更は本人が行う）。

| 項目 | v15 での値 |
|---|---|
| Build command | `npx cf build`（lint・テストを挟むなら `package.json` のスクリプトにまとめ、その中で `cf build` を呼ぶ）。`astro build` を呼ぶ `pnpm build` のままでも配備できた |
| Deploy command | `npx cf deploy --prebuilt` |
| Preview command | `npx cf previews deploy` |

未接続なら、ダッシュボードで GitHub と接続するまでモード B を使う。

---

## モード B: ローカル配備（`--local`）

Workers Builds が未接続のとき、または緊急時に使う。接続済みのリポジトリで配備の後に push すると、もう一度配備が走る。

1. プリフライト
2. 未コミットの変更を確認し、モード A の手順 3 と同じように扱う
3. **ビルドの直前に**もう一度 `git status --short` を見る。身に覚えのない変更があれば止めて本人に聞く。別のセッションの編集が、確認の後に入り込んで本番に載ったことがある
4. `npx cf build`（失敗したら配備しない）
5. `npx cf deploy --prebuilt --dry-run` で、載るバインディングを見る
6. `npx cf deploy --prebuilt`。直前にビルドした物そのものを載せる
7. 反映を確認してから報告する

- `cf build` は `package.json` の `build` スクリプトではなく `astro build` を直接実行する。`build` に前処理があるなら、先にそれを実行する
- タイムアウトは 600000ms（10 分）
- リモートの設定と食い違うと言われて止まったら、差分を本人に見せる。`--force` は自分の判断で付けない
- 配備コマンドが権限の確認で拒否されたら、別の方法で通さない。ビルド済みであることと、本人が入力する `! npx cf deploy --prebuilt` を伝え、実行後に反映の確認へ進む
- push は、本人が頼んだときと remote があるときだけ行う

---

## モード C: プレビュー（`--preview`）

本番の配備を変えずに、確認用の URL を出す。見るだけなら、`npx cf build` の後に `npx astro preview` で手元に立てる方法もある（本番と同じ workerd で動き、公開 URL ができない）。

配備の前に 2 点を確かめる。

- **URL が出る設定か** ─ `workersDev` は、カスタムドメインを設定すると既定で `false` になり、`previewUrls` もそれに従う。このままでは URL が出ない。出すには `previewUrls: true` を足して本番へ 1 回配備する必要がある。公開 URL が増える変更なので、本人に確認する
- **本番のデータにつながらないか** ─ `cloudflare.config.ts` に D1・KV・R2 の本番の ID を固定で書いていると、プレビューも同じデータを読み書きする。書き込みのあるサイトでは、関数形式にして `isPreview` で分ける

```ts
import { bindings, defineConfig } from 'cf/config';

export default defineConfig(({ isPreview }) => ({
  worker: {
    name: 'my-astro-app',
    compatibilityDate: '2026-12-01',
    previewUrls: true,
    env: {
      DB: bindings.d1({ id: isPreview ? '<PREVIEW_DATABASE_ID>' : '<PRODUCTION_DATABASE_ID>' }),
    },
  },
}));
```

```bash
npx cf previews deploy --preview-name <名前>
```

- 名前を省くと今のブランチ名になる。結果は JSON で、URL は `preview_urls`（常に最新）と `deployment_urls`（その回だけ）
- プレビュー URL は誰でも見られる。非公開の内容を人に見せるなら、先に Cloudflare Access をかける（`cf-access-share` スキル）
- Workers Builds では、Settings → Build → Branch control の「Enable Preview Builds」で、本番以外のブランチの push ごとに作れる。Previews の登場より前に接続した Worker は一度だけ切り替えが要り、**元に戻せない**。切り替えは本人に確認してもらう

---

## 反映の確認

1. `npx cf workers deployments list --worker <名前>` の `.deployments[0].versions` で、新しい version が 100% になったことを見る。モード A はビルドに 1〜数分かかるので、30 秒おきに 10 分まで待つ。出力に作者のメールが含まれることがあるので、会話や記録に写さない
2. 変更したページを開き、変えた内容が出ていることを見る

   ```bash
   curl -sL -o /dev/null -w '%{http_code}\n' "https://<本番ドメイン>/<変更したパス>?v=$(date +%s)"
   ```

3. バインディングが変わりうる配備（v15 への移行など）では、前後の版を API（`GET /accounts/{account_id}/workers/scripts/{name}/versions/{version_id}`）で読み、`resources.bindings` の種類・名前・ID が同じかどうかだけを出す

- 直後は、新しいファイルが 404 になったり古い HTML が返ったりする。10 秒おきに 1 分ほど見直し、それでも変わらなければ失敗として調べる
- `-L` を付ける。末尾スラッシュへの転送（307）は失敗ではない
- 進まないときは、Worker の Deployments → View build history でビルドログを見る

## ロールバック

`cf` に Workers 用の rollback コマンドは無い（1.4.0 で確認）。戻したい version を 100% にする配備を作る。本番が切り替わるので、戻し先を示して本人に確認してから実行する。

```bash
npx cf workers deployments list --worker <名前>    # 戻し先の version_id を選ぶ
npx cf workers deployments create --worker <名前> --strategy percentage \
  --versions '[{"version_id":"<VERSION_ID>","percentage":100}]'
```

- ダッシュボードの Deployments からも戻せる（2026-12-25 確認）。一覧はコミット番号でなく版の番号（先頭 8 桁）で並ぶ。binding・Cron・workers.dev の設定は変わらなかった
- ダッシュボードで戻した後でも、Workers Builds の `npx cf deploy --prebuilt` は止まらずに通った（ビルドの再試行で確認）
- 戻るのはコードと静的ファイルだけ。D1 や KV のデータ、スキーマは戻らない
- Workers Builds を使っているなら、原因のコミットも直す。直さないと、次の push で同じ問題が本番に出る

## 環境変数と secret

詳細は `references/secrets-and-env.md`。

- 実行時の値は `import { env } from 'cloudflare:workers'` か `astro:env/server` で読む。`import.meta.env` はビルド時に固定され、実行時の値を読めない
- 公開してよい値は `cloudflare.config.ts` の `bindings.text()`。secret は `bindings.secret()` で名前だけを宣言し、値は本人が別ターミナルで入力する（エージェントは実行しない）
- 秘密の値は、会話・コミット・ログに載せない。マスク表示も使わず、キー名と有無だけを書く

## コマンドに迷ったとき

`cf` は 2026-12-08 に 1.0 になったばかりで、変わりうる。記憶で組まず `npx cf <コマンド> --help` か `npx cf cli search "<やりたいこと>"` で確かめる。`cloudflare` MCP が接続済みなら、`docs` で文書を検索し、`execute` で Workers Builds API を読んでもよい。

## 参照

- `references/preflight-checklist.md` ─ プリフライトのコマンド・期待結果・失敗時の対処
- `references/secrets-and-env.md` ─ 値の置き場所と読み取り方、環境別の配備
- `references/troubleshooting.md` ─ エラー対応表
- `references/v14-wrangler.md` ─ adapter v14 + wrangler の手順と、v15 への移行
- プロジェクトの `docs/` に配備の手順書があれば、先に読む（ビルドコマンドや版の固定はプロジェクトごとに違う）
