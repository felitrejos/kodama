import AppKit
import ApplicationServices
// tap <pid> icon|<x>,<y> [right]
let a = CommandLine.arguments
func attr(_ e: AXUIElement, _ n: String) -> AnyObject? { var v: AnyObject?; AXUIElementCopyAttributeValue(e, n as CFString, &v); return v }
var point = CGPoint.zero
if a[2] == "icon" {
    let app = AXUIElementCreateApplication(pid_t(a[1])!)
    guard let bar = attr(app, "AXExtrasMenuBar"), let item = (attr(bar as! AXUIElement, kAXChildrenAttribute) as? [AXUIElement])?.first else { print("no icon"); exit(1) }
    var p = CGPoint.zero, s = CGSize.zero
    AXValueGetValue(attr(item, kAXPositionAttribute) as! AXValue, .cgPoint, &p)
    AXValueGetValue(attr(item, kAXSizeAttribute) as! AXValue, .cgSize, &s)
    print("icon at", p, s)
    point = CGPoint(x: p.x + s.width / 2, y: p.y + s.height / 2)
} else {
    let c = a[2].split(separator: ",").map { Double($0)! }
    point = CGPoint(x: c[0], y: c[1])
}
let right = a.count > 3
let source = CGEventSource(stateID: .hidSystemState)
CGEvent(mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
usleep(200_000)
CGEvent(mouseEventSource: source, mouseType: right ? .rightMouseDown : .leftMouseDown, mouseCursorPosition: point, mouseButton: right ? .right : .left)?.post(tap: .cghidEventTap)
usleep(60_000)
CGEvent(mouseEventSource: source, mouseType: right ? .rightMouseUp : .leftMouseUp, mouseCursorPosition: point, mouseButton: right ? .right : .left)?.post(tap: .cghidEventTap)
usleep(100_000)
print("tapped", point, right ? "right" : "left")
