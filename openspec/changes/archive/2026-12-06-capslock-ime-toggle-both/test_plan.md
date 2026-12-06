# テスト計画書 (Test Plan): capslock-ime-toggle-both

- **変更名**: `capslock-ime-toggle-both`
- **適用規模レベル**: `L2`
- **変更種別**: `feat` (機能追加)

---

## 1. カバレッジ目標と完了基準

| 指標                        | 目標値（全体 / 新規・変更差分） | 適用対象・備考                                                          |
| :-------------------------- | :------------------------------ | :---------------------------------------------------------------------- |
| **C0（命令網羅 / Line）**   | **80%以上** / **90%以上**       | `Scripts/utils/CapsLockIME.ahk` 全関数・クラスメソッド                  |
| **C1（分岐網羅 / Branch）** | **80%以上** / **85%以上**       | `if/else`, ガード節, try/catch, タイマー分岐, 押下判定ロジック          |
| **C2（複合条件網羅）**      | **100%**（対象ロジック）        | §3 デシジョンテーブル記載の `DetermineAction` 判定ロジック              |
| **Scenario 網羅率**         | **100%**                        | `specs/capslock-ime-toggle/spec.md` の全 `SC-01` 〜 `SC-15` (Happy / Zero-State / 異常系) |

- **カバレッジ除外対象**: なし (自動生成コードなし、全手動実装)
- **モック境界方針**:
  - **モック化する外部境界**: `SendInput`/`SendEvent` (WinAPI), `SetCapsLockState`/`GetKeyState` (WinAPI), `RegRead` (レジストリ), `WinExist`/`DllCall` (プロセス/ウィンドウ検出), `Hotkey`/`SetTimer`/`OnExit` (AHK ランタイム), `OutputDebug` (ログ)
  - **実物を使用する範囲**: `CapsLockIMEConfig` (設定値), `CapsLockIMEState` (状態管理), `DetermineAction` 等の純粋判定ロジック, `Log` (文字列フォーマット), タイマー計算ロジック

---

## 2. シナリオ・トレーサビリティマトリクス

| Spec Capability / Requirement          | Scenario 名                              | 対応機能グループ         | テストレベル   | ケースID・検証観点の要約                                                    |
| :------------------------------------- | :--------------------------------------- | :----------------------- | :------------- | :-------------------------------------------------------------------------- |
| **IME 切替 (Microsoft)**               | SC-01: 単押し OFF→ON                     | Group 1: IME検出・送信   | Unit / Int     | `UT-IME-01`: 正常系, `IT-IME-01`: SendEvent→SendInput フォールバック        |
|                                        | SC-02: 単押し ON→OFF                     | Group 1: IME検出・送信   | Unit / Int     | `UT-IME-02`: 正常系, `IT-IME-02`: 状態非依存で同一キーコード送信            |
| **IME 切替 (Google)**                  | SC-03: Google IME 環境での切替           | Group 1: IME検出・送信   | Unit / Int     | `UT-IME-03`: 検出ロジック, `IT-IME-03`: vkF3sc070 送信                      |
| **CapsLock ネイティブ トグル**         | SC-04: 長押し OFF→ON                     | Group 2: 判定・Caps制御  | Unit / Int     | `UT-CAPS-01`: 境界 500ms, `IT-CAPS-01`: SetCapsLockState→Send フォールバック |
|                                        | SC-05: 長押し ON→OFF                     | Group 2: 判定・Caps制御  | Unit / Int     | `UT-CAPS-02`: 状態取得・反転, `IT-CAPS-02`: GetKeyState 連携                |
| **Escape 送信 (二度押し)**             | SC-06: 二度押しで Escape                 | Group 2: 判定・Escape    | Unit / Int     | `UT-ESC-01`: 300ms 以内, `IT-ESC-01`: SendEvent 経路                       |
| **境界値 (長押し閾値)**                | SC-07: 499ms → 単押し                    | Group 2: 判定ロジック    | Unit (C2)      | `UT-BOUND-01`: `HoldThreshold-1` で単押し扱い                              |
|                                        | SC-08: 500ms → 長押し                    | Group 2: 判定ロジック    | Unit (C2)      | `UT-BOUND-02`: `HoldThreshold` で長押し確定                                |
|                                        | SC-09: 501ms → 長押し                    | Group 2: 判定ロジック    | Unit (C2)      | `UT-BOUND-03`: `HoldThreshold+1` で長押し確定                              |
| **境界値 (二度押し閾値)**              | SC-09: 299ms 間隔 → 二度押し             | Group 2: 判定ロジック    | Unit (C2)      | `UT-BOUND-04`: `DoubleTapTimeout-1` で二度押し                             |
|                                        | SC-10: 301ms 間隔 → 単押し×2             | Group 2: 判定ロジック    | Unit (C2)      | `UT-BOUND-05`: `DoubleTapTimeout+1` で二度押し判定外                       |
| **IME 検出・フォールバック**           | SC-11: 未知 IME → Microsoft キーコード   | Group 1: IME検出         | Unit / Int     | `UT-DETECT-01`: 検出失敗時 Default, `IT-DETECT-01`: レジストリフォールバック |
| **送信フォールバック**                 | SC-12: SendEvent 失敗 → SendInput        | Group 3: 送信戦略        | Int            | `IT-SEND-01`: try/catch 捕捉・リトライ・ログ出力                           |
| **ライフサイクル**                     | SC-13: リロード/二重起動 → クリーン再起動 | Group 4: ライフサイクル  | Int            | `IT-LIFE-01`: #SingleInstance Force, 旧タイマー/ホットキー解除              |
|                                        | SC-14: ExitApp → クリーンアップ          | Group 4: ライフサイクル  | Int            | `IT-LIFE-02`: OnExit 発火, Hotkey Off, タイマー削除                        |
| **共存**                               | SC-15: 他 AHK スクリプトとの共存         | Group 4: ライフサイクル  | Int            | `IT-COHABIT-01`: 後勝ち登録, 相手スクリプトへの影響なし                    |

---

## 3. 複合条件デシジョンテーブル (C2 / MC/DC 網羅)

**対象ロジック**: `DetermineAction(pressCount, timeSinceLastPress, isHeld, config)`  
**条件**: 
- A: `isHeld === true` (長押し確定済み)
- B: `pressCount >= 2` (二度押し回数満たす)
- C: `timeSinceLastPress <= config.DoubleTapTimeout` (二度押し時間窓内)

| ケースID | A: isHeld | B: pressCount≥2 | C: time≤Timeout | 期待アクション | 備考 (MC/DC 独立性) |
| :------- | :-------: | :-------------: | :-------------: | :------------- | :------------------ |
| `DT-01`  |    T      |        -        |        -        | `Ctrl` (Native CapsLock) | A=T で B,C 不問 (短絡) |
| `DT-02`  |    F      |        T        |        T        | `Escape`       | A=F, B=T, C=T → Escape |
| `DT-03`  |    F      |        T        |        F        | `Toggle` (IME) | A=F, B=T, C=F → 二度押し窓外 → 単押し扱い |
| `DT-04`  |    F      |        F        |        -        | `Toggle` (IME) | A=F, B=F → 単押し (C 不問) |

**MC/DC 独立性確認**:
- A の独立性: `DT-01` (A=T) vs `DT-02` (A=F, B=T, C=T) → 結果変化 ✓
- B の独立性: `DT-02` (B=T, C=T) vs `DT-04` (B=F) → 結果変化 ✓
- C の独立性: `DT-02` (B=T, C=T) vs `DT-03` (B=T, C=F) → 結果変化 ✓

---

## 4. テスト実装スケジュール (Apply フェーズ連携)

| 機能グループ | qa-tester (Red) 担当ケース | pg-implementer (Green) 対象 | レビュー観点 |
|-------------|----------------------------|----------------------------|--------------|
| **Group 1: IME検出・送信** | `UT-IME-01~03`, `IT-IME-01~03`, `UT-DETECT-01`, `IT-DETECT-01`, `IT-SEND-01` | `DetectIME`, `SendIMEToggle`, `IME_KeyCodes` | 入力値境界, モック呼び出し正当性, フォールバック順序 |
| **Group 2: 判定・Caps/Escape制御** | `UT-CAPS-01~02`, `UT-ESC-01`, `UT-BOUND-01~05` (C2 全網羅), `IT-CAPS-01~02`, `IT-ESC-01` | `CapsLockIMEState`, `DetermineAction`, `ToggleNativeCapsLock`, `SendEscape` | C2 完全網羅, 状態遷移正当性, タイマー競合なし |
| **Group 3: ライフサイクル・共存** | `IT-LIFE-01~02`, `IT-COHABIT-01` | `Init`, `Cleanup`, `Hotkey` 登録/解除, `OnExit` | リソースリークゼロ, 多重起動安全性, 共存時振る舞い |

---

## 5. テスト環境・データ

| 項目 | 内容 |
|------|------|
| **OS** | Windows 10 21H2+ / Windows 11 (実機または VM) |
| **AHK** | v2.0.18+ (安定版) |
| **IME** | Microsoft IME (標準), Google 日本語入力 (インストール済み) |
| **テストランナー** | `Tests/TestRunner.ahk` (自作フレームワーク) |
| **モックライブラリ** | `Tests/lib/Mocks.ahk` (WinAPIMock, RegistryMock, GuiMock, TimeMock) |
| **カバレッジツール** | 未対応 (将来: `ahk-coverage` または自作ラッパー検討) |
| **CI** | GitHub Actions (Windows runner) で `TestRunner.ahk` 実行予定 |

---

## 6. リスク・未解決項目

| リスク | 影響度 | 対策 |
|--------|--------|------|
| `SendInput` が UIPI でブロックされる環境 (管理者権限アプリ等) | Medium | `SendEvent` フォールバック実装済み、統合テストで検証 |
| Google IME のキーコードがバージョン/設定で変わる可能性 | Low | `GoogleAlt` (vk1Dsc07B) を代替用意、検出失敗時は Microsoft で動作 |
| タイマー精度 (AHK `SetTimer` は ~10-15ms 精度) | Low | 境界値テストで ±50ms 余裕を持たせたケース (450/550ms 等) も追加検討 |
| カバレッジ測定ツール未整備 | Medium | まずは手動確認・コードレビューで代替、将来自作ツール導入 |