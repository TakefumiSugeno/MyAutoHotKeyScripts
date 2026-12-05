#Requires AutoHotKey v2.0
#NoEnv
#Warn All

; =============================================================================
; Assert.ahk - アサーションライブラリ
; =============================================================================

/**
 * アサーションクラス
 * トートロジー（自明な真）検出機能付き
 */
class Assert {
    static Tolerance := 0.0001  ; 浮動小数点比較用許容誤差

    /**
     * 成功記録
     */
    static Pass(message := "") {
        TestRunner.LogResult("", "Assert.Pass", "PASS", message)
    }

    /**
     * 失敗記録（例外を投げてテスト停止）
     */
    static Fail(message := "Assertion failed") {
        throw Exception(message)
    }

    ; ============================================================
    ; 基本アサーション
    ; ============================================================

    /**
     * 真であることを検証
     */
    static True(condition, message := "") {
        if !condition
            this.Fail(this.FormatMsg(message, "Expected true, got false"))
        this.Pass(message)
    }

    /**
     * 偽であることを検証
     */
    static False(condition, message := "") {
        if condition
            this.Fail(this.FormatMsg(message, "Expected false, got true"))
        this.Pass(message)
    }

    /**
     * 等価性検証（厳密比較）
     */
    static Equal(expected, actual, message := "") {
        if (expected != actual)
            this.Fail(this.FormatMsg(message, "Expected: " this.ToStr(expected) ", Actual: " this.ToStr(actual)))
        this.Pass(message)
    }

    /**
     * 非等価性検証
     */
    static NotEqual(expected, actual, message := "") {
        if (expected = actual)
            this.Fail(this.FormatMsg(message, "Expected not equal: " this.ToStr(expected)))
        this.Pass(message)
    }

    /**
     * null/未定義検証
     */
    static Null(value, message := "") {
        if (value != "")
            this.Fail(this.FormatMsg(message, "Expected null/empty, got: " this.ToStr(value)))
        this.Pass(message)
    }

    static NotNull(value, message := "") {
        if (value = "")
            this.Fail(this.FormatMsg(message, "Expected not null/empty"))
        this.Pass(message)
    }

    ; ============================================================
    ; 数値比較
    ; ============================================================

    /**
     * 数値近似等価（浮動小数点対応）
     */
    static CloseTo(expected, actual, tolerance := "", message := "") {
        tolerance := tolerance ? tolerance : this.Tolerance
        diff := Abs(expected - actual)
        if (diff > tolerance)
            this.Fail(this.FormatMsg(message, "Expected ~" expected " (±" tolerance "), got " actual " (diff=" diff ")"))
        this.Pass(message)
    }

    /**
     * 以上
     */
    static GreaterOrEqual(expected, actual, message := "") {
        if (actual < expected)
            this.Fail(this.FormatMsg(message, "Expected >= " expected ", got " actual))
        this.Pass(message)
    }

    /**
     * 以下
     */
    static LessOrEqual(expected, actual, message := "") {
        if (actual > expected)
            this.Fail(this.FormatMsg(message, "Expected <= " expected ", got " actual))
        this.Pass(message)
    }

    ; ============================================================
    ; コレクション・文字列
    ; ============================================================

    /**
     * 配列/マップに要素が含まれることを検証
     */
    static Contains(container, item, message := "") {
        if IsObject(container) {
            if container.Has(item)
                this.Pass(message)
            else
                this.Fail(this.FormatMsg(message, "Container does not contain: " this.ToStr(item)))
        } else if InStr(container, item)
            this.Pass(message)
        else
            this.Fail(this.FormatMsg(message, "String does not contain: " item))
    }

    /**
     * 要素が含まれないことを検証
     */
    static NotContains(container, item, message := "") {
        if IsObject(container) {
            if !container.Has(item)
                this.Pass(message)
            else
                this.Fail(this.FormatMsg(message, "Container should not contain: " this.ToStr(item)))
        } else if !InStr(container, item)
            this.Pass(message)
        else
            this.Fail(this.FormatMsg(message, "String should not contain: " item))
    }

    /**
     * 配列等価性（順序込み）
     */
    static ArrayEqual(expected, actual, message := "") {
        if !IsObject(expected) || !IsObject(actual)
            this.Fail(this.FormatMsg(message, "Both arguments must be arrays/objects"))

        if expected.Length != actual.Length
            this.Fail(this.FormatMsg(message, "Array length mismatch: expected " expected.Length ", got " actual.Length))

        for i, val in expected {
            if (val != actual[i])
                this.Fail(this.FormatMsg(message, "Array[" i "] mismatch: expected " this.ToStr(val) ", got " this.ToStr(actual[i])))
        }
        this.Pass(message)
    }

    /**
     * 文字列正規表現マッチ
     */
    static Matches(pattern, actual, message := "") {
        if !RegExMatch(actual, pattern)
            this.Fail(this.FormatMsg(message, "String does not match pattern: " pattern))
        this.Pass(message)
    }

    ; ============================================================
    ; 例外検証
    ; ============================================================

    /**
     * 例外が投げられることを検証
     */
    static Throws(func, expectedType := "", message := "") {
        try {
            func.Call()
            this.Fail(this.FormatMsg(message, "Expected exception but none thrown"))
        } catch as err {
            if (expectedType != "" && !err.Is(expectedType))
                this.Fail(this.FormatMsg(message, "Wrong exception type: expected " expectedType ", got " err.Type))
            this.Pass(message)
        }
    }

    /**
     * 例外が投げられないことを検証
     */
    static NotThrows(func, message := "") {
        try {
            func.Call()
            this.Pass(message)
        } catch as err {
            this.Fail(this.FormatMsg(message, "Unexpected exception: " err.Message))
        }
    }

    ; ============================================================
    ; トートロジー検出（甘いアサーション防止）
    ; ============================================================

    /**
     * トートロジー疑いをチェック（常に真/偽になる式を検出）
     * 例: Assert.True(x = x), Assert.Equal(1, 1), Assert.NotNull("literal")
     */
    static CheckTautology(expressionStr, message := "") {
        ; 簡易ヒューリスティック: リテラル同士の比較、同一変数比較等を警告
        tautologyPatterns := [
            "^\s*\w+\s*[=!]==?\s*\w+\s*$",  ; 同一変数比較 x == x
            "^\s*\d+\s*[=!]==?\s*\d+\s*$",  ; リテラル数値比較 1 == 1
            "^\s*[""'].*[""']\s*[=!]==?\s*[""'].*[""']\s*$",  ; リテラル文字列比較
            "^\s*True\s*$|^\s*False\s*$",   ; 定数真偽値
        ]

        for pattern in tautologyPatterns {
            if RegExMatch(expressionStr, pattern) {
                ; 警告のみ（失敗させない）
                OutputDebug("⚠ TAUTOLOGY WARNING: " expressionStr)
                break
            }
        }
    }

    ; ============================================================
    ; ユーティリティ
    ; ============================================================

    static FormatMsg(userMsg, defaultMsg) {
        return (userMsg != "" ? userMsg ": " : "") defaultMsg
    }

    static ToStr(value) {
        if IsObject(value) {
            try return JSON.Dump(value)
            catch return "<object>"
        }
        return value = "" ? "<empty>" : value
    }
}

/**
 * ソフトアサーション（失敗しても継続）
 * 複数チェックをまとめて最後に失敗報告したい場合に使用
 */
class SoftAssert {
    static Errors := []

    static True(condition, message := "") {
        if !condition
            this.Errors.Push(message != "" ? message : "Expected true")
    }

    static Equal(expected, actual, message := "") {
        if (expected != actual)
            this.Errors.Push(this.FormatMsg(message, "Expected: " expected ", Actual: " actual))
    }

    static Contains(container, item, message := "") {
        if IsObject(container) {
            if !container.Has(item)
                this.Errors.Push(this.FormatMsg(message, "Missing: " item))
        } else if !InStr(container, item)
            this.Errors.Push(this.FormatMsg(message, "Missing in string: " item))
    }

    static VerifyAll(testName := "") {
        if this.Errors.Length > 0 {
            combined := "Soft assertions failed in " testName ":`n" this.Errors.Map(x => "  - " x).Join("`n")
            this.Errors := []
            Assert.Fail(combined)
        }
    }

    static FormatMsg(userMsg, defaultMsg) {
        return (userMsg != "" ? userMsg ": " : "") defaultMsg
    }
}