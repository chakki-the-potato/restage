import RestageKit
import Testing

@testable import restage

@MainActor
@Suite struct NewWorkspaceDialogTests {
    @Test func theSaveWindowSaysWhyTabsWereNotRead() {
        let captured = WorkspaceCapture.Result(
            draft: WorkspaceDraft(name: "w", screens: []),
            browsersWithoutTabs: [
                WorkspaceCapture.SkippedBrowser(app: "Safari", reason: "allow Safari in Automation"),
                WorkspaceCapture.SkippedBrowser(app: "Aside", reason: "allow Aside in Automation"),
            ],
            browsersWithoutURLs: [], onOtherSpaceCount: 0, hasSharedFullScreen: false, byOrder: [:])

        let notes: [String] = NewWorkspaceDialog.notes(for: captured)

        #expect(notes.count == 2)
        #expect(notes.first?.contains("allow Safari in Automation") == true)
        #expect(notes.last?.contains("allow Aside in Automation") == true)
    }
}
