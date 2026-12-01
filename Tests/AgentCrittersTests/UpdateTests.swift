import AppKit
import Testing
@testable import AgentCritters

struct UpdateTests {
    @Test func readsBuildTags() {
        #expect(Release(tag: "build-13")?.build == 13)
        #expect(Release(tag: "build-13")?.tag == "build-13")
        #expect(Release(tag: "build-0") == nil)
        #expect(Release(tag: "build-x") == nil)
        #expect(Release(tag: "v1.2") == nil)
    }

    @Test func onlyANewerReleaseIsWaiting() {
        #expect(Release.waiting(latest: Release(build: 13), installed: 12) == Release(build: 13))
        #expect(Release.waiting(latest: Release(build: 12), installed: 12) == nil)
        #expect(Release.waiting(latest: Release(build: 11), installed: 12) == nil)
        #expect(Release.waiting(latest: Release(build: 13), installed: nil) == nil)
        #expect(Release.waiting(latest: nil, installed: 12) == nil)
    }

    @Test func autoUpdateIsOffUnlessClearlyOn() {
        #expect(!Settings().autoUpdate)
        #expect(Settings { ["autoUpdate": "true"][$0] }.autoUpdate)
        #expect(Settings { ["autoUpdate": "Yes"][$0] }.autoUpdate)
        #expect(Settings { ["autoUpdate": NSNumber(value: true)][$0] }.autoUpdate)
        #expect(!Settings { ["autoUpdate": "maybe"][$0] }.autoUpdate)
        #expect(!Settings { ["autoUpdate": NSNumber(value: false)][$0] }.autoUpdate)
    }

    @Test @MainActor func theWatcherCanBeToldTheLatestRelease() {
        let watcher = UpdateWatcher(environment: ["AGENT_CRITTERS_LATEST": "build-99"])
        var seen: Release?
        watcher.found = { seen = $0 }
        watcher.start()
        #expect(seen == Release(build: 99))
    }

    @Test func theUpdateJobRunsTheCommandOnceAndLogs() {
        let job = Updater.job(cli: "/A.app/agent-critters", home: "/Users/me", log: "/tmp/u.log")
        #expect(job["Label"] as? String == Updater.label)
        #expect(job["ProgramArguments"] as? [String] == ["/bin/bash", "/A.app/agent-critters", "update"])
        #expect(job["RunAtLoad"] as? Bool == true)
        #expect(job["KeepAlive"] == nil)
        #expect(job["StandardErrorPath"] as? String == "/tmp/u.log")
        #expect((job["EnvironmentVariables"] as? [String: String])?["HOME"] == "/Users/me")
    }

    @Test func theFrogSaysTheReleaseAndTheCommand() {
        let notice = UpdateNotice(release: Release(build: 13))
        #expect(UpdateFrog.text(notice).string == "build-13 is out\nagent-critters update")
        #expect(UpdateFrog.text(UpdateNotice(release: Release(build: 13), updating: true)).string == "Updating to build-13…")
    }

    @Test func theFrogAndBalloonFitTheStripAtEveryScale() {
        for scale in 2...5 {
            #expect(UpdateFrog.height(px: CGFloat(scale)) + 8 < PondView.height(scale: CGFloat(scale)))
        }
    }

    @Test func aFloatingFrogKeepsASlowBeat() {
        let frame = 1.0 / 30
        #expect(Pacing.delay(moving: false, dozing: [], floating: true, frame: frame) == Pacing.floatBeat)
        #expect(Pacing.delay(moving: false, dozing: [], floating: true, frame: 0.1) == 0.1)
        #expect(Pacing.delay(moving: true, dozing: [], floating: true, frame: frame) == frame)
        #expect(Pacing.delay(moving: false, dozing: [0.79], floating: true, frame: frame) == frame)
    }
}
