import CoreGraphics
import Foundation
import ImageIO
import ScreenCaptureKit
import Testing

@testable import OpenPix

func sample(_ scale: Int = 1) throws -> Pixels {
  let c = try #require(
    CGContext(
      data: nil, width: 640 * scale, height: 360 * scale, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
  )
  c.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
  c.setFillColor(red: 0.1, green: 0.1, blue: 0.1, alpha: 1)
  c.fill(CGRect(x: 0, y: 0, width: 640, height: 360))
  c.setFillColor(red: 0.16, green: 0.16, blue: 0.16, alpha: 1)
  c.fill(CGRect(x: 95, y: 221, width: 420, height: 42))
  c.setFillColor(red: 0.8, green: 0.1, blue: 0.1, alpha: 1)
  c.fill(CGRect(x: 100, y: 226, width: 410, height: 32))
  let image = try #require(c.makeImage())
  return try #require(Pixels(image, size: CGSize(width: 640, height: 360)))
}

@Test(arguments: [1, 2]) func edges(_ scale: Int) throws {
  let p = try sample(scale)
  let center = CGPoint(x: 300, y: 120)
  #expect(p.span(center, horizontal: true, threshold: 16, guides: []) == 100...510)
  #expect(p.span(center, horizontal: false, threshold: 16, guides: []) == 102...134)
  #expect(p.span(center, horizontal: true, threshold: 16, guides: [120, 320]) == 120...320)
  let outside = CGPoint(x: 60, y: 120)
  #expect(p.span(outside, horizontal: true, threshold: 5, guides: []) == 0...95)
  #expect(p.span(outside, horizontal: true, threshold: 40, guides: []) == 0...100)
  #expect(p.span(CGPoint(x: 640, y: 360), horizontal: true, threshold: 16, guides: []) == 0...640)
}
@Test func drag() throws {
  let p = try sample(2)
  func drag(_ square: Bool = false, _ snap: Bool = true, _ guides: [CGFloat] = []) -> CGRect {
    p.selection(
      CGPoint(x: 515, y: 138), CGPoint(x: 96, y: 99), threshold: 40, xs: guides, ys: [],
      square: square, snap: snap)
  }
  #expect(drag() == CGRect(x: 100, y: 102, width: 410, height: 32))
  #expect(drag(false, false) == CGRect(x: 96, y: 99, width: 419, height: 39))
  #expect(drag(false, true, [92]).minX == 92)
  let loose = p.selection(
    CGPoint(x: 45, y: 72), CGPoint(x: 568, y: 175), threshold: 40, xs: [], ys: [], square: false,
    snap: true)
  #expect(loose == CGRect(x: 100, y: 102, width: 410, height: 32))
  #expect(drag(true).width == drag(true).height)
}
@Test(.enabled(if: ProcessInfo.processInfo.environment["OPENPIX_REFERENCE"] != nil))
func referenceImage() throws {
  guard let path = ProcessInfo.processInfo.environment["OPENPIX_REFERENCE"] else { return }
  let src = try #require(CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil))
  let image = try #require(CGImageSourceCreateImageAtIndex(src, 0, nil))
  let p = try #require(
    Pixels(image, size: CGSize(width: image.width / 2, height: image.height / 2)))
  let v = p.span(CGPoint(x: 688, y: 300), horizontal: false, threshold: 12, guides: [])
  print("Reference vertical span", v)
  #expect(abs(v.lowerBound - 84) < 3)
  #expect(abs(v.upperBound - 402) < 2)
  let bottom = p.span(CGPoint(x: 688, y: 420), horizontal: false, threshold: 12, guides: [])
  print("Reference lower span", bottom)
  #expect(abs(bottom.upperBound - 450) < 2)
  #expect(abs((bottom.upperBound - v.lowerBound) - 368) <= 3)
}

@Test func screenCaptureDenial() {
  let error = NSError(domain: SCStreamErrorDomain, code: -3801)
  let text = captureFailureMessage(error, path: "/Example/OpenPix.app")
  #expect(text.contains("Screen & System Audio Recording"))
  #expect(text.contains("/Example/OpenPix.app"))
  #expect(text.contains("-3801"))
}

@Test func unrelatedCaptureFailure() {
  for error in [
    NSError(domain: "Other", code: -3801), NSError(domain: SCStreamErrorDomain, code: -3802),
  ] {
    let text = captureFailureMessage(error, path: "/Example/OpenPix.app")
    #expect(!text.contains("System Settings"))
    #expect(text.contains(error.domain))
    #expect(text.contains(String(error.code)))
  }
}

@Test(arguments: [1, 2]) func narrowStrokesAndDescenders(_ scale: Int) throws {
  let c = try #require(
    CGContext(
      data: nil, width: 300 * scale, height: 120 * scale, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
  )
  c.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
  c.setFillColor(red: 0.1, green: 0.1, blue: 0.1, alpha: 1)
  c.fill(CGRect(x: 0, y: 0, width: 300, height: 120))
  c.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
  for x in stride(from: 20, to: 260, by: 10) {
    c.fill(CGRect(x: x, y: 48, width: 6, height: 18))
  }
  c.fill(CGRect(x: 30, y: 42, width: 2, height: 14))
  c.fill(CGRect(x: 250, y: 60, width: 2, height: 15))
  c.fill(CGRect(x: 271, y: 49, width: 2, height: 2))
  c.fill(CGRect(x: 12, y: 69, width: 2, height: 2))
  let image = try #require(c.makeImage())
  let p = try #require(Pixels(image, size: CGSize(width: 300, height: 120)))
  let box = p.selection(
    CGPoint(x: 287, y: 96), CGPoint(x: 5, y: 30), threshold: 12, xs: [], ys: [], square: false,
    snap: true)
  #expect(box == CGRect(x: 12, y: 45, width: 261, height: 33))
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["OPENPIX_TEXT_REFERENCE"] != nil))
func twoLineText() throws {
  guard let path = ProcessInfo.processInfo.environment["OPENPIX_TEXT_REFERENCE"] else { return }
  let src = try #require(CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil))
  let image = try #require(CGImageSourceCreateImageAtIndex(src, 0, nil))
  let p = try #require(Pixels(image, size: CGSize(width: 290, height: 62)))
  // Leave out the existing vertical guide at the far left of the reference.
  let box = p.selection(
    CGPoint(x: 3, y: 2), CGPoint(x: 277, y: 60), threshold: 12, xs: [], ys: [], square: false,
    snap: true)
  print("Text reference in points", box)
  #expect(abs(box.minX - 6) <= 0.5)
  #expect(abs(box.maxX - 269) <= 0.5)
  #expect(abs(box.minY - 5) <= 0.5)
  #expect(abs(box.maxY - 57.5) <= 0.5)
}
