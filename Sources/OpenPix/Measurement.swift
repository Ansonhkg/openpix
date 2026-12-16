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

  // A box around text often has no continuous edge. Sample its perimeter,
  // then trim the background to the first connected pixels on each side.
  private func enclosedContent(_ rect: CGRect, threshold: Int) -> CGRect? {
    let x0 = max(0, Int((rect.minX * sx).rounded(.down)))
    let x1 = min(width, Int((rect.maxX * sx).rounded(.up)))
    let y0 = max(0, Int((rect.minY * sy).rounded(.down)))
    let y1 = min(height, Int((rect.maxY * sy).rounded(.up)))
    guard x1 - x0 >= 3, y1 - y0 >= 3 else { return nil }
    var samples = [Int]()
    for k in 0..<32 {
      let x = x0 + (x1 - x0 - 1) * k / 31
      let y = y0 + (y1 - y0 - 1) * k / 31
      samples += [y0 * width + x, (y1 - 1) * width + x, y * width + x0, y * width + x1 - 1]
    }
    // Select a representative border color even if one corner is covered.
    let candidates = [samples[0], samples[1], samples[124], samples[125], samples[64]]
    func support(_ i: Int) -> Int {
      samples.reduce(0) { $0 + (contrast(i, $1) < threshold ? 1 : 0) }
    }
    guard let base = candidates.max(by: { support($0) < support($1) }),
      support(base) * 10 >= samples.count * 9
    else { return nil }

    func ink(_ x: Int, _ y: Int) -> Bool {
      let i = y * width + x
      guard contrast(base, i) >= threshold else { return false }
      return (x + 1 < x1 && contrast(base, i + 1) >= threshold)
        || (x > x0 && contrast(base, i - 1) >= threshold)
        || (y + 1 < y1 && contrast(base, i + width) >= threshold)
        || (y > y0 && contrast(base, i - width) >= threshold)
    }
    func row(_ y: Int) -> Bool {
      for x in x0..<x1 where ink(x, y) { return true }
      return false
    }
    guard let top = (y0..<y1).first(where: row),
      let bottom = (top..<y1).last(where: row)
    else { return nil }
    func column(_ x: Int) -> Bool {
      for y in top...bottom where ink(x, y) { return true }
      return false
    }
    guard let left = (x0..<x1).first(where: column),
      let right = (left..<x1).last(where: column)
    else { return nil }
    // A clipped shape needs the original outward edge search.
    guard left > x0, right < x1 - 1, top > y0, bottom < y1 - 1 else { return nil }
    return CGRect(
      x: CGFloat(left) / sx, y: CGFloat(top) / sy,
      width: CGFloat(right + 1 - left) / sx, height: CGFloat(bottom + 1 - top) / sy)
  }

  // Vote along each side. A short text stroke should not beat a long object edge.
  func edge(
    _ value: CGFloat, range: ClosedRange<CGFloat>, xAxis: Bool,
    threshold: Int, inward: CGFloat
  ) -> CGFloat {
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
    let content =
      snap
      ? enclosedContent(
        CGRect(
          x: x.lowerBound, y: y.lowerBound,
          width: x.upperBound - x.lowerBound, height: y.upperBound - y.lowerBound),
        threshold: threshold) : nil
    func adjust(_ r: ClosedRange<CGFloat>, _ other: ClosedRange<CGFloat>, _ axis: Bool)
      -> ClosedRange<CGFloat>
    {
      func match(_ n: CGFloat) -> CGFloat {
        let guides = axis ? xs : ys
        if let g = guides.min(by: { abs($0 - n) < abs($1 - n) }), abs(g - n) <= 8 { return g }
        if let content {
          if axis { return n == r.lowerBound ? content.minX : content.maxX }
          return n == r.lowerBound ? content.minY : content.maxY
        }
        return edge(
          n, range: other, xAxis: axis, threshold: threshold,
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
