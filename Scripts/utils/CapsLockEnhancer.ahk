#Requires AutoHotKey v2.0
#SingleInstance Force
#NoEnv
#Warn All
#Persistent

; =============================================================================
; CapsLockEnhancer.ahk - CapsLock キー拡張ユーティリティ
; =============================================================================
; 概要: CapsLock キーの挙動を拡張し、単押し・長押し・二度押しで異なる動作を実現
; 作成日: 2026-12-06
; =============================================================================

/**
 * CapsLock 拡張設定
 */
class CapsLockConfig {
    static TapTimeout := 200      ; 単押し判定タイムアウト (ms)
    static DoubleTapTimeout := 300 ; 二度押し判定タイムアウト (ms)
    static HoldThreshold := 500   ; 長押し判定閾値 (ms)
}

/**
 * CapsLock 状態管理
 */
class CapsLockState {
    static IsEnabled := false
    static LastPressTime := 0
    static PressCount := 0
    static HoldTimer := 0
    static IsHeld := false

    static Reset() {
        this.LastPressTime := 0
        this.PressCount := 0
        this.HoldTimer := 0
        this.IsHeld := false
    }
}

/**
 * ログ出力関数
 * @param {string} message - ログメッセージ
 * @param {string} level - ログレベル (INFO, WARN, ERROR)
 */
Log(message, level := "INFO") {
    timestamp := FormatTime("yyyy-MM-dd HH:mm:ss.fff")
    OutputDebug("[" timestamp "] [" level "] " message)
}

/**
 * CapsLock キー押下ハンドラ
 * 単押し: CapsLock トグル
 * 長押し: Ctrl として機能
 * 二度押し: Escape として機能
 */
CapsLockHandler() {
    global CapsLockState, CapsLockConfig

    currentTime := A_TickCount
    timeSinceLastPress := currentTime - CapsLockState.LastPressTime

    ; 前回押下から一定時間経過していればリセット
    if (timeSinceLastPress > CapsLockConfig.DoubleTapTimeout) {
        CapsLockState.PressCount := 0
    }

    CapsLockState.PressCount++
    CapsLockState.LastPressTime := currentTime

    ; 長押し判定タイマー設定
    if (CapsLockState.HoldTimer) {
        CapsLockState.HoldTimer.Delete()
    }
    CapsLockState.HoldTimer := SetTimer(() => {
        CapsLockState.IsHeld := true
        Log("CapsLock: Hold detected, acting as Ctrl")
        ; Ctrl キーとして機能させる（実際の実装では Send "{Ctrl Down}" 等）
    }, CapsLockConfig.HoldThreshold)

    ; 二度押し判定
    if (CapsLockState.PressCount >= 2 && timeSinceLastPress <= CapsLockConfig.DoubleTapTimeout) {
        CapsLockState.HoldTimer.Delete()
        CapsLockState.Reset()
        Log("CapsLock: Double tap detected, acting as Escape")
        Send("{Escape}")
        return
    }

    ; 単押し判定（タイムアウト後）
    SetTimer(() => {
        if (!CapsLockState.IsHeld && CapsLockState.PressCount == 1) {
            CapsLockState.IsEnabled := !CapsLockState.IsEnabled
            Log("CapsLock: Single tap, toggled to " (CapsLockState.IsEnabled ? "ON" : "OFF"))
            Send("{CapsLock}")
        }
        CapsLockState.Reset()
    }, CapslockConfig.TapTimeout)
}

/**
 * CapsLock キー離上ハンドラ
 */
CapsLockUpHandler() {
    global CapsLockState

    if (CapsLockState.HoldTimer) {
        CapsLockState.HoldTimer.Delete()
        CapsLockState.HoldTimer := 0
    }

    if (CapsLockState.IsHeld) {
        ; 長押しだった場合: Ctrl キーアップ
        Log("CapsLock: Hold released")
        ; Send "{Ctrl Up}"
        CapsLockState.Reset()
    }
}

/**
 * 初期化処理
 */
Init() {
    Log("CapsLockEnhancer: Starting...")

    ; ホットキー登録
    Hotkey("CapsLock", "CapsLockHandler", "On")
    Hotkey("CapsLock Up", "CapsLockUpHandler", "On")

    ; 終了処理登録
    OnExit("Cleanup")

    Log("CapsLockEnhancer: Initialized")
}

/**
 * 終了処理
 */
Cleanup() {
    Log("CapsLockEnhancer: Shutting down...")
    Hotkey("CapsLock", "CapsLockHandler", "Off")
    Hotkey("CapsLock Up", "CapsLockUpHandler", "Off")
    CapsLockState.Reset()
}

/**
 * エントリーポイント
 */
Main() {
    Init()
}

Main()