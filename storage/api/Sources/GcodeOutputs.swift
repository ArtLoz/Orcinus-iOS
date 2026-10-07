// Port of :storage:api GcodeOutputs.kt of the Android version.

import CoreModel

/// Where sliced G-code is written.
///
/// `outputFor`: The G-code file for a plate named [name], without extension.
public typealias GcodeOutputs = @Sendable (_ name: String) -> OutputPath
