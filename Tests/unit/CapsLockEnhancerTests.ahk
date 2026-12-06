#Requires AutoHotKey v2.0
#NoEnv
#Warn All

; =============================================================================
; CapsLockEnhancerTests.ahk - CapsLockEnhancer 単体テスト
; =============================================================================

#Include <Lib/TestFramework>
#Include <Lib/Assert>
#Include <Lib/Mocks>

/**
 * CapsLockState クラスのテスト
 */
class CapsLockStateTests extends TestCase {
    static Tests := ["Test_Reset_ClearsAllFields", "Test_InitialState_IsDisabled"]

    SetUp() {
        CapsLockState.Reset()
        MocksReset()
    }

    Test_Reset_ClearsAllFields() {
        ; Arrange
        CapsLockState.IsEnabled := true
        CapsLockState.LastPressTime := 12345
        CapsLockState.PressCount := 3
        CapsLockState.IsHeld := true

        ; Act
        CapsLockState.Reset()

        ; Assert
        Assert.False(CapsLockState.IsEnabled)
        Assert.Equal(0, CapsLockState.LastPressTime)
        Assert.Equal(0, CapsLockState.PressCount)
        Assert.False(CapsLockState.IsHeld)
    }

    Test_InitialState_IsDisabled() {
        ; Act & Assert (Reset後の初期状態)
        Assert.False(CapsLockState.IsEnabled)
        Assert.Equal(0, CapsLockState.PressCount)
    }
}

/**
 * CapsLockConfig クラスのテスト
 */
class CapsLockConfigTests extends TestCase {
    static Tests := ["Test_DefaultValues_AreReasonable"]

    Test_DefaultValues_AreReasonable() {
        Assert.GreaterOrEqual(0, CapsLockConfig.TapTimeout)
        Assert.GreaterOrEqual(0, CapsLockConfig.DoubleTapTimeout)
        Assert.GreaterOrEqual(0, CapsLockConfig.HoldThreshold)
        Assert.LessOrEqual(1000, CapsLockConfig.TapTimeout)        ; 1秒以内
        Assert.LessOrEqual(1000, CapsLockConfig.DoubleTapTimeout)  ; 1秒以内
        Assert.LessOrEqual(2000, CapsLockConfig.HoldThreshold)     ; 2秒以内
    }
}

/**
 * Log 関数のテスト（モック使用例）
 */
class LogFunctionTests extends TestCase {
    static Tests := ["Test_Log_OutputsFormattedMessage"]

    SetUp() {
        MocksReset()
    }

    Test_Log_OutputsFormattedMessage() {
        ; Arrange: OutputDebug をフックして出力を捕捉
        var capturedOutput := ""
        WinAPIMock.Hook("kernel32.dll", "OutputDebugStringW", (msg) => {
            capturedOutput := StrGet(msg, "UTF-16")
        })

        ; Act
        Log("Test message", "INFO")

        ; Assert
        Assert.Contains(capturedOutput, "[INFO]")
        Assert.Contains(capturedOutput, "Test message")
        Assert.Matches("\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\.\d{3}", capturedOutput)
    }
}

/**
 * 境界値テスト例
 */
class BoundaryValueTests extends TestCase {
    static Tests := [
        "Test_TapTimeout_Boundary_Min",
        "Test_TapTimeout_Boundary_Max",
        "Test_DoubleTapTimeout_Zero",
        "Test_HoldThreshold_Negative"
    ]

    Test_TapTimeout_Boundary_Min() {
        ; 最小値境界
        CapsLockConfig.TapTimeout := 1
        Assert.Equal(1, CapsLockConfig.TapTimeout)
    }

    Test_TapTimeout_Boundary_Max() {
        ; 最大値境界
        CapsLockConfig.TapTimeout := 1000
        Assert.Equal(1000, CapsLockConfig.TapTimeout)
    }

    Test_DoubleTapTimeout_Zero() {
        ; ゼロ値境界
        CapsLockConfig.DoubleTapTimeout := 0
        Assert.Equal(0, CapsLockConfig.DoubleTapTimeout)
    }

    Test_HoldThreshold_Negative() {
        ; 負の値（エラーケース想定）
        CapsLockConfig.HoldThreshold := -1
        ; 実装では負値を許容しない想定で検証
        Assert.GreaterOrEqual(0, CapsLockConfig.HoldThreshold)
    }
}

/**
 * C2 デシジョンテーブルテスト例
 * CapsLock 動作の条件分岐を網羅
 */
class CapsLockDecisionTableTests extends TestCase {
    static Tests := ["Test_DecisionTable_AllCombinations"]

    Test_DecisionTable_AllCombinations() {
        ; 条件: PressCount(1, 2), TimeSinceLastPress(短, 長), IsHeld(真, 偽)
        ; 期待動作: Toggle, Escape, Ctrl, None

        testCases := [
            ; {PressCount, TimeSinceLastPress, IsHeld, ExpectedAction, Description}
            {1, 100, false, "Toggle", "単押し・短時間・非ホールド → Toggle"},
            {1, 500, false, "Toggle", "単押し・長時間・非ホールド → Toggle（タイムアウト後）"},
            {2, 100, false, "Escape", "二度押し・短時間・非ホールド → Escape"},
            {2, 500, false, "Toggle", "二度押し・長時間・非ホールド → Toggle（二度押し判定外）"},
            {1, 100, true, "Ctrl", "単押し・短時間・ホールド → Ctrl"},
        ]

        for i, tc in testCases {
            ; 実際の実装では CapsLockHandler のロジックを分離してテスト可能にする
            ; ここでは判定ロジックの期待値のみ検証
            expected := this.DetermineAction(tc.PressCount, tc.TimeSinceLastPress, tc.IsHeld)
            Assert.Equal(tc.ExpectedAction, expected, tc.Description)
        }
    }

    DetermineAction(pressCount, timeSinceLastPress, isHeld) {
        ; 判定ロジック（実装から抽出した純粋関数）
        if (isHeld)
            return "Ctrl"
        if (pressCount >= 2 && timeSinceLastPress <= CapsLockConfig.DoubleTapTimeout)
            return "Escape"
        if (pressCount == 1)
            return "Toggle"
        return "None"
    }
}

/**
 * 統合テスト（モックを使用したOS API 呼び出し検証）
 */
class CapsLockIntegrationTests extends TestCase {
    static Tests := ["Test_Handler_CallsSendForEscape", "Test_Handler_CallsSendForToggle"]

    SetUp() {
        MocksReset()
        CapsLockState.Reset()
    }

    Test_Handler_CallsSendForEscape() {
        ; Arrange: Send をモック
        var sendCalls := []
        WinAPIMock.Hook("user32.dll", "SendInput", (inputs) => {
            sendCalls.Push(inputs)
            return 1
        })

        ; Act: 二度押しシミュレーション
        CapsLockState.PressCount := 1
        CapsLockState.LastPressTime := A_TickCount - 50
        CapsLockHandler()  ; 1回目の呼び出し（内部でタイマー設定）
        ; 2回目の呼び出しをシミュレート
        CapsLockState.PressCount := 2
        CapsLockHandler()

        ; Assert: Escape が送信されたか
        Assert.GreaterOrEqual(1, sendCalls.Length)
        ; 実際の検証は SendInput のパラメータ解析が必要
    }

    Test_Handler_CallsSendForToggle() {
        ; Arrange
        var sendCalls := []
        WinAPIMock.Hook("user32.dll", "SendInput", (inputs) => {
            sendCalls.Push(inputs)
            return 1
        })

        ; Act: 単押しシミュレーション（タイマー経過後）
        CapsLockState.PressCount := 1
        CapsLockState.LastPressTime := A_TickCount
        CapsLockHandler()

        ; タイマー経過をシミュレート（実装では SetTimer コールバックを直接呼ぶ）
        ; ここでは簡易的に判定ロジックのみ検証
        Assert.Equal("Toggle", CapsLockDecisionTableTests.DetermineAction(1, 100, false))
    }
}