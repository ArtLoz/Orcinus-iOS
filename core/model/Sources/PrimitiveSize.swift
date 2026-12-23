// Port of :core:model PrimitiveSize.kt of the Android version.

import Foundation

/// PrimitiveSizeDialog::Field: a dimension the dialog asks for, by its label (a msgid) and its value in millimetres.
public struct PrimitiveSizeField: Hashable, Sendable {
    public var label: String
    public var value: Double

    public init(label: String, value: Double) {
        self.label = label
        self.value = value
    }
}

/// primitive_size_fields() of GUI_ObjectList.cpp: the dimensions the size
/// dialog asks for of a `shape`, filled with its default size; `side` is
/// get_size_proportional_to_max_bed_size(0.1). None for a shape sized another
/// way (a slab).
public func primitiveSizeFields(_ shape: String, _ side: Double) -> [PrimitiveSizeField] {
    switch shape {
    case "Cube":
        [PrimitiveSizeField(label: "X", value: side), PrimitiveSizeField(label: "Y", value: side), PrimitiveSizeField(label: "Z", value: side)]
    case "Cylinder", "Cone": [PrimitiveSizeField(label: "Diameter", value: side), PrimitiveSizeField(label: "Height", value: side)]
    case "Sphere": [PrimitiveSizeField(label: "Diameter", value: side)]
    case "Disc": [PrimitiveSizeField(label: "Diameter", value: side), PrimitiveSizeField(label: "Height", value: 0.2)]
    case "Torus":
        [PrimitiveSizeField(label: "Inner diameter", value: 0.75 * side), PrimitiveSizeField(label: "Tube diameter", value: 0.25 * side)]
    default: []
    }
}

extension Array where Element == PrimitiveSizeField {
    /// apply_saved_primitive_size(): the size the user saved for the shape, kept as
    /// numbers apart by spaces, in place of the defaults; the defaults stay when
    /// it does not give as many positive numbers.
    public func withSavedSize(_ saved: String) -> [PrimitiveSizeField] {
        // split(Regex("\\s+")): the white space of Java's \s, one unit each.
        let tokens = saved.trim().unicodeScalars.split { $0 == " " || (0x09...0x0D).contains($0.value) }.map { String($0) }
        if tokens.count != count { return self }
        var values: [Double] = []
        for token in tokens {
            // Double() stands for Kotlin's toDoubleOrNull(), which also takes an f or d suffix.
            guard let value = Double(token), value.isFinite && value > 0.0 else { return self }
            values.append(value)
        }
        return enumerated().map { index, field in PrimitiveSizeField(label: field.label, value: values[index]) }
    }
}

/// The size as OrcaSlicer.conf keeps it: float_to_string_decimal_point() of each value, apart by spaces.
public func primitiveSizeText(_ values: [Double]) -> String {
    values.map { sixDigits($0) }.joined(separator: " ")
}

/// Kotlin's `BigDecimal(value).round(MathContext(6)).stripTrailingZeros().toPlainString()`:
/// six significant digits of the exact binary value, a half rounded up, without
/// trailing zeros or an exponent.
private func sixDigits(_ value: Double) -> String {
    precondition(value.isFinite, "Infinite or NaN")
    if value == 0 { return "0" }
    // So many digits (String(format:) cuts the text at 510 characters) that
    // printf's own rounding never reaches the seventh, the one that decides.
    let parts = String(format: "%.400e", value.magnitude).split(separator: "e")
    var digits = parts[0].compactMap(\.wholeNumberValue)
    // The digits before the decimal point; not positive when zeros follow the point first.
    var point = Int(parts[1])! + 1
    let roundsUp = digits[6] >= 5
    digits = Array(digits.prefix(6))
    if roundsUp {
        var index = digits.count - 1
        while index >= 0 && digits[index] == 9 {
            digits[index] = 0
            index -= 1
        }
        if index >= 0 {
            digits[index] += 1
        } else {
            digits.insert(1, at: 0)
            point += 1
        }
    }
    while digits.last == 0 { digits.removeLast() }
    let whole = (0..<max(point, 0)).map { $0 < digits.count ? String(digits[$0]) : "0" }.joined()
    let fraction = String(repeating: "0", count: max(-point, 0)) + digits.dropFirst(max(point, 0)).map(String.init).joined()
    var text = value < 0 ? "-" : ""
    text += whole.ifEmpty("0")
    if digits.count > point { text += "." + fraction }
    return text
}

extension PlateState {
    /// GLCanvas3D::get_size_proportional_to_max_bed_size(0.1): a tenth of the larger side of the bed.
    public func primitiveSide() -> Double {
        let area = plate?.geometry.printableArea ?? []
        if area.isEmpty { return 0.0 }
        return 0.1 * max(area.map(\.x).max()! - area.map(\.x).min()!, area.map(\.y).max()! - area.map(\.y).min()!)
    }
}

/// The size dialog open on a `shape` (its title, a msgid) with its `fields`.
public struct PrimitiveSizeQuestion: Hashable, Sendable {
    public var shape: String
    public var fields: [PrimitiveSizeField]

    public init(shape: String, fields: [PrimitiveSizeField]) {
        self.shape = shape
        self.fields = fields
    }
}

/// OK of the size dialog: the `values`, "Save these settings as default" and "Don't show again".
public struct PrimitiveSizeAnswer: Hashable, Sendable {
    public var values: [Double]
    public var saveAsDefault: Bool
    public var dontShowAgain: Bool

    public init(values: [Double], saveAsDefault: Bool, dontShowAgain: Bool) {
        self.values = values
        self.saveAsDefault = saveAsDefault
        self.dontShowAgain = dontShowAgain
    }
}
