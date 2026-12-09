# テスト計画書 (Test Plan): capslock-ime-fast-tap

- **変更名**: `capslock-ime-fast-tap`
- **適用規模レベル**: `L2`
- **変更種別**: `feat`（機能改善 / 仕様変更）

---

## 1. カバレッジ目標と完了基準

| 指標                        | 目標値（全体 / 新規・変更差分） | 適用対象・備考                                                          |
| :-------------------------- | :------------------------------ | :---------------------------------------------------------------------- |
| **C0（命令網羅 / Line）**   | **80%以上** / **90%以上**       | `Scripts/utils/CapsLockIME.ahk` 全体および本変更の差分関数              |
| **C1（分岐網羅 / Branch）** | **80%以上** / **85%以上**       | `if/else`, ガード節, `try/catch` 全例外経路（フック Start/Stop・SetKeyDelay 失敗含む） |
| **C2（複合条件網羅）**      | **100%**（対象ロジック）        | 下記「3. 複合条件デシジョンテーブル」記載の判定ロジック                 |
| **Scenario 網羅率**         | **100%**                        | メイン仕様（`SC-01`〜`SC-15`）およびデルタ仕様（`SC-16`〜`SC-24`）の全 `Scenario` |

- **AHK v2 カバレッジ検証方針**: `Tests/TestRunner.ahk` / `TestFramework.ahk` に自動カバレッジ計測機能がないため、Apply レビューおよび DoD 時に「変更差分・対象関数の全分岐（C0/C1）およびデシジョンテーブル（C2）とテストケース ID の 1 対 1 静的対応確認」を実施し証跡を残す。
- **カバレッジ除外対象**: スクリプト直接実行ガード（`if (A_IsCompiled || A_ScriptFullPath = A_LineFile)`）および `CapsLockIMEAdapter` 内の 1 行 OS API 委譲ラッパー（ただし複数行ロジックを持つ `_CreateDefaultTapFlushHook` は下記の実ランタイムスモークテスト対象に含める）。
- **モック境界方針**:
  - **モック化する外部境界**: `CapsLockIMEAdapter` 経由の OS / AHK ランタイム呼び出し（`SendEvent`, `SendInput`, `Send`, `SetCapsLockState`, `GetKeyState`, `RegRead`, `ProcessExist`, `WinExist`, `Hotkey`, `SetTimer`, `SetKeyDelay`, `CreateTapFlushHook`, `StopTapFlushHook`, `OnExit`, `OutputDebug`, `GetTickCount`）
  - **実物を使用する範囲**: `CapsLockIMEConfig`, `CapsLockIMEState`, `DetermineAction`, `IsHoldDuration`, `CalcTapWaitMs`, `IsIgnoredFlushVk`, `ApplyFastKeyDelay`, `ConfirmSingleTap`, `CapsLockDownHandler`, `CapsLockUpHandler`, `TapTimerCallback`, `HoldTimerCallback`, `OnOtherKeyDown`, `Init`, `Cleanup` のロジック本体、および軽量実ランタイムスモークテスト（`IT-SMOKE-01/02`）における実 `InputHook("V L0 I1")` と実 `SetKeyDelay(-1, -1)`

---

## 2. シナリオ・トレーサビリティマトリクス

| Spec Capability / Requirement | Scenario 名 | 対応機能グループ | テストレベル | ケースID・検証観点の要約（1行） |
| :-- | :-- | :-- | :-- | :-- |
| `capslock-ime-toggle` / IME 切替 | `SC-01` 単押しによる IME ON（Microsoft IME） | Group 1（回帰） | Unit / Int | `UT-IME-01`, `IT-SC01`: 200ms 基準での単押し Microsoft IME `{vkF3sc029}` 送信 |
| `capslock-ime-toggle` / IME 切替 | `SC-02` 単押しによる IME OFF（状態非依存トグル） | Group 1（回帰） | Int | `IT-SC02`: 窓超過間隔での 2 回単押しで同一トグルキーを 2 回送信 |
| `capslock-ime-toggle` / IME 切替 | `SC-03` Google IME 環境の自動検出と切替 | Group 1（回帰） | Unit / Int | `UT-DETECT-01`, `UT-IME-02`, `IT-SC03`: Google IME 検出と `{vkF3sc070}` 送信 |
| `capslock-ime-toggle` / IME 切替 | `SC-11` 未知 IME 環境のデフォルトフォールバック | Group 1（回帰） | Unit | `UT-DETECT-05`, `UT-IME-03`: 未知環境で `"Default"` / `{vkF3sc029}` へフォールバック |
| `capslock-ime-toggle` / IME 切替 | `SC-12` 送信失敗時のフォールバックとログ出力 | Group 1（回帰） | Unit | `UT-IME-04/05`, `UT-ESC-02/03`: `SendEvent` 失敗→`SendInput` フォールバック・両方失敗 `ERROR` |
| `capslock-ime-toggle` / CapsLock ネイティブトグル | `SC-04` 長押しによる CapsLock OFF→ON | Group 1（回帰） | Unit / Int | `UT-CAPS-01/03`, `IT-SC04`: 500ms 長押しで `SetCapsLockState("On")`・IME 未送信 |
| `capslock-ime-toggle` / CapsLock ネイティブトグル | `SC-05` 長押しによる CapsLock ON→OFF | Group 1（回帰） | Unit | `UT-CAPS-02/04`: ON 状態から OFF への反転と失敗時フォールバック |
| `capslock-ime-toggle` / Escape キー送信（二度押し） | `SC-06` 二度押しによる Escape 送信 | Group 1 / Group 2 | Int | `IT-SC06`: 200ms 内 2 回押下でタイマー・フック全停止・状態リセットのうえ即座に `{Escape}` 送信 |
| `capslock-ime-toggle` / 判定ロジックと境界値制御 | `SC-07` 長押し閾値未満（499ms） | Group 1 | Unit | `UT-BOUND-01`: `IsHoldDuration(499)` が `false`、`DetermineAction` が `"Toggle"` |
| `capslock-ime-toggle` / 判定ロジックと境界値制御 | `SC-08` 長押し閾値（500ms / 501ms） | Group 1 | Unit | `UT-BOUND-02/03`: `IsHoldDuration(500/501)` が `true`、`DetermineAction` が `"Ctrl"` |
| `capslock-ime-toggle` / 判定ロジックと境界値制御 | `SC-09` 二度押し閾値以内（299ms / 300ms） | Group 1 | Unit | `UT-BOUND-04/05`: カスタム `config.DoubleTapTimeout = 300` で `299ms`/`300ms` が `"Escape"` |
| `capslock-ime-toggle` / 判定ロジックと境界値制御 | `SC-10` 二度押し閾値超過（301ms） | Group 1 | Unit | `UT-BOUND-06`: カスタム `config.DoubleTapTimeout = 300` で `301ms` が `"Toggle"` |
| `capslock-ime-toggle` / 判定ロジックと境界値制御 | `SC-21` 二度押し既定閾値以内（199ms / 200ms） | Group 1 | Unit / Int | `UT-BOUND-07/08`, `IT-SC21`: 既定 `DoubleTapTimeout = 200` で `199ms`/`200ms` が `"Escape"`・競合なし |
| `capslock-ime-toggle` / 判定ロジックと境界値制御 | `SC-22` 二度押し既定閾値超過（201ms） | Group 1 | Unit / Int | `UT-BOUND-09`, `IT-SC22`: 既定 `DoubleTapTimeout = 200` で `201ms` が `"Toggle"`・単押し扱い |
| `capslock-ime-toggle` / 単押し応答性の高速化 | `SC-16` 残余時間 0ms 以下での離上時即時確定 | Group 1 | Unit / Int | `UT-WAIT-01..05`（`-1/0/199/200/201ms`）, `IT-SC16-01/02/03`: `199ms` 待機 / `200ms`/`250ms`/`510ms(!IsHeld)` 即時確定＋直後再押下で Escape 誤爆なし |
| `capslock-ime-toggle` / 単押し応答性の高速化 | `SC-17` 待機中の他キー押下による非破壊即時フラッシュと修飾キー除外 | Group 2 | Unit / Int | `UT-VK-01..03`（`IsIgnoredFlushVk`）, `IT-SC17-01/02/03`: `vk=0x41` 即時フラッシュ＋直後 200ms 内再押下で Escape 誤爆なし・修飾キー(`Shift`/`Ctrl`/`Alt`/`Win`)無視・離上前ロールオーバー対象外 |
| `capslock-ime-toggle` / 単押し応答性の高速化 | `SC-18` 待機中の CapsLock 押下はフラッシュ対象外 | Group 2 | Int | `IT-SC18`: 待機中の `vk=0x14` 通知無視＋200ms 内再押下で `{Escape}` のみ送信（IME トグル未送信） |
| `capslock-ime-toggle` / 単押し応答性の高速化 | `SC-19` フラッシュとタイマー発火の排他制御 | Group 2 | Int | `IT-SC19-01/02/03`: フラッシュ後タイマー遅延・タイマー後フック遅延・旧フックインスタンス遅延の 3 経路で二重送信なし、`IT-RACE-05`: `SendIMEToggle()` 実行中の CapsLock 割り込みでも Escape 誤爆・新規 `HoldTimer` 破壊なし |
| `capslock-ime-toggle` / 単押し応答性の高速化 | `SC-20` 他キー監視フック起動失敗時のフェイルセーフ | Group 2 | Int | `IT-SC20-01/02/03`: フック `Start` 例外時 `WARN`＋`TapTimer` 継続、`Stop` 例外時 `WARN`＋参照クリア、`Start` 重複呼出時の旧フック事前停止 |
| `capslock-ime-toggle` / 単押し応答性の高速化 | `SC-23` 残余待機あり単押しの通常タイムアウト完了とフック停止 | Group 2 | Int | `IT-SC23`: 50ms 離上→150ms 待機＋フック起動→200ms タイムアウトでフック停止・状態リセット・IME トグル 1 回送信 |
| `capslock-ime-toggle` / 単押し応答性の高速化 | `SC-24` 判定窓超過後の再押下による遅延フラッシュとフック停止 | Group 2 | Int | `IT-SC24`: 201ms 超過でタイマー/フック残存中の再押下→フック/タイマー停止・旧状態クリア・フラッシュ送信・新規 1 回目開始 |
| `capslock-ime-toggle` / ライフサイクル管理 | `SC-13` リロード・二重起動時のクリーン再起動 | Group 1 / Group 2 | Int | `LC-SC13-01/02`: `Init()` および送信経路で `SetKeyDelay(-1, -1)` 呼出・失敗時 `WARN` 継続、`IT-SMOKE-01/02`: 実 `InputHook("V L0 I1")` 生成/開始/停止と実 `SetKeyDelay(-1, -1)` スモーク検証 |
| `capslock-ime-toggle` / ライフサイクル管理 | `SC-14` 終了時のクリーンアップ（`OnExit`） | Group 2 | Int | `LC-SC14`: `Cleanup()` でホットキー解除・全タイマー停止・`TapFlushHook` 停止・状態リセット |
| `capslock-ime-toggle` / ライフサイクル管理 | `SC-15` 他 AHK スクリプトとの共存 | Group 2 | Int | `LC-SC15`: `$CapsLock` / `$CapsLock Up` 登録および部分失敗ロールバック（フック未起動のまま安全終了） |

---

## 3. 複合条件デシジョンテーブル（C2 / MC/DC 網羅）

### 3.1 `DetermineAction(pressCount, timeSinceLastPress, isHeld, config)`（既定 `DoubleTapTimeout = 200`）

| ケースID | `isHeld` | `pressCount >= 2` | `timeSinceLastPress <= cfg.DoubleTapTimeout` | `pressCount >= 1` | 期待される判定結果 |
| :------- | :------: | :---------------: | :------------------------------------------: | :---------------: | :----------------- |
| `DT-01`  |    T     |         -         |                      -                       |         -         | `"Ctrl"`           |
| `DT-02`  |    F     |         T         |                      T                       |         T         | `"Escape"`         |
| `DT-03`  |    F     |         T         |                      F                       |         T         | `"Toggle"`         |
| `DT-04`  |    F     |         F         |                      -                       |         T         | `"Toggle"`         |
| `DT-05`  |    F     |         F         |                      -                       |         F         | `"None"`           |

### 3.2 `OnOtherKeyDown(ih, vk, sc)`（他キー押下フラッシュの 4 重ガード条件）

判定条件: `TapTimer != 0 && !IsPressed && ih == TapFlushHook && !IsIgnoredFlushVk(vk)`

| ケースID | `TapTimer != 0` | `!IsPressed` | `ih == TapFlushHook` | `!IsIgnoredFlushVk(vk)` | 期待される動作 |
| :------- | :-------------: | :----------: | :------------------: | :---------------------: | :------------- |
| `DT-F01` |        T        |      T       |          T           |            T            | `ConfirmSingleTap("OtherKeyFlush")`（先 `Reset()` → `SendIMEToggle()`） |
| `DT-F02` |        F        |      T       |          T           |            T            | 無視（`Ignored:TapTimerInactive`・二重送信防止） |
| `DT-F03` |        T        |      F       |          T           |            T            | 無視（`Ignored:KeyPressed`・CapsLock 押下中レース保護） |
| `DT-F04` |        T        |      T       |          F           |            T            | 無視（`Ignored:HookMismatch`・旧/ゾンビフック遅延遮断） |
| `DT-F05` |        T        |      T       |          T           |            F            | 無視（`Ignored:IgnoredVk`・CapsLock および修飾キー除外） |

### 3.3 `CapsLockUpHandler` 単押し分岐（`!IsHeld && PressCount == 1` 後）

判定条件: `CalcTapWaitMs(elapsed) <= 0`

| ケースID | `IsHeld` | `PressCount == 1` | `CalcTapWaitMs(elapsed) <= 0` | 期待される動作 |
| :------- | :------: | :---------------: | :---------------------------: | :------------- |
| `DT-U01` |    T     |         -         |               -               | `Reset()` のみ（長押し終了） |
| `DT-U02` |    F     |         F         |               -               | 何もしない（二度押し後などの離上） |
| `DT-U03` |    F     |         T         |               T               | タイマー・フック未起動のまま `ConfirmSingleTap("UpImmediate")`（先 `Reset()` → `SendIMEToggle()`） |
| `DT-U04` |    F     |         T         |               F               | `TapTimer(-waitMs)` 設定＋`StartTapFlushHook()` 起動 |
