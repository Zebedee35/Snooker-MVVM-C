//
//  StageRoom.swift
//  Snooker
//
//  How much room a screen has. Asked of the window, never of the device: an
//  iPad app in a narrow window is laid out like an iPhone.
//

import CoreGraphics

struct StageRoom: Equatable {
    let size: CGSize

    init(_ size: CGSize) { self.size = size }

    /// Enough width for larger faces and type.
    var isRoomy: Bool { size.width >= 700 }
    /// Enough width to put the stage and its details side by side.
    var isWide: Bool { size.width >= 900 && size.width > size.height * 1.1 }

    func pick<Value>(_ compact: Value, roomy: Value) -> Value { isRoomy ? roomy : compact }
}
