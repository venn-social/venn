import Foundation
import Testing
@testable import Venn

/// The import star scale. Mirrors web's `lib/import/__tests__/rating.test.ts`
/// — if the two disagree, the same export lands differently per platform.
struct ImportRatingTests {
    typealias Choice = Recommendation

    @Test(arguments: [
        (5.0, Choice?.some(.dontMiss)),
        (4.5, .dontMiss),
        (4.0, .worthIt),
        (3.5, .worthIt),
        // The band that used to be thrown away. venn can say "it was fine"
        // now, so a three-star import keeps its three stars.
        (3.0, .maybe),
        (2.5, .maybe),
        (2.0, .notForMe),
        (1.5, .notForMe),
        (1.0, .dontBother),
        (0.5, .dontBother),
    ])
    func mapsStarsToATier(stars: Double, expected: Choice?) {
        #expect(ImportRating.choice(stars: stars) == expected)
    }

    @Test
    func noRatingAndZeroHaveNoAnswerAtAll() {
        #expect(ImportRating.choice(stars: nil) == nil)
        #expect(ImportRating.choice(stars: 0) == nil)
    }

    @Test(arguments: [
        (5.0, PostAction.rated, Double?.some(5)),
        (4.0, .rated, 4),
        (3.0, .rated, 3),
        (2.0, .rated, 2),
        (1.0, .rated, 1),
    ])
    func usesTheComposersOwnMapping(stars: Double, action: PostAction, rating: Double?) {
        let result = ImportRating.postValues(stars: stars)
        #expect(result.action == action)
        #expect(result.rating == rating)
    }

    @Test
    func parsesHalfStars() {
        #expect(ImportRating.parseStars("4.5") == 4.5)
        #expect(ImportRating.parseStars(" 3 ") == 3)
    }

    @Test
    func rejectsEmptyZeroOutOfRangeAndJunk() {
        for cell in [nil, "", "0", "6", "five"] {
            #expect(ImportRating.parseStars(cell) == nil)
        }
    }
}
