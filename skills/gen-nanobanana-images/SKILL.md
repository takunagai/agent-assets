---
name: gen-nanobanana-images
description: "Generate and edit images with Google Gemini image models (Nano Banana series): text-to-image, image editing, multi-turn refinement. Models: Nano Banana 3 (default, 1K to 8K), Pro (style-reference slots, premium quality), Lite (fastest 1K draft). Use when the user names Gemini / Nano Banana, or needs infographics and multi-turn edits with Gemini. NOT for: requests naming GPT Image 2 / ChatGPT, and generic \"generate an image\" requests with no model specified (both go to gpt-image-2)."
---

# Nano Banana Image Generation

## Overview

Generate and edit images using Google's Nano Banana series (GA). **Nano Banana 3** (`nb3`) is the default for most generation and editing. **Nano Banana Pro** (`pro`) is for work that needs its style-reference slots or premium quality. **Nano Banana 2 Lite** (`lite`) is for the fastest 1K drafts. Supports text-to-image generation, image editing with input images, and multi-turn iterative refinement with session persistence.

### Prerequisites

- **API Key**: `GEMINI_API_KEY` or `GOOGLE_API_KEY` environment variable (get at https://aistudio.google.com/apikey)
- **Runtime**: [uv](https://docs.astral.sh/uv/) required. Run the script with `uv run -q scripts/generate_image.py ...`; dependencies (`google-genai>=3.8.0,<4`, `Pillow`) are declared in the script's PEP 723 header, which is the source of truth (`requirements.txt` is kept for reference only). No manual `pip install` needed. SDK **>= 3.8.0, < 4 required** — 3.8.0 is the first release with the Nano Banana 3 `image/png` and `8K` options.
- **Billing**: Nano Banana 3 is available on the paid tier only
- **Paths**: `scripts/` is relative to the folder that contains this SKILL.md; use an absolute path when calling from elsewhere. Always pass `-o` (without it, images are saved into the current folder)

## Workflow Decision Tree

Determine which workflow to use:

1. **Want to create a new image from text?** → Go to [Text-to-Image Generation](#text-to-image-generation)
2. **Want to edit or modify an existing image?** → Go to [Image Editing](references/editing-and-style-reference.md)
3. **Want to apply a style from reference images?** → Go to [Style Reference](references/editing-and-style-reference.md) (Pro has official style-reference slots; all models accept references)
4. **Want to iteratively refine an image over multiple turns?** → Go to [Multi-Turn Editing](references/multi-turn-and-grounding.md) (nb3/pro/lite)
5. **Need factual/grounded image content?** → Go to [Google Search Grounding](references/multi-turn-and-grounding.md) (nb3/pro)
6. **Need image-based search results?** → Go to [Image Search Grounding](references/multi-turn-and-grounding.md) (nb3 only)

## Gathering Parameters

Before running the script, collect all required parameters from the user. Follow these principles:

### Non-Interactive Mode (Delegation / Complete Params) — Check This First

**Do NOT use AskUserQuestion when parameters are already sufficient.** Run the script immediately (with sensible defaults for anything unspecified) in these cases:

- **Called as an image-generation engine by another skill** (e.g. `gen-lifestyle-images`, `print-card-comp`). These skills pass a full prompt and flags; never interrupt them with AskUserQuestion.
- **The user's instruction already contains the needed parameters** (subject + any model/ratio/size they cared to specify). Fill unspecified params from defaults (model `nb3`, ratio `1:1`, no `-s` unless requested). When editing with `-i`, omit `-a` to keep the input ratio.

AskUserQuestion is **only** for interactive, brand-new requests where the subject or key parameters are genuinely missing.

### Information Collection Principles

1. **Do not re-ask what's already known** — If the user says "Pro で 16:9 の夕焼け", model (Pro), aspect ratio (16:9), and subject (sunset) are already determined. Only collect missing parameters.
2. **Ask for image description first** — If the user hasn't described what to generate, ask in plain text (AskUserQuestion choices can't express open-ended image descriptions well).
3. **Batch remaining parameters in a single AskUserQuestion** — Collect all missing options in one interaction to minimize back-and-forth.

**対話で不足パラメータを聞くとき**: [references/parameter-collection.md](references/parameter-collection.md) を Read（AskUserQuestion の質問表・モデル別フォローアップ・ワークフロー別の収集パターン）

### Prompt Assembly from Collected Parameters

After collecting all parameters, Claude should automatically build a 6-element prompt:

1. **User's description** → Expand into Subject + Action + Environment
2. **Selected Style** → Append as the Style element
3. **Composition and Lighting** → Claude supplements if not specified by the user
4. **Text rendering** → If "テキスト描画あり" is selected, ensure text portions are wrapped in double quotes
5. **Text language default** → 画像内に描画するテキストは、**ユーザーが言語を明示していない場合は日本語をデフォルト**とする。ただし以下の場合は英語または指定言語を使用:
   - ユーザーが英語（または他言語）で明示的に指定した場合（例: `"HELLO WORLD" と書いて`）
   - ブランド名・固有名詞がそのまま使われている場合（例: `"CAFE TOKYO"`）
   - 技術用語・プログラミング関連で英語が自然な場合
   - どちらが適切か判断が難しい場合は、AskUserQuestion でユーザーに確認する

Example: User says "夕焼けの海辺の灯台" + Style: Photorealistic + Ratio: 16:9
→ `"A lighthouse standing on a seaside cliff at sunset. Golden hour light casting long shadows across the rocky shore. Wide 16:9 cinematic framing. Photorealistic photography style."`

Example: User says "セールのバナーを作って" + テキスト描画あり
→ テキスト部分は `"夏のセール開催中"` のように日本語で生成（ユーザーが英語を指定していない限り）

Example: User says "PREMIUM COFFEE のロゴを作って"
→ `"PREMIUM COFFEE"` はブランド名として英語のまま使用

## Model Selection

Choose the right model for your task. All three are GA models:

| | nb3 (default) | pro | lite |
|---|---|---|---|
| Name | Nano Banana 3 | Nano Banana Pro | Nano Banana 2 Lite |
| Model ID | `gemini-nano-banana-3` | `gemini-3-pro-image` | `gemini-3.1-flash-lite-image` |
| Resolution | 1K / 2K / 4K / 8K | 1K / 2K / 4K | 1K |
| Aspect Ratios | 10 + 4 ultra (1:4, 4:1, 1:8, 8:1) | 10 | 10 |
| Thinking Levels (default) | minimal / medium / high (medium) | low / high | minimal / high (minimal) |
| Google Search / Image Search | Yes / Yes | Yes / No | No / No |
| 14 reference images | 10 objects + 4 persons | 6 objects + 5 persons + 3 style | 14 objects |
| Input / output token limit | 131,072 / 65,536 | 65,536 / 32,768 | 65,536 / 4,096 |

`flash2` is accepted as an alias of `nb3`, so existing settings keep working.

**Recommendation**: Use **nb3** (default) for most tasks. Use **Pro** only when you need the official style-reference slots (3) or consistency across 5 persons, or when text or fine detail breaks with nb3 (1K/2K costs about 2.7–4x nb3). Use **Lite** for drafts where speed matters most (1K costs the same as nb3, so it does not save money; Google says it is not suited to multiple reference images or multi-turn editing).

### Cost Guide (per image, Standard tier, 2026-12-24, source: https://aistudio.google.com/docs/pricing)

| Model | 1K | 2K | 4K | 8K |
|-------|-----|-----|-----|-----|
| nb3 | $0.0336 | $0.0504 | $0.113 | $0.3402 |
| Pro | $0.134 | $0.134 | $0.24 | — |
| Lite | $0.0336 | — | — | — |

These are image output costs only. Thinking (nb3: $7.50 per 1M tokens, default `medium`), input, and search are billed separately.

**Cost guardrail (agent)**: Before running any execution whose estimated cost exceeds **$0.5** (e.g. nb3 8K × 2, nb3 4K × 5, Pro 2K × 4), present the estimate (image count × unit price) to the user and confirm before generating.

## Prompt Construction

Build effective prompts using the **6-element structure**:

1. **Subject** - What to generate
2. **Action** - What it's doing
3. **Environment** - Setting/background
4. **Composition** - Camera angle, framing
5. **Lighting** - Light quality/direction
6. **Style** - Artistic style

**Describe the scene narratively and in the positive (Google official guidance)**: write what you *want* as flowing descriptive sentences, not a keyword list. Prefer "A serene misty forest at dawn with soft golden light" over "forest, mist, dawn, golden, 4k, best quality". If you must exclude something, state it as a positive alternative ("an empty street with no cars" rather than "no cars"). The script no longer auto-appends any negative constraints — add an `Avoid: ...` clause explicitly only when genuinely needed, or opt in via `config.json` (`negative_constraints`).

**Text rendering**: Wrap the exact text in double quotes — `"プレミアム"` — so the model renders it. Keep each text element to **one short string** (a heading + a short label at most; long body text belongs in Figma/Photoshop). Specify a font style when it matters (sans-serif / serif / handwritten). **画像内テキストのデフォルト言語は日本語**。ユーザーが英語や他言語を明示した場合、またはブランド名・固有名詞の場合はそのまま使用。判断が難しい場合はユーザーに確認する。**Always visually verify rendered text after generation** (see [Post-Generation Verification](#post-generation-verification)) — misrendered characters are common, especially in Japanese.

When using AskUserQuestion-collected parameters, incorporate the selected **Style** as the final style element of the prompt. See [Prompt Assembly from Collected Parameters](#prompt-assembly-from-collected-parameters) for the full assembly process.

For industry-specific templates and advanced techniques, see `references/prompt-engineering.md`.

## Post-Generation Verification

**After every generation, open each produced image with the Read tool and check:**

- **(a) Match** — Does the image match what was requested (subject, composition, ratio)?
- **(b) Text integrity** — Are any in-image text strings free of typos / garbled characters? Japanese text is especially prone to corruption.
- **(c) Breakage** — Any broken hands, faces, letters, or composition artifacts?

If in-image text is garbled, either **regenerate** (wrap the text in `「」`/double quotes, shorten it, specify font) or advise the user to **overlay the text afterward in Figma/Photoshop**. Do not deliver an image with garbled text without flagging it.

検証後、`open <path>` か Artifact でユーザーに見せてから承認を求める。

## Generation Record (生成記録.md) — Mandatory

**After every generation run (single image or batch), write a `生成記録.md` into the output directory.** Do this after Post-Generation Verification so the record can include the verification notes.

Rules:

- **One record file per output directory.** If `生成記録.md` already exists there (follow-up batch, multi-turn continuation), **append a new dated section** — never overwrite past records.
- **Keep the output directory clean**: images + `生成記録.md` (+ `session_*.json` for multi-turn) only. Redirect any execution logs to the scratchpad — never leave per-image `.log` files in the output directory.
- **Multi-turn sessions**: append each turn (prompt + produced file) as a subsection under the same record.
- Write the record **in Japanese**, with this structure:

```markdown
# <内容の短いタイトル> ─ 生成記録

- 生成日: YYYY-MM-DD
- スキル: gen-nanobanana-images
- モデル: <正式名>（`<model ID>`）
- 設定: アスペクト比 ／ 解像度 ／ 実行形態（-N 枚数・並列・マルチターン等）
- 料金目安: **約 $X.XX**（$<単価>/枚 × <枚数>。Cost Guide の表から算出し、tier と価格時点を添える）

## ユーザーの指示（原文）

> （ユーザーの依頼文をそのまま引用。スラッシュコマンド経由ならコマンドごと）

## 各画像の生成プロンプト

### <ファイル名> ─ <日本語の短い内容サマリ>

（実際に API へ送ったプロンプト全文をコードブロックで。入力画像 `-i`・参照画像 `-r` を使った場合はそのパスも記載）

## 検証メモ

（Post-Generation Verification で気づいた点: 破綻・文字化け・再生成推奨など。問題なしならその旨を 1 行）
```

## Text-to-Image Generation

Generate a new image from a text prompt.

### Basic Generation (nb3 — default)

```bash
uv run -q scripts/generate_image.py \
  -p "A red apple on a white marble surface. Soft studio lighting. Photorealistic." \
  -o ~/Downloads/<名前>
```

**Pro / テキスト描画 / `-N` 複数生成の実行例、全フラグ・制約・`config.json` の詳細**: [references/cli-and-config.md](references/cli-and-config.md) を Read

## Image Editing / Style Reference

**既存画像の編集（`-i`）や参照画像（`-r`）を使うとき**: [references/editing-and-style-reference.md](references/editing-and-style-reference.md) を Read（入力画像の上限・ロール別枚数・プロンプトの Tips）

## Multi-Turn Editing / Grounding

**`-c` / `--session` の継続編集、`-g` / `--image-search` を使うとき**: [references/multi-turn-and-grounding.md](references/multi-turn-and-grounding.md) を Read

## Error Handling

| Issue | Solution |
|-------|----------|
| No API key | Set `GEMINI_API_KEY` env var |
| Model not found | Model ID may have changed; run `--list-models` to check |
| No images in response | Prompt may be filtered; simplify content (script exits 2) |
| Rate limit / 5xx | Script classifies by `status_code` and auto-retries with backoff (max 3) |
| 4K / 8K timeout | Auto-adjusted to 420s when `--image-size` is `4K` or `8K` |
| `--thinking-level low` with nb3 | Not accepted (the API returns 400 for `low`); the script stops before calling. Use `minimal` / `medium` / `high` |
| Old-format session cannot be continued | The session predates the Interactions API; start a new one with `-c` |
| Import error | Run via `uv run -q scripts/generate_image.py ...` (do not call `python3` directly; dependencies come from the PEP 723 header) |

For detailed error codes and API specifications, see `references/api-reference.md`.

## Dependencies

Dependencies are declared in the PEP 723 header of `scripts/generate_image.py` (`google-genai>=3.8.0,<4`, `Pillow>=10.0.0`) and resolved automatically by `uv run`. `requirements.txt` mirrors them for reference; keep the two in sync when bumping versions.
