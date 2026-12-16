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

func setAXPoint(_ element: AXUIElement, _ point: CGPoint) {
    var p = point
    if let val = AXValueCreate(.cgPoint, &p) {
        AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, val)
    }
}

func setAXSize(_ element: AXUIElement, _ size: CGSize) {
    var s = size
    if let val = AXValueCreate(.cgSize, &s) {
        AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, val)
    }
}

func displayID(for screen: NSScreen) -> CGDirectDisplayID? {
    return screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
}

func run() {
    // Check & prompt for Accessibility permission if not yet granted
    let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
    guard AXIsProcessTrustedWithOptions(options) else {
        // System prompt has been shown; exit cleanly so user can grant permission and click again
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

    var movedCount = 0

    for app in apps {
        let appEl = AXUIElementCreateApplication(app.processIdentifier)
        var windowsValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appEl, kAXWindowsAttribute as CFString, &windowsValue) == .success,
              let windows = windowsValue as? [AXUIElement] else {
            continue
        }

        for win in windows {
            if getAXBool(win, kAXMinimizedAttribute as CFString) == true {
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

            // Determine which screen currently owns most of this window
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

            // If window is already mostly on the built-in display, leave it alone
            if bestScreenIsBuiltIn && bestArea > 0 {
                continue
            }

            // Also double-check direct intersection with built-in frame in case window is off-screen
            let builtInOverlap = winRect.intersection(builtInFrameAX)
            let winArea = winRect.width * winRect.height
            if !builtInOverlap.isNull && (builtInOverlap.width * builtInOverlap.height) > (winArea * 0.5) {
                continue
            }

            // Clamp size to fit comfortably inside the built-in visible area
            let targetWidth = min(size.width, builtInVisibleAX.width)
            let targetHeight = min(size.height, builtInVisibleAX.height)
            let targetSize = CGSize(width: targetWidth, height: targetHeight)

            // Center on built-in display with a slight cascade offset so multiple windows stay visible
            let cascade = CGFloat((movedCount % 8) * 24)
            var targetX = builtInVisibleAX.minX + max(0, (builtInVisibleAX.width - targetWidth) / 2) + cascade
            var targetY = builtInVisibleAX.minY + max(0, (builtInVisibleAX.height - targetHeight) / 2) + cascade

            // Keep clamped inside builtInVisibleAX
            targetX = min(max(targetX, builtInVisibleAX.minX), builtInVisibleAX.maxX - targetWidth)
            targetY = min(max(targetY, builtInVisibleAX.minY), builtInVisibleAX.maxY - targetHeight)

            let targetPos = CGPoint(x: targetX, y: targetY)

            if targetSize != size {
                setAXSize(win, targetSize)
            }
            setAXPoint(win, targetPos)
            if targetSize != size {
                setAXSize(win, targetSize)
            }
            AXUIElementPerformAction(win, kAXRaiseAction as CFString)

            movedCount += 1
        }
    }
}

run()
