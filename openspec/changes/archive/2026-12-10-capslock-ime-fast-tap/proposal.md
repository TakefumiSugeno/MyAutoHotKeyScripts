# Proposal

- **規模レベル**: `L2`（既存機能の仕様変更・応答性改善）
- **変更種別**: `feat`（機能改善 / 仕様変更）
- **対象ファイル**: `Scripts/utils/CapsLockIME.ahk`

## Why

`Scripts/utils/CapsLockIME.ahk` の単押し IME 切替において、二度押し（Escape）判定のための待機窓（`DoubleTapTimeout = 300ms`）が常に経過するまで IME 切替が遅延し、さらに待機中の他キー押下でも確定されないため、日常の日本語/英語切替で体感的に遅く感じる問題がある。二度押し Escape 機能と長押し CapsLock 機能を維持したまま、単押し時の体感遅延を大幅に低減する必要がある（案B）。

## What Changes

- **二度押し判定窓の短縮**: `DoubleTapTimeout` の既定値を `300ms` から `200ms` へ短縮する（コード上の `CapsLockIMEConfig.DoubleTapTimeout` で調整可能。未使用だった `TapTimeout` は削除して設定の一貫性を保つ）。
- **残余時間 0ms 以下の即時確定**: 離上時に `elapsed >= DoubleTapTimeout`（`waitMs <= 0`）かつ長押し未確定（`IsHeld = false`）である場合、`SetTimer`・監視フックを経由せず即座に単押しを確定し IME 切替を実行する。
- **待機中の他キー押下による非破壊即時フラッシュ**: 単押し確定待ち（`TapTimer` 稼働中）に CapsLock および修飾キー単体（`Shift`/`Ctrl`/`Alt`/`Win`）以外の物理キーが押下された場合、タイマーと監視フックを停止・状態リセットしたうえで即座に IME 切替を実行し、他キー入力自体は阻害せず通過させる（`InputHook("V L0 I1")` 採用。キー取りこぼし防止を優先し、極短時間の同時打鍵で最初の 1 文字のみ旧 IME となる既知制約を許容する）。
- **送信遅延の最小化**: 初期化時およびキー送信経路で `SetKeyDelay(-1, -1)` を適用し、`SendEvent` 実行時のデフォルト遅延（10ms）および `Sleep(0)` を解消する。

## Non-goals

- 二度押し（Escape）機能や長押し（CapsLock ネイティブトグル）機能の廃止・別キーへの移設
- キー入力を一時ブロックして再送する破壊的フック（修飾キー互換性・キー取りこぼしリスクを避けるため非破壊 `InputHook("V L0 I1")` を採用）
- `Scripts/utils/CapsLockEnhancer.ahk` など他スクリプトの変更
- GUI 設定画面・トレイメニュー・外部設定ファイル（`.ini` / JSON）の追加

## Capabilities

### New Capabilities

（なし）

### Modified Capabilities

- `capslock-ime-toggle`:
  - 単押し IME 切替の応答性要件を追加（残余待機あり通常完了・残余時間 0ms 以下即時確定・待機中の他キー押下による非破壊即時フラッシュ・遅延フラッシュ時のフック停止・排他制御・フック起動失敗時フェイルセーフ）
  - `DoubleTapTimeout` の既定値（`300ms` → `200ms`）および既定境界シナリオ（`199ms`/`200ms`/`201ms`）を追加（既存 `300ms` シナリオはカスタム `config` 注入の汎用境界検証として保持）
  - ライフサイクル終了・状態リセット時の他キー監視フック停止（リーク防止）および `SetKeyDelay(-1, -1)` による送信遅延最小化要件を追加

## Acceptance Criteria

- **AC-01（判定窓短縮と通常タイムアウト完了）**: **GIVEN** スクリプトが有効で `DoubleTapTimeout` が `200ms` である **WHEN** CapsLock を単押し（50ms で離上）し他キーも 2 回目も押さない **THEN** 残余 `150ms` で `TapTimer` と監視フックが起動され、200ms 経過後に監視フックを停止・状態リセットしたうえで IME トグルキーが 1 回送信される。
- **AC-02（残余 0ms 以下の即時確定）**: **GIVEN** スクリプトが有効である **WHEN** CapsLock を `200ms` 以上押下し長押し未確定（`IsHeld = false`）のまま離上する **THEN** `TapTimer`・監視フックを起動せず、状態をリセットしたうえで即座に IME トグルキーが 1 回送信される。
- **AC-03（他キー押下による非破壊即時フラッシュと修飾キー保護）**: **GIVEN** 単押し離上後、`TapTimer` と監視フックが待機中である **WHEN** CapsLock および修飾キー単体（`Shift`/`Ctrl`/`Alt`/`Win`）以外の物理キー（例: `a`）を押下する **THEN** 他キー入力をブロックせず通過させたまま、`TapTimer` と監視フックが即座に停止・状態リセットされ、IME トグルキーが 1 回だけ送信される。修飾キー単体押下ではフラッシュしない。
- **AC-04（二度押し Escape の維持）**: **GIVEN** スクリプトが有効である **WHEN** `200ms` 以内に CapsLock を 2 回押下する **THEN** 監視フックと待機タイマーが停止され、IME トグルは送信されず即座に `{Escape}` が送信される。
- **AC-05（送信遅延最小化とフェイルセーフ）**: **GIVEN** スクリプト起動および送信時 **WHEN** `Init()` および `SendIMEToggle()` / `SendEscape()` を実行する **THEN** `SetKeyDelay(-1, -1)` が適用される。また、監視フック起動や `SetKeyDelay` が例外で失敗しても `WARN` ログ出力のうえ安全に継続動作する。

## Impact

- 実装: `Scripts/utils/CapsLockIME.ahk`（`CapsLockIMEConfig`, `CapsLockIMEAdapter`, `CapsLockIMEState`, `CalcTapWaitMs`, `IsIgnoredFlushVk`, `ApplyFastKeyDelay`, `ConfirmSingleTap`, `OnOtherKeyDown`, `CapsLockDownHandler`, `CapsLockUpHandler`, `TapTimerCallback`, `Init`, `Cleanup`）
- テスト: `Tests/lib/Mocks.ahk`, `Tests/unit/CapsLockIMETests.ahk`, `Tests/integration/CapsLockIMEIntegrationTests.ahk`, `Tests/integration/CapsLockIMELifecycleTests.ahk`
- 仕様: `openspec/specs/capslock-ime-toggle/spec.md`（Archive 時にデルタ反映）
- ビルド成果物: `build/CapsLockIME.exe`（Ahk2Exe コンパイル検証）
