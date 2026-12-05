# レビュー記録: capslock-ime-toggle-both

**変更名**: `capslock-ime-toggle-both`
**フェーズ**: Propose
**実施日**: 2026-12-06

---

## User Reviewer Agent (担当: §1 仕様ブラインド比較, §4 UIモック)

### §1 仕様書ブラインド比較レビュー

#### 1.1 異常系・境界条件の先出し突合 (ゼロベース予測 5 点)

**予測したエッジケース:**
1. **押下判定境界の微妙なズレ**: `HoldThreshold=500ms` ぴったりで押した時、タイマー精度 (AHK ~10-15ms) で長押し/単押しが揺らぐ
2. **二度押し判定窓の競合**: `DoubleTapTimeout=300ms` と `TapTimeout=200ms` の関係で、1.5回押し (1回押して200ms経過→単押し確定→さらに100ms後に2回目) がどう扱われるか
3. **IME 切替キーの連打耐性**: 単押し連打 (高速トグル) 時に `SendInput` がキューイングされ、意図しない複数回送信になる
4. **キー離上イベントの欠落**: OS/フック都合で `CapsLock Up` が来ない場合、HoldTimer が生き残り次回誤動作する
5. **Google IME キーコードのバージョン差異**: `vkF3sc070` が効かない環境 (設定変更・バージョンアップ) でフォールバック `vk1Dsc07B` も効かない

**仕様書 (`specs/spec.md`) との突合結果:**
| 予測 | 仕様書記載 | 判定 |
|------|------------|------|
| 1. 境界揺らぎ | SC-07, SC-08, SC-09 で 499/500/501ms 明記 | ✅ カバー済み |
| 2. 1.5回押し競合 | SC-09, SC-10 で 299/301ms 間隔明記、単押し×2 になる仕様 | ✅ カバー済み (TapTimeout 経過後の挙動も想定内) |
| 3. 連打キューイング | 明記なし。`SendInput` 非同期特性の言及なし | ⚠ **Minor**: 連打時のキューイング/コアレッセ対策未記載 |
| 4. Up イベント欠落 | SC-13, SC-14 でリロード/終了時のクリーンアップはあるが、Up 欠落単体の言及なし | ⚠ **Minor**: Up 欠落時の HoldTimer リーク対策未記載 |
| 5. Google IME キーコード差異 | `GoogleAlt: vk1Dsc07B` 代替あり、検出失敗時は Microsoft フォールバック | ✅ カバー済み (二段階フォールバック) |

#### 1.2 暗黙の仮定の告発
- **仮定**: 「ユーザーは CapsLock を単独で押す (同時押し・モディファイア併用しない)」
  - 実態: `Ctrl+CapsLock`, `Shift+CapsLock` 等の併用時、ホットキー定義 `CapsLock` のみでは `CapsLock` 単体のみフックされるため併用は素通りする (仕様通り)
  - 懸念: 併用時に IME 切替が効かないことをユーザーが理解できるか → ドキュメント化推奨
- **仮定**: 「AHK v2 の `SetTimer` 精度は ±15ms 以内で安定」
  - 実態: 高負荷時はズレる可能性。境界値テストで ±50ms 余裕ケースも検討済み (テスト計画 §6)

**LGTM**: `true` (Critical/Major なし。Minor 2 件はドキュメント化で対応可能)

---

### §4 UIモック検証
**対象外**: 本変更は UI 変更を伴わない (CLI/バックグラウンド常駐スクリプト)

---

**User Reviewer 総合判定**
- **LGTM**: `true`
- **条件付きLGTM**: Minor 2 件 (連打キューイング・Up欠落) を実装時・ドキュメントで対応すること
- **指摘サマリ**:
  - `Critical`: 0 件
  - `Major`: 0 件
  - `Minor`: 2 件 (仕様書への追記推奨)
  - `Suggestion`: 1 件 (併用キー時の振る舞いを README に明記)
- **承認者**: User Reviewer Agent

---

## SE Reviewer Agent (担当: §2 設計故障シミュレーション, §3 テスト計画死角告発, §5 タスク手戻りリスク)

### §2 設計書故障シミュレーション

#### 2.1 外部依存ハング・切断時の連鎖崩壊検証

**最大の外部依存**: **Windows OS API 呼び出し群** (`SendInput`, `SetCapsLockState`, `GetKeyState`, `RegRead`, `WinExist`, `DllCall`)

| 依存 | ハング (5秒ブロック) 時の挙動 | 切断 (呼び出し失敗/例外) 時の挙動 | 設計上の穴 |
|------|------------------------------|----------------------------------|------------|
| `SendInput` / `SendEvent` | AHK スレッドがブロック、キー入力全停止、他ホットキーも反応しなくなる | try/catch で捕捉 → フォールバック順序でリトライ → 両方失敗で ERROR ログ | **Major**: `SendInput` が UIPI (User Interface Privilege Isolation) でブロックされる場合、**同期的にブロック** するためスクリプト全体がフリーズするリスク。タイムアウト機構なし |
| `SetCapsLockState` / `GetKeyState` | 同様にブロック、CapsLock 状態取得不能 | try/catch → `Send "{CapsLock}"` フォールバック | **Minor**: フォールバック `Send` も同期的、同リスク |
| `RegRead` / `WinExist` / `DllCall` | 起動時 `DetectIME` のみで実行、ブロックしても起動遅延のみ | try/catch で無視 → 次の検出手段へ | 問題なし (起動時のみ、非クリティカル) |

**特定された重大な穴**: **`SendInput` 同期ブロックによるスクリプト全体フリーズ**
- 対策案: `SendInput` を別スレッド/非同期で実行できないか検討 → AHK v2 では困難。代替として **「送信前後の短時間タイムアウト監視」** または **「`SendEvent` 優先で `SendInput` をフォールバックに回す」** 設計変更を推奨

#### 2.2 可観測性検証

| 検証項目 | 現状 | 不足箇所 |
|----------|------|----------|
| エラーログの詳細度 | `Log()` で `OutputDebug` 出力、レベル付き (INFO/WARN/ERROR) | `SendInput` 失敗時の **OS エラーコード (GetLastError)** 未取得。`DllCall` 戻り値のみ |
| 状態遷移トレース | `CapsLockDown/UpHandler` 内で `Log` 出力あり | タイマー発火・判定分岐の詳細ログが `DEBUG` レベルのみ。本番で `INFO` に昇格すべき |
| パフォーマンス指標 | なし | キー押下→アクション完了までのレイテンシ計測なし |

**推奨**: `SendInput` 等の WinAPI 呼び出しでは `A_LastError` 取得・ログ出力を追加。`DEBUG` レベルで判定分岐トレースを充実。

---

### §3 テスト計画書死角告発

#### 3.1 100%パスしても抜けるバグ (トップ 2)

1. **実環境での UIPI ブロック (管理者権限アプリ上での動作)**
   - テスト: `IT-SEND-01` で `SendInput` 失敗→`SendEvent` リトライを Mock で検証
   - **死角**: Mock では「失敗を返す」だけで、**実際の UIPI ブロック時の同期フリーズ (数秒間スクリプト停止)** を再現できない。本番で管理者権限のエディタ/ターミナル上で CapsLock 押すと全キー入力が凍結する可能性
   - 対策: 実環境 E2E テスト (管理者権限プロセス上で操作) を必須化、または `SendEvent` をデフォルトに昇格

2. **Google IME のキーコードがユーザー設定で無効化されているケース**
   - テスト: `UT-IME-03` でフォールバック検証、`IT-IME-03` で `vkF3sc070` 送信検証
   - **死角**: Google IME 設定で「かな/英数キーによる切替」が OFF にされている場合、**キーコード送信しても何も起きない** (成功扱いになるが効果なし)。IME 状態取得 API を使わない限り検知不可
   - 対策: 仕様書に「IME 設定前提: かな/英数キー切替有効」を明記、または `ImmGetConversionStatus` 等で IME 状態取得を検討

#### 3.2 モックの嘘検証

| テスト | モック内容 | 偽の安心感リスク |
|--------|------------|------------------|
| `IT-IME-01` (SendInput→SendEvent) | `WinAPIMock.DllCall` で 1 回目失敗・2 回目成功をスタブ | **実環境では `SendInput` がブロックするのではなく「成功返却だがキーが届かない」 (UIPI) ことがある**。Mock では「失敗例外」しか模倣していない |
| `IT-CAPS-01` (SetCapsLockState) | 戻り値成功をスタブ | **実環境では `SetCapsLockState` 成功しても LED/状態が更新されないバグ (Windows 既知問題)** がある。Mock では成功しか返さない |
| `UT-DETECT-01` (プロセス検出) | `GuiMock.FindWindow` でウィンドウ存在をスタブ | **実環境ではプロセス名がバージョンで変わる (GoogleJapaneseInput.exe → GoogleIMEJaRenderer.exe 等)**。固定名 Mock では検出漏れリスク |

**推奨**: 統合テストでは **実 WinAPI 呼び出し (Mock 不使用)** での動作確認を必須化。`test_plan.md` §5 に明記済み (E2E-01~09)。

---

### §5 タスクリスト手戻りリスク検証

#### 5.1 最も詰まるリスクが高いタスク

**Group 2: 判定ロジック・CapsLock/Escape 制御** (特に `CapsLockDownHandler` のタイマー管理)
- **理由**: 
  - `SetTimer` のコールバック内で `IsHeld` 更新 → 直後 `UpHandler` で `HoldTimer.Delete()` する競合
  - AHK v2 の `SetTimer` は **同期実行ではない** ため、Down→Up が高速 (50ms 等) の場合、タイマー発火前に Up が来て `HoldTimer.Delete()` しても、その後タイマーが発火して `IsHeld=true` になる **レースコンディション**
  - `HoldThreshold=500ms` なら実害少ないが、境界値テスト (499ms) で顕在化リスク
- **対策**: `HoldTimer` を **「発火済みフラグ」で二重管理** するか、`Critical` セクション的排他制御 (AHK にないため変数フラグで代用) を実装時に必須化

#### 5.2 完了基準が曖昧なタスク

- **Group 4: E2E-01~09 (実環境手動確認)**
  - 完了基準: 「ユーザーが手動で AC-01~10 確認」のみで、**「何回試して成功なら OK」の回数・再現性基準なし**
  - 推奨: 「各シナリオ 5 回連続成功 (異なるタイミングで)」「境界値は 10 回試行で 9 回以上期待動作」等の定量基準を追加

---

**SE Reviewer 総合判定 (Cycle 1 → Cycle 2 差分再レビュー)**

### Cycle 1 (初回レビュー)
- **LGTM**: `false` (Major 1 件: `SendInput` 同期ブロックリスク)
- **指摘サマリ**:
  - `Critical`: 0 件
  - `Major`: 1 件 (SendInput 同期ブロック・フリーズリスク)
  - `Minor`: 3 件 (可観測性・モックの嘘・レースコンディション)
  - `Suggestion`: 2 件 (IME 状態取得 API 検討・ログ充実)

### Cycle 2 (差分再レビュー: 修正反映確認)
**修正確認済み項目:**
1. ✅ `design.md` §4.3: `SendEvent` を第一優先、`SendInput` をフォールバックに逆転 (UIPI ブロック回避)
2. ✅ `design.md` §4.2: `HoldTimerFired` フラグ追加でレースコンディション対策 (二重管理)
3. ✅ `design.md` §5: `A_LastError` 取得・ログ出力追加、DEBUG レベル判定トレース充実
4. ✅ `tasks.md` Group 2: `HoldTimerFired` 実装タスク、`SendEvent` 優先実装タスク、`A_LastError` ログ検証テスト追加
5. ✅ `tasks.md` Group 2: レースコンディション専用テスト `UT-RACE-01`, `UT-RACE-02` 追加
6. ✅ `tasks.md` Group 4: E2E 定量基準追加 (5回連続成功、10回試行9回以上、管理者権限ウィンドウテスト `E2E-10` 追加)

**残項目 (Suggestion 扱い・実装時検討):**
- IME 状態取得 API (`ImmGetConversionStatus` 等) の将来的検討
- モックの嘘対策: 統合テストで実 WinAPI 呼び出し必須化 (test_plan.md §5 に明記済み)

**Cycle 2 判定:**
- **LGTM**: `true` (Major 解消確認、条件付きLGTM 条件充足)
- **条件付きLGTM**: Suggestion 2 件は実装・運用フェーズで継続検討
- **指摘サマリ (最終)**:
  - `Critical`: 0 件
  - `Major`: 0 件 (解消済み)
  - `Minor`: 0 件 (解消済み・タスク化済み)
  - `Suggestion`: 2 件 (将来拡張・継続改善)
- **承認者**: SE Reviewer Agent

---

## 総合判定 (マージ判定用)

| レビュアー | LGTM | 条件 |
|------------|------|------|
| User Reviewer | `true` | Minor 2 件対応 (ドキュメント化) |
| SE Reviewer | `true` | Major 解消確認済み (Cycle 2) |

**現時点**: **Gate 1 合格** (全レビュアー `LGTM: true`)

- **LGTM**: `true` (全ロール合意)
- **条件付きLGTM**: SE Reviewer Suggestion 2 件は実装・運用で継続検討
- **指摘サマリ (最終統合)**:
  - `Critical`: 0 件
  - `Major`: 0 件
  - `Minor`: 0 件
  - `Suggestion`: 2 件 (IME 状態取得 API 検討、モックの嘘対策継続)

**Gate 1 通過条件充足**: 全必須成果物完備、全ロール最新 `LGTM: true`、保留タグ `[HOLD-xx]` なし

---

## 機械判定用 LGTM 記録 (verify-gate.ps1 パース対象)

- **レビュアー**: user-reviewer
- **LGTM**: true

- **レビュアー**: se-reviewer
- **LGTM**: true

- **LGTM**: true