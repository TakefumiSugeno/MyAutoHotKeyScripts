#Requires AutoHotKey v2.0
#SingleInstance Force
#Warn All

; =============================================================================
; TestRunner.ahk - AutoHotKey v2 テストランナー (JUnit XML 出力対応)
; =============================================================================

#Include "lib\Assert.ahk"
#Include "lib\TestFramework.ahk"
#Include "lib\Mocks.ahk"
#Include "..\Scripts\utils\CapsLockIME.ahk"
#Include "unit\CapsLockIMETests.ahk"
#Include "integration\CapsLockIMEIntegrationTests.ahk"
#Include "integration\CapsLockIMELifecycleTests.ahk"

RunAllTests() {
    TestSuiteRunner.Reset()
    TestSuiteRunner.RunSuite(CapsLockIMEUnitTests)
    TestSuiteRunner.RunSuite(CapsLockIMEIntegrationTests)
    TestSuiteRunner.RunSuite(CapsLockIMELifecycleTests)

    repoRoot := A_ScriptDir "\.."
    xmlPath := repoRoot "\test\TestResults\junit-results.xml"
    summaryPath := A_ScriptDir "\TestResults\summary.txt"

    TestSuiteRunner.ExportJUnitXml(xmlPath)
    TestSuiteRunner.ExportSummaryText(summaryPath)

    ExitApp(TestSuiteRunner.FailedCount > 0 ? 1 : 0)
}

RunAllTests()
