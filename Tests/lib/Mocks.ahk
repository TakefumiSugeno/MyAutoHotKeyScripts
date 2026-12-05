#Requires AutoHotKey v2.0
#NoEnv
#Warn All

; =============================================================================
; Mocks.ahk - モック・スタブライブラリ
; 外部I/O（ファイル、レジストリ、ネットワーク、OS API）のモック化
; =============================================================================

/**
 * モック基底クラス
 */
class MockBase {
    static Calls := Map()      ; 呼び出し履歴
    static ReturnValues := Map()  ; 戻り値設定
    static ThrowErrors := Map()   ; 例外スロー設定

    /**
     * 呼び出しを記録
     */
    static RecordCall(methodName, params*) {
        key := methodName
        if !this.Calls.Has(key)
            this.Calls[key] := []
        this.Calls[key].Push({Params: params, Time: A_TickCount})
    }

    /**
     * 呼び出し回数取得
     */
    static GetCallCount(methodName) {
        return this.Calls.Has(methodName) ? this.Calls[methodName].Length : 0
    }

    /**
     * 最後の呼び出しパラメータ取得
     */
    static GetLastCall(methodName) {
        if this.Calls.Has(methodName) && this.Calls[methodName].Length > 0
            return this.Calls[methodName][-1]
        return ""
    }

    /**
     * 戻り値設定
     */
    static SetReturn(methodName, value) {
        this.ReturnValues[methodName] := value
    }

    /**
     * 例外スロー設定
     */
    static SetThrow(methodName, errorMessage) {
        this.ThrowErrors[methodName] := errorMessage
    }

    /**
     * 実行時の振る舞い解決
     */
    static Resolve(methodName) {
        if this.ThrowErrors.Has(methodName)
            throw Exception(this.ThrowErrors[methodName])
        if this.ReturnValues.Has(methodName)
            return this.ReturnValues[methodName]
        return ""
    }

    /**
     * 全クリア
     */
    static Reset() {
        this.Calls.Clear()
        this.ReturnValues.Clear()
        this.ThrowErrors.Clear()
    }
}

/**
 * ファイルシステム モック
 */
class FileSystemMock extends MockBase {
    static Files := Map()  ; path => content
    static Dirs := Map()   ; path => true

    /**
     * ファイル存在チェック モック
     */
    static FileExist(path) {
        this.RecordCall("FileExist", path)
        return this.Resolve("FileExist") != "" ? this.Resolve("FileExist") : this.Files.Has(path)
    }

    /**
     * ファイル読み込み モック
     */
    static FileRead(path) {
        this.RecordCall("FileRead", path)
        if this.Files.Has(path)
            return this.Files[path]
        throw Exception("File not found: " path)
    }

    /**
     * ファイル書き込み モック
     */
    static FileWrite(path, content) {
        this.RecordCall("FileWrite", path, content)
        this.Files[path] := content
        return this.Resolve("FileWrite")
    }

    /**
     * ファイル追記 モック
     */
    static FileAppend(path, content) {
        this.RecordCall("FileAppend", path, content)
        this.Files[path] := this.Files.Get(path, "") content
        return this.Resolve("FileAppend")
    }

    /**
     * ディレクトリ作成 モック
     */
    static DirCreate(path) {
        this.RecordCall("DirCreate", path)
        this.Dirs[path] := true
        return this.Resolve("DirCreate")
    }

    /**
     * ファイル/ディレクトリ削除 モック
     */
    static FileDelete(path) {
        this.RecordCall("FileDelete", path)
        this.Files.Delete(path)
        return this.Resolve("FileDelete")
    }

    /**
     * テスト用ファイルセットアップ
     */
    static SetupFile(path, content) {
        this.Files[path] := content
    }

    /**
     * テスト用ディレクトリセットアップ
     */
    static SetupDir(path) {
        this.Dirs[path] := true
    }
}

/**
 * レジストリ モック
 */
class RegistryMock extends MockBase {
    static Values := Map()  ; "HKEY\Path\ValueName" => value

    static Read(rootKey, subKey, valueName := "") {
        key := rootKey "\" subKey (valueName != "" ? "\" valueName : "")
        this.RecordCall("Read", rootKey, subKey, valueName)
        return this.Resolve("Read") != "" ? this.Resolve("Read") : this.Values.Get(key, "")
    }

    static Write(rootKey, subKey, valueName, value, type := "REG_SZ") {
        key := rootKey "\" subKey "\" valueName
        this.RecordCall("Write", rootKey, subKey, valueName, value, type)
        this.Values[key] := {Value: value, Type: type}
        return this.Resolve("Write")
    }

    static Delete(rootKey, subKey, valueName := "") {
        key := rootKey "\" subKey (valueName != "" ? "\" valueName : "")
        this.RecordCall("Delete", rootKey, subKey, valueName)
        this.Values.Delete(key)
        return this.Resolve("Delete")
    }

    static SetupValue(rootKey, subKey, valueName, value, type := "REG_SZ") {
        key := rootKey "\" subKey "\" valueName
        this.Values[key] := {Value: value, Type: type}
    }
}

/**
 * WinAPI モック（DllCall 等のラッパー）
 */
class WinAPIMock extends MockBase {
    static Hooks := Map()  ; functionName => callback

    /**
     * DllCall モック
     */
    static DllCall(libName, funcName, args*) {
        key := libName "." funcName
        this.RecordCall(key, args*)
        return this.Resolve(key) != "" ? this.Resolve(key) : 0
    }

    /**
     * 特定関数のフック設定
     */
    static Hook(libName, funcName, callback) {
        this.Hooks[libName "." funcName] := callback
    }

    /**
     * 戻り値設定
     */
    static SetReturn(libName, funcName, value) {
        this.ReturnValues[libName "." funcName] := value
    }
}

/**
 * ネットワーク モック（WinHttp / URLDownloadToFile 等）
 */
class NetworkMock extends MockBase {
    static Responses := Map()  ; URL => {StatusCode, Body, Headers}
    static Requests := []      ; 送信リクエスト履歴

    static Request(url, method := "GET", data := "", headers := "") {
        this.RecordCall("Request", url, method, data, headers)
        this.Requests.Push({Url: url, Method: method, Data: data, Headers: headers, Time: A_TickCount})

        if this.Responses.Has(url) {
            resp := this.Responses[url]
            return resp.Body
        }
        return this.Resolve("Request") != "" ? this.Resolve("Request") : ""
    }

    static SetupResponse(url, statusCode := 200, body := "", headers := "") {
        this.Responses[url] := {StatusCode: statusCode, Body: body, Headers: headers}
    }

    static SetupError(url, errorMessage) {
        this.ThrowErrors["Request:" url] := errorMessage
    }
}

/**
 * GUI/ウィンドウ操作 モック
 */
class GuiMock extends MockBase {
    static Windows := Map()  ; HWND => {Title, Class, Process, Visible, ...}
    static Messages := []    ; 送信メッセージ履歴

    static FindWindow(className, windowTitle := "") {
        this.RecordCall("FindWindow", className, windowTitle)
        for hwnd, win in this.Windows {
            if (className = "" || win.Class = className) && (windowTitle = "" || InStr(win.Title, windowTitle))
                return hwnd
        }
        return this.Resolve("FindWindow") != "" ? this.Resolve("FindWindow") : 0
    }

    static SendMessage(hwnd, msg, wParam := 0, lParam := 0) {
        this.RecordCall("SendMessage", hwnd, msg, wParam, lParam)
        this.Messages.Push({Hwnd: hwnd, Msg: msg, WParam: wParam, LParam: lParam, Time: A_TickCount})
        return this.Resolve("SendMessage") != "" ? this.Resolve("SendMessage") : 0
    }

    static PostMessage(hwnd, msg, wParam := 0, lParam := 0) {
        this.RecordCall("PostMessage", hwnd, msg, wParam, lParam)
        return this.Resolve("PostMessage") != "" ? this.Resolve("PostMessage") : 1
    }

    static GetWindowText(hwnd) {
        this.RecordCall("GetWindowText", hwnd)
        return this.Windows.Has(hwnd) ? this.Windows[hwnd].Title : ""
    }

    static SetupWindow(hwnd, title := "", class := "", process := "", visible := true) {
        this.Windows[hwnd] := {Title: title, Class: class, Process: process, Visible: visible}
    }
}

/**
 * クリップボード モック
 */
class ClipboardMock extends MockBase {
    static Content := ""
    static History := []

    static Get() {
        this.RecordCall("Get")
        return this.Resolve("Get") != "" ? this.Resolve("Get") : this.Content
    }

    static Set(text) {
        this.RecordCall("Set", text)
        this.History.Push({Content: text, Time: A_TickCount})
        this.Content := text
        return this.Resolve("Set")
    }

    static Clear() {
        this.RecordCall("Clear")
        this.Content := ""
        return this.Resolve("Clear")
    }
}

/**
 * 時刻/タイマー モック（テスト用時間制御）
 */
class TimeMock extends MockBase {
    static BaseTime := 0
    static TickOffset := 0

    static Now() {
        return this.BaseTime + this.TickOffset
    }

    static TickCount() {
        return this.BaseTime + this.TickOffset
    }

    static Advance(ms) {
        this.TickOffset += ms
    }

    static Reset() {
        this.BaseTime := A_TickCount
        this.TickOffset := 0
    }
}

/**
 * 全モック一括リセット
 */
MocksReset() {
    FileSystemMock.Reset()
    RegistryMock.Reset()
    WinAPIMock.Reset()
    NetworkMock.Reset()
    GuiMock.Reset()
    ClipboardMock.Reset()
    TimeMock.Reset()
}

/**
 * 本番環境とテスト環境の切り替えヘルパー
 * 使用例: FileExist := IsTestMode() ? FileSystemMock.FileExist : FileExist
 */
IsTestMode() {
    return A_IsCompiled = 0 && FileExist("Tests\TestRunner.ahk")
}