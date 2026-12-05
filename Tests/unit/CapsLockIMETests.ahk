#Requires AutoHotKey v2.0
#NoEnv
#Warn All

; =============================================================================
; CapsLockIMETests.ahk - CapsLockIME 単体・統合テスト (Group 1: IME検出・送信)
; =============================================================================

#Include <Lib/TestFramework>
#Include <Lib/Assert>
#Include <Lib/Mocks>

/**
 * CapsLockIMEConfig テスト
 */
class CapsLockIMEConfigTests extends TestCase {
    static Tests := [
        "UT_CONFIG_01: IME_KeyCodes_全項目存在",
        "UT_CONFIG_02: IME_KeyCodes_デフォルト値妥当性",
        "UT_CONFIG_03: CurrentIME_初期値_Default"
    ]

    SetUp() {
        MocksReset()
    }

    UT_CONFIG_01_IME_KeyCodes_全項目存在() {
        Assert.Contains(CapsLockIMEConfig.IME_KeyCodes, "Microsoft")
        Assert.Contains(CapsLockIMEConfig.IME_KeyCodes, "Google")
        Assert.Contains(CapsLockIMEConfig.IME_KeyCodes, "GoogleAlt")
        Assert.Contains(CapsLockIMEConfig.IME_KeyCodes, "ATOK")
        Assert.Contains(CapsLockIMEConfig.IME_KeyCodes, "Default")
    }

    UT_CONFIG_02_IME_KeyCodes_デフォルト値妥当性() {
        Assert.Equal("{vkF3sc029}", CapsLockIMEConfig.IME_KeyCodes["Microsoft"])
        Assert.Equal("{vkF3sc070}", CapsLockIMEConfig.IME_KeyCodes["Google"])
        Assert.Equal("{vk1Dsc07B}", CapsLockIMEConfig.IME_KeyCodes["GoogleAlt"])
        Assert.Equal("{vkF3sc029}", CapsLockIMEConfig.IME_KeyCodes["ATOK"])
        Assert.Equal("{vkF3sc029}", CapsLockIMEConfig.IME_KeyCodes["Default"])
    }

    UT_CONFIG_03_CurrentIME_初期値_Default() {
        Assert.Equal("Default", CapsLockIMEConfig.CurrentIME)
    }
}

/**
 * DetectIME テスト (モック使用)
 */
class DetectIMETests extends TestCase {
    static Tests := [
        "UT_DETECT_01: GoogleIME_プロセス検出",
        "UT_DETECT_02: MicrosoftIME_プロセス検出",
        "UT_DETECT_03: 全検出失敗時_レジストリフォールバック",
        "UT_DETECT_04: ATOK_検出",
        "UT_DETECT_05: 例外時_次の手段へフォールバック"
    ]

    SetUp() {
        MocksReset()
        CapsLockIMEConfig.CurrentIME := "Default"
    }

    UT_DETECT_01_GoogleIME_プロセス検出() {
        ; Arrange: Google IME プロセス存在をモック
        GuiMock.SetupWindow(0x12345, "Google IME", "GoogleIMEJaRenderer", "GoogleIMEJaRenderer.exe", true)
        WinAPIMock.Hook("user32.dll", "FindWindowEx", (hwnd, hwndChild, className, windowName) => {
            if (className = "GoogleIMEJaRenderer" || className = "GoogleJapaneseInput")
                return 0x12345
            return 0
        })

        ; Act
        DetectIME()

        ; Assert
        Assert.Equal("Google", CapsLockIMEConfig.CurrentIME)
    }

    UT_DETECT_02_MicrosoftIME_プロセス検出() {
        ; Arrange: Microsoft IME プロセス存在をモック
        GuiMock.SetupWindow(0x12345, "MSIME", "MSIME", "msime.exe", true)
        WinAPIMock.Hook("user32.dll", "FindWindowEx", (hwnd, hwndChild, className, windowName) => {
            if (className = "MSIME" || className = "imekr")
                return 0x12345
            return 0
        })

        ; Act
        DetectIME()

        ; Assert
        Assert.Equal("Microsoft", CapsLockIMEConfig.CurrentIME)
    }

    UT_DETECT_03_全検出失敗時_レジストリフォールバック() {
        ; Arrange: 全プロセス検出失敗、レジストリで 00000411
        RegistryMock.SetupValue("HKCU", "Keyboard Layout\Preload", "1", "00000411")

        ; Act
        DetectIME()

        ; Assert
        Assert.Equal("Microsoft", CapsLockIMEConfig.CurrentIME)
    }

    UT_DETECT_04_ATOK_検出() {
        ; Arrange: ATOK プロセス存在
        GuiMock.SetupWindow(0x12345, "ATOK", "ATOK", "ATOK32.exe", true)
        WinAPIMock.Hook("user32.dll", "FindWindowEx", (hwnd, hwndChild, className, windowName) => {
            if (className = "ATOK")
                return 0x12345
            return 0
        })

        ; Act
        DetectIME()

        ; Assert
        Assert.Equal("ATOK", CapsLockIMEConfig.CurrentIME)
    }

    UT_DETECT_05_例外時_次の手段へフォールバック() {
        ; Arrange: RegRead で例外発生
        RegistryMock.SetThrow("Read", "Registry access denied")

        ; Act & Assert: 例外が投げられず、Default にフォールバック
        Assert.NotThrows(() => DetectIME())
        Assert.Equal("Default", CapsLockIMEConfig.CurrentIME)
    }
}

/**
 * SendIMEToggle テスト (モック使用)
 */
class SendIMEToggleTests extends TestCase {
    static Tests := [
        "UT_IME_01: Microsoft_IME_vkF3sc029送信",
        "UT_IME_02: Google_IME_vkF3sc070送信",
        "UT_IME_03: 未知_IME_Default_vkF3sc029フォールバック",
        "UT_IME_04: SendEvent_優先_SendInput_フォールバック",
        "UT_IME_05: SendEvent_失敗時_SendInput_リトライ_A_LastError記録",
        "UT_IME_06: 両方失敗時_ERRORログ"
    ]

    SetUp() {
        MocksReset()
    }

    UT_IME_01_Microsoft_IME_vkF3sc029送信() {
        ; Arrange
        CapsLockIMEConfig.CurrentIME := "Microsoft"
        var sendCalls := []
        WinAPIMock.Hook("user32.dll", "SendInput", (inputs, nInputs, cbSize) => {
            sendCalls.Push({Func: "SendInput", Inputs: inputs})
            return nInputs  ; 成功
        })
        WinAPIMock.Hook("user32.dll", "SendEvent", (keys) => {
            sendCalls.Push({Func: "SendEvent", Keys: keys})
            return 1
        })

        ; Act
        SendIMEToggle()

        ; Assert: SendEvent が最初に呼ばれる (優先順位)
        Assert.Equal("SendEvent", sendCalls[0].Func)
        Assert.Contains(sendCalls[0].Keys, "{vkF3sc029}")
    }

    UT_IME_02_Google_IME_vkF3sc070送信() {
        ; Arrange
        CapsLockIMEConfig.CurrentIME := "Google"
        var sendCalls := []
        WinAPIMock.Hook("user32.dll", "SendInput", (inputs, nInputs, cbSize) => {
            sendCalls.Push({Func: "SendInput", Inputs: inputs})
            return nInputs
        })
        WinAPIMock.Hook("user32.dll", "SendEvent", (keys) => {
            sendCalls.Push({Func: "SendEvent", Keys: keys})
            return 1
        })

        ; Act
        SendIMEToggle()

        ; Assert
        Assert.Equal("SendEvent", sendCalls[0].Func)
        Assert.Contains(sendCalls[0].Keys, "{vkF3sc070}")
    }

    UT_IME_03_未知_IME_Default_vkF3sc029フォールバック() {
        ; Arrange
        CapsLockIMEConfig.CurrentIME := "UnknownIME"
        var sendCalls := []
        WinAPIMock.Hook("user32.dll", "SendEvent", (keys) => {
            sendCalls.Push(keys)
            return 1
        })

        ; Act
        SendIMEToggle()

        ; Assert: Default キーコード使用
        Assert.Contains(sendCalls[0], "{vkF3sc029}")
    }

    UT_IME_04_SendEvent_優先_SendInput_フォールバック() {
        ; Arrange: SendEvent 失敗 → SendInput 成功
        CapsLockIMEConfig.CurrentIME := "Microsoft"
        var sendCalls := []
        WinAPIMock.Hook("user32.dll", "SendEvent", (keys) => {
            sendCalls.Push({Func: "SendEvent", Keys: keys})
            throw Exception("SendEvent failed: UIPI block")  ; 失敗
        })
        WinAPIMock.Hook("user32.dll", "SendInput", (inputs, nInputs, cbSize) => {
            sendCalls.Push({Func: "SendInput", Inputs: inputs})
            return nInputs  ; 成功
        })

        ; Act
        SendIMEToggle()

        ; Assert: SendEvent 失敗後、SendInput でリトライ成功
        Assert.Equal(2, sendCalls.Length)
        Assert.Equal("SendEvent", sendCalls[0].Func)
        Assert.Equal("SendInput", sendCalls[1].Func)
    }

    UT_IME_05_SendEvent_失敗時_SendInput_リトライ_A_LastError記録() {
        ; Arrange: A_LastError 取得確認
        CapsLockIMEConfig.CurrentIME := "Microsoft"
        var lastErrorLogged := false
        var originalLog := Log
        Log := (msg, level) => {
            if (InStr(msg, "A_LastError"))
                lastErrorLogged := true
            originalLog(msg, level)
        }

        WinAPIMock.Hook("user32.dll", "SendEvent", (keys) => {
            throw Exception("SendEvent failed")
        })
        WinAPIMock.Hook("user32.dll", "SendInput", (inputs, nInputs, cbSize) => {
            return nInputs
        })
        ; A_LastError モック
        DllCallMock := WinAPIMock
        DllCallMock.SetReturn("kernel32.dll", "GetLastError", 5)  ; ERROR_ACCESS_DENIED

        ; Act
        SendIMEToggle()

        ; Assert: A_LastError がログに含まれる
        Assert.True(lastErrorLogged, "A_LastError がログ出力されること")
    }

    UT_IME_06_両方失敗時_ERRORログ() {
        ; Arrange
        CapsLockIMEConfig.CurrentIME := "Microsoft"
        var errorLogged := false
        var originalLog := Log
        Log := (msg, level) => {
            if (level = "ERROR" && InStr(msg, "SendIMEToggle"))
                errorLogged := true
            originalLog(msg, level)
        }

        WinAPIMock.Hook("user32.dll", "SendEvent", (keys) => throw Exception("SendEvent failed"))
        WinAPIMock.Hook("user32.dll", "SendInput", (inputs, nInputs, cbSize) => throw Exception("SendInput failed"))

        ; Act
        SendIMEToggle()

        ; Assert: ERROR ログ出力
        Assert.True(errorLogged, "両方失敗時に ERROR ログが出力されること")
    }
}

/**
 * CapsLockIMEState テスト
 */
class CapsLockIMEStateTests extends TestCase {
    static Tests := [
        "UT_STATE_01: Reset_全フィールドクリア",
        "UT_STATE_02: UpdateCapsLockState_GetKeyState連携"
    ]

    SetUp() {
        MocksReset()
        CapsLockIMEState.Reset()
    }

    UT_STATE_01_Reset_全フィールドクリア() {
        ; Arrange
        CapsLockIMEState.LastPressTime := 12345
        CapsLockIMEState.PressCount := 3
        CapsLockIMEState.HoldTimer := 999
        CapsLockIMEState.IsHeld := true
        CapsLockIMEState.CapsLockState := true

        ; Act
        CapsLockIMEState.Reset()

        ; Assert
        Assert.Equal(0, CapsLockIMEState.LastPressTime)
        Assert.Equal(0, CapsLockIMEState.PressCount)
        Assert.Equal(0, CapsLockIMEState.HoldTimer)
        Assert.False(CapsLockIMEState.IsHeld)
        ; CapsLockState は Reset 対象外 (GetKeyState 依存)
    }

    UT_STATE_02_UpdateCapsLockState_GetKeyState連携() {
        ; Arrange
        WinAPIMock.Hook("user32.dll", "GetKeyState", (vKey) => {
            if (vKey = 0x14)  ; VK_CAPITAL
                return -127  ; ON 状態 (ハイビットセット)
            return 0
        })

        ; Act
        CapsLockIMEState.UpdateCapsLockState()

        ; Assert
        Assert.True(CapsLockIMEState.CapsLockState)
    }
}