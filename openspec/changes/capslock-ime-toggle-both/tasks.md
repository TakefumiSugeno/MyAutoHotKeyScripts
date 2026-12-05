# タスクリスト: capslock-ime-toggle-both

**変更名**: `capslock-ime-toggle-both`
**適用規模レベル**: `L2`
**ブランチ**: `feature/Improve_CapsLock`
**ベースブランチ**: `develop`

---

## 機能グループ構成

各グループは **「qa-tester Red → pg-implementer Green/Refactor → PG/QAレビュー → Gate 2」** のサイクルで実施。
最終グループ完了後に **DoD 一括実行 → se-reviewer Apply 完了時 Verify → UAT** へ進む。

---

## ## 1. Group 1: IME検出・キーコード送信 (IME Detection & Key Sending)

### 目的
IME 種別自動検出と、検出結果に応じた適切なキーコード送信 (`SendIMEToggle`) を実装する。

### 1.1 qa-tester: 先行 Red テスト作成
- [ ] `UT-IME-01`: `SendIMEToggle` - Microsoft IME 時 `vkF3sc029` 送信 (Mock: WinAPIMock.DllCall 捕捉)
- [ ] `UT-IME-02`: `SendIMEToggle` - Google IME 時 `vkF3sc070` 送信
- [ ] `UT-IME-03`: `SendIMEToggle` - 未知 IME 時 `Default` (`vkF3sc029`) フォールバック
- [ ] `UT-DETECT-01`: `DetectIME` - Google IME プロセス検出 → `Config.CurrentIME = "Google"`
- [ ] `UT-DETECT-02`: `DetectIME` - Microsoft IME プロセス検出 → `Config.CurrentIME = "Microsoft"`
- [ ] `UT-DETECT-03`: `DetectIME` - 全検出失敗 → レジストリフォールバック → `"Microsoft"` または `"Default"`
- [ ] `IT-IME-01`: `SendIMEToggle` 統合 - `SendInput` 失敗 → `SendEvent` リトライ (Mock: 1 回目投げる, 2 回目成功)
- [ ] `IT-IME-02`: `SendIMEToggle` 統合 - `SendInput`/`SendEvent` 両方失敗 → ERROR ログ
- [ ] `IT-SEND-01`: フォールバック順序検証 - try/catch ブロック正しくネスト

### 1.2 pg-implementer: Green 実装・Refactor
- [ ] `CapsLockIMEConfig.IME_KeyCodes` Map 実装 (Microsoft, Google, GoogleAlt, ATOK, Default)
- [ ] `DetectIME()` 実装: プロセス名/ウィンドウクラス/レジストリ優先順位
- [ ] `SendIMEToggle()` 実装: `Config.CurrentIME` 参照 → キーコード選択 → `SendInput` → 失敗時 `SendEvent`
- [ ] `Log()` 統一: `OutputDebug` タイムスタンプ・レベル付き
- [ ] Refactor: 重複排除、命名統一、コメント補完 (JSDoc 風)

### 1.3 レビュー & Gate 2
- [ ] **PG Reviewer**: コード潔癖症視点 (暗黙の仮定・例外握りつぶし・30%削減提案)
- [ ] **QA Reviewer**: 破壊テスト実行 (Adversarial QA: 異常キーコード・API失敗連打・トートロジー検出)
- [ ] **Gate 2**: `verify-gate.ps1 -Gate apply -ChangeName capslock-ime-toggle-both` PASS
- [ ] タスク完了マーク: `- [x]` 更新 → commit

---

## ## 2. Group 2: 判定ロジック・CapsLock/Escape 制御 (Decision Logic & Caps/Escape Control)

### 目的
押下判定ステートマシン (`CapsLockIMEState`, `DetermineAction`) と、長押し時の CapsLock ネイティブ制御 (`ToggleNativeCapsLock`)、二度押し時の Escape 送信 (`SendEscape`) を実装する。**C2 100% 網羅必須**。

### 2.1 qa-tester: 先行 Red テスト作成
- [ ] `UT-CAPS-01`: `ToggleNativeCapsLock` - 現在 OFF → `SetCapsLockState On` 呼び出し (Mock 捕捉)
- [ ] `UT-CAPS-02`: `ToggleNativeCapsLock` - 現在 ON → `SetCapsLockState Off` 呼び出し
- [ ] `UT-CAPS-03`: `ToggleNativeCapsLock` - `SetCapsLockState` 失敗 → `Send "{CapsLock}"` フォールバック、**`A_LastError` ログ出力検証**
- [ ] `UT-ESC-01`: `SendEscape` - **`SendEvent "{Escape}"` 送信 (第一選択)、失敗時 `SendInput`** (優先順位確認)
- [ ] `UT-ESC-02`: `SendEscape` - `SendEvent` 失敗 → `SendInput` フォールバック、**`A_LastError` ログ出力検証**
- [ ] `UT-IME-04`: `SendIMEToggle` - **`SendEvent` (キーコード) 送信 (第一選択)、失敗時 `SendInput`** (優先順位確認)
- [ ] `UT-IME-05`: `SendIMEToggle` - `SendEvent` 失敗 → `SendInput` フォールバック、**`A_LastError` ログ出力検証**
- [ ] `UT-RACE-01`: `HoldTimer` レースコンディション - Down→Up 高速 (50ms) で HoldTimer 発火前 Up → コールバック発火時に `HoldTimerFired` で無害化確認
- [ ] `UT-RACE-02`: `HoldTimer` 発火後 Up → `HoldTimerFired=true` で二重実行防止確認
- [ ] `UT-BOUND-01`: `DetermineAction` - `isHeld=true` → `"Ctrl"` (DT-01)
- [ ] `UT-BOUND-02`: `DetermineAction` - `isHeld=false, pressCount=2, time≤300` → `"Escape"` (DT-02)
- [ ] `UT-BOUND-03`: `DetermineAction` - `isHeld=false, pressCount=2, time>300` → `"Toggle"` (DT-03)
- [ ] `UT-BOUND-04`: `DetermineAction` - `isHeld=false, pressCount=1` → `"Toggle"` (DT-04)
- [ ] `UT-BOUND-05`: 境界値 - `HoldThreshold-1ms (499ms)` 押下 → 単押し扱い (SC-07)
- [ ] `UT-BOUND-06`: 境界値 - `HoldThreshold (500ms)` 押下 → 長押し確定 (SC-08)
- [ ] `UT-BOUND-07`: 境界値 - `HoldThreshold+1ms (501ms)` 押下 → 長押し確定 (SC-09)
- [ ] `UT-BOUND-08`: 境界値 - `DoubleTapTimeout-1ms (299ms)` 間隔 → 二度押し (SC-09)
- [ ] `UT-BOUND-09`: 境界値 - `DoubleTapTimeout+1ms (301ms)` 間隔 → 単押し×2 (SC-10)
- [ ] `IT-CAPS-01`: `ToggleNativeCapsLock` 統合 - `GetKeyState` 連携・状態反転確認
- [ ] `IT-ESC-01`: `SendEscape` 統合 - 実キー送信捕捉

### 2.2 pg-implementer: Green 実装・Refactor
- [ ] `CapsLockIMEState` クラス: `PressCount`, `LastPressTime`, `HoldTimer`, `HoldTimerFired`, `IsHeld`, `CapsLockState`, `Reset()`, `UpdateCapsLockState()` **← `HoldTimerFired` 追加 (レース対策)**
- [ ] `DetermineAction(pressCount, timeSinceLastPress, isHeld, config)` 純粋関数抽出 (副作用なし、C2 テスタブル)
- [ ] `CapsLockDownHandler()`: 押下時刻記録、カウント、HoldTimer/TapTimer 設定、**HoldTimer コールバック内で `HoldTimerFired:=true` 設定**、二度押し即時判定、単押し遅延判定
- [ ] `CapsLockUpHandler()`: HoldTimer キャンセル、**`HoldTimerFired` チェックして発火済みなら無害化**、IsHeld フラグ確認、クリーンアップ
- [ ] `ToggleNativeCapsLock()`: `GetKeyState` → 反転 → `SetCapsLockState` → 失敗時 `Send "{CapsLock}"`、**全段階で `A_LastError` 取得・ログ**
- [ ] `SendEscape()`: **`SendEvent "{Escape}"` → 失敗時 `SendInput`** (優先順位逆転: UIPI 対策)
- [ ] `SendIMEToggle()`: **`SendEvent` (キーコード) → 失敗時 `SendInput`** (優先順位逆転: UIPI 対策)
- [ ] Refactor: 判定ロジックを `DownHandler` から完全分離、マジックナンバー排除、コメント補完

### 2.3 レビュー & Gate 2
- [ ] **PG Reviewer**: 状態遷移の網羅性・競合条件 (タイマー重複・リーク)・30%削減 (State クラス簡素化等)
- [ ] **QA Reviewer**: 境界値網羅確認 (C2 表全ケース)、甘いアサーション検出、破壊テスト (タイマー連打・高速押下)
- [ ] **Gate 2**: `verify-gate.ps1 -Gate apply -ChangeName capslock-ime-toggle-both` PASS
- [ ] タスク完了マーク: `- [x]` 更新 → commit

---

## ## 3. Group 3: ライフサイクル・ホットキー管理・共存 (Lifecycle, Hotkeys & Coexistence)

### 目的
スクリプトの初期化 (`Init`)、終了処理 (`Cleanup`)、ホットキー登録/解除、多重起動防止 (`#SingleInstance Force`)、他スクリプトとの共存検証を実装する。

### 3.1 qa-tester: 先行 Red テスト作成
- [ ] `IT-LIFE-01`: `Init` - `DetectIME` 呼び出し、ホットキー 2 つ登録 (`CapsLock`, `CapsLock Up`)、`OnExit` 登録、State 初期化
- [ ] `IT-LIFE-02`: `Cleanup` - ホットキー 2 つ解除 (`Off`)、HoldTimer 削除、State.Reset、IsEnabled=false
- [ ] `IT-LIFE-03`: 二重起動 - 2 回目 `Main()` 呼び出し → `#SingleInstance Force` で旧インスタンス終了 → 新規でクリーン開始
- [ ] `IT-LIFE-04`: `ExitApp` / リロード → `OnExit` 発火 → `Cleanup` 実行確認
- [ ] `IT-COHABIT-01`: 別 AHK スクリプトが `CapsLock` 使用中に当スクリプト起動 → 後勝ちで当スクリプトが制御権取得、相手へ影響なし

### 3.2 pg-implementer: Green 実装・Refactor
- [ ] `Init()`: ログ出力、IME検出、ホットキー登録 (`On`)、`OnExit("Cleanup")`、State 初期化、IsEnabled=true
- [ ] `Cleanup()`: IsEnabled=false、ホットキー解除 (`Off`)、HoldTimer 削除、State.Reset、ログ出力
- [ ] `#SingleInstance Force` ディレクティブ確認 (ファイル冒頭)
- [ ] `#Persistent` ディレクティブ確認 (常駐必須)
- [ ] Refactor: エラーハンドリング統一 (`Hotkey` 登録失敗時 throw)、ログレベル適切化

### 3.3 レビュー & Gate 2
- [ ] **PG Reviewer**: リソースリーク完全排除 (タイマー/ホットキー/OnExit)、例外安全性
- [ ] **QA Reviewer**: 多重起動・リロード・ExitApp 各種終了パターンの破壊テスト
- [ ] **Gate 2**: `verify-gate.ps1 -Gate apply -ChangeName capslock-ime-toggle-both` PASS
- [ ] タスク完了マーク: `- [x]` 更新 → commit

---

## ## 4. Group 4: 統合テスト・E2E 検証・DoD 一括実行 (Integration, E2E & DoD)

### 目的
全機能統合での実環境動作確認 (AC-01〜10 全網羅)、境界値実測、DoD (全テスト・カバレッジ) 一括実行、se-reviewer Apply Verify。

### 4.1 qa-tester: 統合・E2E Red テスト作成 (実環境)
- [ ] `E2E-01`: AC-01 - 実 Microsoft IME 環境で単押し → IME ON 確認 (**5回連続成功、異なるタイミングで**)
- [ ] `E2E-02`: AC-02 - 実 Microsoft IME 環境で単押し → IME OFF 確認 (**5回連続成功**)
- [ ] `E2E-03`: AC-03 - 実 Google IME 環境で単押し → IME 切替確認 (**5回連続成功**)
- [ ] `E2E-04`: AC-04 - 長押し (500ms+) → CapsLock 状態トグル確認 (`GetKeyState` または視覚確認, **5回連続成功**)
- [ ] `E2E-05`: AC-05 - 二度押し (300ms 以内) → Escape 動作確認 (メモ帳でキャンセル等, **5回連続成功**)
- [ ] `E2E-06`: AC-09 - 499ms 押下 → IME 切替 (単押し扱い, **10回試行で9回以上期待動作**)
- [ ] `E2E-07`: AC-10 - 501ms 押下 → CapsLock トグル (長押し扱い, **10回試行で9回以上期待動作**)
- [ ] `E2E-08`: リロード耐性 - 実行中に Reload → 正常継続 (**3回連続成功**)
- [ ] `E2E-09`: 共存確認 - 別スクリプト (`CapsLockEnhancer.ahk` 等) と同時起動 → 両方動作 (**5分間並行稼働で誤動作なし**)
- [ ] `E2E-10`: **管理者権限ウィンドウ上での動作** - 管理者メモ帳/ターミナル上で単押し/長押し/二度押し → **SendEvent 経路で正常動作 (フリーズなし), 5回連続成功**

### 4.2 pg-implementer: 統合不具合修正・仕上げ
- [ ] E2E で見つかった不具合の修正 (タイミング調整、キーコード微調整等)
- [ ] コード整形: `ahk-fmt` または手動で統一スタイル
- [ ] ドキュメント更新: `Scripts/utils/CapsLockIME.ahk` ヘッダコメント・JSDoc 完成度確認

### 4.3 DoD 一括実行 (全グループ完了後)
- [ ] **全単体テスト実行**: `Tests/TestRunner.ahk Tests/unit/` → 全 Pass
- [ ] **全統合テスト実行**: `Tests/TestRunner.ahk Tests/integration/` → 全 Pass
- [ ] **カバレッジ測定**: C0 80%+/90%+, C1 80%+/85%+, C2 100% 達成確認 (手動/ツール)
- [ ] **テストエビデンス出力**: `Tests/TestResults/` に XML/ログ保存

### 4.4 se-reviewer: Apply 完了時 Verify
- [ ] **公式 `openspec-verify-change` または `verify-fallback.md`** で以下検証:
  - Completeness: 全 AC・Scenario・Task 対応済みか
  - Correctness: 実装が Spec/Design と矛盾しないか
  - Coherence: 設計・実装・テストの整合性
  - SSoT 整合: `openspec/specs/` 既存仕様と無矛盾か
  - ロールバック安全性: `Cleanup`・共存・リロードで状態破綻しないか
- [ ] `reviews.md` に `apply-verify: LGTM: true` 記録

### 4.5 UAT (User Acceptance Testing)
- [ ] ユーザー (自分) が実環境で AC-01〜10 全項目手動確認
- [ ] 使い勝手・レスポンス・誤動作なしを確認
- [ ] **UAT 承認** → `handover.md` 作成準備

### 4.6 Archive & Gate 3
- [ ] `handover.md` 作成 (UAT承認記録・テスト結果・[HOLD-xx]転記・なしの場合明記)
- [ ] `verify-gate.ps1 -Gate archive -ChangeName capslock-ime-toggle-both` PASS
- [ ] `openspec archive capslock-ime-toggle-both`
- [ ] `git commit -m "archive(capslock-ime-toggle-both): ..."` → `git push` → `gh pr create --base develop`
- [ ] 人間承認後 `gh pr merge --merge --delete-branch`

---

## 進捗サマリ

| グループ | qa-tester Red | pg-implementer Green | PG/QA Review | Gate 2 | 完了 |
|----------|---------------|----------------------|--------------|--------|------|
| Group 1  | [ ]           | [ ]                  | [ ]          | [ ]    | [ ]  |
| Group 2  | [ ]           | [ ]                  | [ ]          | [ ]    | [ ]  |
| Group 3  | [ ]           | [ ]                  | [ ]          | [ ]    | [ ]  |
| Group 4  | [ ]           | [ ]                  | N/A          | N/A    | [ ]  |
| **DoD/Verify/UAT** | - | - | **se-reviewer Verify** | **Gate 3** | [ ] |

---

## 保留指摘・既知課題 (HOLD)

> 現時点なし。レビューで発生したら `[HOLD-01]` 形式で追記し、Archive 時に転記する。

---

## メモ

- 探索成果物 (試作コード): `openspec/changes/capslock-ime-toggle-both/exploration/CapsLockIME.ahk` に退避済み
- 実装先: `Scripts/utils/CapsLockIME.ahk` (新規作成)
- テスト先: `Tests/unit/CapsLockIMETests.ahk`, `Tests/integration/CapsLockIMETests.ahk` (新規作成)