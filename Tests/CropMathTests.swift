import XCTest
import CoreGraphics
@testable import FotoKu

final class CropMathTests: XCTestCase {

    private let unit = CGRect(x: 0, y: 0, width: 1, height: 1)

    func testInscribedBoundsAtZeroAngleIsWholeImage() {
        let r = CropMath.inscribedBounds(imageAspect: 1.5, angleDegrees: 0)
        XCTAssertEqual(r.width, 1.0, accuracy: 0.001)
        XCTAssertEqual(r.height, 1.0, accuracy: 0.001)
        XCTAssertEqual(r.minX, 0.0, accuracy: 0.001)
    }

    func testInscribedBoundsShrinksWhenStraightening() {
        let r = CropMath.inscribedBounds(imageAspect: 1.5, angleDegrees: 15)
        XCTAssertLessThan(r.width, 1.0)
        XCTAssertGreaterThan(r.width, 0.3)
        XCTAssertEqual(r.midX, 0.5, accuracy: 0.001)
        XCTAssertEqual(r.midY, 0.5, accuracy: 0.001)
    }

    func testFitSquareInsideLandscapeImage() {
        let r = CropMath.fit(aspect: 1.0, imageAspect: 1.5, in: unit)
        XCTAssertEqual(r.height, 1.0, accuracy: 0.001)
        XCTAssertEqual(r.width, 2.0 / 3.0, accuracy: 0.001)
        XCTAssertEqual(r.midX, 0.5, accuracy: 0.001)
    }

    func testMoveStaysInsideBounds() {
        let start = CGRect(x: 0.2, y: 0.2, width: 0.4, height: 0.4)
        let out = CropMath.adjust(start: start, handle: CropHandle.move, dx: 5, dy: -5, bounds: unit, ratio: nil)
        XCTAssertEqual(out.maxX, 1.0, accuracy: 0.001)
        XCTAssertEqual(out.minY, 0.0, accuracy: 0.001)
        XCTAssertEqual(out.width, 0.4, accuracy: 0.001)
        XCTAssertEqual(out.height, 0.4, accuracy: 0.001)
    }

    func testFreeResizeOfRightEdge() {
        let start = CGRect(x: 0.1, y: 0.1, width: 0.4, height: 0.4)
        let out = CropMath.adjust(start: start, handle: CropHandle.right, dx: 0.2, dy: 0, bounds: unit, ratio: nil)
        XCTAssertEqual(out.minX, 0.1, accuracy: 0.001)
        XCTAssertEqual(out.width, 0.6, accuracy: 0.001)
        XCTAssertEqual(out.height, 0.4, accuracy: 0.001)
    }

    func testResizeNeverLeavesBounds() {
        let start = CGRect(x: 0.1, y: 0.1, width: 0.4, height: 0.4)
        let out = CropMath.adjust(start: start, handle: CropHandle.bottomRight, dx: 3, dy: 3, bounds: unit, ratio: nil)
        XCTAssertLessThanOrEqual(out.maxX, 1.0001)
        XCTAssertLessThanOrEqual(out.maxY, 1.0001)
    }

    func testLockedRatioIsKept() {
        let start = CGRect(x: 0.1, y: 0.1, width: 0.4, height: 0.2)
        let out = CropMath.adjust(start: start, handle: CropHandle.bottomRight, dx: 0.2, dy: 0,
                                  bounds: unit, ratio: 2.0)
        XCTAssertEqual(out.width / out.height, 2.0, accuracy: 0.01)
        XCTAssertEqual(out.minX, 0.1, accuracy: 0.001)
        XCTAssertEqual(out.minY, 0.1, accuracy: 0.001)
    }

    func testMinimumSizeIsRespected() {
        let start = CGRect(x: 0.1, y: 0.1, width: 0.4, height: 0.4)
        let out = CropMath.adjust(start: start, handle: CropHandle.right, dx: -5, dy: 0, bounds: unit, ratio: nil)
        XCTAssertGreaterThanOrEqual(out.width, CropMath.minSize - 0.0001)
    }

    func testHitTest() {
        let rect = CGRect(x: 100, y: 100, width: 200, height: 200)
        XCTAssertEqual(CropMath.hitTest(point: CGPoint(x: 102, y: 98), rect: rect, corner: 30, edge: 20),
                       CropHandle.topLeft)
        XCTAssertEqual(CropMath.hitTest(point: CGPoint(x: 100, y: 200), rect: rect, corner: 30, edge: 20),
                       CropHandle.left)
        XCTAssertEqual(CropMath.hitTest(point: CGPoint(x: 200, y: 200), rect: rect, corner: 30, edge: 20),
                       CropHandle.move)
        XCTAssertNil(CropMath.hitTest(point: CGPoint(x: 10, y: 10), rect: rect, corner: 30, edge: 20))
    }

    func testConstrainKeepsRectInside() {
        let r = CropMath.constrain(CGRect(x: 0.9, y: 0.9, width: 0.5, height: 0.5), to: unit)
        XCTAssertGreaterThanOrEqual(r.minX, -0.0001)
        XCTAssertGreaterThanOrEqual(r.minY, -0.0001)
        XCTAssertLessThanOrEqual(r.maxX, 1.0001)
        XCTAssertLessThanOrEqual(r.maxY, 1.0001)
    }
}
