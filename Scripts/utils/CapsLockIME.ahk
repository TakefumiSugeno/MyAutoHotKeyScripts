#Requires AutoHotKey v2.0
#SingleInstance Force
Persistent()

; =============================================================================
; CapsLockIME.ahk - CapsLock キーで IME 切替 + 本来機能両立 (Group 1 実装)
; =============================================================================
; 概要:
;   - 単押し: IME ON/OFF 切替 (Microsoft IME / Google IME 両対応)
;   - 長押し (500ms): CapsLock 本来のトグル (英大文字固定 ON/OFF)
;   - 二度押し (300ms以内): Escape キーとして機能
; 対応 IME: Microsoft IME (vkF3sc029), Google IME (vkF3sc070 / vk1Dsc07B 等)
; 作成日: 2026-12-06
; =============================================================================

/**
 * 設定値一元管理
 */
class CapsLockIMEConfig {
    ; 判定タイムアウト (ms)
    static TapTimeout := 200           ; 単押し確定待ち
    static DoubleTapTimeout := 300     ; 二度押し判定窓
    static HoldThreshold := 500        ; 長押し判定閾値

    ; IME 切替キーコード (環境別)
    static IME_KeyCodes := Map(
        "Microsoft", "{vkF3sc029}",
        "Google",    "{vkF3sc070}",
        "GoogleAlt", "{vk1Dsc07B}",
        "ATOK",      "{vkF3sc029}",
        "Default",   "{vkF3sc029}"
    )

    ; 現在検出された IME タイプ
    static CurrentIME := "Default"
}

/**
 * 状態管理
 */
class CapsLockIMEState {
    static IsEnabled := false
    static LastPressTime := 0
    static PressCount := 0
    static HoldTimer := 0
    static HoldTimerFired := false    ; レースコンディション対策: 発火済みフラグ
    static TapTimer := 0              ; 単押し確定用タイマー
    static IsPressed := false         ; キーリピート抑制フラグ
    static IsHeld := false
    static CapsLockState := false

    static CancelHoldTimer() {
        SetTimer(HoldTimerCallback, 0)
        this.HoldTimer := 0
    }

    static CancelTapTimer() {
        SetTimer(TapTimerCallback, 0)
        this.TapTimer := 0
    }

    static Reset() {
        this.LastPressTime := 0
        this.PressCount := 0
        this.CancelHoldTimer()
        this.CancelTapTimer()
        this.HoldTimerFired := false
        this.IsPressed := false
        this.IsHeld := false
    }

    static UpdateCapsLockState() {
        this.CapsLockState := GetKeyState("CapsLock", "T")
    }
}

/**
 * 統一ログ出力
 * @param {string} message
 * @param {string} level - INFO, WARN, ERROR, DEBUG
 */
Log(message, level := "INFO") {
    try {
        timestamp := FormatTime(, "yyyy-MM-dd HH:mm:ss") "." A_MSec
        OutputDebug("[" timestamp "] [CapsLockIME] [" level "] " message)
    } catch {
        ; OutputDebug 失敗時は無視
    }
}

/**
 * IME 種別検出
 * レジストリやプロセス名から現在の IME を推定
 */
DetectIME() {
    ; 1. 動作中の IME プロセス名で判定 (より確実)
    ; Google IME
    if WinExist("ahk_exe GoogleIMEJaRenderer.exe")
        || WinExist("ahk_exe GoogleJapaneseInput.exe")
        || WinExist("ahk_class GoogleIMEJaRenderer")
        || WinExist("ahk_class GoogleJapaneseInput") {
        CapsLockIMEConfig.CurrentIME := "Google"
        Log("Detected IME: Google IME")
        return
    }
    ; Microsoft IME
    if WinExist("ahk_exe msime.exe")
        || WinExist("ahk_exe imekr.exe")
        || WinExist("ahk_class MSIME")
        || WinExist("ahk_class imekr") {
        CapsLockIMEConfig.CurrentIME := "Microsoft"
        Log("Detected IME: Microsoft IME")
        return
    }
    ; ATOK
    if WinExist("ahk_exe ATOK*.exe")
        || WinExist("ahk_class ATOK") {
        CapsLockIMEConfig.CurrentIME := "ATOK"
        Log("Detected IME: ATOK")
        return
    }

    ; 2. フォールバック: レジストリの既定 IME から推定
    try {
        imeID := RegRead("HKCU\Keyboard Layout\Preload", "1")
        if (imeID = "00000411") {
            CapsLockIMEConfig.CurrentIME := "Microsoft"
            Log("Detected IME via registry: Microsoft IME")
            return
        }
    } catch as err {
        Log("RegRead failed, using default: " err.Message, "DEBUG")
    }

    ; 3. 最終フォールバック
    CapsLockIMEConfig.CurrentIME := "Default"
    Log("Detected IME: Default (fallback)")
}

/**
 * IME 切替キー送信
 * 検出された IME に応じた適切なキーコードを送る
 * 優先順位: SendEvent (UIPI 回避) → SendInput (フォールバック)
 */
SendIMEToggle() {
    keyCode := CapsLockIMEConfig.IME_KeyCodes.Get(CapsLockIMEConfig.CurrentIME, CapsLockIMEConfig.IME_KeyCodes["Default"])

    Log("Sending IME toggle key: " keyCode " (IME: " CapsLockIMEConfig.CurrentIME ")")

    try {
        ; SendEvent 優先: UIPI ブロック回避、管理者権限ウィンドウでも動作
        SendEvent(keyCode)
        Log("SendEvent succeeded for IME toggle")
        return
    } catch as err {
        Log("SendEvent failed, trying SendInput: " err.Message " (A_LastError: " A_LastError ")", "WARN")
    }

    try {
        ; フォールバック: SendInput (ゲーム互換性等)
        SendInput(keyCode)
        Log("SendInput succeeded for IME toggle (fallback)")
        return
    } catch as err {
        Log("SendInput also failed: " err.Message " (A_LastError: " A_LastError ")", "ERROR")
    }
}

/**
 * CapsLock 本来のトグル (長押し時)
 * 優先: SetCapsLockState (確実) → Send "{CapsLock}" (フォールバック)
 */
ToggleNativeCapsLock() {
    CapsLockIMEState.UpdateCapsLockState()
    newState := !CapsLockIMEState.CapsLockState
    Log("Toggling native CapsLock: " (newState ? "ON" : "OFF"))

    try {
        SetCapsLockState(newState ? "On" : "Off")
        CapsLockIMEState.CapsLockState := newState
        Log("SetCapsLockState succeeded")
        return
    } catch as err {
        Log("SetCapsLockState failed, fallback to Send: " err.Message " (A_LastError: " A_LastError ")", "WARN")
    }

    try {
        Send("{CapsLock}")
        CapsLockIMEState.CapsLockState := newState
        Log("Send {CapsLock} succeeded (fallback)")
        return
    } catch as err {
        Log("Send {CapsLock} also failed: " err.Message " (A_LastError: " A_LastError ")", "ERROR")
    }
}

/**
 * Escape 送信 (二度押し時)
 * 優先: SendEvent → SendInput
 */
SendEscape() {
    Log("Sending Escape (double tap)")

    try {
        SendEvent("{Escape}")
        Log("SendEvent Escape succeeded")
        return
    } catch as err {
        Log("SendEvent Escape failed, trying SendInput: " err.Message " (A_LastError: " A_LastError ")", "WARN")
    }

    try {
        SendInput("{Escape}")
        Log("SendInput Escape succeeded (fallback)")
        return
    } catch as err {
        Log("SendInput Escape also failed: " err.Message " (A_LastError: " A_LastError ")", "ERROR")
    }
}

/**
 * CapsLock 押下ハンドラ
 */
CapsLockDownHandler(*) {
    global CapsLockIMEState, CapsLockIMEConfig

    if !CapsLockIMEState.IsEnabled
        return

    ; 長押し中の OS キーリピートを無視
    if CapsLockIMEState.IsPressed
        return
    CapsLockIMEState.IsPressed := true

    currentTime := A_TickCount
    timeSinceLastPress := currentTime - CapsLockIMEState.LastPressTime

    ; 二度押し判定窓を超えていればカウントリセット
    if (timeSinceLastPress > CapsLockIMEConfig.DoubleTapTimeout) {
        CapsLockIMEState.PressCount := 0
    }

    CapsLockIMEState.PressCount++
    CapsLockIMEState.LastPressTime := currentTime

    ; 二度押し判定 (即時実行)
    if (CapsLockIMEState.PressCount >= 2 && timeSinceLastPress <= CapsLockIMEConfig.DoubleTapTimeout) {
        CapsLockIMEState.CancelHoldTimer()
        CapsLockIMEState.CancelTapTimer()
        CapsLockIMEState.Reset()
        CapsLockIMEState.IsPressed := true
        SendEscape()
        return
    }

    ; 長押し判定タイマー設定 (ワンショット: 負の値)
    CapsLockIMEState.CancelHoldTimer()
    SetTimer(HoldTimerCallback, -CapsLockIMEConfig.HoldThreshold)
    CapsLockIMEState.HoldTimer := HoldTimerCallback
}

/**
 * CapsLock 離上ハンドラ
 */
CapsLockUpHandler(*) {
    global CapsLockIMEState, CapsLockIMEConfig

    CapsLockIMEState.IsPressed := false

    if !CapsLockIMEState.IsEnabled
        return

    ; 長押し未確定で離したら長押しタイマーをキャンセル
    CapsLockIMEState.CancelHoldTimer()

    if (CapsLockIMEState.IsHeld) {
        ; 長押し確定済み: 何もしない (ToggleNativeCapsLock は HoldTimer 側で実行済み)
        ; レース対策: HoldTimerFired=true ならコールバック発火済みなので無害
        if (CapsLockIMEState.HoldTimerFired) {
            Log("HoldTimer already fired, Up handler cleanup only")
        }
        Log("Hold released")
        CapsLockIMEState.Reset()
        return
    }

    ; 単押し候補 (PressCount == 1): 二度押し待ちタイマー開始 (ワンショット: 負の値)
    if (CapsLockIMEState.PressCount == 1) {
        CapsLockIMEState.CancelTapTimer()
        SetTimer(TapTimerCallback, -CapsLockIMEConfig.TapTimeout)
        CapsLockIMEState.TapTimer := TapTimerCallback
    }
}

/**
 * タイマーコールバック: 長押し判定
 */
HoldTimerCallback() {
    global CapsLockIMEState, CapsLockIMEConfig
    CapsLockIMEState.HoldTimer := 0
    CapsLockIMEState.CancelTapTimer()
    CapsLockIMEState.HoldTimerFired := true
    CapsLockIMEState.IsHeld := true
    Log("Hold detected (>=" CapsLockIMEConfig.HoldThreshold "ms) -> Native CapsLock toggle")
    ToggleNativeCapsLock()
}

/**
 * タイマーコールバック: 単押し確定
 */
TapTimerCallback() {
    global CapsLockIMEState
    CapsLockIMEState.TapTimer := 0
    if (!CapsLockIMEState.IsHeld && CapsLockIMEState.PressCount == 1) {
        Log("Single tap confirmed -> IME toggle")
        SendIMEToggle()
    }
    CapsLockIMEState.Reset()
}

/**
 * 初期化処理
 */
Init() {
    Log("=== CapsLockIME Starting ===")
    Log("AHK Version: " A_AhkVersion)
    Log("OS: " A_OSVersion)

    ; IME 検出
    DetectIME()

    ; ホットキー登録 ($ プレフィックスで Send("{CapsLock}") からの再帰を防止)
    try {
        Hotkey("$CapsLock", CapsLockDownHandler, "On")
        Hotkey("$CapsLock Up", CapsLockUpHandler, "On")
        Log("Hotkeys registered: $CapsLock, $CapsLock Up")
    } catch as err {
        Log("Hotkey registration failed: " err.Message, "ERROR")
        throw
    }

    ; 終了処理登録 (AHK v2 では関数オブジェクトを渡す)
    OnExit(Cleanup)

    ; 初期状態同期
    CapsLockIMEState.UpdateCapsLockState()
    CapsLockIMEState.IsEnabled := true

    Log("=== CapsLockIME Initialized ===")
}

/**
 * 終了処理
 */
Cleanup(*) {
    Log("=== CapsLockIME Shutting down ===")

    CapsLockIMEState.IsEnabled := false

    try Hotkey("$CapsLock", CapsLockDownHandler, "Off")
    try Hotkey("$CapsLock Up", CapsLockUpHandler, "Off")

    CapsLockIMEState.Reset()

    Log("=== CapsLockIME Stopped ===")
}

/**
 * エントリーポイント
 */
Main() {
    Init()
}

Main()