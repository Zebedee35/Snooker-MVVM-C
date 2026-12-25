//
//  FocusLayout.swift
//  Snooker
//
//  A list with one tall row. Scrolling moves the tall row through the list, so
//  it goes from the first row at the top to the last one at the bottom. Two
//  neighbours always share the extra height, which keeps the total constant.
//

import UIKit

final class FocusLayout: UICollectionViewLayout {

    var rowHeight: CGFloat = 38 { didSet { invalidateLayout() } }
    var focusHeight: CGFloat = 100 { didSet { invalidateLayout() } }

    private var count = 0

    /// The row in focus; between two rows while scrolling.
    private(set) var focus: CGFloat = 0

    private var visibleHeight: CGFloat {
        guard let view = collectionView else { return 0 }
        return view.bounds.height - view.adjustedContentInset.top - view.adjustedContentInset.bottom
    }

    private var travel: CGFloat { max(0, collectionViewContentSize.height - visibleHeight) }

    override var collectionViewContentSize: CGSize {
        let height = count == 0 ? 0 : CGFloat(count - 1) * rowHeight + focusHeight
        return CGSize(width: collectionView?.bounds.width ?? 0, height: height)
    }

    override func prepare() {
        super.prepare()
        guard let view = collectionView else { return }
        count = view.numberOfSections == 0 ? 0 : view.numberOfItems(inSection: 0)
        let progress = travel > 0 ? (view.contentOffset.y + view.adjustedContentInset.top) / travel : 0
        focus = min(1, max(0, progress)) * CGFloat(max(0, count - 1))
    }

    /// Where to scroll so that a row is in focus.
    func offset(focusing index: Int) -> CGFloat {
        let top = collectionView?.adjustedContentInset.top ?? 0
        return count > 1 ? CGFloat(index) / CGFloat(count - 1) * travel - top : -top
    }

    /// The nearest place to come to rest with one row fully in focus.
    func restingOffset(near offset: CGFloat) -> CGFloat {
        guard count > 1, travel > 0 else { return offset }
        let top = collectionView?.adjustedContentInset.top ?? 0
        let index = ((offset + top) / travel * CGFloat(count - 1)).rounded()
        return self.offset(focusing: Int(min(CGFloat(count - 1), max(0, index))))
    }

    private func weight(_ index: Int) -> CGFloat { max(0, 1 - abs(CGFloat(index) - focus)) }

    private func frame(_ index: Int) -> CGRect {
        let extra = focusHeight - rowHeight
        // Extra height already spent on the rows above.
        let spent = min(1, max(0, CGFloat(index) - focus))
        return CGRect(x: 0, y: CGFloat(index) * rowHeight + spent * extra,
                      width: collectionViewContentSize.width, height: rowHeight + weight(index) * extra)
    }

    override func layoutAttributesForItem(at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
        let attributes = UICollectionViewLayoutAttributes(forCellWith: indexPath)
        attributes.frame = frame(indexPath.item)
        return attributes
    }

    override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
        guard count > 0 else { return [] }
        let first = max(0, Int((rect.minY - focusHeight) / rowHeight)), last = min(count - 1, Int(rect.maxY / rowHeight) + 1)
        guard first <= last else { return [] }
        return (first...last).compactMap { layoutAttributesForItem(at: IndexPath(item: $0, section: 0)) }
    }

    override func shouldInvalidateLayout(forBoundsChange newBounds: CGRect) -> Bool { true }
}
