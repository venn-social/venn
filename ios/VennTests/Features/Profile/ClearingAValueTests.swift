import Foundation
import Testing
@testable import Venn

/// Clearing a value has to reach the column.
///
/// Swift's synthesised `Encodable` uses `encodeIfPresent` for an Optional,
/// so a nil is omitted from the JSON entirely rather than sent as null.
/// Against a PostgREST PATCH an absent key means "leave this column alone",
/// so every clear was a silent no-op: the request went out, came back 200,
/// and the old value stayed. On an upsert it is worse — an absent key means
/// the conflicting row keeps that column, so re-logging something you had
/// rated kept the rating on a row that no longer claimed to have one.
///
/// These payloads write `encode(to:)` out by hand for that reason, and
/// these are the tests that would have caught it.
struct ClearingAValueTests {
    private func json(_ value: some Encodable) throws -> [String: Any] {
        let data = try JSONEncoder().encode(value)
        return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test
    func clearingANoteSendsNullRatherThanNothing() throws {
        let encoded = try json(CaptionUpdatePayload(caption: nil))

        #expect(encoded.keys.contains("caption"))
        #expect(encoded["caption"] is NSNull)
    }

    @Test
    func keepingANoteSendsIt() throws {
        let encoded = try json(CaptionUpdatePayload(caption: "Devastating."))
        #expect(encoded["caption"] as? String == "Devastating.")
    }

    @Test
    func clearingARatingSendsNullRatherThanNothing() throws {
        // "Tap the current choice to clear it" is documented behaviour in
        // LogEditSheet; without this the number stayed in the column.
        let encoded = try json(RatingUpdatePayload(action: .logged, rating: nil))

        #expect(encoded["action"] as? String == "logged")
        #expect(encoded.keys.contains("rating"))
        #expect(encoded["rating"] is NSNull)
    }

    @Test
    func loggingWithoutARatingClearsAnyRatingTheRowHeld() throws {
        // Sent to an upsert: an absent key would leave the old rating on the
        // conflicting row.
        let encoded = try json(
            PostInsertPayload(
                authorID: UUID(),
                mediaID: UUID(),
                action: .logged,
                rating: nil,
                caption: nil
            )
        )

        #expect(encoded.keys.contains("rating"))
        #expect(encoded["rating"] is NSNull)
        #expect(encoded.keys.contains("caption"))
        #expect(encoded["caption"] is NSNull)
    }

    @Test
    func aRatedPostStillCarriesItsRatingAndNote() throws {
        let encoded = try json(
            PostInsertPayload(
                authorID: UUID(),
                mediaID: UUID(),
                action: .rated,
                rating: 5,
                caption: "Devastating."
            )
        )

        #expect(encoded["action"] as? String == "rated")
        #expect(encoded["rating"] as? Double == 5)
        #expect(encoded["caption"] as? String == "Devastating.")
    }
}
