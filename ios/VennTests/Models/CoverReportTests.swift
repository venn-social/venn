import Foundation
import Testing
@testable import Venn

/// The client's half of reporting a cover. The adoption rule itself — whether
/// a replacement becomes the cover — belongs to `report_cover()` and is
/// covered by supabase/tests/cover_reports_test.sql.
struct CoverReportTests {
    private let user = UUID(uuidString: "A1B2C3D4-0000-0000-0000-000000000000")
    private let media = UUID(uuidString: "11111111-2222-3333-4444-555555555555")

    /// The bucket policy checks `(storage.foldername(name))[1] = auth.uid()`,
    /// and `auth.uid()` renders lowercase. An uppercase folder would pass
    /// every check on this side and be refused by Postgres.
    @Test
    func theUploadLandsInTheUploadersOwnFolderLowercased() throws {
        let path = try CoverReport.uploadPath(userID: #require(user), mediaID: #require(media))
        #expect(path.hasPrefix("a1b2c3d4-0000-0000-0000-000000000000/"))
    }

    @Test
    func theUploadNamesTheTitleSoOnePersonsUploadsAreTellableApart() throws {
        let path = try CoverReport.uploadPath(userID: #require(user), mediaID: #require(media))
        #expect(path.contains("11111111-2222-3333-4444-555555555555-"))
    }

    /// A report already filed may still be pointing at the previous attempt,
    /// so a second one cannot land on the same object — including two picks
    /// made inside the same second, which is why the suffix is not a clock.
    @Test
    func twoAttemptsDoNotShareAPath() throws {
        let userID = try #require(user)
        let mediaID = try #require(media)
        let paths = Set((0..<50).map { _ in
            CoverReport.uploadPath(userID: userID, mediaID: mediaID)
        })
        #expect(paths.count == 50)
    }

    /// With nothing on screen there is nothing to diagnose, so "missing" is
    /// never offered as a choice — it is the answer before the question.
    @Test
    func missingIsNotOfferedAsAReasonForAPictureThatExists() {
        #expect(!CoverReport.reasonsForExistingCover.contains(.missing))
        #expect(CoverReport.reasonsForExistingCover == [.wrong, .poor])
    }

    @Test
    func everyReasonIsSpelledExactlyAsTheDatabaseEnum() {
        // The raw values are cast straight to public.cover_report_reason.
        #expect(CoverReport.Reason.allCases.map(\.rawValue) == ["missing", "wrong", "poor"])
    }

    /// Adding is not reporting, and the control should not claim otherwise.
    @Test
    func theControlSaysWhichOfTheTwoActsItIs() {
        #expect(CoverReport.actionLabel(hasCover: false) == "Add a picture")
        #expect(CoverReport.actionLabel(hasCover: true) == "Report picture")
    }

    /// Promising a swap that `report_cover()` will not perform is the one
    /// thing this copy must not do.
    @Test
    func theNoteDoesNotPromiseAReplacementItCannotMake() {
        #expect(CoverReport.hasCoverNote.contains("won't replace it straight away"))
        #expect(CoverReport.noCoverNote.contains("becomes the cover"))
    }

    @Test
    func thePublicURLResolvesThroughTheCoversBucket() {
        // Nil in a test host with no SUPABASE_URL in its bundle, which is the
        // documented fallback — either way it never points somewhere else.
        let url = CoverReport.publicURL(forPath: "u1/m1.jpg")
        #expect(url == nil || url?.absoluteString.contains("/media-covers/u1/m1.jpg") == true)
    }
}
