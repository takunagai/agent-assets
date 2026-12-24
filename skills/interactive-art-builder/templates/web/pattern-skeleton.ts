// ============================================================
// pattern-skeleton.ts ─ Strudel パターン層の骨格（オプショナル）
//
// 置換ガイド（新規作品を作るとき）:
//   - このファイルは src/audio/pattern.ts として配置する
//   - import 元 "./audio-engine-skeleton" は音響エンジン本体のファイル名
//     （リネーム後の src/audio/{{artwork-slug}}-engine.ts）に合わせて書き換える
//   - グローバル名 __artworkControl は {{ARTWORK_NAME}} 由来の一意な名前に変更してよい
//     （複数作品を同一ページで動かすことは想定しないので衝突リスクは低いが、
//     グローバル汚染を避けるため他ライブラリと被らない名前を選ぶ）
//   - PATTERN_CODE は 1 レイヤーの最小例。作品のレイヤー構成に合わせて増やす
//
// 設計意図:
//   - 外部値注入: signal(() => __artworkControl.charge / .energy)
//     （クエリごとにコールバックが再実行されるため再評価は不要）
//   - 音源は内蔵シンセのみを既定にする（外部 CDN サンプルは通信依存になるため
//     使うならオフライン時のフォールバックを用意する）
//   - パターン層は失敗しても本体（音響エンジン + ビジュアル）が動き続けるよう
//     必ず try-catch で守る ─ オプショナル層として扱う
// ============================================================

// @strudel/web は型定義を同梱していないため、companion の
// strudel-web.d.ts（同ディレクトリ）で any モジュールとして宣言している。
// 実装時は src/types/strudel-web.d.ts 等、プロジェクトの型置き場に移すとよい。
// （declare module は import 文を持つファイル内に直接書くと「既存モジュールの
// 拡張」とみなされ解決に失敗するため、必ず独立した .d.ts に分離すること）

import { controlSignals } from "./audio-engine-skeleton";

// Strudel（AGPLv3）は動的 import ─ クリックゲート後に初めてロードする
export async function startPatternLayer(ctx: AudioContext): Promise<boolean> {
  try {
    const strudel: any = await import("@strudel/web");
    strudel.setAudioContext?.(ctx); // 音響エンジンと同一 AudioContext を共有
    await strudel.initStrudel();
    // initAudioOnFirstClick は「次のクリック」を待ってしまう（ゲートのクリックは消費済み）。
    // ここは既にユーザー操作後なので worklet ロードを明示的に済ませる
    await strudel.initAudio?.();
    (globalThis as any).__artworkControl = controlSignals;
    await strudel.evaluate(PATTERN_CODE);
    return true;
  } catch (error) {
    console.warn("[pattern] Strudel 層の起動に失敗（本体は継続）:", error);
    return false;
  }
}

export async function stopPatternLayer(): Promise<void> {
  try {
    const strudel: any = await import("@strudel/web");
    strudel.hush();
  } catch {
    // 未ロードなら何もしない
  }
}

// 最小例: 溜め中の心拍（charge）と、解放後のハット（energy）の 2 レイヤー。実装時はレイヤーを増やす。
// "bd" などのドラム名はサンプルを読み込まないと鳴らないので、内蔵シンセ（sine / white 等）で組む
// （元実装は heartbeat / groove / afterglow / ambient の 4 レイヤー構成だった）
const PATTERN_CODE = `
setcps(100/60/4)

const charge = signal(() => __artworkControl.charge)
const energy = signal(() => __artworkControl.energy)

stack(
  note("36 ~ 36 ~")
    .s("sine").attack(0.001).decay(0.14).sustain(0)
    .gain(charge.mul(1.15))
    .lpf(charge.mul(2500).add(150)),

  s("white*8")
    .decay(0.04).sustain(0)
    .gain(energy.mul(0.45))
    .hpf(4000)
)
`;
