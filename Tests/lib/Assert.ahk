#Requires AutoHotKey v2.0

; =============================================================================
; Assert.ahk - AutoHotKey v2 テストアサーションライブラリ
; =============================================================================

class Assert {
    static Equal(expected, actual, message := "") {
        if (expected != actual) {
            detail := "Expected: <" String(expected) ">, Actual: <" String(actual) ">"
            throw Error((message != "" ? message " - " : "") detail)
        }
    }

    static NotEqual(notExpected, actual, message := "") {
        if (notExpected == actual) {
            detail := "Expected not equal to: <" String(notExpected) ">"
            throw Error((message != "" ? message " - " : "") detail)
        }
    }

    static True(condition, message := "") {
        if (!condition) {
            throw Error(message != "" ? message : "Expected true, got false")
        }
    }

    static False(condition, message := "") {
        if (condition) {
            throw Error(message != "" ? message : "Expected false, got true")
        }
    }

    static Contains(haystack, needle, message := "") {
        if (haystack is Map) {
            if (!haystack.Has(needle)) {
                throw Error((message != "" ? message " - " : "") "Map does not contain key: " String(needle))
            }
            return
        }
        if (haystack is Array) {
            for item in haystack {
                if (item == needle)
                    return
            }
            throw Error((message != "" ? message " - " : "") "Array does not contain item: " String(needle))
        }
        if (!InStr(String(haystack), String(needle))) {
            throw Error((message != "" ? message " - " : "") "String '" String(haystack) "' does not contain '" String(needle) "'")
        }
    }

    static Throws(fn, message := "") {
        threw := false
        try {
            fn.Call()
        } catch {
            threw := true
        }
        if (!threw) {
            throw Error(message != "" ? message : "Expected function to throw an error, but it did not")
        }
    }

    static NotThrows(fn, message := "") {
        try {
            fn.Call()
        } catch as err {
            throw Error((message != "" ? message " - " : "") "Unexpected error thrown: " err.Message)
        }
    }
}
