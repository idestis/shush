import Foundation

/// Groups Core Audio process objects into one row per app (SPEC §5.3).
///
/// Many apps play from helpers: Chrome and Electron from "… Helper" processes inside their bundle,
/// Safari from the shared WebKit GPU process. Without private API the owner is found by
///  1. the outermost `.app` in the executable path (helpers live inside their app's bundle),
///  2. WebKit's shared processes, which belong to Safari when it runs,
///  3. bundle ID prefix matching (`com.google.Chrome.helper` → `com.google.Chrome`),
///  4. the running app with the same PID.
nonisolated enum AppGrouping {
  static let safariID = "com.apple.Safari"
  static let webKitPrefix = "com.apple.WebKit"

  /// Processes that make up "system sounds" or audio plumbing, never a row of their own.
  static let systemBundleIDs: Set<String> = [
    "com.apple.audio.coreaudiod", "com.apple.coreaudiod", "com.apple.systemsoundserverd",
    "com.apple.PowerChime", "com.apple.audio.AudioComponentRegistrar", "com.apple.CoreSpeech",
    "com.apple.corespeechd", "com.apple.accessibility.heard", "com.apple.controlcenter",
    "com.apple.audio.DriverHelper",
  ]

  struct Owner: Hashable {
    let id: String
    let name: String
    let bundlePath: String?
  }

  static func group(_ processes: [AudioProcess], apps: [RunningApp], ownBundleID: String?) -> [AppGroup] {
    let byPath = Dictionary(apps.compactMap { a in a.bundlePath.map { ($0, a) } }, uniquingKeysWith: { a, _ in a })
    let byID = Dictionary(apps.compactMap { a in a.bundleID.map { ($0, a) } }, uniquingKeysWith: { a, _ in a })
    let byPID = Dictionary(apps.map { ($0.pid, $0) }, uniquingKeysWith: { a, _ in a })

    var groups: [String: AppGroup] = [:]
    var order: [String] = []
    for p in processes {
      guard let owner = owner(of: p, byPath: byPath, byID: byID, byPID: byPID) else { continue }
      if let own = ownBundleID, owner.id == own || owner.id.hasPrefix(own + ".") { continue }
      if systemBundleIDs.contains(owner.id) { continue }
      if var g = groups[owner.id] {
        g.processObjects.append(p.objectID)
        g.isPlaying = g.isPlaying || p.isRunningOutput
        groups[owner.id] = g
      } else {
        groups[owner.id] = AppGroup(
          id: owner.id, name: owner.name, bundlePath: owner.bundlePath, processObjects: [p.objectID],
          isPlaying: p.isRunningOutput)
        order.append(owner.id)
      }
    }
    return order.compactMap { groups[$0] }.map { g in
      var g = g
      g.processObjects.sort()
      return g
    }
  }

  static func owner(
    of p: AudioProcess, byPath: [String: RunningApp], byID: [String: RunningApp], byPID: [Int32: RunningApp]
  ) -> Owner? {
    if let path = p.path, let bundle = outermostAppBundle(in: path) {
      if let app = byPath[bundle] { return Owner(running: app) }
      // A helper of an app we can't see as running (or the app itself before NSWorkspace knows it).
      if let app = byPID[p.pid] { return Owner(running: app) }
      let id = p.bundleID.flatMap { parentID(of: $0, in: byID) } ?? p.bundleID ?? bundle
      return Owner(id: id, name: displayName(ofBundle: bundle), bundlePath: bundle)
    }
    if let id = p.bundleID, id.hasPrefix(webKitPrefix) {
      if let safari = byID[safariID] { return Owner(running: safari) }
      return Owner(id: webKitPrefix, name: String(localized: "Web content"), bundlePath: nil)
    }
    if let id = p.bundleID, let parent = parentID(of: id, in: byID), let app = byID[parent] {
      return Owner(running: app)
    }
    if let app = byPID[p.pid] { return Owner(running: app) }
    guard let id = p.bundleID, !id.isEmpty else { return nil }
    let name = p.path.map { ($0 as NSString).lastPathComponent } ?? id
    return Owner(id: id, name: name, bundlePath: nil)
  }

  /// `/Applications/Google Chrome.app/Contents/Frameworks/…/Helper.app/Contents/MacOS/x` → `/Applications/Google Chrome.app`
  static func outermostAppBundle(in path: String) -> String? {
    guard let range = path.range(of: ".app/") ?? (path.hasSuffix(".app") ? path.range(of: ".app") : nil) else {
      return nil
    }
    return String(path[..<range.lowerBound]) + ".app"
  }

  /// Strips trailing bundle ID components until one matches a running app: `a.b.c.helper` → `a.b.c`.
  static func parentID(of id: String, in byID: [String: RunningApp]) -> String? {
    var parts = id.split(separator: ".").map(String.init)
    while parts.count > 2 {
      parts.removeLast()
      let candidate = parts.joined(separator: ".")
      if byID[candidate] != nil { return candidate }
    }
    return nil
  }

  static func displayName(ofBundle path: String) -> String {
    let file = (path as NSString).lastPathComponent
    return file.hasSuffix(".app") ? String(file.dropLast(4)) : file
  }
}

extension AppGrouping.Owner {
  nonisolated init(running app: RunningApp) {
    self.init(id: app.bundleID ?? app.bundlePath ?? "pid.\(app.pid)", name: app.name, bundlePath: app.bundlePath)
  }
}
