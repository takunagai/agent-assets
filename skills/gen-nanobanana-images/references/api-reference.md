# Nano Banana API Reference

## Model Specifications

GA models:

| | nb3（既定） | pro | lite |
|---|---|---|---|
| 正式名 | Nano Banana 3 | Nano Banana Pro | Nano Banana 2 Lite |
| モデル ID | `gemini-nano-banana-3` | `gemini-3-pro-image` | `gemini-3.1-flash-lite-image` |
| 解像度 | 1K / 2K / 4K / 8K | 1K / 2K / 4K | 1K |
| 縦横比 | 10 + 超縦横長 4 | 10 | 10 |
| 思考レベル（既定） | minimal / medium / high（medium） | low / high | minimal / high（minimal） |
| Google 検索 / 画像検索 | 可 / 可 | 可 / 不可 | 不可 / 不可 |
| 参照画像 14 枚の内訳 | 物体 10 + 人物 4 | 物体 6 + 人物 5 + スタイル 3 | 物体 14 |
| 入力 / 出力トークン上限 | 131,072 / 65,536 | 65,536 / 32,768 | 65,536 / 4,096 |

### 旧モデル（廃止）

- `gemini-2.5-flash-image`（旧 Flash）: 公式で「レガシー」。**2027-03-15 に停止**。本スキルからは削除済み。下書き用途は Lite を使う。
- `gemini-3.1-flash-image`: **2026-10-06 から非推奨**（停止日は未発表）。廃止予定表の移行先は `gemini-nano-banana-3`。旧名 `flash2` で始めた過去のセッションは、記録されたこのモデルのまま続く（モデルは開始時に固定）。ただし 1K 未満の解像度で始めたセッションは続けられないため、`-c` で作り直す。
- `gemini-3.1-flash-image-preview` / `gemini-3-pro-image-preview`（preview ID）: 2026-05-28 に deprecated 告知、**2026-06-25 shutdown**。`--list-models` には preview ID がまだ列挙されることがあるが常用してはならない。

## Pricing（画像 1 枚あたり, Standard tier, 2026-12-24, 出典 https://aistudio.google.com/docs/pricing）

| Model | 1K | 2K | 4K | 8K |
|-------|-----|-----|-----|-----|
| nb3 | $0.0336 | $0.0504 | $0.113 | $0.3402 |
| Pro | $0.134 | $0.134 | $0.24 | — |
| Lite | $0.0336 | — | — | — |

画像の出力分だけの値。思考（nb3 は $7.50 / 100 万トークン、既定 medium）、入力、検索は別に掛かる。

## Aspect Ratios

**Standard (all models)**: `1:1`, `3:2`, `2:3`, `3:4`, `4:3`, `4:5`, `5:4`, `9:16`, `16:9`, `21:9`

**Extended (nb3 only)**: `1:4`, `4:1`, `1:8`, `8:1`

## Interactions API

The skill calls the **Interactions API** (`client.interactions.create`). The official docs treat the older `generate_content` path as legacy, but it remains available.

### Request

```python
from google import genai
import base64

client = genai.Client(
    api_key=api_key,
    http_options={"api_version": "v1beta", "retry_options": {"attempts": 1}},
)

interaction = client.interactions.create(
    model="gemini-nano-banana-3",
    input=input_blocks,                 # str, or list[dict] (see below)
    response_format={"type": "image", "aspect_ratio": "16:9", "image_size": "2K", "mime_type": "image/png"},
    # optional, only when needed:
    tools=[{"type": "google_search", "search_types": ["web_search"]}],
    generation_config={"thinking_level": "high"},   # lowercase; nb3: minimal | medium | high
    previous_interaction_id=prev_id,    # multi-turn continuation
    store=store,                        # single-shot: False; multi-turn: omit (server default true)
)
```

All arguments are flat keyword arguments — there is **no** `config=GenerateContentConfig(...)` wrapper. `response_modalities` and `response_format.delivery` are not passed. For nb3, set `mime_type` to `image/png` explicitly: when it is omitted, an opaque image comes back as JPEG. Pro and Lite get no `mime_type`, and a non-PNG result is converted to PNG locally.

### Input blocks

`input` is either a plain string (text-only) or a list of typed blocks. Images **must** be explicit base64 strings — raw `bytes` are not auto-converted (only PathLike/IO are):

```python
input_blocks = [
    {"type": "image", "data": base64.b64encode(img_bytes).decode("ascii"), "mime_type": "image/png"},
    # ... more -i / -r images ...
    {"type": "text", "text": full_prompt},   # text goes last
]
```

Supported image MIME types: `image/png`, `image/jpeg`, `image/webp`, `image/heic`, `image/heif`.

### response_format

```python
response_format = {"type": "image"}
if aspect_ratio:                          # not sent when editing (-i) without -a
    response_format["aspect_ratio"] = aspect_ratio
if mime_type:                             # "image/png" for nb3
    response_format["mime_type"] = mime_type
if image_size:
    response_format["image_size"] = image_size
```

When `-i` is given without `-a` (and `config.json` sets no `aspect_ratio`), `aspect_ratio` is not sent, so the output follows the input image's ratio.

### tools (search grounding)

```python
# -g only:             search_types = ["web_search"]
# --image-search only: search_types = ["image_search"]
# both:                search_types = ["web_search", "image_search"]
tools = [{"type": "google_search", "search_types": search_types}]
```

Validation is unchanged: Lite supports no grounding, `image_search` is nb3 only. The old typed `types.Tool(googleSearch=...)` / `types.SearchTypes` classes are no longer used.

### thinking

Pass `generation_config={"thinking_level": level}` with a **lowercase** value. Allowed values are model-specific: nb3 `minimal`/`medium`/`high` (default `medium`; `low` returns 400), pro `low`/`high`, lite `minimal`/`high` (default `minimal`).

### Response parsing

```python
interaction.id            # continuation key for multi-turn — always capture it

for step in interaction.steps:
    if step.type == "model_output":
        for block in step.content:
            if block.type == "image":
                data = block.data          # base64 string
                mime = block.mime_type
            elif block.type == "text":
                text = block.text

# convenience fallbacks if the steps walk yields no image:
interaction.output_image   # first image block
interaction.output_text    # concatenated text
```

Saving: `base64.b64decode(data)` → open with PIL → save as PNG (falls back to writing raw bytes with a mime-derived extension if PIL cannot open it). If no image block is present, the prompt was likely filtered — the script warns and exits 2.

**Note**: The `interaction.outputs[-1]` pattern seen in some older external write-ups is a retired schema (removed 2026-06-08). Use the `steps` walk plus the `output_image`/`output_text` convenience properties shown above.

### Multi-turn and store

- Capture `interaction.id` each turn; the next turn sets `previous_interaction_id` to the previous id.
- **store**: single-shot generations send `store=False` (no retention needed). Multi-turn (`-c`/`--session`) **omits** `store` and relies on the server default — `store` is **true** by default — which retains the interaction so the `previous_interaction_id` chain works. No local history rebuild is needed; `-i`/`-r` may be sent on continuation turns.
- **Retention**: stored interactions are kept for **55 days (Paid Tier)** or **1 day (Free Tier)**; Paid can change this to 7/14/28/55 days in AI Studio. Session continuation is valid only within that window — an expired session fails to continue, so restart it with `-c`.

### Error hierarchy

Retries are done only by the script: SDK-level retries are turned off (`retry_options.attempts = 1`), so one call is sent at most 3 times.

Interactions API exceptions live on a **separate hierarchy** from `google.genai.errors.APIError` (an internal compat-errors path). Do **not** import from that private path. Classify by duck-typing on `status_code`:

- `status_code == 429` or `>= 500` → retry with exponential backoff (max 3).
- `status_code is None` (network / timeout) → retry.
- other 4xx → raise immediately.

Substring matching on the message (`"400" in str(e)`) is not used anywhere.

## Legacy (generate_content era)

Earlier builds used `client.models.generate_content` with `types.GenerateContentConfig(imageConfig=..., thinkingConfig=..., tools=[types.Tool(googleSearch=...)])`, parsed `response.candidates[0].content.parts`, and threaded **thought signatures** (base64-stored raw bytes, key `thought_signature_b64`) through session files for Pro multi-turn. The Interactions API removes all of that: server-side `previous_interaction_id` replaces thought signatures, so sessions created that way (a `history` key, no `version`) cannot be continued. `generate_content` remains available as the Core API but is not used by this skill.

## Error Codes

| HTTP Code | Cause | Resolution |
|-----------|-------|------------|
| 400 | Invalid request (bad params) | Check parameters |
| 403 | Invalid API key or quota exceeded | Verify API key at aistudio.google.com |
| 404 | Model not found | Check model ID spelling |
| 429 | Rate limit exceeded | Wait and retry with exponential backoff |
| 500 | Internal server error | Retry after delay |
| 503 | Service temporarily unavailable | Retry with exponential backoff |

### Content Filtering

If the response contains no image parts, the prompt was likely filtered by safety settings. Try:
- Removing potentially sensitive content from the prompt
- Using more neutral language
- Avoiding copyrighted characters or real persons

## Constraints Summary

| Constraint | Value |
|-----------|-------|
| Max inline size | インラインは 1 リクエスト 100 MB（スクリプトは合計 70 MB で止める） |
| Max images per prompt (all models) | 14 |
| Image sizes (nb3) | 1K, 2K, 4K, 8K |
| Image sizes (Pro) | 1K, 2K, 4K |
| Image sizes (Lite) | 1K only |

`generation_config.max_output_tokens` は送らない（公式が、失敗の原因になるとしている）。

## この CLI が対応していない nb3 の機能

透過背景・アップスケール・層への分解・レイヤー SVG・マスク編集・知覚マップ。公式ガイド: https://aistudio.google.com/docs/image-generation
