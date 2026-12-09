# Design: capslock-ime-fast-tap

## Context

背景・課題は [proposal.md](./proposal.md) の Why を参照。
現行の `Scripts/utils/CapsLockIME.ahk` は、`CapsLockIMEConfig`・`CapsLockIMEAdapter`（外部 OS / AHK ランタイム境界）・`CapsLockIMEState`・純粋判定関数（`DetermineAction` / `IsHoldDuration`）・イベントハンドラ群で構成されている。
本変更ではこのレイヤ分離とテスト容易性を維持しつつ、単押し判定の応答性・耐障害性・可観測性を改善する。

## Goals / Non-Goals

**Goals:**

- 単押し離上後の最大待機時間を `300ms` → `200ms` へ短縮する。
- 離上時に残余時間が `0ms` 以下（長押し未確定）の場合、タイマー・監視フックを経由せず即座に IME 切替を実行する。
- 待機中に CapsLock および修飾キー単体以外の物理キーが押下された場合、キー入力を阻害せず単押しを即時確定（フラッシュ）する。
- `SendEvent` のデフォルトキー遅延（10ms）および `Sleep(0)` を `SetKeyDelay(-1, -1)`（初期化時＋送信スレッド側）で解消する。
- 外部キー送信の遅延・割り込み・フック失敗・重複起動に対するレースコンディション・状態破壊・ゾンビフックリークを構造的に防止する。
- 本番障害を 1 分以内に切り分けられる診断ログ出力仕様を整備する。

**Non-Goals:**

- キー入力を捕捉・一時保留して順序制御する破壊的フック（修飾キー互換性・取りこぼしリスク回避のため非採用）。
- 既存の `SendEvent` → `SendInput` フォールバック方針（UIPI 回避）の変更。

## Decisions

### 1. `DoubleTapTimeout` 短縮と設定定数の整理

- **決定**:
  - `CapsLockIMEConfig.DoubleTapTimeout` を `300` → `200` (ms) に変更する。
  - 未使用だった `CapsLockIMEConfig.TapTimeout` は削除する。
  - 送信遅延設定として `CapsLockIMEConfig.SendKeyDelay := -1` および `CapsLockIMEConfig.SendKeyDuration := -1` を追加し、一部 RDP 環境等で調整が必要な場合に定数変更のみで対応可能にする。
- **理由**: 200ms は意図的な二度押しを十分許容しつつ単押し待機上限を 100ms 削減できる実用的なバランス点であり、設定定数一元管理により将来の調整も容易になる。
- **代替案**: 150ms（二度押し失敗率が増える）、二度押し廃止（案A、要件外）。

### 2. 残余時間計算と修飾キー除外の純粋関数化

- **決定**: 以下の純粋関数を追加する。
  1. `CalcTapWaitMs(elapsedMs, config := "")`:
     - `elapsedMs < 0` の場合（OS ティック異常等）は `0` にクランプして安全に `cfg.DoubleTapTimeout` を返す。
     - `waitMs := cfg.DoubleTapTimeout - clampedElapsed`
     - `waitMs <= 0` の場合は `0` を返し、それ以外は `waitMs` を返す。
  2. `IsIgnoredFlushVk(vk)`:
     - CapsLock（`0x14`）および修飾キー（`0x10`: Shift, `0x11`: Ctrl, `0x12`: Alt, `0xA0`/`0xA1`: L/RShift, `0xA2`/`0xA3`: L/RCtrl, `0xA4`/`0xA5`: L/RAlt, `0x5B`/`0x5C`: L/RWin）であれば `true`、それ以外は `false` を返す。
- **理由**: 境界値（`-1 / 0 / 199 / 200 / 201ms`）および修飾キー除外ロジックを純粋関数として単体テスト可能にし、300〜499ms 押下時の不要な 1 ティック遅延とショートカット誤爆を完全に排除する。

### 3. 【重要】送信前リセット（`ConfirmSingleTap`）による割り込み耐性確保

- **決定**: 単押し確定処理を共通関数 `ConfirmSingleTap(reason)` に集約し、**外部 I/O（`SendIMEToggle()`）の実行前に必ず状態リセットを完了させる**。
  ```ahk
  ConfirmSingleTap(reason) {
      Log("ConfirmSingleTap (" reason ") -> Reset state then IME toggle", "DEBUG")
      CapsLockIMEState.Reset()
      SendIMEToggle()
  }
  ```
  - `CapsLockDownHandler` の判定窓超過遅延フラッシュ経路（`timeSinceLastPress > DoubleTapTimeout` かつ `TapTimer` 稼働中）も同様に、先に `CapsLockIMEState.CancelTapTimer()`（フック停止含む）・`shouldFlush := (!IsHeld && PressCount == 1)` 退避・`PressCount := 0`・`LastPressTime := 0` を行ったうえで `if (shouldFlush) SendIMEToggle()` を実行し、送信直後に `if (!CapsLockIMEState.IsPressed) return` ガード（`[HOLD-01]` 対応：送信中に物理離上が割り込んでいた場合は新規押下状態と `HoldTimer` を後からセットせず安全終了する）を通過した場合のみ新規押下状態（`PressCount := 1`, `LastPressTime := currentTime`, `HoldTimer`）を確立する。
- **理由**: AHK v2 は疑似マルチスレッド（割り込み型）であるため、`SendIMEToggle()` がフォアグラウンドアプリや IME の応答待ちで数秒ブロックしている間に次の `CapsLock` ホットキーが割り込むと、送信後リセット方式では `PressCount == 1` 残存による Escape 誤爆や、復帰時の `Reset()` による新規 `HoldTimer` 破壊が発生する。先に状態をクリーンにしてから外部 I/O を呼ぶことで、二度押し経路（`Reset()` → `SendEscape()`）と同一の割り込み安全性を担保する。

### 4. 非破壊他キー監視フック（`InputHook("V L0 I1")`）と統一 I/F 契約

- **決定**: フックインスタンスの所有権を `CapsLockIMEState.TapFlushHook` に一本化し、`CapsLockIMEAdapter` と `CapsLockIMEState` の I/F を以下に統一する。
  - **`CapsLockIMEAdapter`（OS ランタイム境界）**:
    - `static CreateTapFlushHookFn := (onKeyDown) => CapsLockIMEAdapter._CreateDefaultTapFlushHook(onKeyDown)`
      - 実ランタイム実装 `_CreateDefaultTapFlushHook(onKeyDown)`:
        1. `ih := InputHook("V L0 I1")`（`V`: Visible 非破壊通過、`L0`: バッファ蓄積無効化、`I1`: `MinSendLevel = 1` で自スクリプトの `SendLevel = 0` 送信を構造的に無視）
        2. `ih.KeyOpt("{All}", "N")`
        3. `ih.KeyOpt("{CapsLock}{LShift}{RShift}{LCtrl}{RCtrl}{LAlt}{RAlt}{LWin}{RWin}", "-N")`
        4. `ih.OnKeyDown := onKeyDown`
        5. `ih.Start()`
        6. `return ih`
    - `static StopTapFlushHookFn := (hookObj) => hookObj.Stop()`
  - **`CapsLockIMEState`（状態・ライフサイクル管理）**:
    - `static TapFlushHook := 0`
    - `static StartTapFlushHook()`:
      - 重複起動によるゾンビフック防止のため、冒頭で必ず `this.StopTapFlushHook()` を呼び出して既存アクティブフックを停止する。
      - `try` で `this.TapFlushHook := CapsLockIMEAdapter.CreateTapFlushHookFn.Call(OnOtherKeyDown)` を実行。失敗時は `this.TapFlushHook := 0` のまま `WARN` ログ（`err.Message`, `A_LastError`）を出力し、`TapTimer` のみで継続する。
    - `static StopTapFlushHook()`:
      - `if (!this.TapFlushHook)` なら即 return。
      - `hookObj := this.TapFlushHook` をローカル退避し、**先に `this.TapFlushHook := 0` をクリア**してから `try CapsLockIMEAdapter.StopTapFlushHookFn.Call(hookObj)` を呼ぶ。例外時は `WARN` ログ（`err.Message`, `A_LastError`, 取得可能なら `InProgress`/`EndReason`）を出力し参照リークを残さない。
    - `static CancelTapTimer()`: `SetTimer(TapTimerCallback, 0)`, `this.TapTimer := 0`, **`this.StopTapFlushHook()`** を一括実行する。
    - `static Reset()`: `CancelHoldTimer()`, `CancelTapTimer()`（フック停止含む）および全状態フィールドを初期化する。
  - **コールバック `OnOtherKeyDown(ih, vk, sc)`**:
    - ガード条件（4重防御）:
      1. `!CapsLockIMEState.TapTimer` → `Ignored:TapTimerInactive`
      2. `CapsLockIMEState.IsPressed` → `Ignored:KeyPressed`
      3. `ih != CapsLockIMEState.TapFlushHook` → `Ignored:HookMismatch`（旧/ゾンビフックからの遅延通知を完全遮断）
      4. `IsIgnoredFlushVk(vk)` → `Ignored:IgnoredVk`（CapsLock・修飾キーの多層防御）
    - 全ガード通過時: `DEBUG` ログ（`vk`/`sc`）を出力し、`ConfirmSingleTap("OtherKeyFlush")` を呼び出す（内部で `Reset()`＝フック/タイマー停止＋状態初期化を完了した後に `SendIMEToggle()`）。
- **代替案**: 非 Visible `InputHook("")` による一時捕捉＋再送方式（修飾キー・IME 変換キーの互換性破綻リスクが高いため不採用）。

### 5. `SetKeyDelay(-1, -1)` とスレッドローカル確実適用

- **決定**:
  - `CapsLockIMEAdapter.SetKeyDelayFn := (delay := -1, pressDuration := -1) => SetKeyDelay(delay, pressDuration)` を追加する。
  - 共通ヘルパー `ApplyFastKeyDelay()` を設け、`try CapsLockIMEAdapter.SetKeyDelayFn.Call(CapsLockIMEConfig.SendKeyDelay, CapsLockIMEConfig.SendKeyDuration)` を呼び、失敗時は `WARN` ログ（`err.Message`, `A_LastError`）を出力して処理を継続する。
  - `Init()`（auto-execute スレッドへの既定値設定）と、**`SendIMEToggle()` / `SendEscape()` の `SendEvent` 実行直前**の双方で `ApplyFastKeyDelay()` を呼ぶ。
- **理由**: AHK v2 で `SetKeyDelay(0, -1)` は `Sleep(0)` を伴うが、`SetKeyDelay(-1, -1)` が完全無遅延である。また `SetKeyDelay` はスレッドローカル設定であるため、別スレッドや `#Include` 経由起動でも送信経路で確実に無遅延が効くようにする。

### 6. データフロー・状態遷移・診断ログ（可観測性）仕様

```text
[CapsLock Down]
  ├─ DoubleTapTimeout(200ms) 以内の2回目 -> Reset()(Hold/Tap/Hook全停止) -> IsPressed:=true -> SendEscape()
  └─ 1回目(or 窓超過)
       ├─ 窓超過かつ TapTimer 稼働中 -> CancelTapTimer()(Hook停止) -> shouldFlush退避 -> PressCount:=0, LastPressTime:=0 -> if(shouldFlush) SendIMEToggle()
       └─ PressCount++, LastPressTime:=now -> HoldTimer(-500) 開始

[CapsLock Up]
  ├─ CancelHoldTimer()
  ├─ IsHeld == true -> Reset()
  └─ PressCount == 1:
       ├─ CalcTapWaitMs(elapsed) <= 0 -> Log(DEBUG: ImmediateConfirm) -> ConfirmSingleTap("UpImmediate")
       └─ waitMs > 0 -> Log(DEBUG: TimerWait) -> TapTimer(-waitMs) 開始 -> StartTapFlushHook()

[TapTimer 待機中のイベント]
  ├─ 他キー押下 -> OnOtherKeyDown(ih, vk, sc) -> 4重ガード通過 -> ConfirmSingleTap("OtherKeyFlush")
  ├─ TapTimerCallback 発火 -> ガード通過 -> CancelTapTimer()(Hook停止) -> DetermineAction()=="Toggle" -> ConfirmSingleTap("TapTimer")
  └─ CapsLock 再押下 (<=200ms) -> DownHandler が Reset()(Hook/Timer停止) -> SendEscape()
```

- **診断ログ仕様（MTTR 短縮）**:
  - `Init()` 完了時 (`INFO`): `DoubleTapTimeout`, `HoldThreshold`, `SendKeyDelay`/`SendKeyDuration`, `ApplyFastKeyDelay` 結果を出力。
  - `CapsLockUpHandler` (`DEBUG`): `elapsed=<ms>ms waitMs=<ms>ms path=<ImmediateConfirm|TimerWait>` を出力。
  - `OnOtherKeyDown` (`DEBUG`): `vk=0x<hex> sc=0x<hex> result=<Flushed|Ignored:TapTimerInactive|Ignored:KeyPressed|Ignored:HookMismatch|Ignored:IgnoredVk>` を出力。
  - 異常系 (`WARN`): `StartTapFlushHook` / `StopTapFlushHook` / `ApplyFastKeyDelay` 失敗時に `err.Message` と `A_LastError`（`Stop` 時は取得可能な `InProgress` / `EndReason` も併記）を出力。

### 7. 常駐スクリプトのライフサイクル

- **起動 (`Init`)**: `ApplyFastKeyDelay()` → `DetectIME()` → `$CapsLock` / `$CapsLock Up` 登録（失敗時ロールバック）→ `OnExit(Cleanup)` → 状態同期 → `IsEnabled := true` → 設定サマリ `INFO` ログ。
- **終了 (`Cleanup`)**: `IsEnabled := false` → ホットキー解除 → `CapsLockIMEState.Reset()`（`HoldTimer`・`TapTimer`・`TapFlushHook` をすべて停止・参照破棄）。
- **リロード・二重起動**: `#SingleInstance Force` により旧インスタンスの `OnExit(Cleanup)` が発火し全リソースを解放した後に新インスタンスが起動する。

## Risks / Trade-offs

- **[Risk] `InputHook("V L0 I1")` は非破壊のため、CapsLock 離上から数ミリ秒以内に文字キーを打鍵した場合、最初の 1 文字のみ切替前の IME 状態で入力される可能性がある** → **Mitigation**: `DoubleTapTimeout` 200ms 待機や `SetKeyDelay` 10ms を排除し、`OnKeyDown` 発火と同時に最小遅延で `SendIMEToggle()` を送ることで発生頻度を極小化する。キー入力ブロックによる入力ロストより安全性を優先する。
- **[Risk] `DoubleTapTimeout` を 300ms → 200ms に短縮することで、ゆっくりした二度押しが単押し 2 回と判定される場合がある** → **Mitigation**: `CapsLockIMEConfig.DoubleTapTimeout` として設定を一元管理しているため定数 1 箇所で調整可能。
- **[Risk] `SetKeyDelay(-1, -1)` が一部 RDP / レガシーアプリで取りこぼされる可能性** → **Mitigation**: `CapsLockIMEConfig.SendKeyDelay` / `SendKeyDuration` を設定定数化し、必要時に `0` や `10` へ調整可能とする。
- **[Risk] `InputHook` の重複起動や停止漏れによるゾンビフックリーク** → **Mitigation**: `StartTapFlushHook()` 冒頭の既存停止、`StopTapFlushHook()` での先クリア、`OnOtherKeyDown` の `ih == TapFlushHook` 一致チェック、`CancelTapTimer()` / `Reset()` / `Cleanup()` 全経路での停止、および実ランタイムスモークテストで防止する。
