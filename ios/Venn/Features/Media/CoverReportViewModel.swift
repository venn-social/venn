import Foundation
import Observation

/// Drives one pass through the report sheet: pick a reason, optionally
/// attach a picture, send, and say which of the two things happened.
///
/// Mirrors the state web's `CoverReport` component holds (rule 17).
@MainActor
@Observable
final class CoverReportViewModel: Identifiable {
    /// Where the sheet is in its one short life.
    enum Phase: Equatable {
        case editing
        case sending
        /// Sent. Carries the sentence to show, which differs depending on
        /// whether the picture became the cover.
        case sent(String)
    }

    private(set) var phase: Phase = .editing
    /// The database's own refusal, shown verbatim — the rate limit and both
    /// ownership checks all say something a person can act on, and replacing
    /// them with "something went wrong" throws that away.
    private(set) var failure: String?

    /// With no picture there is nothing to diagnose; `missing` is the answer
    /// before the question is asked.
    var reason: CoverReport.Reason
    /// The replacement, already re-encoded as JPEG by the picker.
    var replacement: Data?

    /// One pass per presentation, so the sheet's `item:` binding treats a
    /// second open as a new sheet rather than reusing the finished one.
    let id = UUID()
    let mediaID: UUID
    let hasCover: Bool
    private let userID: UUID
    private let service: any CoverReportServicing

    init(
        mediaID: UUID,
        hasCover: Bool,
        userID: UUID,
        service: any CoverReportServicing
    ) {
        self.mediaID = mediaID
        self.hasCover = hasCover
        self.userID = userID
        self.service = service
        reason = hasCover ? .wrong : .missing
    }

    /// Nothing to send when the only thing on offer is a picture and there
    /// isn't one. With a cover, the report stands on its own.
    var canSend: Bool {
        guard phase == .editing else { return false }
        return hasCover || replacement != nil
    }

    var note: String {
        hasCover ? CoverReport.hasCoverNote : CoverReport.noCoverNote
    }

    func send() async {
        guard canSend else { return }
        phase = .sending
        failure = nil
        do {
            var path: String?
            if let replacement {
                path = try await service.uploadReplacement(
                    userID: userID,
                    mediaID: mediaID,
                    jpegData: replacement
                )
            }
            let adopted = try await service.report(
                mediaID: mediaID,
                reason: reason,
                replacementPath: path
            )
            phase = .sent(adopted ? CoverReport.adopted : CoverReport.thanks)
        } catch let error as AppError {
            phase = .editing
            failure = Self.message(for: error)
        } catch {
            phase = .editing
            failure = LoadErrorReason.unknown.sentence
        }
    }

    /// `LoadErrorReason` folds `.validation` into `.unknown`, which is right
    /// for a whole screen that failed to load and wrong here: every check in
    /// `report_cover()` arrives as a validation message written for the
    /// person reading it.
    private static func message(for error: AppError) -> String {
        if case let .validation(message) = error {
            return message
        }
        return LoadErrorReason(error).sentence
    }
}
