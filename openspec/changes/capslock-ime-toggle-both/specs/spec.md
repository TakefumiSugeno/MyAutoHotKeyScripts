# Spec: CapsLock IME Toggle + Native CapsLock

**Change**: capslock-ime-toggle-both
**Version**: 1.0
**Status**: Draft

---

## 1. 概要 (Overview)

CapsLock キー単体で **IME ON/OFF 切替** と **CapsLock ネイティブ機能 (英大文字固定)** を両立させる。押下時間・回数によるモード切替で実現する。

- **単押し** (タップ, ≤200ms, 長押し非確定): IME 切替
- **長押し** (ホールド, ≥500ms): CapsLock ネイティブ トグル
- **二度押し** (ダブルタップ, ≤300ms 間隔): Escape キー送信

対応 IME: Microsoft IME (標準), Google IME (日本語入力), フォールバック対応。

---

## 2. 用語定義 (Glossary)

| 用語 | 定義 |
|------|------|
| TapTimeout | 単押し確定待ち時間 (200ms)。この時間内に次の押下または長押し確定がなければ単押し確定 |
| DoubleTapTimeout | 二度押し判定窓 (300ms)。前回押下からこの時間以内に 2 回押されれば二度押し |
| HoldThreshold | 長押し判定閾値 (500ms)。この時間押し続ければ長押し確定 |
| IME Toggle | Microsoft IME: `vkF3sc029` (変換/無変換), Google IME: `vkF3sc070` (かな/英数) 送信 |
| Native CapsLock | `SetCapsLockState On/Off` で OS レベルの CapsLock 状態を制御 |
| PressCount | 直近の DoubleTapTimeout 内での押下回数 |

---

## 3. 外部観測可能な振る舞い (External Behavior)

### 3.1 状態遷移図 (State Machine)

```
[Idle]
  │ CapsLock Down
  ▼
[Pressed: PressCount=1, HoldTimer=500ms]
  │ (HoldTimer 発火)                    │ (DoubleTapTimeout 内に 2 回押下)
  ▼                                     ▼
[Held: IsHeld=true]                 [DoubleTap: PressCount=2]
  │ CapsLock Up                          │ (即時実行)
  ▼                                     ▼
[Idle] ← ToggleNativeCapsLock()      [Idle] ← SendEscape()
  │
  │ (TapTimeout 経過, !IsHeld, PressCount=1)
  ▼
[Idle] ← SendIMEToggle()
```

### 3.2 シナリオ一覧 (Scenarios)

| ID | シナリオ名 | 前提条件 | 操作手順 | 期待結果 | 優先度 |
|----|-----------|----------|----------|----------|--------|
| SC-01 | 単押しで IME OFF→ON | IME=OFF, Microsoft IME | CapsLock 押下→200ms 内に離す | IME=ON (vkF3sc029 送信) | Must |
| SC-02 | 単押しで IME ON→OFF | IME=ON, Microsoft IME | CapsLock 押下→200ms 内に離す | IME=OFF (vkF3sc029 送信) | Must |
| SC-03 | 単押しで IME 切替 (Google IME) | IME=OFF, Google IME | CapsLock 押下→200ms 内に離す | IME=ON (vkF3sc070 送信) | Must |
| SC-04 | 長押しで CapsLock トグル OFF→ON | CapsLock=OFF | CapsLock 500ms 以上押し続け→離す | CapsLock=ON (SetCapsLockState On) | Must |
| SC-05 | 長押しで CapsLock トグル ON→OFF | CapsLock=ON | CapsLock 500ms 以上押し続け→離す | CapsLock=OFF (SetCapsLockState Off) | Must |
| SC-06 | 二度押しで Escape 送信 | 任意 | CapsLock 連打 (300ms 以内) | Escape キー送信 | Must |
| SC-07 | 境界: 499ms 押下→単押し扱い | 任意 | 499ms 押下→離す | IME 切替 (長押し非確定) | Should |
| SC-08 | 境界: 500ms 押下→長押し扱い | 任意 | 500ms 押下→離す | CapsLock トグル (長押し確定) | Should |
| SC-09 | 境界: 299ms 間隔→二度押し | 任意 | 押下→299ms 後→再押下 | Escape 送信 | Should |
| SC-10 | 境界: 301ms 間隔→単押し×2 | 任意 | 押下→301ms 後→再押下 | IME 切替 ×2 (二度押し判定外) | Should |
| SC-11 | IME 検出失敗時フォールバック | 不明な IME | スクリプト起動 | Microsoft キーコードで動作 | Must |
| SC-12 | SendInput 失敗時フォールバック | SendInput ブロック環境 | 単押し/長押し/二度押し | SendEvent で再送信 | Should |
| SC-13 | スクリプト再読み込み (リロード) | 起動済み | Reload または 2 重起動 | 旧インスタンス終了、新規でクリーン開始 | Must |
| SC-14 | 明示的終了 (ExitApp) | 起動済み | ExitApp またはタスク終了 | ホットキー解除、タイマー削除、リークなし | Must |
| SC-15 | 他 AHK スクリプト共存 | 別スクリプトで CapsLock 使用 | 当スクリプト起動 | #SingleInstance Force で当スクリプト優先 | Must |

---

## 4. 非機能要件 (Non-Functional)

| ID | 項目 | 要件 |
|----|------|------|
| NFR-01 | レイテンシ | キー押下→アクション実行 ≤ 50ms (タイマー待ち除く) |
| NFR-02 | メモリ | 常駐時 ≤ 10MB, タイマー・ハンドル リークゼロ |
| NFR-03 | CPU | アイドル時 0% (イベント駆動のみ) |
| NFR-04 | 互換性 | Windows 10 1809+ / Windows 11, AutoHotKey v2.0+ |
| NFR-05 | 信頼性 | 24 時間連続稼働でクラッシュ・フリーズなし |

---

## 5. インターフェイス仕様 (Interfaces)

### 5.1 ホットキー

| キー | 方向 | 動作 |
|------|------|------|
| `CapsLock` | Down | 判定ロジック開始 (PressCount++, タイマー設定) |
| `CapsLock Up` | Up | 長押しタイマー キャンセル、Held フラグ確認 |

### 5.2 設定項目 (CapsLockIMEConfig)

| プロパティ | 型 | デフォルト | 説明 |
|------------|-----|-----------|------|
| TapTimeout | Integer (ms) | 200 | 単押し確定待ち |
| DoubleTapTimeout | Integer (ms) | 300 | 二度押し判定窓 |
| HoldThreshold | Integer (ms) | 500 | 長押し判定閾値 |
| IME_KeyCodes | Map | 後述 | IME 別キーコード |

### 5.3 IME_KeyCodes 定義

```autohotkey
IME_KeyCodes := {
    "Microsoft": "{vkF3sc029}",      ; 変換/無変換
    "Google":    "{vkF3sc070}",      ; かな/英数
    "GoogleAlt": "{vk1Dsc07B}",      ; 無変換 (代替)
    "ATOK":      "{vkF3sc029}",
    "Default":   "{vkF3sc029}"
}
```

### 5.4 検出優先順位 (DetectIME)

1. `GoogleIMEJaRenderer.exe` / `GoogleJapaneseInput.exe` プロセス存在 → "Google"
2. `msime.exe` / `imekr.exe` / `MSIME` クラスウィンドウ → "Microsoft"
3. `ATOK*.exe` / `ATOK` クラスウィンドウ → "ATOK"
4. レジストリ `HKCU\Keyboard Layout\Preload\1` = `00000411` → "Microsoft"
5. 上記全て不一致 → "Default"

---

## 6. エラーハンドリング (Error Handling)

| 状況 | 検知方法 | 対応 |
|------|----------|------|
| `SendInput` 失敗 | try/catch | `SendEvent` でリトライ、失敗時 ERROR ログ |
| `SetCapsLockState` 失敗 | try/catch | `Send "{CapsLock}"` でリトライ、失敗時 ERROR ログ |
| `Hotkey` 登録失敗 | try/catch | 致命的エラーとしてスロー、起動中止 |
| `RegRead` 失敗 | try/catch | 無視して次の検出手段へ |
| タイマー重複/リーク | `HoldTimer` 変数チェック | 既存タイマー `.Delete()` 後再設定 |

---

## 7. 既存仕様との整合性 (Compatibility)

- **既存 `Scripts/utils/CapsLockEnhancer.ahk`**: 同一キー (CapsLock) で異なる挙動 (Ctrl/Escape) を定義しているが、別ファイル・別エントリーポイントとして共存可能
- **既存 `C:\Users\spjao\var\app\AHK\CapsLock.ahk`**: IME 切替のみの旧実装。本仕様で置き換え可能
- **OpenSpec 既存仕様 (`openspec/specs/`)**:
  - 新規仕様として追加、既存仕様と矛盾なし
  - ホットキー管理・常駐スクリプト・IME 制御の共通パターンとして参照可能

---

## 8. トレーサビリティ (Traceability)

| Spec ID | Proposal AC | Test Case (予定) | Task Group |
|---------|-------------|------------------|------------|
| SC-01, SC-02 | AC-01, AC-02 | UT-IME-01, UT-IME-02, IT-IME-01 | Task 1, 3 |
| SC-03 | AC-05 | UT-IME-03, IT-IME-02 | Task 1, 3 |
| SC-04, SC-05 | AC-03 | UT-CAPS-01, UT-CAPS-02, IT-CAPS-01 | Task 2, 3 |
| SC-06 | AC-04 | UT-ESC-01, IT-ESC-01 | Task 2, 3 |
| SC-07, SC-08 | AC-09, AC-10 | UT-BOUND-01~04 (C2 決定表) | Task 2 |
| SC-09, SC-10 | AC-09, AC-10 | UT-BOUND-05~08 (C2 決定表) | Task 2 |
| SC-11 | AC-05, AC-06 (フォールバック) | UT-DETECT-01, IT-DETECT-01 | Task 1 |
| SC-12 | - | IT-SEND-01 (Mock) | Task 3 |
| SC-13, SC-14 | AC-08 | IT-LIFECYCLE-01, IT-LIFECYCLE-02 | Task 4 |
| SC-15 | AC-07 | IT-COHABIT-01 | Task 4 |