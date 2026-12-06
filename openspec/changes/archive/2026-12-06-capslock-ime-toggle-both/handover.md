# 申し送り事項 (Handover): capslock-ime-toggle-both

- **変更名**: `capslock-ime-toggle-both`
- **日付**: 2026-12-06
- **UAT承認**: 承認済み (2026-12-06)
- **ブランチ**: `feature/Improve_CapsLock`
- **関連 Issue / PR**: なし

---

## 1. 変更サマリ

CapsLock キー 1 つで **IME ON/OFF 切替（単押し）**・**CapsLock ネイティブトグル（500ms 以上長押し）**・**Escape 送信（300ms 以内二度押し）** を両立させる AutoHotKey v2 常駐スクリプト [CapsLockIME.ahk](file:///D:/programming/repos/MyGitHubRepos/MyAutoHotKeyScripts/Scripts/utils/CapsLockIME.ahk) を実装した。Microsoft IME / Google 日本語入力 / ATOK の自動検出とフォールバック、UIPI 回避のための `SendEvent` 優先→`SendInput` フォールバック、および `CapsLockIMEAdapter` による外部境界 DI 分離を備えている。

### 原因と対応（Apply 検証で解消した不具合）

- **原因**: AHK v2 固有仕様（`Hotkey` 1 引数コールバック、`OnExit` 関数オブジェクト、`SetTimer` 戻り値なし・負値ワンショット、`FormatTime` / `RegRead` 引数順）および `TapTimeout` (200ms) と `DoubleTapTimeout` (300ms) の競合・遅延 `TapTimer` レース。
- **対応**:
  1. `CapsLockDownHandler(*)` / `CapsLockUpHandler(*)` / `Cleanup(*)`、`$CapsLock` フック、`OnExit(Cleanup)`、`SetTimer(fn, -ms)` / `SetTimer(fn, 0)`、`FormatTime(, ...)`、`RegRead("HKCU\...", "1")` へ全面是正。
  2. 純粋関数 `DetermineAction()` / `IsHoldDuration()` を抽出し、`TapTimer` の残余時間待機・遅延発火ガード・`HoldTimer` ガード・`CapsLock Up` 欠落フェイルセーフ・`ProcessExist` 検出・`Init()` 部分失敗ロールバックを実装。
  3. AHK v2 テストランナー（`Tests/TestRunner.ahk`）および単体・統合テスト 48 ケースを実動作・JUnit XML 出力対応へ刷新。

---

## 2. 品質・テストエビデンス

- **単体/結合/E2Eテスト**: `AutoHotkey.exe Tests\TestRunner.ahk` → 48 件 Pass（失敗 0 / スキップ 0、実行時間 0.016s）
  - 単体テスト: 32 件 Pass（`Tests/unit/CapsLockIMETests.ahk`）
  - 統合テスト: 12 件 Pass（`Tests/integration/CapsLockIMEIntegrationTests.ahk`）
  - ライフサイクル・共存テスト: 4 件 Pass（`Tests/integration/CapsLockIMELifecycleTests.ahk`）
  - コンパイル・実起動検証: `Ahk2Exe.exe` ビルド成功（`build/CapsLockIME.exe`）、起動エラーダイアログ 0 件、`WM_CLOSE` 正常終了（Exit 0）
- **カバレッジ**: C2 デシジョンテーブル（`DT-01`〜`DT-05`）100%、Scenario（`SC-01`〜`SC-15`）100%。C0/C1 自動 % 計測は AHK v2 ネイティブツール不在のため `[HOLD-01]` として管理。
- **エビデンス出力先**: `test/TestResults/junit-results.xml` および `Tests/TestResults/summary.txt`（Git 管理外）

---

## 3. 保留指摘・技術的負債

| 保留タグ | 指摘元（フェーズ/タスク/役割） | 内容 | 保留理由 | 推奨対応時期 |
| --- | --- | --- | --- | --- |
| `[HOLD-01]` | apply-verify / Cycle 3 / se | AHK v2 ランタイムに C0/C1 カバレッジを自動出力するネイティブツールがなく機械的 % 数値は未計測（48 テストで主要経路・C2 100% 確認済み） | AHK v2 エコシステム上の外部環境制約 | カバレッジ計測ツール整備時 |
| `[HOLD-02]` | apply-verify / Cycle 3 / se | 自動テスト環境制約により物理キーボード・実 IME・管理者権限ウィンドウ上の E2E 動作は自動未検証 | 実機デスクトップ入力は自動ランナー代替不能（UAT にてユーザー実機承認済み） | UI 自動化基盤導入時 |

---

## 4. 将来の改善・リファクタ候補

- タイミング設定（`DoubleTapTimeout` / `HoldThreshold`）および IME キーコードの外部 `.ini` / JSON 設定ファイル化。
- タスクトレイアイコンによる CapsLock / IME 状態表示・設定リロードメニューの追加。

---

## 5. 運用上の注意事項

- **起動方法**: `build\CapsLockIME.exe` を直接実行（または `Scripts\utils\CapsLockIME.ahk` を AutoHotKey v2 で実行）。`#SingleInstance Force` により多重起動時は自動的に新プロセスへ切り替わります。
- **ビルド注意**: `build\` フォルダ内に同名の `.ahk` ファイルを置かないこと（`AutoHotkey.exe` ベース実行時の混同防止）。
- **ロールバック手順**: トレイアイコンまたは `Stop-Process -Name CapsLockIME` で停止し、`git revert` で安全に元の状態へ復旧可能（レジストリ書込・永続データ変更なし）。
