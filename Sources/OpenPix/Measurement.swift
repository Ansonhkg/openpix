import CoreGraphics

struct Pixels {
  let width: Int, height: Int
  let sx: CGFloat, sy: CGFloat
  let bytes: [UInt8]
  let size: CGSize

  init?(_ image: CGImage, size: CGSize) {
    let w = image.width
    let h = image.height
    var buffer = [UInt8](repeating: 0, count: w * h * 4)
    let ok = buffer.withUnsafeMutableBytes { memory -> Bool in
      guard
        let context = CGContext(
          data: memory.baseAddress, width: w, height: h,
          bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
      else { return false }
      context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
      return true
    }
    guard ok else { return nil }
    width = w
    height = h
    bytes = buffer
    self.size = size
    sx = CGFloat(w) / size.width
    sy = CGFloat(h) / size.height
  }

  // Compare both the previous pixel and the starting colour to catch soft edges.
  func contrast(_ a: Int, _ b: Int) -> Int {
    let i = a * 4
    let j = b * 4
    return max(
      abs(Int(bytes[i]) - Int(bytes[j])), abs(Int(bytes[i + 1]) - Int(bytes[j + 1])),
      abs(Int(bytes[i + 2]) - Int(bytes[j + 2])))
  }

  func span(_ p: CGPoint, horizontal: Bool, threshold: Int, guides: [CGFloat]) -> ClosedRange<
    CGFloat
  > {
    let x = min(width - 1, max(0, Int(p.x * sx)))
    let y = min(height - 1, max(0, Int(p.y * sy)))
    let origin = y * width + x
    let step = horizontal ? 1 : width
    let start = horizontal ? x : y
    let end = horizontal ? width : height
    let scale = horizontal ? sx : sy
    func limit(_ direction: Int) -> CGFloat {
      var index = origin
      var pos = start
      while pos + direction >= 0 && pos + direction < end {
        let next = index + direction * step
        if contrast(index, next) >= threshold || contrast(origin, next) >= threshold * 2 { break }
        index = next
        pos += direction
      }
      return CGFloat(pos + (direction == 1 ? 1 : 0)) / scale
    }
    let cursor = horizontal ? p.x : p.y
    var lo = limit(-1)
    var hi = limit(1)
    for g in guides {
      if g <= cursor { lo = max(lo, g) } else { hi = min(hi, g) }
    }
    return lo...hi
  }

  // Vote along each side. A short text stroke should not beat a long object edge.
  func edge(
    _ value: CGFloat, range: ClosedRange<CGFloat>, xAxis: Bool,
    threshold: Int, guides: [CGFloat], inward: CGFloat
  ) -> CGFloat {
    if let g = guides.min(by: { abs($0 - value) < abs($1 - value) }), abs(g - value) <= 8 {
      return g
    }
    let scale = xAxis ? sx : sy
    let other = xAxis ? sy : sx
    // Search farther inside the drag than outside. Stop before the opposite half.
    let reach = min(96, abs(inward) * 0.48)
    let low = max(1, Int((value - (inward < 0 ? max(14, reach) : 14)) * scale))
    let high = min(
      (xAxis ? width : height) - 1, Int((value + (inward > 0 ? max(14, reach) : 14)) * scale))
    guard low <= high else { return value }
    var best = value
    var score = 0.0
    let count = min(64, max(1, Int((range.upperBound - range.lowerBound) * other)))
    for i in low...high {
      var votes = 0
      for k in 0..<count {
        let t = (CGFloat(k) + 0.5) / CGFloat(count)
        let j = min(
          (xAxis ? height : width) - 1,
          max(0, Int((range.lowerBound * (1 - t) + range.upperBound * t) * other)))
        let b = xAxis ? j * width + i : i * width + j
        if contrast(b, b - (xAxis ? 1 : width)) >= threshold { votes += 1 }
      }
      let candidate = CGFloat(i) / scale
      let weight = Double(votes) / (1 + abs(candidate - value) / 16)
      if votes * 8 >= count && weight > score {
        best = candidate
        score = weight
      }
    }
    return best
  }

  func selection(
    _ a: CGPoint, _ b: CGPoint, threshold: Int, xs: [CGFloat], ys: [CGFloat],
    square: Bool, snap: Bool
  ) -> CGRect {
    var x = min(a.x, b.x)...max(a.x, b.x)
    var y = min(a.y, b.y)...max(a.y, b.y)
    func adjust(_ r: ClosedRange<CGFloat>, _ other: ClosedRange<CGFloat>, _ axis: Bool)
      -> ClosedRange<CGFloat>
    {
      func match(_ n: CGFloat) -> CGFloat {
        edge(
          n, range: other, xAxis: axis, threshold: threshold, guides: axis ? xs : ys,
          inward: (r.upperBound - n) + (r.lowerBound - n))
      }
      let l = match(r.lowerBound)
      let h = match(r.upperBound)
      return l < h ? l...h : r
    }
    if snap {
      let previous = x
      x = adjust(x, y, true)
      y = adjust(y, previous, false)
    }
    let w = x.upperBound - x.lowerBound
    let h = y.upperBound - y.lowerBound
    if !square { return CGRect(x: x.lowerBound, y: y.lowerBound, width: w, height: h) }
    let side = min(
      max(w, h), a.x > b.x ? x.upperBound : size.width - x.lowerBound,
      a.y > b.y ? y.upperBound : size.height - y.lowerBound)
    return CGRect(
      x: a.x > b.x ? x.upperBound - side : x.lowerBound,
      y: a.y > b.y ? y.upperBound - side : y.lowerBound, width: side, height: side)
  }
}
