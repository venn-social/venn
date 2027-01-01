import Foundation
import Testing
@testable import Venn

/// The words, and the order.
///
/// Web has its own copy of this table in `web/lib/__tests__/mediaSocial.test.ts`,
/// case for case. The two platforms render the same sentences about the same
/// `posts` rows, so a verb that differs is a product that differs
/// (CLAUDE.md rule 17).
struct MediaSocialTests {
    private func standing(
        username: String,
        action: PostAction,
        rating: Double? = nil,
        inFavorites: Bool = false
    ) -> FriendStanding {
        FriendStanding(
            profile: UserProfile(
                id: UUID(),
                username: username,
                displayName: nil,
                avatarURL: nil,
                bio: nil,
                isPrivate: false,
                language: .en,
                createdAt: Date()
            ),
            action: action,
            rating: rating,
            inFavorites: inFavorites
        )
    }

    // MARK: - theirStanding

    @Test
    func leadsWithTheRatingWhenThereIsOne() {
        #expect(
            MediaSocial.theirStanding(action: .rated, rating: 5, kind: .movie)
                == "rated it Don't Miss It"
        )
        #expect(
            MediaSocial.theirStanding(action: .rated, rating: 4, kind: .book)
                == "rated it Worth It"
        )
    }

    @Test
    func usesTheVerbThatFitsTheThing() {
        #expect(MediaSocial.theirStanding(action: .logged, rating: nil, kind: .book) == "read it")
        #expect(
            MediaSocial.theirStanding(action: .logged, rating: nil, kind: .album)
                == "listened to it"
        )
        #expect(
            MediaSocial.theirStanding(action: .started, rating: nil, kind: .show)
                == "is watching it"
        )
        #expect(
            MediaSocial.theirStanding(action: .started, rating: nil, kind: .album)
                == "is listening to it"
        )
    }

    @Test
    func namesTheShelfForSomethingNotStarted() {
        #expect(
            MediaSocial.theirStanding(action: .saved, rating: nil, kind: .movie)
                == "has it in Up Next"
        )
    }

    /// venn never asks anybody for their pronouns, so no sentence about
    /// somebody else may contain one.
    @Test
    func neverNeedsAPronoun() {
        let pronouns = ["his", "her", "their", "hers", "theirs"]

        for kind in MediaKind.allCases {
            for action in PostAction.allCases {
                let phrase = MediaSocial.theirStanding(
                    action: action,
                    rating: action == .rated ? 4 : nil,
                    kind: kind
                )
                for pronoun in pronouns {
                    #expect(
                        !phrase.lowercased().split(separator: " ").contains(Substring(pronoun)),
                        "\(phrase) contains \(pronoun)"
                    )
                }
            }
        }
    }

    // MARK: - yourStanding

    @Test
    func speaksInTheSecondPerson() {
        #expect(
            MediaSocial.yourStanding(action: .rated, rating: 5, kind: .movie, inFavorites: false)
                == "You rated this Don't Miss It"
        )
        #expect(
            MediaSocial.yourStanding(action: .logged, rating: nil, kind: .book, inFavorites: false)
                == "You read this"
        )
        #expect(
            MediaSocial.yourStanding(action: .started, rating: nil, kind: .book, inFavorites: false)
                == "You're reading this"
        )
        #expect(
            MediaSocial.yourStanding(action: .saved, rating: nil, kind: .album, inFavorites: false)
                == "This is in your Up Next"
        )
    }

    @Test
    func addsFavoritesToWhateverElseIsTrue() {
        #expect(
            MediaSocial.yourStanding(action: .rated, rating: 5, kind: .movie, inFavorites: true)
                == "You rated this Don't Miss It · in your Favorites"
        )
        #expect(
            MediaSocial.yourStanding(action: .logged, rating: nil, kind: .show, inFavorites: true)
                == "You watched this · in your Favorites"
        )
    }

    // MARK: - reach

    /// The same ordering web asserts, and the same one
    /// `taste_internal.signal_weight` encodes: starred, then by rating,
    /// then finished, then part-way, then meaning to.
    @Test
    func ordersByHowFarEachPersonGot() {
        let standings = [
            standing(username: "ana", action: .saved),
            standing(username: "ben", action: .rated, rating: 5),
            standing(username: "cara", action: .started),
            standing(username: "dee", action: .logged),
            standing(username: "eli", action: .rated, rating: 2, inFavorites: true),
        ]

        let sorted = standings
            .sorted { $0.reach == $1.reach ? $0.username < $1.username : $0.reach > $1.reach }

        // eli leads despite a low rating: putting a thing on your profile is
        // the strongest statement the product has.
        #expect(sorted.map(\.username) == ["eli", "ben", "dee", "cara", "ana"])
    }
}
