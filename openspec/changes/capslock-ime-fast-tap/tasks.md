# Tasks: capslock-ime-fast-tap

## 1. 判定窓短縮・残余時間即時確定・送信前リセット・送信遅延最小化

- [ ] 1.1 [qa-tester] Group 1 対象の先行 Red テストを作成・更新する（`Tests/lib/Mocks.ahk` に `SetKeyDelayFn` モック追加、カスタム 300ms 境界 `UT-BOUND-04..06` を `config` 注入へ維持したうえで既定 200ms 境界 `UT-BOUND-07..09` 追加、`CalcTapWaitMs` 境界 `UT-WAIT-01..05`（`-1/0/199/200/201ms`）、即時確定 `IT-SC16-01..03`（`199ms` 待機 / `200ms`/`250ms`/`510ms(!IsHeld)` 即時確定＋直後再押下）、先リセット割り込み耐性 `IT-RACE-05`、`SetKeyDelay(-1, -1)` 呼出・失敗時 `WARN` 継続 `LC-SC13-01/02`、既存統合テスト `IT_SC01`〜`IT_SC03`, `IT_SC06`, `IT_SC09`, `IT_SC10`, `IT_RACE_04` の 200ms 既定値整合と `IT-SC21`/`IT-SC22` 追加）。`Tests/TestRunner.ahk` を実行し、新規・更新テストが想定通り失敗（Red）することを確認する
- [ ] 1.2 [pg-implementer] `Scripts/utils/CapsLockIME.ahk` に Group 1 の実装を行う（`DoubleTapTimeout := 200`・`SendKeyDelay := -1`・`SendKeyDuration := -1`・未使用 `TapTimeout` 削除、`CalcTapWaitMs()` 追加、`ConfirmSingleTap(reason)` による先 `Reset()` → `SendIMEToggle()` 統一、`CapsLockDownHandler` 窓超過フラッシュの先クリア化、`CapsLockUpHandler` の `waitMs <= 0` 即時確定と診断 `DEBUG` ログ、`CapsLockIMEAdapter.SetKeyDelayFn` 追加および `ApplyFastKeyDelay()` の `Init()`・`SendIMEToggle()`・`SendEscape()` 適用）。`Tests/TestRunner.ahk` で Group 1 関連テストがすべて Pass（Green）し、`#Warn All` 警告ゼロであることを確認する
- [ ] 1.3 Group 1 のフォーマット確認・C0/C1/C2 分岐/条件静的照合・`pg-reviewer` / `qa-reviewer` レビューを実施し、`reviews.md` 記録のうえ `pwsh ./openspec/scripts/verify-gate.ps1 -Gate apply -ChangeName capslock-ime-fast-tap`（Gate 2）を通過・コミットする

## 2. 他キー押下による非破壊即時フラッシュ・修飾キー除外・ライフサイクル管理

- [ ] 2.1 [qa-tester] Group 2 対象の先行 Red テストを作成する（`Tests/lib/Mocks.ahk` に `CreateTapFlushHookFn` / `StopTapFlushHookFn` モック追加、`IsIgnoredFlushVk` 単体テスト `UT-VK-01..03`、他キー即時フラッシュ・修飾キー除外・ロールオーバー対象外・直後再押下 `IT-SC17-01..03`、CapsLock 除外 `IT-SC18`、排他・旧フック無視 `IT-SC19-01..03`、フック `Start`/`Stop` 例外・重複起動 `IT-SC20-01..03`、通常タイムアウト完了フック停止 `IT-SC23`、窓超過遅延フラッシュフック停止 `IT-SC24`、C2 デシジョンテーブル `DT-F01..F05`、`Cleanup`/`Reset` 時のフック停止 `LC-SC14`、`LC-SC15`、実ランタイムスモークテスト `IT-SMOKE-01/02`（実 `InputHook("V L0 I1")` 生成/開始/停止と実 `SetKeyDelay(-1, -1)`））。`Tests/TestRunner.ahk` を実行し、追加テストが失敗（Red）することを確認する
- [ ] 2.2 [pg-implementer] `Scripts/utils/CapsLockIME.ahk` に Group 2 の実装を行う（`IsIgnoredFlushVk(vk)`、`CapsLockIMEAdapter.CreateTapFlushHookFn`（`InputHook("V L0 I1")`・`KeyOpt("{All}", "N")`・CapsLock/修飾キー `"-N"`）/ `StopTapFlushHookFn`、`CapsLockIMEState.TapFlushHook`・`StartTapFlushHook()`（重複時事前停止）・`StopTapFlushHook()`（先参照クリア＋例外時 `WARN` ログ）、`CancelTapTimer()` / `Reset()` / `Cleanup()` での確実なフック停止、`OnOtherKeyDown(ih, vk, sc)` の 4 重ガードと `vk`/`sc`/理由の `DEBUG` ログ）。`Tests/TestRunner.ahk` で全テストが Pass（Green）し、`#Warn All` 警告ゼロであることを確認する
- [ ] 2.3 Group 2 のフォーマット確認・C0/C1/C2 分岐/条件静的照合・`pg-reviewer` / `qa-reviewer` レビューを実施し、`reviews.md` 記録のうえ `pwsh ./openspec/scripts/verify-gate.ps1 -Gate apply -ChangeName capslock-ime-fast-tap`（Gate 2）を通過・コミットする

## 3. DoD 一括検証・コンパイル検証・Apply Verify

- [ ] 3.1 `Tests/TestRunner.ahk` で全テスト（単体・統合・ライフサイクル・実ランタイムスモーク）を一括実行し、全件 Pass・skip 0・`test/TestResults/junit-results.xml` の正常出力、および Prettier（`npx prettier --write "**/*.md"`）・AHK 整形・C0/C1/C2 静的照合完了を確認する
- [ ] 3.2 `Ahk2Exe.exe /in Scripts\utils\CapsLockIME.ahk /out build\CapsLockIME.exe /base "C:\Program Files\AutoHotkey\v2\AutoHotkey.exe"` を実行して `build/CapsLockIME.exe` の生成とファイル存在を確認する（v2.0.33 既知のサイレント失敗が発生した場合は `AGENTS.md` の手順に従い Ahk2Exe GUI でエラー確認・別バージョンまたは代替確認を実施）
- [ ] 3.3 `se-reviewer` による Apply 完了時 Verify（`openspec/changes/capslock-ime-fast-tap` 全体の Completeness / Correctness / Coherence・SSoT 整合・ロールバック安全性確認）を実施し、`reviews.md` に `LGTM: true` を記録する

## Workflow follow-up

- UAT（実機での単押し・他キー連続入力・修飾キー併用・二度押し Escape・長押し CapsLock の体感確認）承認後、`handover.md` を作成し Gate 3（`pwsh ./openspec/scripts/verify-gate.ps1 -Gate archive -ChangeName capslock-ime-fast-tap`）を通過させる。
- `openspec archive` を実行し、コミット・プッシュ後に `gh pr create --base develop` で PR を作成する。
