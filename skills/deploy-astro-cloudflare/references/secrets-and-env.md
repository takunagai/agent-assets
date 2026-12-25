# 環境変数と secret（v15 + cf）

値の「置き場所」と「読み取り方」を分けて整理する。

## 置き場所

| 種類 | 置き場所 | コミット |
|---|---|---|
| 公開してよい値 | `cloudflare.config.ts` の `bindings.text()`・`bindings.json()` | 可 |
| secret（本番） | 名前は `bindings.secret()` で宣言し、値は Cloudflare に登録する | 値は不可 |
| secret（ローカル） | `.dev.vars` | 不可（`.gitignore` に入れる） |
| ビルド時だけ使う値 | Workers Builds の Build variables and secrets | 対象外 |

```ts
import { bindings, defineConfig } from 'cf/config';

export default defineConfig({
  worker: {
    name: 'my-astro-app',
    compatibilityDate: '2026-12-01',
    env: {
      API_HOST: bindings.text('api.example.com'),
      API_KEY: bindings.secret(),
    },
  },
});
```

- **ダッシュボードで足した平文の変数は、次の `cf deploy` で上書きされる。** `cf` に `keep_vars` に当たる設定は無いので、`cloudflare.config.ts` に書く。secret は、設定に書いていなくても配備で消えない
- `bindings.secret()` で名前を宣言すると、手書きの型が要らなくなる。`.dev.vars` が無いローカルでは、dev のログに `Missing required secrets` の警告が出るが、動く
- 平文の変数と同じ名前の secret があると、変数が secret を置き換えて消す。名前を重ねない
- 秘密の値を、会話・コミット・PR・ログに載せない。マスク表示も使わず、キー名と有無だけを書く

## 本番の secret を登録する

本人が別ターミナルで行う。エージェントは実行せず、手順だけを案内する（`~/.claude/rules/secret-injection.md` があれば、先に読んで従う）。

```bash
npx cf workers secrets update <KEY> --worker <Worker 名>
```

先に `npx cf auth login` が要る。種類を聞かれたら `secret_text` を選ぶ（`secret_key` は暗号処理用の鍵）。入力待ちになってから値を貼って Enter を押す。入力は伏せ字になる。値をコマンドに書いたり、パイプで渡したりしない。

新しい値を入れると、その場で新しい版ができて本番に出る（deployments の `workers/triggered_by` は `secret`）。`delete` も新しい版を出す。前と同じ値を入れ直すと、成功と表示されるが新しい版はできない（2026-12-25 確認）。

登録済みかどうかは `npx cf workers secrets list --worker <Worker 名>` の名前で見る。

## 読み取り方

```ts
// バインディング（KV・D1・R2 など）と変数
import { env } from 'cloudflare:workers';
const kv = env.MY_KV;

// 型付きの変数・secret。astro.config の env.schema で定義する
import { API_KEY } from 'astro:env/server';
```

```js
// astro.config.mjs
import { defineConfig, envField } from 'astro/config';

export default defineConfig({
  env: {
    schema: {
      API_KEY: envField.string({ context: 'server', access: 'secret' }),
    },
  },
});
```

`import.meta.env` はビルド時に値が埋め込まれ、実行時の変数や secret を読めない。ビルドは通るのに本番で 500 になるときは、まずこれを疑う。`Astro.locals.runtime` は削除された API で、`cloudflare:workers` の `env` に置き換える。

## 環境ごとの配備（モード）

`cloudflare.config.ts` を関数形式にし、`mode` で設定を分ける。環境ごとの設定は合成されないので、モードごとに全体を返す。`name` を変えたときだけ、別の Worker になる。

```bash
npx cf build --mode staging
npx cf deploy --prebuilt
```

- `--prebuilt` は、ビルドしたときのモードを使う
- `cf` は `CLOUDFLARE_ENV` を見ない。wrangler の `--env staging` は `--mode staging` に置き換える
- `cf` は配備のとき、`.env` と `.env.<モード>` から API トークンなどの認証情報も読む

## Sessions

Sessions 用の KV は、名前 `SESSION` で自動で用意される。名前はアダプターの `sessionKVBindingName` で変えられる。使わないなら `astro.config` に `session: false` を書くと、KV も作られない。書き込みは、別の地域に伝わるまで最大 60 秒かかる。
