#Requires AutoHotKey v2.0
#SingleInstance Force
#NoEnv
#Warn All

; =============================================================================
; TestRunner.ahk - AutoHotKey テストランナー
; =============================================================================

#Include <Lib/TestFramework>
#Include <Lib/Assert>
#Include <Lib/Mocks>

/**
 * テストランナー メインクラス
 */
class TestRunner {
    static Results := []
    static CurrentSuite := ""
    static PassedCount := 0
    static FailedCount := 0
    static SkippedCount := 0
    static StartTime := 0

    /**
     * テストスイートを実行
     * @param {string} testFilePath - テストファイルのパス（省略時は全テスト）
     */
    static Run(testFilePath := "") {
        this.StartTime := A_TickCount
        this.Results := []
        this.PassedCount := 0
        this.FailedCount := 0
        this.SkippedCount := 0

        if (testFilePath = "") {
            ; 全テストファイルを検索して実行
            Loop Files, "Tests\**\*Tests.ahk", "F" {
                this.RunTestFile(A_LoopFileFullPath)
            }
        } else {
            this.RunTestFile(testFilePath)
        }

        this.PrintSummary()
        this.ExportResults()
    }

    /**
     * 単一テストファイルを実行
     */
    static RunTestFile(filePath) {
        try {
            #Include %filePath%
            ; テストファイル内の Test_* 関数を列挙して実行
            ; ※ AHK v2 では動的関数呼び出しで実装
            this.DiscoverAndRunTests(filePath)
        } catch as err {
            this.LogResult("", "SuiteLoad", "FAIL", "テストファイル読み込みエラー: " err.Message)
        }
    }

    /**
     * テスト関数を検出して実行
     */
    static DiscoverAndRunTests(filePath) {
        ; 簡易実装: ファイルを読み込んで Test_ で始まる関数を探す
        FileRead, content, %filePath%
        pos := 1
        while (pos := RegExMatch(content, "m)^\s*(?:static\s+)?(?:class\s+\w+\s*\{[^}]*?\s+)?(?:function\s+)?Test_(\w+)\s*\(", content, &m)) {
            testName := m[1]
            this.RunTest(filePath, testName)
            pos += m.Len(0)
        }
    }

    /**
     * 個別テストを実行
     */
    static RunTest(filePath, testName) {
        ; 実際の実装では動的呼び出しを行う
        ; ここではプレースホルダー
        this.LogResult(filePath, testName, "SKIP", "未実装: 動的テスト呼び出し機能が必要")
    }

    /**
     * 結果を記録
     */
    static LogResult(filePath, testName, status, message := "") {
        this.Results.Push({
            File: filePath,
            Test: testName,
            Status: status,
            Message: message,
            Duration: 0
        })

        if (status = "PASS") this.PassedCount++
        else if (status = "FAIL") this.FailedCount++
        else if (status = "SKIP") this.SkippedCount++
    }

    /**
     * サマリーを出力
     */
    static PrintSummary() {
        elapsed := (A_TickCount - this.StartTime) / 1000
        total := this.PassedCount + this.FailedCount + this.SkippedCount

        Output := "
========================================
Test Summary
========================================
Total:  " total "
Passed: " this.PassedCount "
Failed: " this.FailedCount "
Skipped: " this.SkippedCount "
Time:   " elapsed "s
========================================
"
        MsgBox(Output)
        FileAppend(Output, "Tests\TestResults\summary.txt")
    }

    /**
     * 結果をエクスポート（JUnit XML 等）
     */
    static ExportResults() {
        DirCreate("Tests\TestResults")
        ; XML/JSON 出力は将来実装
    }
}

/**
 * コマンドライン引数処理
 */
if (A_Args.Length > 0) {
    TestRunner.Run(A_Args[1])
} else {
    TestRunner.Run()
}