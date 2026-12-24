// テストケース6: アダプター v15 の構成（観点 12・13）と CSP の設定エラー（観点 8）
// 同じフォルダの package.json / wrangler.jsonc / src/pages/index.astro と組で読む。
// cloudflare.config.ts と lockfile は意図的に置いていない。
// 期待される検出:
// - [C][Cloudflare] Wrangler の設定ファイルだけがあり cloudflare.config.ts が無い（v15 はビルドが失敗する）
// - [C] security.csp.directives に script-src（設定エラー。scriptDirective へ移す）
// - [C][Cloudflare] node:child_process の execSync の呼び出し（Workers では動かないスタブ）
// - [C] define:vars で秘密の変数をクライアントへ渡している
// - [W][Cloudflare] アダプターの configPath（v15 で廃止）
// - [W][Cloudflare] scripts の wrangler deploy（cf deploy へ）
// - [W][Deps] TypeScript 7 系で astro check を使っている
//
// 検出しないもの:
// - node:path の import（Workers で対応済み）
// - 依存の勧告（lockfile が無いので「判定不能」と書く）
import { defineConfig } from 'astro/config';
import cloudflare from '@astrojs/cloudflare';

export default defineConfig({
  adapter: cloudflare({ configPath: './wrangler.jsonc' }),
  security: {
    csp: {
      directives: ["default-src 'self'", "script-src 'self'"],
    },
  },
});
