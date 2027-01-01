import Foundation
import Testing
@testable import Venn

/// The URL shape the Supabase client would have built, built without one.
/// Exercises the pure half — the bundle-backed half has nothing to assert
/// that is not the bundle's.
struct StoragePublicURLTests {
    private let base = URL(staticString: "https://abc.supabase.co")

    @Test
    func buildsThePublicObjectRoute() {
        #expect(
            StoragePublicURL.url(base: base, bucket: "media-covers", path: "u1/m1.jpg")
                .absoluteString == "https://abc.supabase.co/storage/v1/object/public/media-covers/u1/m1.jpg"
        )
    }

    /// The first path component is the uploader's id and is what the bucket
    /// policy splits on. Escaping the separator itself would make every
    /// folder check fail.
    @Test
    func keepsTheFolderSeparatorAndEncodesWithinSegments() {
        #expect(
            StoragePublicURL.url(base: base, bucket: "media-covers", path: "u1/a b.jpg")
                .absoluteString == "https://abc.supabase.co/storage/v1/object/public/media-covers/u1/a%20b.jpg"
        )
    }

    @Test
    func doesNotDoubleTheSlashWhenTheBaseHasATrailingOne() {
        let trailing = URL(staticString: "https://abc.supabase.co/")
        #expect(
            StoragePublicURL.url(base: trailing, bucket: "media-covers", path: "u1/m1.jpg")
                .absoluteString == "https://abc.supabase.co/storage/v1/object/public/media-covers/u1/m1.jpg"
        )
    }

    @Test
    func anEmptyPathResolvesToNothingRatherThanToTheBucketRoot() {
        #expect(StoragePublicURL.forObject(bucket: "media-covers", path: "") == nil)
    }
}
