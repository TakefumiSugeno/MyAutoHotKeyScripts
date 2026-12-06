#Requires AutoHotKey v2.0
#SingleInstance Force
#Warn All
Persistent()

; =============================================================================
; CapsLockIME.ahk - CapsLock キーで IME 切替 + 本来機能両立
; =============================================================================
; 概要:
;   - 単押し: IME ON/OFF 切替 (Microsoft IME / Google IME 両対応)
;   - 長押し (500ms以上): CapsLock 本来のトグル (英大文字固定 ON/OFF)
;   - 二度押し (300ms以内): Escape キーとして機能
; 対応 IME: Microsoft IME (vkF3sc029), Google IME (vkF3sc070 / vk1Dsc07B 等)
; 作成日: 2026-12-06
; =============================================================================

/**
 * 設定値一元管理
 */
class CapsLockIMEConfig {
    ; 判定タイムアウト (ms)
    static TapTimeout := 200           ; 単押し判定基準 (参考値)
    static DoubleTapTimeout := 300     ; 二度押し判定窓 (単押し確定待ち上限)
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
 * 外部 OS / AHK ランタイム境界アダプタ (テスト時にモック差し替え可能)
 */
class CapsLockIMEAdapter {
    static SendEventFn := (keys) => SendEvent(keys)
    static SendInputFn := (keys) => SendInput(keys)
    static SendFn := (keys) => Send(keys)
    static SetCapsLockStateFn := (state) => SetCapsLockState(state)
    static GetKeyStateFn := (key, mode := "") => GetKeyState(key, mode)
    static RegReadFn := (keyName, valueName := "") => RegRead(keyName, valueName)
    static ProcessExistFn := (name) => ProcessExist(name)
    static WinExistFn := (criteria) => WinExist(criteria)
    static HotkeyFn := (keyName, action, options := "") => Hotkey(keyName, action, options)
    static SetTimerFn := (funcObj, period) => SetTimer(funcObj, period)
    static OnExitFn := (funcObj) => OnExit(funcObj)
    static OutputDebugFn := (text) => OutputDebug(text)
    static GetTickCountFn := () => A_TickCount

    static Reset() {
        this.SendEventFn := (keys) => SendEvent(keys)
        this.SendInputFn := (keys) => SendInput(keys)
        this.SendFn := (keys) => Send(keys)
        this.SetCapsLockStateFn := (state) => SetCapsLockState(state)
        this.GetKeyStateFn := (key, mode := "") => GetKeyState(key, mode)
        this.RegReadFn := (keyName, valueName := "") => RegRead(keyName, valueName)
        this.ProcessExistFn := (name) => ProcessExist(name)
        this.WinExistFn := (criteria) => WinExist(criteria)
        this.HotkeyFn := (keyName, action, options := "") => Hotkey(keyName, action, options)
        this.SetTimerFn := (funcObj, period) => SetTimer(funcObj, period)
        this.OnExitFn := (funcObj) => OnExit(funcObj)
        this.OutputDebugFn := (text) => OutputDebug(text)
        this.GetTickCountFn := () => A_TickCount
    }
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
        CapsLockIMEAdapter.SetTimerFn.Call(HoldTimerCallback, 0)
        this.HoldTimer := 0
    }

    static CancelTapTimer() {
        CapsLockIMEAdapter.SetTimerFn.Call(TapTimerCallback, 0)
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
        this.CapsLockState := !!CapsLockIMEAdapter.GetKeyStateFn.Call("CapsLock", "T")
    }
}

/**
 * 純粋関数: アクション判定 (C2 デシジョンテーブル対象)
 * @param {Integer} pressCount
 * @param {Integer} timeSinceLastPress
 * @param {Boolean} isHeld
 * @param {Object} config
 * @returns {String} "Ctrl" | "Escape" | "Toggle" | "None"
 */
DetermineAction(pressCount, timeSinceLastPress, isHeld, config := "") {
    cfg := (config != "") ? config : CapsLockIMEConfig
    if (isHeld)
        return "Ctrl"
    if (pressCount >= 2 && timeSinceLastPress <= cfg.DoubleTapTimeout)
        return "Escape"
    if (pressCount >= 1)
        return "Toggle"
    return "None"
}

/**
 * 純粋関数: 長押し閾値判定 (境界値テスト対象)
 * @param {Integer} pressDurationMs
 * @param {Object} config
 * @returns {Boolean}
 */
IsHoldDuration(pressDurationMs, config := "") {
    cfg := (config != "") ? config : CapsLockIMEConfig
    return pressDurationMs >= cfg.HoldThreshold
}

/**
 * 統一ログ出力
 * @param {String} message
 * @param {String} level - INFO, WARN, ERROR, DEBUG
 */
Log(message, level := "INFO") {
    try {
        timestamp := FormatTime(, "yyyy-MM-dd HH:mm:ss") "." A_MSec
        CapsLockIMEAdapter.OutputDebugFn.Call("[" timestamp "] [CapsLockIME] [" level "] " message)
    } catch {
        ; OutputDebug 失敗時はアプリ継続を優先
    }
}

/**
 * IME 種別検出
 * プロセス名・ウィンドウクラス・レジストリから現在の IME を推定
 */
DetectIME() {
    prevHidden := A_DetectHiddenWindows
    DetectHiddenWindows(true)
    try {
        ; 1. 動作中の IME プロセス名・ウィンドウクラスで判定
        if (CapsLockIMEAdapter.ProcessExistFn.Call("GoogleIMEJaRenderer.exe")
            || CapsLockIMEAdapter.ProcessExistFn.Call("GoogleJapaneseInput.exe")
            || CapsLockIMEAdapter.WinExistFn.Call("ahk_exe GoogleIMEJaRenderer.exe")
            || CapsLockIMEAdapter.WinExistFn.Call("ahk_exe GoogleJapaneseInput.exe")
            || CapsLockIMEAdapter.WinExistFn.Call("ahk_class GoogleIMEJaRenderer")
            || CapsLockIMEAdapter.WinExistFn.Call("ahk_class GoogleJapaneseInput")) {
            CapsLockIMEConfig.CurrentIME := "Google"
            Log("Detected IME: Google IME")
            return
        }

        if (CapsLockIMEAdapter.ProcessExistFn.Call("msime.exe")
            || CapsLockIMEAdapter.ProcessExistFn.Call("imekr.exe")
            || CapsLockIMEAdapter.WinExistFn.Call("ahk_exe msime.exe")
            || CapsLockIMEAdapter.WinExistFn.Call("ahk_exe imekr.exe")
            || CapsLockIMEAdapter.WinExistFn.Call("ahk_class MSIME")
            || CapsLockIMEAdapter.WinExistFn.Call("ahk_class imekr")) {
            CapsLockIMEConfig.CurrentIME := "Microsoft"
            Log("Detected IME: Microsoft IME")
            return
        }

        if (CapsLockIMEAdapter.ProcessExistFn.Call("ATOK32.exe")
            || CapsLockIMEAdapter.ProcessExistFn.Call("ATOK31.exe")
            || CapsLockIMEAdapter.ProcessExistFn.Call("ATOK.exe")
            || CapsLockIMEAdapter.WinExistFn.Call("ahk_class ATOK")) {
            CapsLockIMEConfig.CurrentIME := "ATOK"
            Log("Detected IME: ATOK")
            return
        }
    } finally {
        DetectHiddenWindows(prevHidden)
    }

    ; 2. フォールバック: レジストリの既定 IME から推定
    try {
        imeID := CapsLockIMEAdapter.RegReadFn.Call("HKCU\Keyboard Layout\Preload", "1")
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
        CapsLockIMEAdapter.SendEventFn.Call(keyCode)
        Log("SendEvent succeeded for IME toggle")
        return
    } catch as err {
        Log("SendEvent failed, trying SendInput: " err.Message " (A_LastError: " A_LastError ")", "WARN")
    }

    try {
        CapsLockIMEAdapter.SendInputFn.Call(keyCode)
        Log("SendInput succeeded for IME toggle (fallback)")
        return
    } catch as err {
        Log("SendIMEToggle SendInput also failed: " err.Message " (A_LastError: " A_LastError ")", "ERROR")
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
        CapsLockIMEAdapter.SetCapsLockStateFn.Call(newState ? "On" : "Off")
        CapsLockIMEState.CapsLockState := newState
        Log("SetCapsLockState succeeded")
        return
    } catch as err {
        Log("SetCapsLockState failed, fallback to Send: " err.Message " (A_LastError: " A_LastError ")", "WARN")
    }

    try {
        CapsLockIMEAdapter.SendFn.Call("{CapsLock}")
        CapsLockIMEState.CapsLockState := newState
        Log("Send {CapsLock} succeeded (fallback)")
        return
    } catch as err {
        Log("ToggleNativeCapsLock Send also failed: " err.Message " (A_LastError: " A_LastError ")", "ERROR")
    }
}

/**
 * Escape 送信 (二度押し時)
 * 優先: SendEvent → SendInput
 */
SendEscape() {
    Log("Sending Escape (double tap)")

    try {
        CapsLockIMEAdapter.SendEventFn.Call("{Escape}")
        Log("SendEvent Escape succeeded")
        return
    } catch as err {
        Log("SendEvent Escape failed, trying SendInput: " err.Message " (A_LastError: " A_LastError ")", "WARN")
    }

    try {
        CapsLockIMEAdapter.SendInputFn.Call("{Escape}")
        Log("SendInput Escape succeeded (fallback)")
        return
    } catch as err {
        Log("SendEscape SendInput also failed: " err.Message " (A_LastError: " A_LastError ")", "ERROR")
    }
}

/**
 * CapsLock 押下ハンドラ
 */
CapsLockDownHandler(*) {
    if !CapsLockIMEState.IsEnabled
        return

    ; 長押し中の OS キーリピートを無視 (ただし物理キー離上済みなら Up 欠落フェイルセーフで回復)
    if (CapsLockIMEState.IsPressed) {
        if (CapsLockIMEAdapter.GetKeyStateFn.Call("CapsLock", "P"))
            return
        Log("Detected missed CapsLock Up event; recovering IsPressed state", "WARN")
        CapsLockIMEState.IsPressed := false
    }
    CapsLockIMEState.IsPressed := true

    currentTime := CapsLockIMEAdapter.GetTickCountFn.Call()
    timeSinceLastPress := (CapsLockIMEState.LastPressTime > 0)
        ? (currentTime - CapsLockIMEState.LastPressTime)
        : (CapsLockIMEConfig.DoubleTapTimeout + 1)

    ; 二度押し判定窓を超えていれば未確定の単押しを完結させてからカウントリセット
    if (timeSinceLastPress > CapsLockIMEConfig.DoubleTapTimeout) {
        if (CapsLockIMEState.TapTimer) {
            CapsLockIMEState.CancelTapTimer()
            if (!CapsLockIMEState.IsHeld && CapsLockIMEState.PressCount == 1) {
                Log("Flushing pending single tap before new press", "DEBUG")
                SendIMEToggle()
            }
        }
        CapsLockIMEState.PressCount := 0
    }

    CapsLockIMEState.PressCount++
    CapsLockIMEState.LastPressTime := currentTime

    action := DetermineAction(CapsLockIMEState.PressCount, timeSinceLastPress, false, CapsLockIMEConfig)
    Log("DownHandler: PressCount=" CapsLockIMEState.PressCount " Delta=" timeSinceLastPress "ms Action=" action, "DEBUG")

    ; 二度押し判定 (即時実行)
    if (action = "Escape") {
        CapsLockIMEState.Reset()
        CapsLockIMEState.IsPressed := true
        SendEscape()
        return
    }

    ; 長押し判定タイマー設定 (ワンショット: 負の値)
    CapsLockIMEState.CancelHoldTimer()
    CapsLockIMEAdapter.SetTimerFn.Call(HoldTimerCallback, -CapsLockIMEConfig.HoldThreshold)
    CapsLockIMEState.HoldTimer := HoldTimerCallback
}

/**
 * CapsLock 離上ハンドラ
 */
CapsLockUpHandler(*) {
    CapsLockIMEState.IsPressed := false

    if !CapsLockIMEState.IsEnabled
        return

    ; 長押し未確定で離したら長押しタイマーをキャンセル
    CapsLockIMEState.CancelHoldTimer()

    if (CapsLockIMEState.IsHeld) {
        if (CapsLockIMEState.HoldTimerFired) {
            Log("HoldTimer already fired, Up handler cleanup only")
        }
        Log("Hold released")
        CapsLockIMEState.Reset()
        return
    }

    ; 単押し候補 (PressCount == 1): DoubleTapTimeout の残余時間待機後に単押し確定
    if (CapsLockIMEState.PressCount == 1) {
        elapsed := CapsLockIMEAdapter.GetTickCountFn.Call() - CapsLockIMEState.LastPressTime
        waitMs := CapsLockIMEConfig.DoubleTapTimeout - elapsed
        if (waitMs < 1)
            waitMs := 1
        CapsLockIMEState.CancelTapTimer()
        CapsLockIMEAdapter.SetTimerFn.Call(TapTimerCallback, -waitMs)
        CapsLockIMEState.TapTimer := TapTimerCallback
    }
}

/**
 * タイマーコールバック: 長押し判定
 */
HoldTimerCallback() {
    ; レース対策: 離上済み / キャンセル済み / 発火済みなら無害化
    if (!CapsLockIMEState.IsPressed || !CapsLockIMEState.HoldTimer || CapsLockIMEState.HoldTimerFired) {
        Log("HoldTimerCallback ignored (already cancelled or fired)", "DEBUG")
        return
    }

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
    ; レース対策: キャンセル済みまたは次の押下中なら状態破壊を防ぐため無害化
    if (!CapsLockIMEState.TapTimer || CapsLockIMEState.IsPressed) {
        Log("TapTimerCallback ignored (cancelled or key currently pressed)", "DEBUG")
        return
    }
    CapsLockIMEState.TapTimer := 0
    elapsed := CapsLockIMEAdapter.GetTickCountFn.Call() - CapsLockIMEState.LastPressTime
    action := DetermineAction(CapsLockIMEState.PressCount, elapsed, CapsLockIMEState.IsHeld, CapsLockIMEConfig)
    if (action = "Toggle") {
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

    ; ホットキー登録 ($ プレフィックスで自己送信の再帰を防止、部分失敗時はロールバック)
    downRegistered := false
    try {
        CapsLockIMEAdapter.HotkeyFn.Call("$CapsLock", CapsLockDownHandler, "On")
        downRegistered := true
        CapsLockIMEAdapter.HotkeyFn.Call("$CapsLock Up", CapsLockUpHandler, "On")
        Log("Hotkeys registered: $CapsLock, $CapsLock Up")
    } catch as err {
        if (downRegistered) {
            try CapsLockIMEAdapter.HotkeyFn.Call("$CapsLock", CapsLockDownHandler, "Off")
        }
        Log("Hotkey registration failed: " err.Message, "ERROR")
        throw
    }

    ; 終了処理登録 (AHK v2 では関数オブジェクトを渡す)
    CapsLockIMEAdapter.OnExitFn.Call(Cleanup)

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

    try CapsLockIMEAdapter.HotkeyFn.Call("$CapsLock", CapsLockDownHandler, "Off")
    try CapsLockIMEAdapter.HotkeyFn.Call("$CapsLock Up", CapsLockUpHandler, "Off")

    CapsLockIMEState.Reset()

    Log("=== CapsLockIME Stopped ===")
}

/**
 * エントリーポイント
 */
Main() {
    Init()
}

; 直接実行またはコンパイル済み .exe 実行時のみ起動 (テストからの #Include 時は自動起動しない)
if (A_IsCompiled || A_ScriptFullPath = A_LineFile) {
    Main()
}
