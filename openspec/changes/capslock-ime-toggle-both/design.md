# Design: CapsLock IME Toggle + Native CapsLock

**Change**: capslock-ime-toggle-both
**Version**: 1.0
**Status**: Draft

---

## 1. アーキテクチャ概要 (Architecture Overview)

```
┌─────────────────────────────────────────────────────────────┐
│                    CapsLockIME.ahk                          │
│  #Requires v2.0  #SingleInstance Force  #Persistent         │
├─────────────────────────────────────────────────────────────┤
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────────┐  │
│  │ CapsLockIME  │  │ CapsLockIME  │  │   Global Funcs   │  │
│  │   Config     │  │   State      │  │ Log, DetectIME,  │  │
│  │  (Settings)  │  │ (Runtime)    │  │ SendIMEToggle,   │  │
│  └──────────────┘  └──────────────┘  │ ToggleNative..., │  │
│         │                │           │ SendEscape,      │  │
│         │                │           │ Init, Cleanup,   │  │
│         ▼                ▼           │ Main             │  │
│  ┌──────────────────────────────────┐                    │
│  │     Event Handlers               │                    │
│  │  CapsLockDownHandler()           │                    │
│  │  CapsLockUpHandler()             │                    │
│  └──────────────────────────────────┘                    │
│                           │                              │
│                           ▼                              │
│  ┌─────────────────────────────────────────────────────┐ │
│  │              OS / AHK API Layer                      │ │
│  │  Hotkey(), SetTimer(), SendInput(), SendEvent(),    │ │
│  │  SetCapsLockState(), GetKeyState(), DllCall(),      │ │
│  │  RegRead(), WinExist(), OnExit()                    │ │
│  └─────────────────────────────────────────────────────┘ │
└─────────────────────────────────────────────────────────────┘
```

**設計原則**:
- **単一ファイル完結**: 配布・運用が容易
- **クラスベース設定/状態**: グローバル変数汚染防止、テスタブル
- **純粋関数分離**: 判定ロジックは副作用なしで単体テスト可能
- **防御的プログラミング**: 全外部呼び出し try/catch、フォールバック実装
- **リソース管理**: タイマー・ホットキーの確実なクリーンアップ
- **非同期安全性**: UIPI ブロック対策で `SendEvent` 優先・`SendInput` フォールバック、タイマー競合対策で発火済みフラグ二重管理

---

## 2. 責務分離 (Separation of Concerns)

| モジュール | 責務 | 公開 API | 依存 |
|------------|------|----------|------|
| `CapsLockIMEConfig` | 設定値保持・IMEキーコードマップ | 静的プロパティのみ | なし |
| `CapsLockIMEState` | 実行時状態 (カウント、タイマー、フラグ) | `Reset()`, `UpdateCapsLockState()` | なし |
| `Log()` | 統一ログ出力 (OutputDebug) | `Log(msg, level)` | なし |
| `DetectIME()` | IME 種別検出・Config.CurrentIME 設定 | なし (副作用で Config 更新) | `RegRead`, `WinExist`, `DllCall` |
| `SendIMEToggle()` | 現在 IME に応じたキーコード送信 | なし (副作用: キー送信) | `SendInput`, `SendEvent`, `Config` |
| `ToggleNativeCapsLock()` | CapsLock 状態取得・反転・設定 | なし (副作用: 状態変更) | `GetKeyState`, `SetCapsLockState`, `Send`, `State` |
| `SendEscape()` | Escape キー送信 | なし (副作用: キー送信) | `SendInput`, `SendEvent` |
| `CapsLockDownHandler()` | Down イベント処理・判定分岐 | なし (Hotkey コールバック) | `State`, `Config`, 全送信関数, `SetTimer` |
| `CapsLockUpHandler()` | Up イベント処理・タイマー整理 | なし (Hotkey コールバック) | `State` |
| `Init()` | 起動時初期化 (検出、ホットキー登録、OnExit) | なし | 全上記, `Hotkey`, `OnExit` |
| `Cleanup()` | 終了時後始末 (ホットキー解除、タイマー削除) | なし | `Hotkey`, `State` |

---

## 3. データフロー (Data Flow)

### 3.1 起動シーケンス

```
Main()
  → Init()
       → Log("Starting...")
       → DetectIME() ──→ Config.CurrentIME 設定
       → Hotkey("CapsLock", DownHandler, "On")
       → Hotkey("CapsLock Up", UpHandler, "On")
       → OnExit("Cleanup")
       → State.UpdateCapsLockState()
       → State.IsEnabled := true
       → Log("Initialized")
```

### 3.2 キー押下→アクション実行

```
CapsLock Down
  → DownHandler()
       → currentTime := A_TickCount
       → timeSinceLastPress := currentTime - State.LastPressTime
       → if timeSinceLastPress > DoubleTapTimeout: 未確定 TapTimer を完結/キャンセル後 PressCount := 0
       → PressCount++
       → LastPressTime := currentTime
       → if DetermineAction() == "Escape":
            Reset(), SendEscape(), return
       → HoldTimer 設定 (HoldThreshold 後: IsHeld=true, ToggleNativeCapsLock)
CapsLock Up
  → UpHandler()
       → HoldTimer キャンセル (未発火なら停止)
       → if IsHeld: Reset() (ToggleNative は HoldTimer 側で実行済み)
       → else if PressCount == 1: TapTimer 設定 (DoubleTapTimeout 残余時間後: DetermineAction=="Toggle" なら SendIMEToggle, Reset)
```

---

## 4. インターフェイス詳細 (Interface Details)

### 4.1 ホットキー登録

```autohotkey
Hotkey("$CapsLock", CapsLockDownHandler, "On")      ; 下りエッジ ($ フックで自己送信の再帰防止)
Hotkey("$CapsLock Up", CapsLockUpHandler, "On")     ; 上りエッジ (AHK v2 関数参照)
```

- `"On"`: 既存同一ホットキーを上書き (最後勝ち)
- `#SingleInstance Force` と併用で多重起動時は新インスタンスが制御権取得

### 4.2 タイマー管理

| タイマー | 設定箇所 | 発火条件 | アクション | クリーンアップ | 競合対策 |
|----------|----------|----------|------------|----------------|----------|
| `HoldTimer` | DownHandler | `HoldThreshold` 経過 (ワンショット `-500`) | ガード確認後 `HoldTimerFired:=true`, `IsHeld:=true`, `ToggleNativeCapsLock()` | UpHandler / 二度押し時 `SetTimer(HoldTimerCallback, 0)` | **ガード二重管理**: `HoldTimer == 0` または `!IsPressed` または `HoldTimerFired` なら無害化 |
| `TapTimer` | UpHandler | `DoubleTapTimeout` 残余時間経過 (ワンショット) | `DetermineAction()` が `"Toggle"` なら `SendIMEToggle()`, `Reset()` | 二度押し時 / Hold確定時 `SetTimer(TapTimerCallback, 0)` | `DoubleTapTimeout` (300ms) 以内の二度押しを確実に捕捉してから単押し確定 |

### 4.3 キー送信戦略 (UIPI 対策版)

| 送信関数 | 優先 | フォールバック | 用途 | 変更理由 |
|----------|------|----------------|------|----------|
| `SendEvent` | 1st | `SendInput` | IME切替, Escape | **UIPI ブロック回避**: `SendEvent` は UIPI 影響を受けにくく、管理者権限ウィンドウ上でも動作。`SendInput` は同期ブロックリスクあり |
| `SendInput` | 2nd | - | ゲーム互換が必要な場合のみ | 従来の高速・ゲーム互換用途は残すがデフォルトでは不使用 |
| `SetCapsLockState` | 1st | `Send "{CapsLock}"` | CapsLock トグル | 確実・状態取得可。`Send` も UIPI 影響受けるため同リスク (頻度低) |

**実装方針**: `SendIMEToggle()` と `SendEscape()` は内部で `SendEvent` を第一選択とし、失敗時のみ `SendInput` を試行する。

---

## 5. エラー・異常系設計 (Error Handling)

| 箇所 | 想定エラー | 検知 | 対応 | ログレベル |
|------|------------|------|------|------------|
| `Hotkey()` 登録 | 既に他スレッドでフック失敗 | try/catch | 致命的: 起動中止、ERROR ログ | ERROR |
| `SendEvent()` | ゲームフック、権限 | try/catch | `SendInput` リトライ (逆順)、失敗なら ERROR | WARN→ERROR |
| `SendInput()` | UIPI ブロック、ゲームフック | try/catch | 諦め、ERROR ログ + `A_LastError` 記録 | ERROR |
| `SetCapsLockState()` | 権限不足、OS バグ | try/catch | `Send "{CapsLock}"` リトライ、失敗なら ERROR + `A_LastError` | WARN→ERROR |
| `Send "{CapsLock}"` | 同上 | try/catch | 諦め、ERROR ログ + `A_LastError` | ERROR |
| `RegRead()` | キー不存在、権限 | try/catch | 次の検出手段へ (無視) | DEBUG |
| `WinExist()` | プロセス列挙失敗 | try/catch | 次の検出手段へ (無視) | DEBUG |
| `SetTimer()` | ハンドル枯渇 | try/catch | 致命的: 起動中止 | ERROR |
| `DllCall()` 系 | WinAPI 失敗 | try/catch | `A_LastError` 取得・ログ出力、フォールバック実行 | WARN/ERROR |

**可観測性強化**: 全 `DllCall`/`SendEvent`/`SendInput`/`SetCapsLockState` で `A_LastError` を即座に取得し、`Log("API failed: " A_LastError, "ERROR")` で出力。`DEBUG` レベルで判定分岐トレース (`PressCount`, `timeSinceLastPress`, `IsHeld`, 選択アクション) を充実。

---

## 6. テスタビリティ設計 (Testability)

### 6.1 純粋関数化対象 (単体テスト容易)

```autohotkey
; 判定ロジックのみ抽出 (State/Config 依存を引数化)
DetermineAction(pressCount, timeSinceLastPress, isHeld, config) {
    if (isHeld) return "Ctrl"
    if (pressCount >= 2 && timeSinceLastPress <= config.DoubleTapTimeout) return "Escape"
    if (pressCount >= 1) return "Toggle"
    return "None"
}
```

### 6.2 モック境界 (統合テストで捕捉)

| 実関数 | モック対象 | 検証内容 |
|--------|------------|----------|
| `SendInput` | `WinAPIMock.DllCall` | 正しいキーコード・フラグで呼ばれたか |
| `SendEvent` | 同上 | フォールバック経路で呼ばれたか |
| `SetCapsLockState` | `WinAPIMock.DllCall` | `On`/`Off` 正しく呼ばれたか |
| `GetKeyState` | `WinAPIMock.DllCall` | 現在状態を正しく返すか |
| `RegRead` | `RegistryMock.Read` | 正しいキー読み取りか |
| `WinExist` | `GuiMock.FindWindow` | 正しいクラス/プロセスで検索か |
| `Hotkey` | `WinAPIMock.Hook` | 登録・解除が正しく呼ばれたか |
| `SetTimer` | `TimeMock` / `WinAPIMock` | 正しい遅延・コールバックか |

---

## 7. 設定値・チューニングパラメータ

| パラメータ | デフォルト | 調整指針 |
|------------|------------|----------|
| `TapTimeout` | 200ms | 単押し認識の感度。短すくと誤検知、長すくと遅延感 |
| `DoubleTapTimeout` | 300ms | 二度押し窓。一般的なダブルクリック速度 (200-400ms) に合わせる |
| `HoldThreshold` | 500ms | 長押し判定。Windows 標準の「長押し」認識 (500-1000ms) に準拠 |

**将来拡張**: `.ini` / JSON 外部設定ファイル化でユーザー調整可能に

---

## 8. パフォーマンス・リソース見積もり

| リソース | 見積もり | 備考 |
|----------|----------|------|
| メモリ | ~2-5 MB | AHK 基盤 + クラス数個 + タイマー 2-3 本 |
| CPU (アイドル) | 0% | イベント駆動、ポーリングなし |
| CPU (キー操作時) | <1% (瞬間) | 数 µs 程度の演算 + OS API 呼び出し |
| ハンドル | タイマー 2-3, ホットキー 2 | `Cleanup()` で全解放 |
| 起動時間 | <100ms | `DetectIME` のプロセス/レジストリ参照のみ（待機なし） |

---

## 9. 将来拡張・スケーラビリティ

| 拡張案 | 影響範囲 | 実装難易度 |
|--------|----------|------------|
| 設定ファイル外部化 (JSON/INI) | `Config` クラスのみ | 低 |
| 追加 IME 対応 (ATOK, 独自) | `IME_KeyCodes` Map 追加のみ | 低 |
| 他キーへの展開 (Ctrl, Alt 等) | ハンドラ汎用化・キー名パラメータ化 | 中 |
| 状態表示 UI (トレイアイコン, OSD) | 新規クラス・ウィンドウ管理追加 | 中 |
| 複数プロファイル (ゲーム/通常切替) | 状態管理にプロファイル概念追加 | 中 |

---

## 10. セキュリティ・プライバシー

- **キーロガー懸念**: 特定キー (CapsLock) のみフック、汎用キーログなし
- **外部通信**: なし (完全ローカル)
- **レジストリ書き込み**: なし (読み取りのみ)
- **権限**: 標準ユーザー権限で動作 (管理者不要)
- **署名**: 必要に応じてコードサイニング証明書で署名可能