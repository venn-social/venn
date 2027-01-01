import Foundation
import Supabase

/// Uploads a replacement cover and files the report. Behind a protocol so
/// ``CoverReportViewModel`` unit-tests with a fake (ADR 0005).
///
/// Mirrors web/lib/coverReports.ts.
protocol CoverReportServicing: Sendable {
    /// Uploads `jpegData` and returns its **object path** — not a URL.
    func uploadReplacement(userID: UUID, mediaID: UUID, jpegData: Data) async throws -> String

    /// Files the report. Returns whether the replacement became the cover,
    /// so the caller can say which of the two things just happened instead
    /// of guessing.
    func report(mediaID: UUID, reason: CoverReport.Reason, replacementPath: String?) async throws -> Bool
}

struct CoverReportService: CoverReportServicing {
    let client: SupabaseClient

    func uploadReplacement(userID: UUID, mediaID: UUID, jpegData: Data) async throws -> String {
        guard jpegData.count <= CoverReport.maximumBytes else {
            throw AppError.validation("That picture is too large. Pick one under 4 MB.")
        }
        do {
            let path = CoverReport.uploadPath(userID: userID, mediaID: mediaID)
            try await client.storage
                .from(CoverReport.bucket)
                .upload(
                    path,
                    data: jpegData,
                    // Not an upsert, unlike the avatar: a report already
                    // filed may still be pointing at the previous attempt.
                    options: FileOptions(cacheControl: "3600", contentType: "image/jpeg", upsert: false)
                )
            return path
        } catch {
            throw AppError.from(error)
        }
    }

    func report(
        mediaID: UUID,
        reason: CoverReport.Reason,
        replacementPath: String?
    ) async throws -> Bool {
        do {
            let response: CoverReportOutcome = try await client
                .rpc("report_cover", params: ReportCoverParams(
                    mediaID: mediaID,
                    reason: reason.rawValue,
                    replacementPath: replacementPath
                ))
                .execute()
                .value
            return response.adopted
        } catch {
            throw AppError.from(error)
        }
    }
}

/// The RPC's three arguments, spelled exactly as the function declares them.
private struct ReportCoverParams: Encodable {
    let mediaID: UUID
    let reason: String
    let replacementPath: String?

    enum CodingKeys: String, CodingKey {
        case mediaID = "_media_id"
        case reason = "_reason"
        case replacementPath = "_replacement_path"
    }
}

/// `report_cover()` returns `{"adopted": bool}`.
private struct CoverReportOutcome: Decodable {
    let adopted: Bool
}
