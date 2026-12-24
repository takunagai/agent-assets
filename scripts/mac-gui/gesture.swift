// 長押し・ドラッグ・スクロール（click ヘルパーで足りない操作用。座標はグローバル座標・ポイント）
// 使い方: gesture press <x> <y> <秒> | gesture drag <x1> <y1> <x2> <y2> <秒> | gesture scroll <x> <y> <量（正で上へ）>
import CoreGraphics
import Foundation

func fail() -> Never {
    print("usage: gesture press <x> <y> <sec> | drag <x1> <y1> <x2> <y2> <sec> | scroll <x> <y> <amount>")
    exit(1)
}
func mouse(_ type: CGEventType, _ point: CGPoint) {
    CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
}

let args = CommandLine.arguments
guard args.count >= 2 else { fail() }
let values = args.dropFirst(2).compactMap { Double($0) }
let expected = ["press": 3, "drag": 5, "scroll": 3]
guard let count = expected[args[1]], values.count == count, args.count == count + 2,
      values.allSatisfy({ $0.isFinite && abs($0) < 100_000 }) else { fail() }
let start = CGPoint(x: values[0], y: values[1])
if args[1] != "scroll" {
    guard let seconds = values.last, seconds >= 0, seconds <= 30 else { fail() }
}

mouse(.mouseMoved, start)
usleep(150_000)
switch args[1] {
case "press":
    mouse(.leftMouseDown, start)
    usleep(UInt32(values[2] * 1_000_000))
    mouse(.leftMouseUp, start)
case "drag":
    let end = CGPoint(x: values[2], y: values[3])
    let steps = 40
    mouse(.leftMouseDown, start)
    usleep(80_000)
    for step in 1...steps {
        let ratio = Double(step) / Double(steps)
        mouse(.leftMouseDragged, CGPoint(x: start.x + (end.x - start.x) * ratio, y: start.y + (end.y - start.y) * ratio))
        usleep(UInt32(values[4] * 1_000_000 / Double(steps)))
    }
    mouse(.leftMouseUp, end)
default:
    let total = Int32(values[2])
    let steps: Int32 = 10
    for step in 1...steps {
        let delta = total * step / steps - total * (step - 1) / steps
        CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: delta, wheel2: 0, wheel3: 0)?.post(tap: .cghidEventTap)
        usleep(20_000)
    }
}
