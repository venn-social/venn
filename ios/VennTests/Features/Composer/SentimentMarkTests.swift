import Foundation
import Testing
@testable import Venn

/// How a stored rating is *shown*. The mapping itself lives in
/// ``RatingChoiceTests``; this is only the vocabulary on top of it.
///
/// Mirrors `web/lib/__tests__/sentiment.test.ts`.
struct SentimentMarkTests {
    @Test
    func labelsEveryChoiceInBothSingleAndAverageVoice() {
        #expect(SentimentMark.label(for: .love) == "Loved")
        #expect(SentimentMark.label(for: .like) == "Liked")
        #expect(SentimentMark.label(for: .dislike) == "Disliked")
        #expect(SentimentMark.averageLabel(for: .love) == "Mostly loved")
        #expect(SentimentMark.averageLabel(for: .like) == "Mostly liked")
        #expect(SentimentMark.averageLabel(for: .dislike) == "Mostly disliked")
    }

    @Test
    func reusesTheGlyphTheRatingChipOffered() {
        // Input and output speak the same language, which is the whole
        // point: the chip's glyph is the mark. A star out of five read as a
        // score, so "Like" came back as "3.0" and looked like a mediocre
        // review of something the person had enjoyed.
        for choice in ComposerViewModel.RatingChoice.allCases {
            #expect(!choice.systemImage.isEmpty)
            #expect(!SentimentMark.label(for: choice).isEmpty)
        }
    }

    @Test
    func neverPresentsASentimentAsANumber() {
        for choice in ComposerViewModel.RatingChoice.allCases {
            let label = SentimentMark.label(for: choice)
            #expect(!label.contains { $0.isNumber })
            #expect(!label.contains("★"))
        }
    }
}
