import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

// Convert an NSScreen rect (Cocoa bottom-left origin) to Quartz/AX coordinates (top-left origin of primary screen)
func cocoaToAX(_ rect: CGRect, primaryHeight: CGFloat) -> CGRect {
    return CGRect(
        x: rect.origin.x,
        y: primaryHeight - rect.maxY,
        width: rect.width,
        height: rect.height
    )
}

func getAXPoint(_ element: AXUIElement, _ attr: CFString) -> CGPoint? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, attr, &value) == .success,
          let axVal = value,
          CFGetTypeID(axVal) == AXValueGetTypeID() else {
        return nil
    }
    var point = CGPoint.zero
    guard AXValueGetValue(axVal as! AXValue, .cgPoint, &point) else { return nil }
    return point
}

func getAXSize(_ element: AXUIElement, _ attr: CFString) -> CGSize? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, attr, &value) == .success,
          let axVal = value,
          CFGetTypeID(axVal) == AXValueGetTypeID() else {
        return nil
    }
    var size = CGSize.zero
    guard AXValueGetValue(axVal as! AXValue, .cgSize, &size) else { return nil }
    return size
}

func getAXBool(_ element: AXUIElement, _ attr: CFString) -> Bool? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, attr, &value) == .success else {
        return nil
    }
    return value as? Bool
}

func getAXString(_ element: AXUIElement, _ attr: CFString) -> String? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, attr, &value) == .success else {
        return nil
    }
    return value as? String
}

@discardableResult
func setAXPoint(_ element: AXUIElement, _ point: CGPoint) -> AXError {
    var p = point
    guard let val = AXValueCreate(.cgPoint, &p) else { return .failure }
    return AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, val)
}

@discardableResult
func setAXSize(_ element: AXUIElement, _ size: CGSize) -> AXError {
    var s = size
    guard let val = AXValueCreate(.cgSize, &s) else { return .failure }
    return AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, val)
}

func displayID(for screen: NSScreen) -> CGDirectDisplayID? {
    return screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
}

let kAXFullScreenAttr = "AXFullScreen" as CFString

func pressExitFullScreenMenuItem(_ appEl: AXUIElement) -> Bool {
    var menuBarRef: CFTypeRef?
    guard AXUIElementCopyAttributeValue(appEl, kAXMenuBarAttribute as CFString, &menuBarRef) == .success,
          let menuBar = menuBarRef,
          CFGetTypeID(menuBar) == AXUIElementGetTypeID() else {
        return false
    }
    var topItemsRef: CFTypeRef?
    guard AXUIElementCopyAttributeValue(menuBar as! AXUIElement, kAXChildrenAttribute as CFString, &topItemsRef) == .success,
          let topItems = topItemsRef as? [AXUIElement] else {
        return false
    }
    let targets: Set<String> = ["exit full screen", "exit fullscreen", "leave full screen"]
    for topItem in topItems.dropFirst() {
        var subMenusRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(topItem, kAXChildrenAttribute as CFString, &subMenusRef) == .success,
              let subMenus = subMenusRef as? [AXUIElement],
              let menu = subMenus.first else {
            continue
        }
        var itemsRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(menu, kAXChildrenAttribute as CFString, &itemsRef) == .success,
              let items = itemsRef as? [AXUIElement] else {
            continue
        }
        for item in items {
            if let title = getAXString(item, kAXTitleAttribute as CFString)?.lowercased(),
               targets.contains(title),
               AXUIElementPerformAction(item, kAXPressAction as CFString) == .success {
                return true
            }
        }
    }
    return false
}

func exitFullScreen(_ win: AXUIElement, appEl: AXUIElement) {
    if AXUIElementSetAttributeValue(win, kAXFullScreenAttr, kCFBooleanFalse) == .success {
        Thread.sleep(forTimeInterval: 0.2)
        if getAXBool(win, kAXFullScreenAttr) != true {
            return
        }
    }

    var btnValue: CFTypeRef?
    if AXUIElementCopyAttributeValue(win, kAXFullScreenButtonAttribute as CFString, &btnValue) == .success,
       let btn = btnValue,
       CFGetTypeID(btn) == AXUIElementGetTypeID(),
       AXUIElementPerformAction(btn as! AXUIElement, kAXPressAction as CFString) == .success {
        Thread.sleep(forTimeInterval: 0.2)
        if getAXBool(win, kAXFullScreenAttr) != true {
            return
        }
    }

    _ = pressExitFullScreenMenuItem(appEl)
}

func isOnBuiltInDisplay(_ winRect: CGRect,
                        allScreenFramesAX: [(isBuiltIn: Bool, rect: CGRect)],
                        builtInFrameAX: CGRect) -> Bool {
    var bestScreenIsBuiltIn = false
    var bestArea: CGFloat = -1

    for s in allScreenFramesAX {
        let intersection = winRect.intersection(s.rect)
        let area = intersection.isNull ? 0 : (intersection.width * intersection.height)
        if area > bestArea {
            bestArea = area
            bestScreenIsBuiltIn = s.isBuiltIn
        }
    }

    if bestScreenIsBuiltIn && bestArea > 0 {
        return true
    }

    let builtInOverlap = winRect.intersection(builtInFrameAX)
    let winArea = winRect.width * winRect.height
    if !builtInOverlap.isNull && (builtInOverlap.width * builtInOverlap.height) > (winArea * 0.5) {
        return true
    }

    return false
}

func collectAppWindows(_ appEl: AXUIElement) -> [AXUIElement] {
    var result: [AXUIElement] = []

    func appendUnique(_ candidate: AXUIElement) {
        if !result.contains(where: { CFEqual($0, candidate) }) {
            result.append(candidate)
        }
    }

    var windowsValue: CFTypeRef?
    if AXUIElementCopyAttributeValue(appEl, kAXWindowsAttribute as CFString, &windowsValue) == .success,
       let windows = windowsValue as? [AXUIElement] {
        for w in windows { appendUnique(w) }
    }

    for attr in [kAXMainWindowAttribute as CFString, kAXFocusedWindowAttribute as CFString] {
        var val: CFTypeRef?
        if AXUIElementCopyAttributeValue(appEl, attr, &val) == .success,
           let w = val,
           CFGetTypeID(w) == AXUIElementGetTypeID() {
            appendUnique(w as! AXUIElement)
        }
    }

    return result
}

func run() {
    // Check & prompt for Accessibility permission if not yet granted
    let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
    guard AXIsProcessTrustedWithOptions(options) else {
        return
    }

    let screens = NSScreen.screens
    guard !screens.isEmpty else { return }

    let primaryHeight = screens[0].frame.height

    // Find the built-in MacBook display
    guard let builtInScreen = screens.first(where: { screen in
        guard let id = displayID(for: screen) else { return false }
        return CGDisplayIsBuiltin(id) != 0
    }) else {
        return
    }

    let builtInFrameAX = cocoaToAX(builtInScreen.frame, primaryHeight: primaryHeight)
    let builtInVisibleAX = cocoaToAX(builtInScreen.visibleFrame, primaryHeight: primaryHeight)

    let allScreenFramesAX: [(isBuiltIn: Bool, rect: CGRect)] = screens.map { screen in
        let id = displayID(for: screen)
        let isBuiltIn = (id != nil && CGDisplayIsBuiltin(id!) != 0)
        return (isBuiltIn, cocoaToAX(screen.frame, primaryHeight: primaryHeight))
    }

    let myPID = ProcessInfo.processInfo.processIdentifier
    let apps = NSWorkspace.shared.runningApplications.filter {
        $0.activationPolicy == .regular && $0.processIdentifier != myPID
    }

    var windowsToMove: [(appEl: AXUIElement, win: AXUIElement, size: CGSize, exitedFullScreen: Bool)] = []
    var exitingFullScreenWindows: [AXUIElement] = []

    for app in apps {
        let appEl = AXUIElementCreateApplication(app.processIdentifier)
        let windows = collectAppWindows(appEl)
        if windows.isEmpty {
            continue
        }

        for win in windows {
            if getAXBool(win, kAXMinimizedAttribute as CFString) == true {
                continue
            }

            // Skip non-window desktop elements (such as Finder's spanning desktop scroll area)
            if let role = getAXString(win, kAXRoleAttribute as CFString), role != (kAXWindowRole as String) {
                continue
            }
            if getAXString(win, kAXSubroleAttribute as CFString) == "AXDesktop" {
                continue
            }

            guard let pos = getAXPoint(win, kAXPositionAttribute as CFString),
                  let size = getAXSize(win, kAXSizeAttribute as CFString) else {
                continue
            }

            // Skip tiny utility/invisible windows
            if size.width < 50 || size.height < 50 {
                continue
            }

            let winRect = CGRect(origin: pos, size: size)
            if isOnBuiltInDisplay(winRect, allScreenFramesAX: allScreenFramesAX, builtInFrameAX: builtInFrameAX) {
                continue
            }

            let wasFullScreen = (getAXBool(win, kAXFullScreenAttr) == true)
            if wasFullScreen {
                exitFullScreen(win, appEl: appEl)
                exitingFullScreenWindows.append(win)
            }

            windowsToMove.append((appEl: appEl, win: win, size: size, exitedFullScreen: wasFullScreen))
        }
    }

    // Wait for any macOS fullscreen Space exit animations to finish
    if !exitingFullScreenWindows.isEmpty {
        let deadline = Date().addingTimeInterval(2.5)
        while Date() < deadline {
            let stillFullScreen = exitingFullScreenWindows.contains {
                getAXBool($0, kAXFullScreenAttr) == true
            }
            if !stillFullScreen {
                break
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
        Thread.sleep(forTimeInterval: 0.35)
    }

    var movedCount = 0

    for item in windowsToMove {
        let win = item.win
        let cascade = CGFloat((movedCount % 8) * 24)
        let maxAttempts = item.exitedFullScreen ? 12 : 2
        var didMove = false

        for attempt in 1...maxAttempts {
            if attempt == 4 && getAXBool(win, kAXFullScreenAttr) == true {
                exitFullScreen(win, appEl: item.appEl)
                Thread.sleep(forTimeInterval: 0.4)
            }

            let currentSize = getAXSize(win, kAXSizeAttribute as CFString) ?? item.size
            if let currentPos = getAXPoint(win, kAXPositionAttribute as CFString) {
                let currentRect = CGRect(origin: currentPos, size: currentSize)
                if attempt > 1 && isOnBuiltInDisplay(currentRect, allScreenFramesAX: allScreenFramesAX, builtInFrameAX: builtInFrameAX) {
                    didMove = true
                    break
                }
            }

            // Clamp size to fit comfortably inside the built-in visible area
            let targetWidth = min(currentSize.width, builtInVisibleAX.width)
            let targetHeight = min(currentSize.height, builtInVisibleAX.height)
            let targetSize = CGSize(width: targetWidth, height: targetHeight)

            // Center on built-in display with a slight cascade offset so multiple windows stay visible
            var targetX = builtInVisibleAX.minX + max(0, (builtInVisibleAX.width - targetWidth) / 2) + cascade
            var targetY = builtInVisibleAX.minY + max(0, (builtInVisibleAX.height - targetHeight) / 2) + cascade
            targetX = min(max(targetX, builtInVisibleAX.minX), builtInVisibleAX.maxX - targetWidth)
            targetY = min(max(targetY, builtInVisibleAX.minY), builtInVisibleAX.maxY - targetHeight)
            let targetPos = CGPoint(x: targetX, y: targetY)

            if targetSize != currentSize {
                setAXSize(win, targetSize)
            }
            setAXPoint(win, targetPos)
            if targetSize != currentSize {
                setAXSize(win, targetSize)
            }

            if let verifyPos = getAXPoint(win, kAXPositionAttribute as CFString),
               let verifySize = getAXSize(win, kAXSizeAttribute as CFString) {
                let verifyRect = CGRect(origin: verifyPos, size: verifySize)
                if isOnBuiltInDisplay(verifyRect, allScreenFramesAX: allScreenFramesAX, builtInFrameAX: builtInFrameAX) {
                    didMove = true
                    break
                }
            }

            if attempt < maxAttempts {
                Thread.sleep(forTimeInterval: 0.15)
            }
        }

        if didMove {
            AXUIElementPerformAction(win, kAXRaiseAction as CFString)
            movedCount += 1
        }
    }
}

run()
