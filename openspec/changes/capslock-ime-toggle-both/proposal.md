# Proposal: CapsLock IME Toggle + Native CapsLock Both

**Change Name**: capslock-ime-toggle-both
**Level**: L2 (通常変更: 機能拡張・仕様変更・複数IME対応)
**Type**: feat (機能追加)
**Branch**: feature/Improve_CapsLock
**Base Branch**: develop

---

## 1. What & Why

### What (何をするか)
CapsLock キー 1 つで **IME ON/OFF 切替** と **CapsLock 本来の機能（英大文字固定トグル）** を両立させるユーティリティスクリプトを実装する。

- **単押し** (200ms 以内・長押しでない): IME 切替 (Microsoft IME / Google IME 自動検出対応)
- **長押し** (500ms 以上): CapsLock ネイティブ トグル (SetCapsLockState で確実に制御)
- **二度押し** (300ms 以内): Escape キーとして機能 (誤操作防止・代替 Escape)

### Why (なぜ必要か)
- **現状**: `C:\Users\spjao\var\app\AHK\CapsLock.ahk` は IME 切替のみ (`SendEvent "{vkF3sc029}")` で、CapsLock 本来機能が失われている
- **課題**: 日本語環境では「CapsLock で IME 切替」が一般的だが、英字入力時やプログラミング時に大文字固定が必要な場面がある
- **解決**: 押下時間・回数でモードを切り替え、両方のニーズを 1 キーで満たす
- **拡張性**: Google IME と Microsoft IME 両対応で環境依存を吸収、将来的に ATOK 等も追加容易

### Non-Goals (やらないこと)
- キーボードフックレベルでの低レイテンシ制御 (AHK ホットキー API で十分)
- IME 状態の取得・表示 (ON/OFF 切替のみ)
- 他のキーへの展開 (CapsLock のみスコープ)

---

## 2. 受け入れ基準 (Acceptance Criteria)

| ID | Given (前提) | When (操作) | Then (期待結果) | Priority |
|----|-------------|-------------|----------------|----------|
| AC-01 | IME が OFF 状態 | CapsLock 単押し (<200ms) | IME が ON になる (Microsoft IME: vkF3sc029, Google IME: vkF3sc070) | Must |
| AC-02 | IME が ON 状態 | CapsLock 単押し (<200ms) | IME が OFF になる | Must |
| AC-03 | 任意の状態 | CapsLock 長押し (≥500ms) | CapsLock ネイティブ状態がトグル (GetKeyState/SetCapsLockState で確認可) | Must |
| AC-04 | 任意の状態 | CapsLock 二度押し (<300ms間隔) | Escape キーが送信される | Must |
| AC-05 | Google IME 環境 | スクリプト起動 | 自動で Google IME と検出され、vkF3sc070 で切替 | Must |
| AC-06 | Microsoft IME 環境 | スクリプト起動 | 自動で Microsoft IME と検出され、vkF3sc029 で切替 | Must |
| AC-07 | 他 AHK スクリプト併用 | 当スクリプト起動 | #SingleInstance Force で多重起動防止、ホットキーは最後勝ちで登録 | Must |
| AC-08 | スクリプト終了 (ExitApp/リロード) | OnExit 発火 | ホットキー解除、タイマー削除、状態リセット | Should |
| AC-09 | 単押し→長押し判定境界 | 499ms 押し続け → 離す | 単押し扱い (IME 切替) | Should |
| AC-10 | 単押し→長押し判定境界 | 501ms 押し続け → 離す | 長押し扱い (CapsLock トグル) | Should |

---

## 3. 影響範囲・リスク

| 領域 | 影響 | リスク対策 |
|------|------|------------|
| 既存スクリプト | なし (新規ファイル `Scripts/utils/CapsLockIME.ahk`) | 既存 `CapsLock.ahk` は別管理・共存可能 |
| ホットキー競合 | CapsLock キーをフック | `#SingleInstance Force` + 明示的 `Hotkey ... Off` でクリーンアップ |
| IME 互換性 | Google/Microsoft 両対応 | 検出ロジック失敗時は Microsoft キーコードでフォールバック |
| パフォーマンス | 常駐・タイマー 2-3 本 | `#NoEnv` `#Warn All`、タイマーは即時削除でリーク防止 |

---

## 4. 実装方針 (High-Level Design)

- **アーキテクチャ**: 単一ファイル常駐スクリプト (`#Persistent`)、クラスベースで設定・状態・ロジック分離
- **IME 検出**: 起動時にプロセス名・ウィンドウクラス・レジストリで推定、失敗時はデフォルト (Microsoft)
- **判定ロジック**: 押下時刻・回数・長押しタイマーの組み合わせで 3 モード振り分け (ステートマシン的)
- **キーコード送信**: `SendInput` 優先、失敗時 `SendEvent` フォールバック (ゲーム互換性)
- **CapsLock 制御**: `SetCapsLockState` (v2 ネイティブ) 優先、失敗時 `Send "{CapsLock}"`
- **ログ**: `OutputDebug` 統一、レベル付き (INFO/WARN/ERROR/DEBUG)

---

## 5. テスト戦略 (Test Plan 概要)

| レベル | 対象 | 手法 | 目標 |
|--------|------|------|------|
| 単体 (Unit) | `CapsLockIMEConfig`, `CapsLockIMEState`, 判定ロジック純粋関数 | AHK テストフレームワーク (Mock 使用) | C0 90%+ / C1 85%+ / C2 100% |
| 統合 (Integration) | `SendIMEToggle`, `ToggleNativeCapsLock`, `DetectIME` | WinAPIMock / GuiMock で OS API 捕捉 | Scenario 100% (Happy/Negative/Recovery) |
| E2E | 実環境でのキー操作→IME 状態変化確認 | 手動 + 半自動 (将来自動化) | AC-01~10 全網羅 |

### C2 デシジョンテーブル (判定ロジック網羅)

| PressCount | TimeSinceLastPress | IsHeld | 期待アクション |
|------------|-------------------|--------|--------------|
| 1 | ≤200ms | false | IME Toggle |
| 1 | >200ms | false | IME Toggle (タイムアウト後) |
| 2 | ≤300ms | false | Escape |
| 2 | >300ms | false | IME Toggle (二度押し判定外→単押し扱い) |
| 1 | - | true | Native CapsLock Toggle |

---

## 6. タスク分解 (Tasks Overview)

| # | 機能グループ | 主な内容 |
|---|-------------|---------|
| 1 | **IME 検出・設定** | `DetectIME()`, `CapsLockIMEConfig.IME_KeyCodes`, レジストリ/プロセス検出 |
| 2 | **状態管理・判定ロジック** | `CapsLockIMEState`, 押下カウント/タイマー/長押し判定、純粋関数化でテスタブルに |
| 3 | **キーコード送信・CapsLock 制御** | `SendIMEToggle()`, `ToggleNativeCapsLock()`, `SendEscape()`, フォールバック実装 |
| 4 | **ホットキー登録・ライフサイクル** | `Init()`, `Cleanup()`, `OnExit`, `#SingleInstance Force` |
| 5 | **統合テスト・E2E 検証** | 実環境での AC-01~10 確認、境界値 (499/500/501ms, 299/300/301ms) |

---

## 7. 移行・ロールバック計画

- **移行**: 既存 `CapsLock.ahk` 利用者はショートカット/起動登録を `CapsLockIME.ahk` に差し替えのみ
- **ロールバック**: `CapsLockIME.ahk` を停止・削除し、旧 `CapsLock.ahk` を再登録 (データ移行不要)
- **共存期間**: 両方配置しておき、ユーザーが切り替え可能

---

## 8. 参照

- 元スクリプト: `C:\Users\spjao\var\app\AHK\CapsLock.ahk`
- テンプレート: `Scripts/utils/CapsLockEnhancer.ahk`
- プロジェクトルール: `AGENTS.md`, `openspec/config.yaml`