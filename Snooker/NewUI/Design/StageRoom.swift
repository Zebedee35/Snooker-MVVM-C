//
//  StageRoom.swift
//  Snooker
//
//  How much room a screen has, and where it folds. Asked of the window, never
//  of the device: an iPad app in a narrow window is laid out like an iPhone.
//

import SwiftUI

/// Where a half open screen bends.
struct StageFold: Equatable {
    /// The axis the two halves follow each other along.
    let axis: Axis
    /// The crease itself. Colours may meet on it; text and faces keep `margin` away.
    let middle: CGFloat

    static let margin: CGFloat = 20

    /// Nil when the area lies on one side of the crease, or as good as.
    init?(_ region: CGRect, in size: CGSize) {
        axis = region.height > region.width ? .horizontal : .vertical
        middle = axis == .horizontal ? region.midX : region.midY
        let length = axis == .horizontal ? size.width : size.height
        guard middle >= 240, length - middle >= 240 else { return nil }
    }
}

struct StageRoom: Equatable {
    let size: CGSize
    /// Only while the screen is bent; one lying flat is a single surface.
    let fold: StageFold?

    init(_ size: CGSize, fold: StageFold? = nil) {
        self.size = size
        self.fold = fold
    }

    /// From here on there is width for larger faces and type.
    static let roomyWidth: CGFloat = 640

    var isRoomy: Bool { size.width >= Self.roomyWidth }
    /// The stage and its details side by side: there is the width, or a fold between them.
    var isWide: Bool { fold.map { $0.axis == .horizontal } ?? (isRoomy && size.width > size.height * 1.1) }
    /// Half open on a table: the players stand up, everything about them lies below the fold.
    var isTable: Bool { fold?.axis == .vertical }

    /// How wide the first of two sides is; a fold decides where there is one.
    func firstSide(_ width: CGFloat) -> CGFloat {
        if let fold, fold.axis == .horizontal { fold.middle } else { width }
    }

    /// How high the stage is; a fold decides where there is one.
    func stageHeight(_ height: CGFloat) -> CGFloat {
        if let fold, fold.axis == .vertical { fold.middle } else { height }
    }

    /// What to leave free before two equal columns, so that the space between them is on the fold.
    var columnsInset: CGFloat {
        if let fold, fold.axis == .horizontal { max(0, 2 * fold.middle - size.width) } else { 0 }
    }

    func pick<Value>(_ compact: Value, roomy: Value) -> Value { isRoomy ? roomy : compact }
}

extension GeometryProxy {
    /// The room in here. A screen that also draws under the bars passes how much it gains there.
    func stageRoom(adding insets: EdgeInsets = EdgeInsets()) -> StageRoom {
        let full = CGSize(width: size.width + insets.leading + insets.trailing, height: size.height + insets.top + insets.bottom)
        guard #available(iOS 27.1, *) else { return StageRoom(full) }
        let fold = reservedRegions(kind: .division).first.flatMap {
            StageFold($0.frame.offsetBy(dx: insets.leading, dy: insets.top), in: full)
        }
        return StageRoom(full, fold: fold)
    }
}

extension UIView {
    /// The room in here. Read in a layout pass, which runs again when the screen bends.
    var stageRoom: StageRoom {
        guard #available(iOS 27.1, *) else { return StageRoom(bounds.size) }
        return StageRoom(bounds.size, fold: reservedRegions(kind: .division).first.flatMap { StageFold($0.frame, in: bounds.size) })
    }
}
