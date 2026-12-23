// Port of :core:model ColorDifference.kt of the Android version.

import Foundation

/// compute_delta_e() of libslic3r's TexturePainting.cpp: the CIEDE2000
/// difference of the colour `rgb` of a painting and the filament colour
/// `filament`, both "#RRGGBB". The filament's colour goes through the floats
/// of parse_color_string() as the desktop app's does, and
/// calc_rgb_color_difference_by_ciede2000() of TextureToColor/ColorUtils.cpp
/// compares them, carried over unchanged.
public func deltaE2000(_ rgb: String, _ filament: String) -> Double {
    let first = parseRgb(rgb)
    let second = parseRgb(filament).map { Int((Float($0) / 255) * 255.0) }
    return ciede2000(rgbToLab(first), rgbToLab(second))
}

private func parseRgb(_ color: String) -> [Int] {
    // parse_color_string(): white unless "#RRGGBB".
    if color.utf16.count < 7 || color.utf16.first != "#".utf16.first { return [255, 255, 255] }
    guard let value = Int64(color.substring(1, 7), radix: 16) else { return [255, 255, 255] }
    return [Int((value >> 16) & 0xFF), Int((value >> 8) & 0xFF), Int(value & 0xFF)]
}

/// convert_rgb_to_xyz() and convert_xyz_to_lab() with the D65 white point.
private func rgbToLab(_ rgb: [Int]) -> [Double] {
    func gammaCorrect(_ component: Int) -> Double {
        let v = Double(component) / 255.0
        return v > 0.04045 ? pow((v + 0.055) / 1.055, 2.4) : v / 12.92
    }
    let r = gammaCorrect(rgb[0])
    let g = gammaCorrect(rgb[1])
    let b = gammaCorrect(rgb[2])
    let x = r * 0.4124564 + g * 0.3575761 + b * 0.1804375
    let y = r * 0.2126729 + g * 0.7151522 + b * 0.0721750
    let z = r * 0.0193339 + g * 0.1191920 + b * 0.9503041
    func f(_ t: Double) -> Double {
        let delta = 6.0 / 29.0
        return t > delta * delta * delta ? cbrt(t) : t / (3.0 * delta * delta) + 4.0 / 29.0
    }
    let fx = f(x / 0.95047)
    let fy = f(y / 1.0)
    let fz = f(z / 1.08883)
    return [116.0 * fy - 16.0, 500.0 * (fx - fy), 200.0 * (fy - fz)]
}

/// ciede2000() of ColorUtils.cpp.
func ciede2000(_ lab1: [Double], _ lab2: [Double]) -> Double {
    let l1 = lab1[0]
    let a1 = lab1[1]
    let b1 = lab1[2]
    let l2 = lab2[0]
    let a2 = lab2[1]
    let b2 = lab2[2]

    let c1 = sqrt(a1 * a1 + b1 * b1)
    let c2 = sqrt(a2 * a2 + b2 * b2)
    let cAvg = (c1 + c2) / 2.0

    let c7 = cAvg * cAvg * cAvg * cAvg * cAvg * cAvg * cAvg
    let g = 0.5 * (1.0 - sqrt(c7 / (c7 + 6103515625.0)))

    let a1Prime = (1.0 + g) * a1
    let a2Prime = (1.0 + g) * a2

    let c1Prime = sqrt(a1Prime * a1Prime + b1 * b1)
    let c2Prime = sqrt(a2Prime * a2Prime + b2 * b2)
    let cPrimeAvg = (c1Prime + c2Prime) / 2.0

    var h1Prime = atan2(b1, a1Prime)
    var h2Prime = atan2(b2, a2Prime)
    if h1Prime < 0 { h1Prime += 2 * Double.pi }
    if h2Prime < 0 { h2Prime += 2 * Double.pi }

    let dhPrime =
        if abs(h1Prime - h2Prime) <= Double.pi {
            h2Prime - h1Prime
        } else if h2Prime <= h1Prime {
            h2Prime - h1Prime + 2 * Double.pi
        } else {
            h2Prime - h1Prime - 2 * Double.pi
        }

    let dHPrime = 2.0 * sqrt(c1Prime * c2Prime) * sin(dhPrime / 2.0)
    let dLPrime = l2 - l1
    let dCPrime = c2Prime - c1Prime

    let hPrimeAvg = abs(h1Prime - h2Prime) > Double.pi ? (h1Prime + h2Prime + 2 * Double.pi) / 2.0 : (h1Prime + h2Prime) / 2.0

    // The sum in Kotlin's order, in steps the type checker takes quickly.
    var t: Double = 1.0 - 0.17 * cos(hPrimeAvg - Double.pi / 6.0)
    t = t + 0.24 * cos(2.0 * hPrimeAvg)
    t = t + 0.32 * cos(3.0 * hPrimeAvg + Double.pi / 30.0)
    t = t - 0.20 * cos(4.0 * hPrimeAvg - 3.0 * Double.pi / 6.0)

    let hPrimeAvgDeg = hPrimeAvg * 180.0 / Double.pi
    let cPrimeAvg7 = pow(cPrimeAvg, 7)
    let turn: Double = (60.0 * Double.pi / 180.0) * exp(-pow((hPrimeAvgDeg - 275.0) / 25.0, 2))
    let r = -2.0 * sqrt(cPrimeAvg7 / (cPrimeAvg7 + 6103515625.0)) * sin(turn)

    let lPrimeAvg = (l1 + l2) / 2.0
    let sl = 1.0 + 0.015 * pow(lPrimeAvg - 50.0, 2) / sqrt(20 + pow(lPrimeAvg - 50.0, 2))
    let sc = 1.0 + 0.045 * cPrimeAvg
    let sh = 1.0 + 0.015 * cPrimeAvg * t

    return sqrt(pow(dLPrime / sl, 2) + pow(dCPrime / sc, 2) + pow(dHPrime / sh, 2) + r * (dCPrime / sc) * (dHPrime / sh))
}
