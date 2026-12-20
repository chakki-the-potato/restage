import Testing

@testable import RestageKit

private let safari = AppID("Safari")
private let notion = AppID("Notion")

private func rows() -> [RunRow] {
    [
        RunRow(id: 0, screenID: "main", app: safari),
        RunRow(id: 1, screenID: "main", app: notion),
    ]
}

private func started(_ name: String, on board: inout RunBoard) -> Int {
    guard case .start(_, let id)? = board.press(name).last else {
        Issue.record("pressing \(name) did not start a run")
        return 0
    }
    board.start(id: id, rows: rows())
    return id
}

@Test func pressingTheRunningSettingAgainIsIgnored() {
    var board = RunBoard()
    _ = started("dev", on: &board)
    #expect(board.press("dev").isEmpty)
    #expect(board.isRunning("dev"))
}

@Test func pressingAnotherSettingCancelsAndStartsIt() {
    var board = RunBoard()
    let first = started("dev", on: &board)
    let commands = board.press("writing")
    #expect(commands.first == .cancel(id: first))
    guard case .start("writing", let second)? = commands.last else {
        Issue.record("the other setting did not start")
        return
    }
    #expect(second != first)
    #expect(board.runningName == "writing")
    #expect(board.lists["dev"] == nil)
}

@Test func waitingToRestartCountsAsRunning() {
    var board = RunBoard()
    let first = started("dev", on: &board)
    #expect(board.displayChanged() == [.cancel(id: first)])
    #expect(board.isRunning("dev"))
    #expect(board.lists["dev"]?.state == .waitingForDisplays)
    #expect(board.press("dev").isEmpty)
    #expect(board.displayChanged().isEmpty)
}

@Test func anotherSettingDuringTheRestartWaitStartsWithoutCancellingAgain() {
    var board = RunBoard()
    _ = started("dev", on: &board)
    _ = board.displayChanged()
    let commands = board.press("writing")
    #expect(commands.count == 1)
    #expect(board.runningName == "writing")
    #expect(board.displaysSettled().isEmpty)
}

@Test func settledDisplaysRestartTheSameSettingFromScratch() {
    var board = RunBoard()
    let first = started("dev", on: &board)
    _ = board.displayChanged()
    guard case .start("dev", let second)? = board.displaysSettled().first else {
        Issue.record("the run did not restart")
        return
    }
    #expect(second != first)
    board.finish(id: first, results: [])
    #expect(board.isRunning("dev"))
}

@Test func noVersionAfterTheRestartEndsTheRunAndClosesTheList() {
    var board = RunBoard()
    _ = started("dev", on: &board)
    _ = board.displayChanged()
    guard case .start(_, let second)? = board.displaysSettled().first else {
        Issue.record("the run did not restart")
        return
    }
    board.abandon(id: second)
    #expect(board.runningName == nil)
    #expect(board.lists["dev"] == nil)
}

@Test func displayChangesWhileIdleDoNothing() {
    var board = RunBoard()
    #expect(board.displayChanged().isEmpty)
    #expect(board.displaysSettled().isEmpty)
}

@Test func lockingDuringARunStopsItAndLeavesRetry() {
    var board = RunBoard()
    let id = started("dev", on: &board)
    #expect(board.sessionInterrupted() == [.cancel(id: id)])
    #expect(board.runningName == nil)
    #expect(board.lists["dev"]?.state == .stopped(.sessionInterrupted))
    board.finish(id: id, results: [])
    #expect(board.lists["dev"]?.state == .stopped(.sessionInterrupted))
}

@Test func lockingWhileWaitingToRestartStopsWithoutAnotherCancel() {
    var board = RunBoard()
    _ = started("dev", on: &board)
    _ = board.displayChanged()
    #expect(board.sessionInterrupted().isEmpty)
    #expect(board.lists["dev"]?.state == .stopped(.sessionInterrupted))
    #expect(board.displaysSettled().isEmpty)
}

@Test func progressChecksOffTheNextRowOfThatApp() {
    var board = RunBoard()
    let id = started("dev", on: &board)
    board.progress(id: id, app: notion)
    #expect(board.lists["dev"]?.rows.map(\.mark) == [.pending, .done])
}

@Test func aCleanRunCompletesAndClosesItsList() {
    var board = RunBoard()
    let id = started("dev", on: &board)
    board.finish(
        id: id,
        results: [
            RunResult(mark: .placed, detail: ""), RunResult(mark: .otherDesktop, detail: ""),
        ])
    #expect(board.runningName == nil)
    #expect(board.lists["dev"]?.state == .completed)
    board.closeCompleted(runID: id)
    #expect(board.lists["dev"] == nil)
}

@Test func failuresKeepTheListForRetryOrUseAsIs() {
    var board = RunBoard()
    let id = started("dev", on: &board)
    board.finish(
        id: id,
        results: [
            RunResult(mark: .placed, detail: ""), RunResult(mark: .failed, detail: "timed out"),
        ])
    #expect(board.lists["dev"]?.state == .stopped(.failures))
    #expect(board.lists["dev"]?.rows[1].detail == "timed out")
    board.closeCompleted(runID: id)
    #expect(board.lists["dev"] != nil)

    board.accept("dev")
    #expect(board.lists["dev"] == nil)
}

@Test func retryStartsANewRunAndClosesTheOldList() {
    var board = RunBoard()
    let id = started("dev", on: &board)
    board.finish(id: id, results: [RunResult(mark: .failed, detail: "")])
    let commands = board.press("dev")
    #expect(commands.count == 1)
    #expect(board.lists["dev"] == nil)
    #expect(board.isRunning("dev"))
}

@Test func useAsIsDoesNothingWhileRunning() {
    var board = RunBoard()
    _ = started("dev", on: &board)
    board.accept("dev")
    #expect(board.lists["dev"] != nil)
}

@Test func deletingTheRunningSettingCancelsItAndDropsItsList() {
    var board = RunBoard()
    let id = started("dev", on: &board)
    #expect(board.retain(["writing"]) == [.cancel(id: id)])
    #expect(board.runningName == nil)
    #expect(board.lists.isEmpty)
}

@Test func outcomeStatusesMapToRunMarks() {
    #expect(RunMark(status: .constrained) == .constrained)
    #expect(RunMark(status: .unreachable).isFailure)
    #expect(RunMark(status: .skipped).isFailure)
    #expect(!RunMark.otherDesktop.isFailure)
}
