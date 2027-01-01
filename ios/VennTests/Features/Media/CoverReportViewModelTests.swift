import Foundation
import Testing
@testable import Venn

@MainActor
struct CoverReportViewModelTests {
    private func makeViewModel(
        hasCover: Bool,
        service: any CoverReportServicing
    ) -> CoverReportViewModel {
        CoverReportViewModel(
            mediaID: UUID(),
            hasCover: hasCover,
            userID: UUID(),
            service: service
        )
    }

    /// With nothing on screen there is nothing to diagnose.
    @Test
    func opensOnMissingWhenThereIsNoPicture() {
        #expect(makeViewModel(hasCover: false, service: FakeCoverReportService()).reason == .missing)
    }

    @Test
    func opensOnWrongWhenThereIsOneToDiagnose() {
        #expect(makeViewModel(hasCover: true, service: FakeCoverReportService()).reason == .wrong)
    }

    /// Nothing to send when the only thing on offer is a picture and there
    /// isn't one.
    @Test
    func willNotSendAnEmptyAdd() {
        let viewModel = makeViewModel(hasCover: false, service: FakeCoverReportService())
        #expect(!viewModel.canSend)
        viewModel.replacement = Data([0x1])
        #expect(viewModel.canSend)
    }

    /// "That's the wrong cover" is worth hearing from somebody who has no
    /// better picture to hand.
    @Test
    func sendsABareReportWhenThereIsAPictureToComplainAbout() async {
        let service = FakeCoverReportService()
        let viewModel = makeViewModel(hasCover: true, service: service)
        #expect(viewModel.canSend)

        await viewModel.send()

        #expect(await service.uploads == 0)
        #expect(await service.lastPath == nil)
        #expect(await service.lastReason == .wrong)
        #expect(viewModel.phase == .sent(CoverReport.thanks))
    }

    /// The path the upload returns is the one the RPC is given. If the two
    /// ever came apart, `report_cover` would reject every replacement.
    @Test
    func handsTheRPCThePathTheUploadReturned() async {
        let service = FakeCoverReportService(path: "u1/m1-abc.jpg", adopted: true)
        let viewModel = makeViewModel(hasCover: false, service: service)
        viewModel.replacement = Data([0x1])

        await viewModel.send()

        #expect(await service.uploads == 1)
        #expect(await service.lastPath == "u1/m1-abc.jpg")
        #expect(viewModel.phase == .sent(CoverReport.adopted))
    }

    /// Two outcomes, two sentences. Saying "that's the cover now" when the
    /// database kept the old one is the one lie this must not tell.
    @Test
    func saysWhichOfTheTwoThingsHappened() async {
        let filed = makeViewModel(hasCover: true, service: FakeCoverReportService(adopted: false))
        filed.replacement = Data([0x1])
        await filed.send()
        #expect(filed.phase == .sent(CoverReport.thanks))

        let adopted = makeViewModel(hasCover: false, service: FakeCoverReportService(adopted: true))
        adopted.replacement = Data([0x1])
        await adopted.send()
        #expect(adopted.phase == .sent(CoverReport.adopted))
    }

    /// Every check in `report_cover()` arrives as a validation message
    /// written for the person reading it — the rate limit, both ownership
    /// checks, the unknown reason. Replacing them with "something went
    /// wrong" throws away the only useful thing in the response.
    @Test
    func showsTheDatabasesOwnRefusal() async {
        let service = FakeCoverReportService(
            failure: .validation("Too many cover reports. Try again later.")
        )
        let viewModel = makeViewModel(hasCover: true, service: service)

        await viewModel.send()

        #expect(viewModel.failure == "Too many cover reports. Try again later.")
        #expect(viewModel.phase == .editing)
    }

    /// A failure that has no message of its own still gets a sentence, and
    /// the sheet goes back to being usable rather than stuck on "Sending…".
    @Test
    func fallsBackToTheSharedSentenceAndReturnsToEditing() async {
        let viewModel = makeViewModel(
            hasCover: true,
            service: FakeCoverReportService(failure: .network)
        )

        await viewModel.send()

        #expect(viewModel.failure == LoadErrorReason.offline.sentence)
        #expect(viewModel.phase == .editing)
    }

    /// One row per person per title: a second pass would only overwrite the
    /// first, so the sheet stops offering one.
    @Test
    func stopsSendingOnceItHasSent() async {
        let service = FakeCoverReportService()
        let viewModel = makeViewModel(hasCover: true, service: service)

        await viewModel.send()
        await viewModel.send()

        #expect(await service.reports == 1)
        #expect(!viewModel.canSend)
    }

    /// An upload that fails never files a report pointing at nothing.
    @Test
    func aFailedUploadFilesNothing() async {
        let service = FakeCoverReportService(uploadFailure: .server)
        let viewModel = makeViewModel(hasCover: false, service: service)
        viewModel.replacement = Data([0x1])

        await viewModel.send()

        #expect(await service.reports == 0)
        #expect(viewModel.phase == .editing)
    }
}

private actor FakeCoverReportService: CoverReportServicing {
    private(set) var uploads = 0
    private(set) var reports = 0
    private(set) var lastPath: String?
    private(set) var lastReason: CoverReport.Reason?

    private let path: String
    private let adopted: Bool
    private let failure: AppError?
    private let uploadFailure: AppError?

    init(
        path: String = "u1/m1-aaaa.jpg",
        adopted: Bool = false,
        failure: AppError? = nil,
        uploadFailure: AppError? = nil
    ) {
        self.path = path
        self.adopted = adopted
        self.failure = failure
        self.uploadFailure = uploadFailure
    }

    func uploadReplacement(userID _: UUID, mediaID _: UUID, jpegData _: Data) async throws -> String {
        uploads += 1
        if let uploadFailure {
            throw uploadFailure
        }
        return path
    }

    func report(
        mediaID _: UUID,
        reason: CoverReport.Reason,
        replacementPath: String?
    ) async throws -> Bool {
        if let failure {
            throw failure
        }
        reports += 1
        lastReason = reason
        lastPath = replacementPath
        return adopted
    }
}
