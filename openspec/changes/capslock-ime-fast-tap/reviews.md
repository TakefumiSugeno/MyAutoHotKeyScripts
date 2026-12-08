# レビュー記録: capslock-ime-fast-tap

---

# レビュー記録: capslock-ime-fast-tap / propose / Cycle 1 (user-reviewer)

- **日時**: 2026-12-08
- **フェーズ**: propose
- **ロール**: user-reviewer
- **レビュアー**: user-reviewer
- **サイクル**: 1
- **使用プロトコル**: openspec/templates/checklist_propose.md (§1. 仕様書のブラインド比較レビュー, §4. UIモック検証)
- **対象成果物**: `openspec/changes/capslock-ime-fast-tap/proposal.md`, `openspec/changes/capslock-ime-fast-tap/specs/capslock-ime-toggle/spec.md`, `openspec/specs/capslock-ime-toggle/spec.md`

## 1. 指摘サマリ（Cycle 1 / user-reviewer）

1. **[Major] `AC-01`（通常タイムアウト満了）シナリオ欠落と通常完了・遅延フラッシュ時の監視フック停止漏れ**: `AC-01` 対応シナリオが `specs/` に不在。200ms タイムアウト通常確定時および窓超過後の次回 CapsLock 押下による遅延フラッシュ時の監視フック停止要件が欠落。
2. **[Major] `SC-17` における「他キー」範囲（修飾キー・論理キー・マウス）および入力順序・修飾キー干渉の未定義**: 非破壊通過と IME 切替の順序制約、修飾キー単体押下の扱い、論理入力・マウス操作の扱いが未定義。
3. **[Major] ロールオーバー・状態リセット対象・極限境界（201ms 遅延発火時 / `HoldTimer` 遅延時）の未定義**: 離上前他キー押下、`LastPressTime`/`PressCount` のリセット明記、201ms 遅延発火時および `HoldTimer` 遅延時の挙動が未定義。
4. **[Minor] `SC-09`/`SC-10`（300ms）と `SC-21`/`SC-22`（200ms）の無注記並存と変更背景不足**: 300ms シナリオの位置づけ（カスタム設定注入テスト）と既定値変更根拠の明記が必要。
5. **[Minor] `SetKeyDelay` 制約・200ms 短縮時の調整余地・`SC-20` 表現曖昧さ**: 表現を「例外を黙殺せず `WARN` ログへ記録したうえでフォールバック継続」等へ明確化。

## 2. 判定（Cycle 1 / user-reviewer）

- **LGTM**: false
- **条件付きLGTM**: なし
- **保留指摘（申し送り）**: なし
- **解消済み保留タグ**: なし
- **次のアクション**: 指摘 1〜5 を `proposal.md` / `specs/capslock-ime-toggle/spec.md` へ反映し、Cycle 2 再レビューを実施

---

# レビュー記録: capslock-ime-fast-tap / propose / Cycle 1 (se-reviewer)

- **日時**: 2026-12-08
- **フェーズ**: propose
- **ロール**: se-reviewer
- **レビュアー**: se-reviewer
- **サイクル**: 1
- **使用プロトコル**: openspec/templates/checklist_propose.md (§2. 設計書の故障シミュレーション, §3. テスト計画書の死角告発, §5. タスクリストの手戻りリスク検証)
- **対象成果物**: `openspec/changes/capslock-ime-fast-tap/{proposal.md, specs/capslock-ime-toggle/spec.md, design.md, test_plan.md, tasks.md}`, `Scripts/utils/CapsLockIME.ahk`

## 1. 指摘サマリ（Cycle 1 / se-reviewer）

1. **[Critical] 外部キー送信完了後に `Reset()` を配置していることによる割り込み時状態破壊・Escape 誤爆レース**: `SendIMEToggle()` 実行中にフォアグラウンド遅延等で次回 `CapsLock` が割り込むと、未リセットの `PressCount`/`LastPressTime` による Escape 誤爆や復帰時の `Reset()` による新規状態破壊が起きる。送信前に `Reset()` を完了する順序へ変更必須。
2. **[Major] `InputHook("V")` の修飾キー誤爆・オプション欠如・重複起動リーク・I/F 契約不整合**: 修飾キー単体押下の除外、`L0`/`I1`（`MinSendLevel`）設定、重複起動時の旧フック停止とインスタンス一致ガード、メソッド名・所有権の統一が必要。
3. **[Major] `SetKeyDelay(0, -1)` の AHK v2 仕様誤認（`0` vs `-1`）とスレッドローカル継承境界**: 完全無遅延は `SetKeyDelay(-1, -1)` であり、送信経路側でも確実に適用する設計が必要。
4. **[Major] 本番障害切り分けのための可観測性（診断ログ仕様）不足**: `elapsed`/`waitMs`/選択パス、`vk`/`sc`/破棄理由、`A_LastError`/`InProgress`/`EndReason`、起動時設定サマリのログ出力仕様を `design.md` に明記すること。
5. **[Major] 過剰モックによる「偽の安心感」と実ランタイムスモークテストの欠如**: 実 `InputHook` アダプタ生成・`KeyOpt`・`Start/Stop`・`SetKeyDelay` の軽量実ランタイムスモークテストを追加すること。
6. **[Major] `test_plan.md` のメイン仕様シナリオ欠落および異常系・境界・レースケースの死角**: メイン仕様 `SC-01`〜`SC-05`, `SC-11`, `SC-12` のマトリクス網羅、フラッシュ直後再押下・送信中割り込み・`Stop` 例外回復・`Start` 重複・負値 `elapsed`・`199ms` 境界を追加すること。
7. **[Major] 成果物間の番号・I/F・テスト出力パス不整合**: `UT-BOUND-04..06` vs `07..09`、関数名統一、`test/TestResults/junit-results.xml` パス修正。
8. **[Minor] `tasks.md` のカバレッジ計測・品質チェック・コンパイル要件の完了基準曖昧さ**: AHK v2 向け分岐/条件静的照合、フォーマット、`#Warn All`、`Ahk2Exe.exe /base` コマンド明記。

## 2. 判定（Cycle 1 / se-reviewer）

- **LGTM**: false
- **条件付きLGTM**: なし
- **保留指摘（申し送り）**: なし
- **解消済み保留タグ**: なし
- **次のアクション**: 指摘 1〜8 を `design.md` / `test_plan.md` / `tasks.md` / `specs/` へ反映し、Cycle 2 再レビューを実施

---

# レビュー記録: capslock-ime-fast-tap / propose / Cycle 2 (user-reviewer)

- **日時**: 2026-12-08
- **フェーズ**: propose
- **ロール**: user-reviewer
- **レビュアー**: user-reviewer
- **サイクル**: 2
- **使用プロトコル**: openspec/templates/checklist_propose.md (§1. 仕様書のブラインド比較レビュー, §4. UIモック検証)
- **対象成果物**: `openspec/changes/capslock-ime-fast-tap/proposal.md`, `openspec/changes/capslock-ime-fast-tap/specs/capslock-ime-toggle/spec.md`, `openspec/specs/capslock-ime-toggle/spec.md`

## 1. 指摘サマリ（Cycle 2 / user-reviewer）

なし（Cycle 1 の指摘 1〜5 がすべて適切に解消され、`proposal.md` と `specs/capslock-ime-toggle/spec.md` 間の整合性および異常系・境界条件の網羅性を確認済み。§4 UIモック検証は対象外 N/A）

## 2. 判定（Cycle 2 / user-reviewer）

- **LGTM**: true
- **条件付きLGTM**: なし
- **保留指摘（申し送り）**: なし
- **解消済み保留タグ**: なし
- **次のアクション**: 他ロール（`se-reviewer`）の承認および Gate 1 通過後、Apply フェーズへ進む

---

# レビュー記録: capslock-ime-fast-tap / propose / Cycle 2 (se-reviewer)

- **日時**: 2026-12-08
- **フェーズ**: propose
- **ロール**: se-reviewer
- **レビュアー**: se-reviewer
- **サイクル**: 2
- **使用プロトコル**: openspec/templates/checklist_propose.md (§2. 設計書の故障シミュレーション, §3. テスト計画書の死角告発, §5. タスクリストの手戻りリスク検証)
- **対象成果物**: `openspec/changes/capslock-ime-fast-tap/{proposal.md, specs/capslock-ime-toggle/spec.md, design.md, test_plan.md, tasks.md}`

## 1. 指摘事項（Cycle 2 / se-reviewer）

### 指摘1: [HOLD-01] `CapsLockDownHandler` 窓超過フラッシュ経路における新状態設定と `SendIMEToggle()` の実行順序

- **内容**: `design.md` の `CapsLockDownHandler` 窓超過遅延フラッシュ経路では、旧状態クリア後に `if (shouldFlush) SendIMEToggle()` を実行し、その後に新規押下状態（`PressCount++`・`LastPressTime`・`HoldTimer(-500)`）を設定する順序となっている。タイマー遅延による窓超過と送信中の物理離上割り込みが同時に起きた極稀ケースで新押下状態が離上後に設定されうる（`HoldTimerCallback` の `!IsPressed` ガードにより長押し誤暴発や二重送信は防がれる）。
- **重要度**: Minor
- **対応方針**: 保留
- **理由**: 発生条件が二重の稀少イベントであり致命的状態破壊には至らないため Propose ブロッカーとせず、Apply 実装時（タスク 1.2 またはタスク 3.3 Verify）に改善可否を確認する申し送りとする。
- **対応コミット**: Apply 実装時に検討（または将来リファクタへ申し送り）

## 2. 判定（Cycle 2 / se-reviewer）

- **LGTM**: true
- **条件付きLGTM**: なし（Cycle 1 の Critical 1 件・Major 6 件・Minor 1 件がすべて解消済み）
- **保留指摘（申し送り）**: [HOLD-01]
- **解消済み保留タグ**: なし
- **次のアクション**: Gate 1（`verify-gate.ps1 -Gate propose`）確認後、Apply フェーズへ進む

---

# レビュー記録: capslock-ime-fast-tap / apply / Group 1 Cycle 1 (pg-reviewer)

- **日時**: 2026-12-08
- **フェーズ**: apply
- **タスク**: Group 1 (1.2) 実装レビュー
- **ロール**: pg-reviewer
- **レビュアー**: pg-reviewer
- **サイクル**: 1
- **使用プロトコル**: openspec/templates/checklist_apply_impl.md (§2. 暗黙の仮定・例外握りつぶしの告発, §3. コード削減と簡素化リファクタ案)
- **対象成果物**: `Scripts/utils/CapsLockIME.ahk`

## 1. 指摘サマリ（Group 1 Cycle 1 / pg-reviewer）

1. **[Major] `CapsLockDownHandler` 窓超過フラッシュ経路の `Up → Down` 再押下割り込みによる状態破壊**: `if (!CapsLockIMEState.IsPressed)` のみでは送信中の `Up → Down` 再入（ABA 問題）を防げない。完全リセット＋世代トークン/状態チェック強化が必要。
2. **[Minor] `A_TickCount` ラップアラウンド（負の経過時間）の非対称性**: `CapsLockDownHandler` / `TapTimerCallback` にも負値ガードが必要。
3. **[Minor] `SetTimerFn` 呼出と `TapTimer`/`HoldTimer` 代入順序・例外保護**: 先代入＋`try/catch` 保護へ改善。
4. **[Minor] `Cleanup()` の無言例外握りつぶし**: `catch as err` で `WARN` ログ出力を追加。
5. **[Minor] コード重複・冗長再代入の簡素化**: `SendIMEToggle`/`SendEscape` を `SendKeyWithFallback` へ統合（約 48% 削減）、`CalcTapWaitMs` 簡素化、`CapsLockDownHandler` 二重ゼロ代入整理、`TapTimerCallback` 重複ログ整理。

## 2. 判定（Group 1 Cycle 1 / pg-reviewer）

- **LGTM**: false
- **条件付きLGTM**: なし
- **保留指摘（申し送り）**: なし
- **解消済み保留タグ**: なし
- **次のアクション**: 指摘 1〜5 を反映して Cycle 2 再レビューを実施

---

# レビュー記録: capslock-ime-fast-tap / apply / Group 1 Cycle 1 (qa-reviewer)

- **日時**: 2026-12-08
- **フェーズ**: apply
- **タスク**: Group 1 (1.1 テスト / 1.2 実装 Adversarial QA + テストレビュー)
- **ロール**: qa-reviewer
- **レビュアー**: qa-reviewer
- **サイクル**: 1
- **使用プロトコル**: openspec/templates/checklist_apply_impl.md (§1), openspec/templates/checklist_apply_test.md
- **対象成果物**: `Scripts/utils/CapsLockIME.ahk`, `Tests/lib/Mocks.ahk`, `Tests/unit/CapsLockIMETests.ahk`, `Tests/integration/CapsLockIMEIntegrationTests.ahk`, `Tests/integration/CapsLockIMELifecycleTests.ahk`

## 1. Adversarial QA 実行結果要約

- **破壊テスト**: `Tests\_tmp_adversarial_g1.ahk`（実行後削除済み）
- **判定**: バグ検出（Red / Total=10, Passed=5, Failed=5, `EXIT_CODE=1`）
- **検出バグ**: `ATK-01`/`ATK-02`（窓超過フラッシュ ABA 再入）、`ATK-03`（長押し後 `Up` 欠落回復の `IsHeld` 未リセット）、`ATK-04`（`Tick==0` センチネル衝突）、`ATK-06`（`CalcTapWaitMs(199.6)` の Float 返却による `SetTimer` 無発火）

## 2. 指摘サマリ（Group 1 Cycle 1 / qa-reviewer）

1. **[Major] `CapsLockDownHandler` 窓超過フラッシュ経路の ABA 再入による状態破壊・誤爆（`ATK-01`, `ATK-02`）**: 世代トークン（`StateEpoch`）等で ABA 再入を完全防御すること。
2. **[Major] `CalcTapWaitMs` の Float 返却による JSDoc 契約違反と実 `SetTimer` 無発火（`ATK-06`）**: `waitMs > 0` 時に `Ceil(waitMs)`（整数 ms）を返すこと。
3. **[Major] テストの順序検証・カスタム設定検証・完了検証不足**: `LC_SC13_01`（厳密回数・`SetKeyDelay`→`SendEvent` 順序・カスタム設定反映）、`LC_SC13_02`（ログ詳細）、`IT_SC21`（2回目離上後リセット）、`IT_SC16_01`（1ms 待機後 `TapTimerCallback` 完了）を補強すること。
4. **[Major] `Missed CapsLock Up` 回復時の `IsHeld` / `HoldTimerFired` 未リセット（`ATK-03`）**: 回復時に `CapsLockIMEState.Reset()` 相当の状態整合を行うこと。
5. **[Minor] `LastPressTime == 0` センチネル衝突（`ATK-04`）**: `PressCount > 0` 判定等により `Tick == 0` 衝突を解消すること。

## 3. 判定（Group 1 Cycle 1 / qa-reviewer）

- **LGTM**: false
- **条件付きLGTM**: なし
- **保留指摘（申し送り）**: なし
- **解消済み保留タグ**: なし
- **次のアクション**: 指摘 1〜5 を反映して Cycle 2 再レビューを実施

---

# レビュー記録: capslock-ime-fast-tap / apply / Group 1 Cycle 2 (pg-reviewer)

- **日時**: 2026-12-08
- **フェーズ**: apply
- **タスク**: Group 1 (1.2) 実装レビュー（差分再レビュー）
- **ロール**: pg-reviewer
- **レビュアー**: pg-reviewer
- **サイクル**: 2
- **使用プロトコル**: openspec/templates/checklist_apply_impl.md (§2. 暗黙の仮定・手抜き実装の告発, §3. 30%コード削減・過剰抽象化の告発)
- **対象成果物**: `Scripts/utils/CapsLockIME.ahk`

## 1. 指摘サマリ（Group 1 Cycle 2 / pg-reviewer）

なし（Cycle 1 の指摘 1〜5 がすべて修正され、新たな暗黙の仮定・例外握りつぶし・冗長実装・過剰抽象化なしを確認済み）

## 2. 判定（Group 1 Cycle 2 / pg-reviewer）

- **LGTM**: true
- **条件付きLGTM**: なし
- **保留指摘（申し送り）**: なし
- **解消済み保留タグ**: [HOLD-01]
- **次のアクション**: Gate 2 通過後、Group 1 コミットおよび Group 2 へ進む

---

# レビュー記録: capslock-ime-fast-tap / apply / Group 1 Cycle 2 (qa-reviewer)

- **日時**: 2026-12-08
- **フェーズ**: apply
- **タスク**: Group 1（Cycle 1 指摘 1〜5 修正後の差分再レビュー・Adversarial QA 再実行）
- **ロール**: qa-reviewer
- **レビュアー**: qa-reviewer
- **サイクル**: 2
- **使用プロトコル**: openspec/templates/checklist_apply_impl.md (§1), openspec/templates/checklist_apply_test.md
- **対象成果物**: `Scripts/utils/CapsLockIME.ahk`, `Tests/lib/Mocks.ahk`, `Tests/unit/CapsLockIMETests.ahk`, `Tests/integration/CapsLockIMEIntegrationTests.ahk`, `Tests/integration/CapsLockIMELifecycleTests.ahk`

## 1. Adversarial QA 実行結果要約（Cycle 2）

- **破壊テスト**: `Tests\_tmp_adversarial_g1_c2.ahk`（実行後削除済み）
- **判定**: 堅牢性確認（Green / Total=12, Passed=12, Failed=0, `ADV_EXIT_CODE=0`）
- **既存＋補強テスト**: `Total: 68 / Passed: 68 / Failed: 0 / Skipped: 0`（`#Warn All` 警告ゼロ）

## 2. 指摘サマリ（Group 1 Cycle 2 / qa-reviewer）

なし（Cycle 1 指摘 1〜5 すべて解消、新規追加 `ATK-08`〜`ATK-10` 含む全 12 件堅牢性確認済み）

## 3. 判定（Group 1 Cycle 2 / qa-reviewer）

- **LGTM**: true
- **条件付きLGTM**: なし
- **保留指摘（申し送り）**: なし
- **解消済み保留タグ**: [HOLD-01]
- **次のアクション**: Gate 2 通過後、Group 1 コミットおよび Group 2 へ進む
