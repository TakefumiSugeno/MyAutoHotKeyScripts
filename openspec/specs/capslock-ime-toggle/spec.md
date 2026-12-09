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

CapsLock キーを `DoubleTapTimeout`（既定 200ms、コード上の設定定数で調整可能）以内の間隔で 2 回押下した場合、即座に Escape キーを送信しなければならない（SHALL）。単押し確定待ちタイマーおよび他キー監視フックは二度押し判定窓（`DoubleTapTimeout`）と競合してはならない（MUST NOT）。

#### Scenario: SC-06 二度押しによる Escape 送信

- **GIVEN** スクリプトが有効である
- **WHEN** CapsLock キーを 200ms 以内の間隔で 2 回押下する
- **THEN** 保留中の長押し・単押しタイマーおよび他キー監視フックをキャンセルし、状態をリセットしたうえで即座に `{Escape}` を送信する

### Requirement: 判定ロジックと境界値制御（`DetermineAction`）

アクション判定ロジックは純粋関数 `DetermineAction(pressCount, timeSinceLastPress, isHeld, config)` として分離し、長押し閾値（既定 500ms）および二度押し閾値（既定 200ms、任意 `config` 注入にも対応）の境界値を正確に処理しなければならない（SHALL）。

#### Scenario: SC-07 長押し閾値未満（499ms）は単押し扱い

- **GIVEN** `HoldThreshold` が 500ms である
- **WHEN** 押下時間 499ms（`isHeld = false`, `pressCount = 1`）で判定する
- **THEN** `DetermineAction` は `"Toggle"` を返す

#### Scenario: SC-08 長押し閾値ちょうど（500ms）および超過（501ms）は長押し確定

- **GIVEN** `HoldThreshold` が 500ms である
- **WHEN** 押下時間 500ms または 501ms（`isHeld = true`）で判定する
- **THEN** `DetermineAction` は `"Ctrl"`（Native CapsLock Toggle）を返す

#### Scenario: SC-09 二度押し閾値以内（299ms / 300ms）は二度押し確定

- **GIVEN** カスタム設定として `config.DoubleTapTimeout` に 300ms を注入している（任意設定値での汎用境界検証）
- **WHEN** 1 回目押下から 299ms または 300ms 後に 2 回目を押下する（`isHeld = false`, `pressCount = 2`, `timeSinceLastPress = 299` または `300`）
- **THEN** `DetermineAction` は `"Escape"` を返す

#### Scenario: SC-10 二度押し閾値超過（301ms）は二度押し判定外

- **GIVEN** カスタム設定として `config.DoubleTapTimeout` に 300ms を注入している（任意設定値での汎用境界検証）
- **WHEN** 1 回目押下から 301ms 後に押下する（`isHeld = false`, `pressCount = 2`, `timeSinceLastPress = 301`）
- **THEN** `DetermineAction` は `"Toggle"`（単押し扱い）を返す

#### Scenario: SC-21 二度押し既定閾値以内（199ms / 200ms）は二度押し確定

- **GIVEN** 既定の `CapsLockIMEConfig.DoubleTapTimeout` が 200ms である（応答性改善のため 300ms から短縮された正本既定値）
- **WHEN** 1 回目押下から 199ms または 200ms 後に 2 回目を押下する（`isHeld = false`, `pressCount = 2`, `timeSinceLastPress = 199` または `200`）
- **THEN** `DetermineAction` は `"Escape"` を返す

#### Scenario: SC-22 二度押し既定閾値超過（201ms）は二度押し判定外

- **GIVEN** 既定の `CapsLockIMEConfig.DoubleTapTimeout` が 200ms である
- **WHEN** 1 回目押下から 201ms 後に押下する（`isHeld = false`, `pressCount = 2`, `timeSinceLastPress = 201`）
- **THEN** `DetermineAction` は `"Toggle"`（単押し扱い）を返す

### Requirement: ライフサイクル管理と他スクリプト共存

常駐スクリプトとして安全に起動・再起動・終了し、起動時およびキー送信経路で `SetKeyDelay(-1, -1)` による無遅延送信を設定したうえで、終了・リセット時にリソース（ホットキー・タイマー・他キー監視フック）をリークさせてはならない（MUST NOT）。

#### Scenario: SC-13 リロード・二重起動時のクリーン再起動

- **GIVEN** スクリプトが起動済みである
- **WHEN** 同一スクリプトを再起動する
- **THEN** `#SingleInstance Force` により旧インスタンスが終了し、新インスタンスが `SetKeyDelay(-1, -1)` を設定して正常に初期化する（`SetKeyDelay` 失敗時は `WARN` ログ出力のうえ継続し、一部 RDP 環境等で遅延調整が必要な場合は設定定数で調整可能）

#### Scenario: SC-14 終了時のクリーンアップ（`OnExit`）

- **GIVEN** スクリプトが有効でホットキー・タイマー・他キー監視フックが登録されている
- **WHEN** `Cleanup`（`OnExit` コールバック）が発火する
- **THEN** ホットキーを解除し、全タイマーおよび他キー監視フックを停止し、状態をリセットする

#### Scenario: SC-15 他 AHK スクリプトとの共存

- **GIVEN** 他の AHK スクリプトが同時起動している
- **WHEN** `Init()` を実行する
- **THEN** `$CapsLock` / `$CapsLock Up` を `"On"` で登録し、異常終了せず共存動作する

### Requirement: 単押し応答性の高速化（即時確定・他キー押下フラッシュ）

単押し確定待ちの遅延を低減するため、離上時の残余時間が 0ms 以下かつ長押し未確定なら即座に IME を切り替え、残余がある間は非破壊の他キー監視フックで CapsLock と修飾キー単体を除く物理キー押下時に即時確定しなければならない（SHALL）。状態リセット（`LastPressTime`/`PressCount` 初期化とフック停止）は送信前に完了して二重送信・誤爆・リークを防ぎ、フック起動失敗時は待機タイマーのみで安全に継続しなければならない（MUST）。

#### Scenario: SC-16 残余時間 0ms 以下での離上時即時確定

- **GIVEN** スクリプトが有効で `DoubleTapTimeout` が 200ms である
- **WHEN** CapsLock キーを 200ms 以上押下し長押し未確定（`IsHeld = false`、OS 負荷による `HoldTimer` 遅延時も含む）のまま離上する
- **THEN** 単押し待機タイマーおよび他キー監視フックを起動せず、`LastPressTime`・`PressCount` を含む状態を先にリセットしたうえで、離上ハンドラ内で即座に IME トグルキーを 1 回送信する（直後 200ms 以内に再押下しても二度押し Escape にならない）

#### Scenario: SC-17 待機中の他キー押下による非破壊即時フラッシュと修飾キー除外

- **GIVEN** CapsLock キーの単押し離上後、単押し待機タイマーと他キー監視フックが稼働中である（CapsLock 押下中＝離上前のロールオーバー押下時は監視フック未起動のため対象外）
- **WHEN** 待機中に CapsLock（`vk=0x14`）および修飾キー単体（`Shift`/`Ctrl`/`Alt`/`Win`）を除く物理キーボードキー（例: `a` キー、`vk=0x41`）が押下される（マウス操作および `SendLevel = 0` の自己・論理送信は対象外）
- **THEN** 他キー入力をブロックせず非破壊で通過させたまま（極短時間の同時打鍵時に 1 文字目が旧 IME となる既知制約はキーロスト防止のため許容）、単押し待機タイマーと監視フックを即座に停止し、`LastPressTime`・`PressCount` を含む状態をリセットしたうえで IME トグルキーを 1 回送信する。一方、修飾キー単体押下時はショートカット干渉防止のためフラッシュせず待機を継続する

#### Scenario: SC-18 待機中の CapsLock 押下はフラッシュ対象外（二度押し保護）

- **GIVEN** CapsLock キーの単押し離上後、単押し待機タイマーと他キー監視フックが稼働中である
- **WHEN** `DoubleTapTimeout`（200ms）以内に CapsLock キー（`vk=0x14`）が再度押下される
- **THEN** 他キー監視フックのフラッシュ処理は無視され、通常の二度押し判定により監視フックと待機タイマーを停止・状態リセットしたうえで `{Escape}` のみを送信する

#### Scenario: SC-19 フラッシュとタイマー発火の排他制御（二重送信防止）

- **GIVEN** 単押し待機中に他キー押下による即時フラッシュが完了した直後である
- **WHEN** 遅延していた `TapTimerCallback` が発火する（または先にタイマー発火後に遅延フック通知・旧フック通知が届く）
- **THEN** 後続コールバックは無害化され、IME トグルキーが二重送信されない

#### Scenario: SC-20 他キー監視フック起動失敗時のフェイルセーフ

- **GIVEN** スクリプトが有効であり、他キー監視フックの起動が OS/ランタイム例外で失敗する状態である
- **WHEN** CapsLock キーを単押し（50ms で離上）する
- **THEN** 例外を黙殺せず `WARN` レベルのログ（エラー内容および `A_LastError` を含む）へ記録したうえで安全にフォールバック継続し、単押し待機タイマー（残余 150ms）のみで正常に IME トグルを実行する

#### Scenario: SC-23 残余待機あり単押しの通常タイムアウト完了とフック停止

- **GIVEN** スクリプトが有効で `DoubleTapTimeout` が 200ms である
- **WHEN** CapsLock キーを 50ms 押下して離上し、他キーも 2 回目の CapsLock も押さずに 200ms が経過する
- **THEN** 離上時に残余 150ms の待機タイマーと他キー監視フックが起動され、タイムアウト発火時に監視フックを確実に停止し `LastPressTime`・`PressCount` を含む状態をリセットしたうえで IME トグルキーを 1 回送信する

#### Scenario: SC-24 判定窓超過後の再押下による遅延フラッシュとフック停止

- **GIVEN** 1 回目の単押し離上後、OS タイマー遅延により 201ms 以上経過しても `TapTimer` および他キー監視フックがまだ稼働中である
- **WHEN** 2 回目の CapsLock キーが押下される
- **THEN** 保留中の待機タイマーと他キー監視フックを即座に停止し、旧単押し状態をクリアしてから未確定の IME トグルキーを 1 回フラッシュ送信したうえで、今回の押下を新規 1 回目（`PressCount = 1`・`HoldTimer` 開始）として処理する
