# capslock-ime-toggle Specification

## Purpose
TBD - created by archiving change capslock-ime-toggle-both. Update Purpose after archive.

## Requirements

### Requirement: IME 切替（Microsoft IME / Google IME / フォールバック）

CapsLock キーの単押し（長押し閾値未満かつ二度押し窓内に 2 回目が来ない場合）により、検出された IME に応じた切替キーコードを送信して IME ON/OFF を切り替えなければならない（SHALL）。

#### Scenario: SC-01 単押しによる IME ON（Microsoft IME）

- **GIVEN** Microsoft IME 環境でスクリプトが有効である
- **WHEN** CapsLock キーを単押しする
- **THEN** `SendEvent` を優先して `{vkF3sc029}` を送信する

#### Scenario: SC-02 単押しによる IME OFF（状態非依存トグル）

- **GIVEN** IME が ON 状態でスクリプトが有効である
- **WHEN** CapsLock キーを単押しする
- **THEN** 現在の IME 状態に依存せず同一の IME トグルキーコードを送信する

#### Scenario: SC-03 Google IME 環境の自動検出と切替

- **GIVEN** Google 日本語入力のプロセスまたはウィンドウが存在する
- **WHEN** `DetectIME()` 実行後に CapsLock キーを単押しする
- **THEN** `CurrentIME` が `"Google"` と判定され、`{vkF3sc070}` を送信する

#### Scenario: SC-11 未知 IME 環境のデフォルトフォールバック

- **GIVEN** 既知 IME のプロセス・ウィンドウ・日本語キーボードレイアウトのレジストリ値が検出できない
- **WHEN** `DetectIME()` を実行する
- **THEN** `CurrentIME` は `"Default"` に設定され、送信時は `{vkF3sc029}` を使用する

#### Scenario: SC-12 送信失敗時のフォールバックとログ出力

- **GIVEN** 第一選択の `SendEvent` が例外を送出する
- **WHEN** `SendIMEToggle()` または `SendEscape()` を実行する
- **THEN** `WARN` ログ（`A_LastError` 含む）を出力した上で `SendInput` へフォールバックし、両方失敗した場合は `ERROR` ログを出力する

### Requirement: CapsLock ネイティブトグル（長押し）

CapsLock キーを `HoldThreshold`（既定 500ms）以上押し続けた場合、CapsLock 本来のトグル（英大文字固定 ON/OFF）を切り替えなければならない（SHALL）。

#### Scenario: SC-04 長押しによる CapsLock OFF→ON

- **GIVEN** CapsLock ネイティブ状態が OFF である
- **WHEN** CapsLock キーを 500ms 以上長押しする
- **THEN** `SetCapsLockState("On")` を優先して CapsLock を ON にし、失敗時は `Send("{CapsLock}")` へフォールバックする

#### Scenario: SC-05 長押しによる CapsLock ON→OFF

- **GIVEN** CapsLock ネイティブ状態が ON である
- **WHEN** CapsLock キーを 500ms 以上長押しする
- **THEN** `GetKeyState("CapsLock", "T")` の現在状態を反転し、`SetCapsLockState("Off")` で OFF に切り替える

### Requirement: Escape キー送信（二度押し）

CapsLock キーを `DoubleTapTimeout`（既定 300ms）以内の間隔で 2 回押下した場合、即座に Escape キーを送信しなければならない（SHALL）。単押し確定待ちタイマーは二度押し判定窓（`DoubleTapTimeout`）と競合してはならない（MUST NOT）。

#### Scenario: SC-06 二度押しによる Escape 送信

- **GIVEN** スクリプトが有効である
- **WHEN** CapsLock キーを 300ms 以内の間隔で 2 回押下する
- **THEN** 保留中の長押し・単押しタイマーをキャンセルし、即座に `{Escape}` を送信する

### Requirement: 判定ロジックと境界値制御（`DetermineAction`）

アクション判定ロジックは純粋関数 `DetermineAction(pressCount, timeSinceLastPress, isHeld, config)` として分離し、長押し閾値および二度押し閾値の境界値を正確に処理しなければならない（SHALL）。

#### Scenario: SC-07 長押し閾値未満（499ms）は単押し扱い

- **GIVEN** `HoldThreshold` が 500ms である
- **WHEN** 押下時間 499ms（`isHeld = false`, `pressCount = 1`）で判定する
- **THEN** `DetermineAction` は `"Toggle"` を返す

#### Scenario: SC-08 長押し閾値ちょうど（500ms）および超過（501ms）は長押し確定

- **GIVEN** `HoldThreshold` が 500ms である
- **WHEN** 押下時間 500ms または 501ms（`isHeld = true`）で判定する
- **THEN** `DetermineAction` は `"Ctrl"`（Native CapsLock Toggle）を返す

#### Scenario: SC-09 二度押し閾値以内（299ms / 300ms）は二度押し確定

- **GIVEN** `DoubleTapTimeout` が 300ms である
- **WHEN** 1 回目押下から 299ms 後に 2 回目を押下する（`isHeld = false`, `pressCount = 2`, `timeSinceLastPress = 299`）
- **THEN** `DetermineAction` は `"Escape"` を返す

#### Scenario: SC-10 二度押し閾値超過（301ms）は二度押し判定外

- **GIVEN** `DoubleTapTimeout` が 300ms である
- **WHEN** 1 回目押下から 301ms 後に押下する（`isHeld = false`, `pressCount = 2`, `timeSinceLastPress = 301`）
- **THEN** `DetermineAction` は `"Toggle"`（単押し扱い）を返す

### Requirement: ライフサイクル管理と他スクリプト共存

常駐スクリプトとして安全に起動・再起動・終了し、リソース（ホットキー・タイマー）をリークさせてはならない（MUST NOT）。

#### Scenario: SC-13 リロード・二重起動時のクリーン再起動

- **GIVEN** スクリプトが起動済みである
- **WHEN** 同一スクリプトを再起動する
- **THEN** `#SingleInstance Force` により旧インスタンスが終了し、新インスタンスが正常に初期化する

#### Scenario: SC-14 終了時のクリーンアップ（`OnExit`）

- **GIVEN** スクリプトが有効でホットキー・タイマーが登録されている
- **WHEN** `Cleanup`（`OnExit` コールバック）が発火する
- **THEN** ホットキーを解除し、全タイマーを停止し、状態をリセットする

#### Scenario: SC-15 他 AHK スクリプトとの共存

- **GIVEN** 他の AHK スクリプトが同時起動している
- **WHEN** `Init()` を実行する
- **THEN** `$CapsLock` / `$CapsLock Up` を `"On"` で登録し、異常終了せず共存動作する
