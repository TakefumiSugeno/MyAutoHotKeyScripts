#Requires AutoHotKey v2.0

; =============================================================================
; TestFramework.ahk - AutoHotKey v2 テストフレームワーク (JUnit XML 出力対応)
; =============================================================================

class TestSuiteRunner {
    static Results := []
    static PassedCount := 0
    static FailedCount := 0
    static SkippedCount := 0
    static StartTick := 0

    static Reset() {
        this.Results := []
        this.PassedCount := 0
        this.FailedCount := 0
        this.SkippedCount := 0
        this.StartTick := A_TickCount
    }

    static RunSuite(suiteClass) {
        suiteName := suiteClass.Prototype.__Class
        instance := suiteClass()
        for testMethod in suiteClass.Tests {
            t0 := A_TickCount
            status := "PASS"
            errMsg := ""
            try {
                if (HasMethod(instance, "SetUp"))
                    instance.SetUp()
                instance.%testMethod%()
            } catch as err {
                status := "FAIL"
                errMsg := err.Message (err.Extra != "" ? " (" err.Extra ")" : "")
            } finally {
                try {
                    if (HasMethod(instance, "TearDown"))
                        instance.TearDown()
                } catch as tdErr {
                    if (status = "PASS") {
                        status := "FAIL"
                        errMsg := "TearDown failed: " tdErr.Message
                    }
                }
            }
            durationSec := Round((A_TickCount - t0) / 1000.0, 4)
            this.Results.Push({
                Suite: suiteName,
                Name: testMethod,
                Status: status,
                Message: errMsg,
                Duration: durationSec
            })
            if (status = "PASS")
                this.PassedCount++
            else if (status = "FAIL")
                this.FailedCount++
            else
                this.SkippedCount++
        }
    }

    static EscapeXml(text) {
        s := String(text)
        s := StrReplace(s, "&", "&amp;")
        s := StrReplace(s, "<", "&lt;")
        s := StrReplace(s, ">", "&gt;")
        s := StrReplace(s, '"', "&quot;")
        s := StrReplace(s, "'", "&apos;")
        return s
    }

    static ExportJUnitXml(outPath) {
        total := this.PassedCount + this.FailedCount + this.SkippedCount
        totalSec := Round((A_TickCount - this.StartTick) / 1000.0, 4)

        SplitPath(outPath, , &dirPath)
        if (dirPath != "" && !DirExist(dirPath))
            DirCreate(dirPath)

        xml := '<?xml version="1.0" encoding="UTF-8"?>`n'
        xml .= '<testsuites name="MyAutoHotKeyScripts" tests="' total '" failures="' this.FailedCount '" errors="0" skipped="' this.SkippedCount '" time="' totalSec '">`n'
        xml .= '  <testsuite name="CapsLockIME" tests="' total '" failures="' this.FailedCount '" errors="0" skipped="' this.SkippedCount '" time="' totalSec '">`n'
        for r in this.Results {
            cls := this.EscapeXml(r.Suite)
            nm := this.EscapeXml(r.Name)
            xml .= '    <testcase classname="' cls '" name="' nm '" time="' r.Duration '"'
            if (r.Status = "PASS") {
                xml .= ' />`n'
            } else {
                xml .= '>`n'
                xml .= '      <failure message="' this.EscapeXml(r.Message) '">' this.EscapeXml(r.Message) '</failure>`n'
                xml .= '    </testcase>`n'
            }
        }
        xml .= '  </testsuite>`n'
        xml .= '</testsuites>`n'

        try FileDelete(outPath)
        FileAppend(xml, outPath, "UTF-8-RAW")
    }

    static ExportSummaryText(outPath) {
        total := this.PassedCount + this.FailedCount + this.SkippedCount
        totalSec := Round((A_TickCount - this.StartTick) / 1000.0, 4)

        SplitPath(outPath, , &dirPath)
        if (dirPath != "" && !DirExist(dirPath))
            DirCreate(dirPath)

        out := "========================================`n"
        out .= "Test Summary`n"
        out .= "========================================`n"
        out .= "Total:   " total "`n"
        out .= "Passed:  " this.PassedCount "`n"
        out .= "Failed:  " this.FailedCount "`n"
        out .= "Skipped: " this.SkippedCount "`n"
        out .= "Time:    " totalSec "s`n"
        out .= "========================================`n"
        for r in this.Results {
            if (r.Status != "PASS") {
                out .= "[FAIL] " r.Suite "." r.Name ": " r.Message "`n"
            }
        }

        try FileDelete(outPath)
        FileAppend(out, outPath, "UTF-8-RAW")
    }
}
