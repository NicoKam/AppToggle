import AppToggleCore
import Foundation
import Combine

@main @MainActor private struct BehaviorRunner {
    static func main() async {
        let tests = BehaviorTests()
        let cases: [(String, @MainActor () async throws -> Void)] = [
            ("givenValidApps_whenAddingCopiesOrSelf_thenOnlyOneRuleAndFocusOriginal", tests.givenValidApps_whenAddingCopiesOrSelf_thenOnlyOneRuleAndFocusOriginal),
            ("givenBinding_whenEscCancels_thenSavedChordAndListenerStillWork", tests.givenBinding_whenEscCancels_thenSavedChordAndListenerStillWork),
            ("givenAnyRecorderActive_whenOldBindingPressed_thenNotToggledOrLeakedAfterRecording", tests.givenAnyRecorderActive_whenOldBindingPressed_thenNotToggledOrLeakedAfterRecording),
            ("givenDisabledRule_whenComboRecordedElsewhere_thenRejectAndNameConflictingApp", tests.givenDisabledRule_whenComboRecordedElsewhere_thenRejectAndNameConflictingApp),
            ("whenReplacing_thenRegisterBeforeRemovingOldAndIgnoreStaleEvents", tests.whenReplacing_thenRegisterBeforeRemovingOldAndIgnoreStaleEvents),
            ("givenOSRejection_whenReplacingOrEnabling_thenKeepPreviousConfigAndShowActualError", tests.givenOSRejection_whenReplacingOrEnabling_thenKeepPreviousConfigAndShowActualError),
            ("givenFailedOldUnregistration_whenReplacing_thenNewTokenIsRolledBack", tests.givenFailedOldUnregistration_whenReplacing_thenNewTokenIsRolledBack),
            ("whenDisablingDeletingQuittingAndRestarting_thenOnlyEnabledSavedListenersAreRestored", tests.whenDisablingDeletingQuittingAndRestarting_thenOnlyEnabledSavedListenersAreRestored),
            ("givenActionFinished_whenPhysicalPressIsStillHeld_thenRepeatsDoNotToggleAgain", tests.givenActionFinished_whenPhysicalPressIsStillHeld_thenRepeatsDoNotToggleAgain),
            ("givenSlowLaunch_whenTappedAgain_thenIgnoreWithoutQueueAndAllowNextImmediatelyAfterCompletion", tests.givenSlowLaunch_whenTappedAgain_thenIgnoreWithoutQueueAndAllowNextImmediatelyAfterCompletion),
            ("givenFailedAndTimedOutActions_whenRetried_thenRuleWorksAndOldCompletionCannotOverwrite", tests.givenFailedAndTimedOutActions_whenRetried_thenRuleWorksAndOldCompletionCannotOverwrite),
            ("givenCompletedActions_whenCancelledDeadlinesExpire_thenNoLateErrorsOrQueuedActions", tests.givenCompletedActions_whenCancelledDeadlinesExpire_thenNoLateErrorsOrQueuedActions),
            ("givenStalePath_whenLaunching_thenRejectWrongIDReResolveAndSaveOnlyMatchingTargets", tests.givenStalePath_whenLaunching_thenRejectWrongIDReResolveAndSaveOnlyMatchingTargets),
            ("whenRestartingWithMovedOrMissingApps_thenRepairMatchingPathOrPreserveTheRule", tests.whenRestartingWithMovedOrMissingApps_thenRepairMatchingPathOrPreserveTheRule),
            ("whenCurrentDesktopStateChanges_thenIntentIsLaunchActivateUnhideOrHide", tests.whenCurrentDesktopStateChanges_thenIntentIsLaunchActivateUnhideOrHide),
            ("givenUntrustedAccess_whenConfiguredOrNeeded_thenNoAutomaticRequest", tests.givenUntrustedAccess_whenConfiguredOrNeeded_thenNoAutomaticRequest),
            ("givenPermissionRequest_whenDeniedOrReturned_thenNeverAssumeGrant", tests.givenPermissionRequest_whenDeniedOrReturned_thenNeverAssumeGrant),
            ("givenTrustedAccess_whenRevokedAndRefreshed_thenLiveStateWins", tests.givenTrustedAccess_whenRevokedAndRefreshed_thenLiveStateWins),
            ("givenUntrustedManualStartup_whenOffered_thenShowOnlyOnce", tests.givenUntrustedManualStartup_whenOffered_thenShowOnlyOnce),
            ("givenTrustedManualStartup_whenRestarting_thenNoGuide", tests.givenTrustedManualStartup_whenRestarting_thenNoGuide),
            ("givenLoginOrBackgroundStartup_whenUntrusted_thenStayInMenuBar", tests.givenLoginOrBackgroundStartup_whenUntrusted_thenStayInMenuBar),
            ("givenBackgroundStartup_whenUserOpensLater_thenOfferManualGuide", tests.givenBackgroundStartup_whenUserOpensLater_thenOfferManualGuide),
            ("givenFailedEdit_whenOldBindingValid_thenNoProblemFlash", tests.givenFailedEdit_whenOldBindingValid_thenNoProblemFlash),
            ("givenFirstBindingRejected_whenNoticeExpires_thenStillFailed", tests.givenFirstBindingRejected_whenNoticeExpires_thenStillFailed),
            ("givenRepeatedFailures_whenOldTimerFires_thenOneLatestNotice", tests.givenRepeatedFailures_whenOldTimerFires_thenOneLatestNotice),
            ("givenNotice_whenCancelOrStop_thenClearWithoutFailure", tests.givenNotice_whenCancelOrStop_thenClearWithoutFailure),
            ("whenClearingEnabledBinding_thenNilPersistsAndOldKeyStops", tests.whenClearingEnabledBinding_thenNilPersistsAndOldKeyStops),
            ("whenClearingDisabledBinding_thenKeepIdentityAndRebind", tests.whenClearingDisabledBinding_thenKeepIdentityAndRebind),
            ("givenRecording_whenCleared_thenCannotResurrect", tests.givenRecording_whenCleared_thenCannotResurrect),
            ("givenClearRejection_whenUnregisterOrSaveFails_thenRetainBinding", tests.givenClearRejection_whenUnregisterOrSaveFails_thenRetainBinding),
            ("whenLoginRequestReturnsOrThrows_thenDisplayOnlySystemStatus", tests.whenLoginRequestReturnsOrThrows_thenDisplayOnlySystemStatus)        ]
        var failed = 0
        for (name, body) in cases {
            assertionFailures = 0
            do { try await body() }
            catch { assertionFailures += 1; print("  \(error)") }
            if assertionFailures == 0 { print("PASS \(name)") }
            else { failed += 1; print("FAIL \(name) (\(assertionFailures) assertion failure(s))") }
        }
        print("\(cases.count - failed)/\(cases.count) behavior scenarios passed")
        if failed != 0 { exit(1) }
    }
}

@MainActor private var assertionFailures = 0

@MainActor private func expect(_ passed: Bool, line: UInt = #line) {
    if !passed { assertionFailures += 1; print("  Behavior assertion failed at line \(line)") }
}

private func require<T>(_ value: T?, line: UInt = #line) throws -> T {
    guard let value else { throw FixtureFailure(message: "Required fixture value missing at line \(line)") }
    return value
}

@MainActor struct BehaviorTests {
    func givenValidApps_whenAddingCopiesOrSelf_thenOnlyOneRuleAndFocusOriginal() throws {
        let scene = Scene()
        let original = try require(scene.engine.select(scene.editor.url))
        let copy = Scene.target("com.test.editor", "Editor Copy")
        scene.targets.add(copy)
        expect(scene.engine.select(copy.url) == nil)
        expect(scene.engine.notice?.focus == original)
        expect(scene.engine.notice?.message.contains("Editor") == true)
        let own = Scene.target(Scene.own, "AppToggle")
        scene.targets.add(own)
        expect(scene.engine.select(own.url) == nil)
        expect(scene.engine.select(URL(fileURLWithPath: "/tmp/notes.txt")) == nil)
        expect(scene.engine.select(URL(fileURLWithPath: "/tmp", isDirectory: true)) == nil)
        expect(scene.engine.rules.count == 1)
        expect(try scene.store.load().map(\.id) == [original])
    }

    func givenBinding_whenEscCancels_thenSavedChordAndListenerStillWork() async throws {
        let scene = Scene()
        let id = try scene.bind(scene.editor, Scene.first)
        let token = try scene.keys.token(Scene.first)
        scene.engine.beginRecording(id)
        scene.engine.cancelRecording()
        expect(scene.engine.recording == nil)
        expect(try scene.store.load().first?.chord == Scene.first)
        expect(try scene.keys.token(Scene.first) == token)
        scene.tap(token, id)
        expect(await wait { scene.engine.activity(for: scene.engine.rules[0]) == .received })
        expect(scene.driver.prepared == [scene.editor])
    }

    func givenAnyRecorderActive_whenOldBindingPressed_thenNotToggledOrLeakedAfterRecording() throws {
        let scene = Scene()
        let firstID = try scene.bind(scene.editor, Scene.first)
        let secondID = try require(scene.engine.select(scene.browser.url))
        let token = try scene.keys.token(Scene.first)
        scene.engine.beginRecording(secondID)
        scene.engine.hotKey(.pressed, token: token, id: firstID)
        expect(scene.engine.notice?.message.contains("Editor") == true)
        expect(scene.engine.rules[1].chord == nil)
        expect(scene.driver.prepared.isEmpty)
        scene.engine.hotKey(.pressed, token: token, id: firstID)
        expect(scene.driver.prepared.isEmpty)
        scene.engine.hotKey(.released, token: token, id: firstID)
        scene.tap(token, firstID)
        expect(scene.driver.prepared == [scene.editor])
    }

    func givenDisabledRule_whenComboRecordedElsewhere_thenRejectAndNameConflictingApp() throws {
        let scene = Scene()
        let first = try scene.bind(scene.editor, Scene.first)
        scene.engine.setEnabled(false, id: first)
        let second = try scene.bind(scene.browser, Scene.second)
        scene.engine.beginRecording(second)
        scene.engine.submitRecording(Scene.first)
        expect(scene.engine.rules.map(\.chord) == [Scene.first, Scene.second])
        expect(scene.keys.active.values.map(\.chord) == [Scene.second])
        expect(scene.engine.notice?.message.contains("Editor") == true)
    }

    func whenReplacing_thenRegisterBeforeRemovingOldAndIgnoreStaleEvents() throws {
        let scene = Scene()
        let id = try scene.bind(scene.editor, Scene.first)
        let old = try scene.keys.token(Scene.first)
        scene.keys.calls.removeAll()
        scene.engine.beginRecording(id)
        scene.engine.submitRecording(Scene.second)
        expect(scene.keys.calls == [.register(Scene.second), .unregister(old)])
        expect(try scene.store.load().first?.chord == Scene.second)
        scene.tap(old, id)
        expect(scene.driver.prepared.isEmpty)
        scene.tap(try scene.keys.token(Scene.second), id)
        expect(scene.driver.prepared == [scene.editor])
    }

    func givenOSRejection_whenReplacingOrEnabling_thenKeepPreviousConfigAndShowActualError() throws {
        let scene = Scene()
        let id = try scene.bind(scene.editor, Scene.first)
        let old = try scene.keys.token(Scene.first)
        scene.keys.occupied.insert(Scene.second)
        scene.engine.beginRecording(id)
        scene.engine.submitRecording(Scene.second)
        expect(try scene.store.load().first?.chord == Scene.first)
        expect(try scene.keys.token(Scene.first) == old)
        expect(scene.engine.notice?.message.contains("-9878") == true)
        expect(scene.engine.details(for: id).isEmpty)
        scene.engine.setEnabled(false, id: id)
        scene.keys.occupied.insert(Scene.first)
        scene.engine.setEnabled(true, id: id)
        expect(try scene.store.load().first?.enabled == false)
        expect(scene.engine.rules[0].chord == Scene.first)
        expect(scene.keys.active.isEmpty)
        expect(scene.engine.details(for: id).joined().contains("-9878"))
    }

    func givenFailedOldUnregistration_whenReplacing_thenNewTokenIsRolledBack() throws {
        let scene = Scene()
        let id = try scene.bind(scene.editor, Scene.first)
        let old = try scene.keys.token(Scene.first)
        scene.keys.refusesRemoval.insert(old)
        scene.engine.beginRecording(id)
        scene.engine.submitRecording(Scene.second)
        expect(try scene.store.load().first?.chord == Scene.first)
        expect(scene.keys.active.keys.sorted() == [old])
        expect(scene.engine.notice?.message.contains("注销") == true)
        expect(scene.engine.activity(for: scene.engine.rules[0]) == .registered)
    }

    func whenDisablingDeletingQuittingAndRestarting_thenOnlyEnabledSavedListenersAreRestored() throws {
        let scene = Scene()
        let first = try scene.bind(scene.editor, Scene.first)
        let second = try scene.bind(scene.browser, Scene.second)
        scene.engine.setEnabled(false, id: first)
        expect(scene.keys.active.values.map(\.chord) == [Scene.second])
        expect(try scene.store.load().first?.chord == Scene.first)
        let old = try scene.keys.token(Scene.second)
        scene.engine.stop()
        expect(scene.keys.active.isEmpty)
        scene.tap(old, second)
        expect(scene.driver.prepared.isEmpty)
        scene.keys.occupied.insert(Scene.second)
        let restart = scene.makeEngine()
        restart.start()
        expect(restart.rules.map(\.id) == [first, second])
        expect(restart.activity(for: restart.rules[1]) == .registrationFailed)
        expect(restart.details(for: second).joined().contains("-9878"))
        scene.keys.occupied.remove(Scene.second)
        restart.setEnabled(true, id: second)
        expect(scene.keys.active.values.map(\.chord) == [Scene.second])
        restart.delete(second)
        expect(scene.keys.active.isEmpty)
        expect(try scene.store.load().map(\.id) == [first])
    }

    func givenActionFinished_whenPhysicalPressIsStillHeld_thenRepeatsDoNotToggleAgain() async throws {
        let scene = Scene()
        let id = try scene.bind(scene.editor, Scene.first)
        let token = try scene.keys.token(Scene.first)
        scene.engine.hotKey(.pressed, token: token, id: id)
        expect(await wait { scene.engine.activity(for: scene.engine.rules[0]) == .received })
        for _ in 0..<20 { scene.engine.hotKey(.pressed, token: token, id: id) }
        expect(scene.driver.prepared == [scene.editor])
        scene.engine.hotKey(.released, token: token, id: id)
        scene.tap(token, id)
        expect(scene.driver.prepared == [scene.editor, scene.editor])
    }

    func givenSlowLaunch_whenTappedAgain_thenIgnoreWithoutQueueAndAllowNextImmediatelyAfterCompletion() async throws {
        let scene = Scene()
        scene.driver.next = .gated
        let id = try scene.bind(scene.editor, Scene.first)
        let token = try scene.keys.token(Scene.first)
        scene.tap(token, id)
        expect(await wait { scene.driver.gate != nil })
        for _ in 0..<20 { scene.tap(token, id) }
        expect(scene.driver.prepared == [scene.editor])
        scene.driver.releaseGate()
        expect(await wait { scene.engine.activity(for: scene.engine.rules[0]) == .received })
        expect(scene.driver.prepared == [scene.editor])
        scene.tap(token, id)
        expect(scene.driver.prepared == [scene.editor, scene.editor])
    }

    func givenCompletedActions_whenCancelledDeadlinesExpire_thenNoLateErrorsOrQueuedActions() async throws {
        let scene = Scene(timeout: .milliseconds(50))
        let id = try scene.bind(scene.editor, Scene.first)
        let token = try scene.keys.token(Scene.first)
        for _ in 0..<30 {
            scene.tap(token, id)
            expect(await wait { scene.engine.activity(for: scene.engine.rules[0]) == .received })
        }
        try await Task.sleep(for: .milliseconds(80))
        expect(scene.driver.prepared == Array(repeating: scene.editor, count: 30))
        expect(scene.engine.details(for: id).isEmpty)
        scene.tap(token, id)
        expect(await wait { scene.engine.activity(for: scene.engine.rules[0]) == .received })
        expect(scene.driver.prepared.count == 31)
    }

    func givenFailedAndTimedOutActions_whenRetried_thenRuleWorksAndOldCompletionCannotOverwrite() async throws {
        let scene = Scene(timeout: .milliseconds(70))
        let id = try scene.bind(scene.editor, Scene.first)
        let token = try scene.keys.token(Scene.first)
        scene.driver.next = .fails
        scene.tap(token, id)
        expect(await wait { scene.engine.details(for: id).joined().contains("启动失败") })
        scene.driver.next = .gated
        scene.tap(token, id)
        expect(await wait { scene.engine.details(for: id).joined().contains("时限") })
        scene.tap(token, id)
        expect(await wait { scene.engine.activity(for: scene.engine.rules[0]) == .received })
        scene.driver.releaseGate()
        for _ in 0..<5 { await Task.yield() }
        expect(scene.engine.details(for: id).isEmpty)
        expect(scene.driver.prepared.count == 3)
    }

    func givenStalePath_whenLaunching_thenRejectWrongIDReResolveAndSaveOnlyMatchingTargets() throws {
        let scene = Scene()
        let id = try scene.bind(scene.editor, Scene.first)
        let token = try scene.keys.token(Scene.first)
        scene.targets.add(.init(bundleID: scene.browser.bundleID, url: scene.editor.url, name: "Not Editor"))
        scene.targets.locations[scene.editor.bundleID] = scene.browser.url
        scene.tap(token, id)
        expect(scene.engine.needsReplacement(id))
        expect(scene.driver.prepared.isEmpty)
        expect(scene.engine.rules[0].path == scene.editor.url.path)
        let moved = Scene.target(scene.editor.bundleID, "Moved Editor")
        scene.targets.add(moved)
        scene.targets.locations[scene.editor.bundleID] = moved.url
        scene.tap(token, id)
        expect(scene.driver.prepared == [moved])
        expect(try scene.store.load().first?.path == moved.url.path)
        expect(!scene.engine.needsReplacement(id))
        let replacement = Scene.target("com.test.new", "Replacement")
        scene.targets.add(replacement)
        expect(scene.engine.select(replacement.url, replacing: id) == id)
        expect(try scene.store.load().first?.chord == Scene.first)
        expect(scene.engine.rules[0].bundleID == replacement.bundleID)
        expect(try scene.keys.token(Scene.first) == token)
    }

    func whenRestartingWithMovedOrMissingApps_thenRepairMatchingPathOrPreserveTheRule() throws {
        let scene = Scene()
        let editor = try scene.bind(scene.editor, Scene.first)
        let browser = try scene.bind(scene.browser, Scene.second)
        scene.engine.stop()
        scene.targets.apps[scene.editor.url] = nil
        scene.targets.apps[scene.browser.url] = nil
        let moved = Scene.target(scene.editor.bundleID, "Moved Editor")
        scene.targets.add(moved)
        scene.targets.locations[scene.editor.bundleID] = moved.url
        let restart = scene.makeEngine()
        restart.start()
        expect(restart.rules[0].id == editor)
        expect(try scene.store.load().first?.path == moved.url.path)
        expect(restart.needsReplacement(browser))
        expect(restart.rules[1].path == scene.browser.url.path)
        expect(scene.keys.active.count == 2)
    }

    func whenCurrentDesktopStateChanges_thenIntentIsLaunchActivateUnhideOrHide() {
        let normal = [AppWindowState(minimized: false, fullScreen: false)]
        let full = [AppWindowState(minimized: false, fullScreen: true)]
        let minimized = [AppWindowState(minimized: true, fullScreen: false)]
        expect(ToggleIntent(running: false, hidden: false, frontmost: false, windows: []) == .launch)
        expect(ToggleIntent(running: true, hidden: false, frontmost: false, windows: normal) == .activate)
        expect(ToggleIntent(running: true, hidden: true, frontmost: false, windows: normal) == .unhideAndActivate)
        expect(ToggleIntent(running: true, hidden: false, frontmost: true, windows: normal) == .hide)
        expect(ToggleIntent(running: true, hidden: false, frontmost: true, windows: full) == .keepVisible)
        expect(ToggleIntent(running: true, hidden: false, frontmost: false, windows: full) == .activate)
        expect(ToggleIntent(running: true, hidden: false, frontmost: true, windows: minimized) == .restoreMinimized)
        expect(ToggleIntent(running: true, hidden: true, frontmost: false, windows: minimized) == .restoreMinimized)
        expect(ToggleIntent(running: true, hidden: false, frontmost: true, windows: []) == .reopen)
        expect(ToggleIntent(running: true, hidden: false, frontmost: false, windows: []) == .reopen)
        expect(ToggleIntent(running: true, hidden: false, frontmost: true, windows: full + normal) == .keepVisible)
        expect(ToggleIntent(running: true, hidden: false, frontmost: false, windows: full + normal) == .activate)
        expect(ToggleIntent(running: true, hidden: true, frontmost: false, windows: full + normal) == .unhideAndActivate)
    }

    func whenLoginRequestReturnsOrThrows_thenDisplayOnlySystemStatus() {
        let service = LoginFixture()
        let login = LoginSettings(service: service)
        expect(login.status == .disabled)
        login.setEnabled(true)
        expect(login.status == .awaitingApproval)
        service.status = .enabled
        login.refresh()
        expect(login.status == .enabled)
        login.setEnabled(false)
        expect(login.issue != nil)
        expect(login.status == .enabled)
        service.status = .disabled
        login.refresh()
        expect(login.status == .disabled)
    }

    func givenUntrustedAccess_whenConfiguredOrNeeded_thenNoAutomaticRequest() async {
        let service = AccessFixture()
        let settings = WindowAccessSettings(service: service)
        expect(settings.status == .untrusted)
        expect(!settings.needsAttention)
        expect(service.requests == 0)
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<20 { group.addTask { @MainActor in settings.refresh() } }
        }
        expect(service.requests == 0)
        settings.markNeeded()
        settings.markNeeded()
        expect(settings.needsAttention)
        expect(service.requests == 0)
        expect(ToggleIntent(running: false, hidden: false, frontmost: false, windows: []) == .launch)
    }

    func givenPermissionRequest_whenDeniedOrReturned_thenNeverAssumeGrant() {
        let service = AccessFixture()
        let settings = WindowAccessSettings(service: service)
        settings.markNeeded()
        service.rejectsRequest = true
        settings.request()
        expect(settings.issue?.contains("系统拒绝") == true)
        expect(settings.status == .untrusted)
        expect(settings.needsAttention)
        service.rejectsRequest = false
        settings.request()
        expect(settings.issue == nil)
        expect(settings.status == .untrusted)
        expect(service.requests == 2)
    }

    func givenTrustedAccess_whenRevokedAndRefreshed_thenLiveStateWins() {
        let service = AccessFixture()
        let settings = WindowAccessSettings(service: service)
        settings.markNeeded()
        service.isTrusted = true
        settings.refresh()
        expect(settings.status == .trusted)
        expect(!settings.needsAttention)
        for _ in 0..<20 {
            settings.refresh()
            settings.markNeeded()
            settings.request()
        }
        expect(service.requests == 0)
        service.isTrusted = false
        settings.refresh()
        expect(settings.status == .revoked)
        let restart = WindowAccessSettings(service: service)
        expect(restart.status == .untrusted)
        expect(!restart.needsAttention)
    }

    func givenUntrustedManualStartup_whenOffered_thenShowOnlyOnce() {
        let guide = StartupGuide()
        expect(guide.offer(kind: .manual, isTrusted: false))
        for _ in 0..<20 { expect(!guide.offer(kind: .manual, isTrusted: false)) }
    }

    func givenTrustedManualStartup_whenRestarting_thenNoGuide() {
        let guide = StartupGuide()
        expect(!guide.offer(kind: .manual, isTrusted: true))
        expect(!guide.offer(kind: .manual, isTrusted: false))
        let restart = StartupGuide()
        expect(!restart.offer(kind: .manual, isTrusted: true))
    }

    func givenLoginOrBackgroundStartup_whenUntrusted_thenStayInMenuBar() {
        for kind in [StartupKind.loginItem, .background] {
            let guide = StartupGuide()
            for _ in 0..<20 { expect(!guide.offer(kind: kind, isTrusted: false)) }
        }
    }

    func givenBackgroundStartup_whenUserOpensLater_thenOfferManualGuide() {
        let guide = StartupGuide()
        expect(!guide.offer(kind: .background, isTrusted: false))
        expect(guide.offer(kind: .manual, isTrusted: false))
        expect(!guide.offer(kind: .manual, isTrusted: false))
    }

    func givenFailedEdit_whenOldBindingValid_thenNoProblemFlash() throws {
        let scene = Scene()
        let id = try scene.bind(scene.editor, Scene.first)
        let original = scene.engine.rules[0]
        let token = try scene.keys.token(Scene.first)
        var observedProblems: [Bool] = []
        let observation = scene.engine.$hasProblems.sink { observedProblems.append($0) }
        scene.keys.occupied.insert(Scene.second)
        scene.engine.beginRecording(id)
        scene.engine.submitRecording(Scene.second)
        expect(scene.engine.rules[0] == original)
        expect(try scene.store.load().first == original)
        expect(try scene.keys.token(Scene.first) == token)
        expect(scene.engine.activity(for: original) == .registered)
        expect(scene.engine.details(for: id).isEmpty)
        expect(observedProblems == [false])
        expect(scene.engine.notice?.kind == .bindingFailure)
        expect(scene.engine.notice?.message.contains("保留原快捷键") == true)
        scene.noticeClock.advance(2)
        expect(scene.engine.notice != nil)
        scene.noticeClock.advance(1)
        expect(scene.engine.notice == nil)
        scene.tap(token, id)
        expect(scene.driver.prepared == [scene.editor])
        withExtendedLifetime(observation) {}
    }

    func givenFirstBindingRejected_whenNoticeExpires_thenStillFailed() throws {
        let scene = Scene()
        let id = try require(scene.engine.select(scene.editor.url))
        scene.keys.occupied.insert(Scene.first)
        scene.engine.beginRecording(id)
        scene.engine.submitRecording(Scene.first)
        expect(scene.engine.activity(for: scene.engine.rules[0]) == .registrationFailed)
        expect(scene.engine.rules[0].chord == nil)
        expect(scene.keys.active.isEmpty)
        scene.noticeClock.advance(3)
        expect(scene.engine.notice == nil)
        expect(scene.engine.activity(for: scene.engine.rules[0]) == .registrationFailed)
        expect(scene.engine.details(for: id).joined().contains("-9878"))
    }

    func givenRepeatedFailures_whenOldTimerFires_thenOneLatestNotice() throws {
        let scene = Scene()
        let id = try scene.bind(scene.editor, Scene.first)
        scene.keys.occupied.insert(Scene.second)
        scene.engine.beginRecording(id)
        scene.engine.submitRecording(Scene.second)
        let old = scene.noticeClock.last
        scene.noticeClock.advance(2)
        for _ in 0..<20 {
            scene.engine.beginRecording(id)
            scene.engine.submitRecording(Scene.second)
        }
        let newest = try require(scene.engine.notice?.id)
        expect(scene.noticeClock.pendingCount == 1)
        scene.noticeClock.deliverEvenIfCancelled(old)
        expect(scene.engine.notice?.id == newest)
        scene.noticeClock.advance(2)
        expect(scene.engine.notice?.id == newest)
        scene.noticeClock.advance(1)
        expect(scene.engine.notice == nil)
    }

    func givenNotice_whenCancelOrStop_thenClearWithoutFailure() throws {
        let scene = Scene()
        let id = try scene.bind(scene.editor, Scene.first)
        scene.engine.beginRecording(id)
        scene.engine.rejectRecording("无效组合")
        let old = scene.noticeClock.last
        scene.engine.cancelRecording()
        expect(scene.engine.notice == nil)
        expect(scene.noticeClock.pendingCount == 0)
        scene.noticeClock.deliverEvenIfCancelled(old)
        expect(scene.engine.notice == nil)
        scene.engine.beginRecording(id)
        scene.engine.cancelRecording()
        expect(scene.engine.notice == nil)
        expect(scene.engine.details(for: id).isEmpty)
        scene.engine.beginRecording(id)
        scene.engine.rejectRecording("无效组合")
        scene.engine.stop()
        expect(scene.noticeClock.pendingCount == 0)
        scene.noticeClock.advance(10)
        expect(scene.engine.notice == nil)
    }

    func whenClearingEnabledBinding_thenNilPersistsAndOldKeyStops() throws {
        let scene = Scene()
        let id = try scene.bind(scene.editor, Scene.first)
        let original = scene.engine.rules[0]
        let token = try scene.keys.token(Scene.first)
        scene.engine.clearShortcut(id)
        expect(scene.engine.rules[0].id == original.id)
        expect(scene.engine.rules[0].bundleID == original.bundleID)
        expect(scene.engine.rules[0].enabled == original.enabled)
        expect(scene.engine.rules[0].chord == nil)
        expect(try scene.store.load().first?.chord == nil)
        expect(scene.engine.activity(for: scene.engine.rules[0]) == .needsShortcut)
        scene.tap(token, id)
        expect(scene.driver.prepared.isEmpty)
        let second = try scene.bind(scene.browser, Scene.first)
        expect(scene.engine.rules[1].id == second)
        expect(scene.keys.active.count == 1)
        scene.engine.stop()
        let restart = scene.makeEngine()
        restart.start()
        expect(restart.rules[0].id == id && restart.rules[0].chord == nil)
        expect(restart.activity(for: restart.rules[0]) == .needsShortcut)
        restart.stop()
    }

    func whenClearingDisabledBinding_thenKeepIdentityAndRebind() throws {
        let scene = Scene()
        let id = try scene.bind(scene.editor, Scene.first)
        scene.engine.setEnabled(false, id: id)
        scene.engine.clearShortcut(id)
        expect(scene.engine.rules[0].id == id)
        expect(!scene.engine.rules[0].enabled && scene.engine.rules[0].chord == nil)
        expect(scene.keys.active.isEmpty)
        scene.engine.beginRecording(id)
        scene.engine.submitRecording(Scene.second)
        expect(!scene.engine.rules[0].enabled)
        expect(scene.keys.active.isEmpty)
        scene.engine.setEnabled(true, id: id)
        expect(try scene.keys.token(Scene.second) > 0)
        expect(scene.engine.activity(for: scene.engine.rules[0]) == .registered)
    }

    func givenRecording_whenCleared_thenCannotResurrect() throws {
        let scene = Scene()
        let id = try scene.bind(scene.editor, Scene.first)
        scene.engine.beginRecording(id)
        scene.engine.clearShortcut(id)
        scene.engine.submitRecording(Scene.second)
        expect(scene.engine.recording == nil)
        expect(scene.engine.rules[0].chord == nil)
        expect(scene.keys.active.isEmpty)
        scene.engine.beginRecording(id)
        scene.engine.submitRecording(Scene.second)
        expect(scene.engine.rules[0].chord == Scene.second)
        expect(scene.engine.activity(for: scene.engine.rules[0]) == .registered)
    }

    func givenClearRejection_whenUnregisterOrSaveFails_thenRetainBinding() throws {
        let scene = Scene()
        let id = try scene.bind(scene.editor, Scene.first)
        let token = try scene.keys.token(Scene.first)
        scene.keys.refusesRemoval.insert(token)
        scene.engine.clearShortcut(id)
        expect(scene.engine.rules[0].chord == Scene.first)
        expect(try scene.keys.token(Scene.first) == token)
        expect(try scene.store.load().first?.chord == Scene.first)
        expect(scene.engine.notice?.kind == .bindingFailure)
        scene.keys.refusesRemoval.remove(token)
        scene.store.rejectsSave = true
        scene.engine.clearShortcut(id)
        expect(scene.engine.rules[0].chord == Scene.first)
        expect(try scene.store.load().first?.chord == Scene.first)
        expect(scene.keys.active.values.first?.chord == Scene.first)
        expect(scene.engine.activity(for: scene.engine.rules[0]) == .registered)
    }

    private func wait(_ condition: @MainActor () -> Bool) async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(1))
        while !condition(), clock.now < deadline { try? await Task.sleep(for: .milliseconds(2)) }
        return condition()
    }
}

@MainActor private final class Scene {
    static let own = "local.apptoggle.test"
    static let first = KeyChord(keyCode: 20, modifiers: 0x1900)
    static let second = KeyChord(keyCode: 21, modifiers: 0x1900)
    let editor = Scene.target("com.test.editor", "Editor")
    let browser = Scene.target("com.test.browser", "Browser")
    let targets = Resolver()
    let driver = Driver()
    let keys = Registry()
    let suite = "AppToggle.Behavior.\(UUID().uuidString)"
    lazy var defaults = UserDefaults(suiteName: suite)!
    lazy var store = FixtureStore(defaults: defaults)
    lazy var engine = makeEngine()
    let timeout: Duration
    let noticeClock = ManualNoticeScheduler()
    var settingsOpenRequests = 0

    init(timeout: Duration = .seconds(2)) {
        self.timeout = timeout
        targets.add(editor)
        targets.add(browser)
        engine.start()
    }

    deinit { UserDefaults.standard.removePersistentDomain(forName: suite) }

    static func target(_ id: String, _ name: String) -> AppTarget {
        .init(bundleID: id, url: URL(fileURLWithPath: "/fixture/\(name).app"), name: name)
    }

    func makeEngine() -> RuleEngine {
        RuleEngine(store: store, resolver: targets, registry: keys, driver: driver, ownBundleID: Self.own,
                   onOpenSettings: { [weak self] in self?.settingsOpenRequests += 1 }, timeout: timeout, noticeScheduler: noticeClock)
    }

    func bind(_ app: AppTarget, _ chord: KeyChord) throws -> UUID {
        let id = try require(engine.select(app.url))
        engine.beginRecording(id)
        engine.submitRecording(chord)
        return id
    }

    func tap(_ token: UInt32, _ id: UUID) {
        engine.hotKey(.pressed, token: token, id: id)
        engine.hotKey(.released, token: token, id: id)
    }
}

@MainActor private final class ManualNoticeScheduler: RuleNoticeScheduler {
    private final class Entry {
        let deadline: TimeInterval
        let action: @MainActor () -> Void
        var cancelled = false
        var delivered = false
        init(deadline: TimeInterval, action: @escaping @MainActor () -> Void) {
            self.deadline = deadline
            self.action = action
        }
    }
    private var now: TimeInterval = 0
    private var entries: [Entry] = []
    var last: Int { entries.count - 1 }
    var pendingCount: Int { entries.filter { !$0.cancelled && !$0.delivered }.count }
    func schedule(after delay: TimeInterval, action: @escaping @MainActor () -> Void) -> @MainActor () -> Void {
        let entry = Entry(deadline: now + delay, action: action)
        entries.append(entry)
        return { entry.cancelled = true }
    }
    func advance(_ interval: TimeInterval) {
        now += interval
        for entry in entries where !entry.cancelled && !entry.delivered && entry.deadline <= now {
            entry.delivered = true
            entry.action()
        }
    }
    func deliverEvenIfCancelled(_ index: Int) { entries[index].action() }
}

@MainActor private final class FixtureStore: RulePersistence {
    private let base: DefaultsRules
    var rejectsSave = false
    init(defaults: UserDefaults) { base = DefaultsRules(defaults: defaults) }
    func load() throws -> [AppRule] { try base.load() }
    func save(_ rules: [AppRule]) throws {
        if rejectsSave { throw FixtureFailure(message: "保存失败") }
        try base.save(rules)
    }
    func loadSettingsShortcut() throws -> KeyChord? { try base.loadSettingsShortcut() }
    func saveSettingsShortcut(_ chord: KeyChord?) throws {
        if rejectsSave { throw FixtureFailure(message: "保存失败") }
        try base.saveSettingsShortcut(chord)
    }
}

@MainActor private final class Resolver: TargetResolver {
    var apps: [URL: AppTarget] = [:]
    var locations: [String: URL] = [:]
    func inspect(_ url: URL) -> AppTarget? { apps[url] }
    func locate(_ bundleID: String) -> URL? { locations[bundleID] }
    func add(_ app: AppTarget) { apps[app.url] = app }
}

@MainActor private final class Registry: HotKeyRegistry {
    enum Call: Equatable { case register(KeyChord), unregister(UInt32) }
    var active: [UInt32: (chord: KeyChord, id: UUID)] = [:]
    var occupied: Set<KeyChord> = []
    var refusesRemoval: Set<UInt32> = []
    var calls: [Call] = []
    var last: UInt32 = 0

    func register(_ chord: KeyChord, for id: UUID) throws -> UInt32 {
        calls.append(.register(chord))
        if occupied.contains(chord) { throw FixtureFailure(message: "OSStatus -9878") }
        last += 1
        active[last] = (chord, id)
        return last
    }

    func unregister(_ token: UInt32) throws {
        calls.append(.unregister(token))
        if refusesRemoval.contains(token) { throw FixtureFailure(message: "注销失败") }
        active[token] = nil
    }

    func token(_ chord: KeyChord) throws -> UInt32 {
        try require(active.first(where: { $0.value.chord == chord })?.key)
    }
}

@MainActor private final class Driver: ToggleDriver {
    enum Plan { case succeed, fails, gated }
    var prepared: [AppTarget] = []
    var next: Plan = .succeed
    var gate: CheckedContinuation<Void, Never>?

    func prepare(_ target: AppTarget, operationID: UUID) -> ToggleOperation {
        prepared.append(target)
        let plan = next
        next = .succeed
        return {
            switch plan {
            case .succeed: break
            case .fails: throw FixtureFailure(message: "启动失败")
            case .gated: await withCheckedContinuation { self.gate = $0 }
            }
        }
    }

    func releaseGate() { gate?.resume(); gate = nil }
}

@MainActor private final class LoginFixture: LoginService {
    var status: LoginStatus = .disabled
    func enable() throws { status = .awaitingApproval }
    func disable() throws { throw FixtureFailure(message: "系统拒绝撤销") }
}

@MainActor private final class AccessFixture: WindowAccessService {
    var isTrusted = false
    var rejectsRequest = false
    var requests = 0
    func openSettings() throws {
        requests += 1
        if rejectsRequest { throw FixtureFailure(message: "系统拒绝") }
    }
}

private struct FixtureFailure: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}
