# プリフライトチェックリスト（v15 + cf）

配備の前に確かめる項目。正本は「到達状態」で、コマンドは一例。

## 1. 構成の判定

**到達状態**: SKILL.md の「構成の判定」の表で、進み方が 1 つに決まっている。

```bash
for p in astro @astrojs/cloudflare cf wrangler; do
  [ -f "node_modules/$p/package.json" ] && echo "$p $(node -p "require('./node_modules/$p/package.json').version")" || echo "$p なし"
done
/bin/ls | grep -E '^(cloudflare\.config\.ts|wrangler\.(jsonc?|toml))$'
```

- adapter 15 は astro 7.5.0 以上を要求する
- `cf` が無ければ開発用の依存に足す（`npm install -D cf`）。`cloudflare.config.ts` が `cf/config` を読むため

## 2. パッケージマネージャ

**到達状態**: 以降のコマンドの実行方法が決まっている。

| lockfile | 実行例 |
|---|---|
| `pnpm-lock.yaml` | `pnpm exec cf ...` |
| `bun.lock` / `bun.lockb` | `bunx cf ...` |
| `package-lock.json` | `npx cf ...` |

複数あるときは `package.json` の `packageManager` に従う。それも無ければ本人に聞く。

## 3. `cloudflare.config.ts` の検証

**到達状態**: ビルドが通り、載る設定が意図どおり。

- `worker.name` が本番の Worker 名と一致している。違う名前だと別の Worker ができる
- `compatibilityDate` が `2026-08-04` 以降（adapter 15 の公式の案内）
- `throw new Error("Migration incomplete...")` や `TODO(@cloudflare)` が残っていない（`cf migrate` の後片付けが未完了の印）
- `.gitignore` に `.cloudflare/` がある
- `astro.config.*` に `configPath` と `platformProxy` が残っていない（どちらも削除された設定）

```bash
npx cf build && npx cf deploy --prebuilt --dry-run
```

認証もアップロードも要らず、載るバインディングが表示される。

## 4. ダッシュボードだけにある変数

**到達状態**: 本番の平文の変数が、すべて `cloudflare.config.ts` の `bindings.text()` か `bindings.json()` にある。

`cf` には `keep_vars` に当たる設定が無い。ダッシュボードで足した平文の変数は、次の配備で上書きされる。Worker の Settings → Variables and Secrets を本人に見てもらい、名前を照らす。secret は配備しても残る。

## 5. Node と認証

**到達状態**: Node.js が要件を満たし、モード B・C では `cf` にサインイン済み。

```bash
node -v              # 22.23.4 以上。奇数メジャー（23・25 など）は非対応
npx cf auth whoami   # アカウント名やメールは会話に写さない
```

- 未サインインなら、本人に `npx cf auth login` を実行してもらう（ブラウザでの承認が要る）。wrangler のログインは引き継がれない
- `CLOUDFLARE_API_TOKEN` があると、そちらが優先される。`cf` は `.env` からも読む
- 複数のアカウントに入れるときは、`cloudflare.config.ts` の `accountId` か `CLOUDFLARE_ACCOUNT_ID` で決める。公開リポジトリには ID を書かない
