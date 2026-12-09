# 申し送り事項 (Handover): capslock-ime-fast-tap

- **変更名**: `capslock-ime-fast-tap`
- **日付**: 2026-12-10
- **UAT承認**: 承認済み (2026-12-10)
- **ブランチ**: `feature/capslock-ime-fast-tap`
- **関連 Issue / PR**: なし（アーカイブ後に `develop` 向け PR を作成）

---

## 1. 変更サマリ

`Scripts/utils/CapsLockIME.ahk` における単押し IME 切替の体感遅延を解消するため、二度押し（Escape）および長押し（CapsLock ネイティブトグル）機能を維持したまま以下の応答性改善（案B）を実施した。

1. **二度押し判定窓の短縮**: `CapsLockIMEConfig.DoubleTapTimeout` を `300ms` → `200ms` に短縮し、未使用の `TapTimeout` を削除した。
2. **残余時間 0ms 以下の即時確定**: 純粋関数 `CalcTapWaitMs()` を導入し、`elapsed >= DoubleTapTimeout` かつ長押し未確定の場合はタイマー・フックを経由せず即座に `ConfirmSingleTap()` を実行するようにした。
3. **他キー押下による非破壊即時フラッシュ**: `InputHook("V L0 I1")` と `KeyOpt`・`IsIgnoredFlushVk()` により、待機中に CapsLock および修飾キー単体を除く物理キーが押下された瞬間にキー入力を阻害せず即座に IME 切替を確定するようにした。
4. **送信遅延最小化と耐障害性強化**: 起動時および送信経路で `SetKeyDelay(-1, -1)` を適用し、`ConfirmSingleTap()` の送信前リセット・`StateEpoch` 世代トークン・タイマー/フック例外保護により割り込みレースやゾンビフックリークを構造的に防止した。

---

## 2. 品質・テストエビデンス

- **単体/結合/E2Eテスト**: `AutoHotkey64.exe /ErrorStdOut Tests\TestRunner.ahk` → **98 件 Pass（失敗 0 / スキップ 0、`#Warn All` 警告 0 件）**
  - 単体テスト: 45 件 Pass / 統合テスト: 42 件 Pass / ライフサイクル・実ランタイムスモークテスト: 11 件 Pass
  - Adversarial QA 破壊テスト: Group 1（12/12 Pass）・Group 2（18/18 Pass）
- **カバレッジ**: メイン仕様（`SC-01`〜`SC-15`）およびデルタ仕様（`SC-16`〜`SC-24`）の全 24 シナリオ 100% 網羅、C2 デシジョンテーブル（`DT-01..05`, `DT-F01..05`, `DT-U01..04`）100% 網羅、差分 C0（90%+）/ C1（85%+）静的照合充足
- **コンパイル検証**: `Ahk2Exe.exe`（`/base AutoHotkey64.exe /silent verbose`）により `build/CapsLockIME.exe`（`1,112,576 bytes`）の生成および実機常駐起動・UAT 承認を確認済み
- **エビデンス出力先**: `test/TestResults/junit-results.xml`（Git 管理外）

---

## 3. 保留指摘・技術的負債

なし（全タスク・全観点 LGTM。Propose Cycle 2 で申し送られた `[HOLD-01]` は Group 1 Cycle 2 の `StateEpoch` 世代トークン導入＋送信前リセットにより解消済み、Apply Verify で解消確認済み）

---

## 4. 将来の改善・リファクタ候補

- 外部設定ファイル（`.ini` 等）による `DoubleTapTimeout` / `SendKeyDelay` のランタイム変更対応（現在は `CapsLockIMEConfig` 定数での調整が可能）

---

## 5. 運用上の注意事項

- **設定調整**: 二度押し判定窓（既定 `200ms`）や一部 RDP/レガシーアプリ向けの送信遅延（既定 `SendKeyDelay = -1`, `SendKeyDuration = -1`）は `Scripts/utils/CapsLockIME.ahk` 内の `CapsLockIMEConfig` 定数で調整可能。
- **既知制約**: 非破壊 `InputHook("V L0 I1")` を採用しているため、CapsLock 離上から極短時間（数 ms）での同時打鍵時に 1 文字目のみ切替前の IME 状態で入力される可能性がある（キー入力ロスト回避を優先した仕様）。
- **ロールバック手順**: 本変更は `Scripts/utils/CapsLockIME.ahk` 単体で完結しており永続ストア変更を含まないため、問題発生時は `git revert` 後に `Ahk2Exe.exe` で旧ビルドを再生成・再起動するだけで安全に復旧可能。
