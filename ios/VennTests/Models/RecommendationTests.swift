import Foundation
import Testing
@testable import Venn

/// The numbers are the contract.
///
/// Web has its own copy of this table in `web/lib/__tests__/recommendation.test.ts`,
/// case for case. Anything asserted here is asserted there — the two platforms
/// share a `posts.rating` column, so a tier that writes 4 on one and 3 on the
/// other would silently disagree about what a friend said.
///
/// Replaces `RatingChoiceTests` and `SentimentMarkTests`, which split one
/// vocabulary across two suites back when the mapping and the words lived in
/// different types.
struct RecommendationTests {
    /// Tier to stored rating. The same five pairs as web's `EXPECTED`.
    private static let expected: [(Recommendation, Double)] = [
        (.dontMiss, 5),
        (.worthIt, 4),
        (.maybe, 3),
        (.notForMe, 2),
        (.dontBother, 1),
    ]

    // MARK: - The mapping

    @Test
    func everyTierWritesItsOwnRating() {
        for (tier, rating) in Self.expected {
            let result = Recommendation.postValues(for: tier)
            #expect(result.action == .rated)
            #expect(result.rating == rating)
        }
    }

    @Test
    func skippingLogsWithoutARating() {
        // Skipping is not "one thumb down" — it is no answer at all, which is
        // a different row entirely and must not read as a bad review.
        let result = Recommendation.postValues(for: nil)
        #expect(result.action == .logged)
        #expect(result.rating == nil)
    }

    @Test
    func everyTierRoundTripsThroughItsStoredRating() {
        // The editor opens on whatever you said last time, so this has to
        // invert exactly.
        for tier in Recommendation.allCases {
            let stored = Recommendation.postValues(for: tier).rating
            #expect(Recommendation(rating: stored) == tier)
        }
    }

    @Test
    func anUnratedPostOpensWithNothingSelected() {
        #expect(Recommendation(rating: nil) == nil)
    }

    @Test
    func importedRatingsRoundToTheNearerTierAndNeverOverstate() {
        // Each band is the half-point either side of its tier. A 4.5 is as
        // close to 5 as it is to 4 and takes the stronger claim; a 4.4 does
        // not.
        #expect(Recommendation(rating: 4.5) == .dontMiss)
        #expect(Recommendation(rating: 4.4) == .worthIt)
        #expect(Recommendation(rating: 3.5) == .worthIt)
        #expect(Recommendation(rating: 3.4) == .maybe)
        #expect(Recommendation(rating: 2.5) == .maybe)
        #expect(Recommendation(rating: 2.4) == .notForMe)
        #expect(Recommendation(rating: 1.5) == .notForMe)
        #expect(Recommendation(rating: 1.4) == .dontBother)
    }

    @Test
    func theEndsOfTheColumnStayInsideTheScale() {
        #expect(Recommendation(rating: 0) == .dontBother)
        #expect(Recommendation(rating: 5) == .dontMiss)
    }

    @Test
    func aNonFiniteRatingIsNoAnswerRatherThanTheWorstOne() {
        #expect(Recommendation(rating: .nan) == nil)
    }

    // MARK: - The two-step flow

    @Test
    func everyTierSitsUnderExactlyOneAnswer() {
        for tier in Recommendation.allCases {
            let answer = tier.answer
            if answer == .maybe {
                // Maybe is settled by its own answer, so it has no follow-ups
                // to be among.
                #expect(answer.settled == tier)
            } else {
                #expect(answer.followUps.contains(tier))
            }
        }
    }

    @Test
    func yesAndNoEachOfferTwoFollowUpsStrongestFirst() {
        #expect(RecommendationAnswer.yes.followUps == [.dontMiss, .worthIt])
        #expect(RecommendationAnswer.no.followUps == [.notForMe, .dontBother])
    }

    @Test
    func maybeEndsOnTheFirstTap() {
        #expect(RecommendationAnswer.maybe.followUps.isEmpty)
        #expect(RecommendationAnswer.maybe.settled == .maybe)
    }

    @Test
    func yesAndNoSettleNothingOnTheirOwn() {
        #expect(RecommendationAnswer.yes.settled == nil)
        #expect(RecommendationAnswer.no.settled == nil)
    }

    @Test
    func noTierEverNeedsMoreThanTwoTaps() {
        for tier in Recommendation.allCases {
            let taps = tier.answer.settled == tier ? 1 : 2
            #expect(taps <= 2)
        }
    }

    @Test
    func theFirstStepPreviewsTheSingleThumbNotTheDoubledOne() {
        // The second tap is what doubles the thumb, so the first step has to
        // show the shape the doubling happens to.
        #expect(RecommendationAnswer.yes.previewTier == .worthIt)
        #expect(RecommendationAnswer.no.previewTier == .notForMe)
        #expect(RecommendationAnswer.maybe.previewTier == .maybe)
    }

    // MARK: - The words

    @Test
    func tiersRunStrongestToWeakest() {
        #expect(Recommendation.strongestFirst == Self.expected.map(\.0))
        let ratings = Recommendation.strongestFirst.map(\.rating)
        #expect(ratings == ratings.sorted(by: >))
    }

    @Test
    func eachTierIsSpelledExactlyOnce() {
        let phrases = Recommendation.allCases.map(\.phrase)
        #expect(Set(phrases).count == phrases.count)
    }

    @Test
    func noPhraseNamesACostSoOneFitsANovelAnAlbumAndARestaurant() {
        // "Worth the Time" was the first draft of `worthIt` and it only reads
        // for things whose cost is time. Nothing here may name a currency.
        let all = (Recommendation.allCases.map(\.phrase)
            + Recommendation.allCases.map(\.averagePhrase)
            + RecommendationAnswer.allCases.map(\.phrase))
            .joined(separator: " ")
            .lowercased()
        for cost in ["time", "money", "hours", "minutes", "pages"] {
            #expect(!all.contains(cost))
        }
    }

    @Test
    func aYearReadsDifferentlyFromASingleTitle() {
        for tier in Recommendation.allCases {
            #expect(tier.averagePhrase != tier.phrase)
            #expect(!tier.phrase.isEmpty)
            #expect(!tier.averagePhrase.isEmpty)
        }
    }

    @Test
    func neverPresentsAnAnswerAsANumber() {
        for tier in Recommendation.allCases {
            #expect(!tier.phrase.contains { $0.isNumber })
            #expect(!tier.phrase.contains("★"))
            #expect(!tier.averagePhrase.contains { $0.isNumber })
        }
    }

    @Test
    func theSectionKeyIsTheSameStringWebGroupsBy() {
        // `LibraryArrangement` keys its rating sections by this, and so does
        // web — one string, so the two files describe the same cut.
        #expect(Recommendation.dontMiss.sectionKey == "dontMiss")
        #expect(Recommendation.worthIt.sectionKey == "worthIt")
        #expect(Recommendation.maybe.sectionKey == "maybe")
        #expect(Recommendation.notForMe.sectionKey == "notForMe")
        #expect(Recommendation.dontBother.sectionKey == "dontBother")
    }
}
