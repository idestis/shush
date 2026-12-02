import os

nonisolated enum Log {
  static let subsystem = "io.github.idestis.shush"
  static func make(_ category: String) -> Logger { Logger(subsystem: subsystem, category: category) }
}
