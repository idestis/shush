import Testing

@testable import ShushTests

@Suite struct AppGroupingTests {
  let apps = [
    RunningApp(pid: 10, bundleID: "com.apple.Music", bundlePath: "/System/Applications/Music.app", name: "Music"),
    RunningApp(pid: 20, bundleID: "com.google.Chrome", bundlePath: "/Applications/Google Chrome.app", name: "Chrome"),
    RunningApp(pid: 30, bundleID: "com.apple.Safari", bundlePath: "/Applications/Safari.app", name: "Safari"),
    RunningApp(pid: 40, bundleID: "com.tinyspeck.slackmacgap", bundlePath: "/Applications/Slack.app", name: "Slack"),
  ]

  func process(_ id: UInt32, pid: Int32, bundle: String?, path: String?, playing: Bool = false) -> AudioProcess {
    AudioProcess(objectID: id, pid: pid, bundleID: bundle, path: path, isRunningOutput: playing)
  }

  @Test func appItselfIsOneRow() {
    let groups = AppGrouping.group(
      [
        process(
          1, pid: 10, bundle: "com.apple.Music", path: "/System/Applications/Music.app/Contents/MacOS/Music",
          playing: true)
      ],
      apps: apps, ownBundleID: "io.github.idestis.shush")
    #expect(groups.map(\.id) == ["com.apple.Music"])
    #expect(groups[0].isPlaying)
    #expect(groups[0].name == "Music")
  }

  @Test func helpersJoinTheirAppByBundlePath() {
    let helper =
      "/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/Versions/1/Helpers/Google Chrome Helper.app/Contents/MacOS/Google Chrome Helper"
    let groups = AppGrouping.group(
      [
        process(5, pid: 21, bundle: "com.google.Chrome.helper", path: helper, playing: true),
        process(
          3, pid: 20, bundle: "com.google.Chrome", path: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"),
      ], apps: apps, ownBundleID: nil)
    #expect(groups.count == 1)
    #expect(groups[0].id == "com.google.Chrome")
    #expect(groups[0].processObjects == [3, 5])
    #expect(groups[0].isPlaying)
  }

  @Test func webKitBelongsToSafari() {
    let groups = AppGrouping.group(
      [
        process(
          7, pid: 99, bundle: "com.apple.WebKit.GPU",
          path:
            "/System/Library/Frameworks/WebKit.framework/XPCServices/com.apple.WebKit.GPU.xpc/Contents/MacOS/com.apple.WebKit.GPU"
        )
      ],
      apps: apps, ownBundleID: nil)
    #expect(groups.map(\.id) == ["com.apple.Safari"])
  }

  @Test func webKitWithoutSafariIsWebContent() {
    let groups = AppGrouping.group(
      [process(7, pid: 99, bundle: "com.apple.WebKit.GPU", path: nil)], apps: [], ownBundleID: nil)
    #expect(groups.map(\.id) == ["com.apple.WebKit"])
  }

  @Test func bundlePrefixFallback() {
    let groups = AppGrouping.group(
      [process(8, pid: 41, bundle: "com.tinyspeck.slackmacgap.helper.renderer", path: "/private/var/x/helper")],
      apps: apps, ownBundleID: nil)
    #expect(groups.map(\.id) == ["com.tinyspeck.slackmacgap"])
  }

  @Test func ownAndSystemProcessesAreHidden() {
    let groups = AppGrouping.group(
      [
        process(1, pid: 1, bundle: "io.github.idestis.shush", path: "/Applications/Shush.app/Contents/MacOS/Shush"),
        process(2, pid: 2, bundle: "com.apple.systemsoundserverd", path: "/usr/libexec/systemsoundserverd"),
      ], apps: [], ownBundleID: "io.github.idestis.shush")
    #expect(groups.isEmpty)
  }

  @Test func outermostApp() {
    #expect(AppGrouping.outermostAppBundle(in: "/A/B.app/Contents/C.app/x") == "/A/B.app")
    #expect(AppGrouping.outermostAppBundle(in: "/usr/bin/afplay") == nil)
  }
}
