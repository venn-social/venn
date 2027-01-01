import type { SupabaseClient } from "@supabase/supabase-js";
import { describe, expect, it, vi } from "vitest";
import { fetchFriendStandings, theirStanding, yourStanding } from "@/lib/mediaSocial";

const VIEWER = "11111111-1111-1111-1111-111111111111";
const MEDIA = "22222222-2222-2222-2222-222222222222";

function profile(username: string) {
  return { username, display_name: null, avatar_url: null };
}

/**
 * Two tables, one mock: `follows` answers with ids, `posts` with rows. The
 * function asks them in that order and nothing else, which is the shape
 * worth pinning — a second round trip per friend is the regression this
 * would catch.
 */
function makeClient(follows: string[], posts: unknown[]) {
  const froms: string[] = [];
  const client = {
    from: vi.fn((table: string) => {
      froms.push(table);
      if (table === "follows") {
        const chain = {
          select: vi.fn(() => chain),
          eq: vi.fn(() => chain),
          then: (resolve: (r: unknown) => unknown) =>
            Promise.resolve(
              resolve({ data: follows.map((id) => ({ followee_id: id })), error: null })
            )
        };
        return chain;
      }
      const chain = {
        select: vi.fn(() => chain),
        eq: vi.fn(() => chain),
        in: vi.fn(() => chain),
        then: (resolve: (r: unknown) => unknown) =>
          Promise.resolve(resolve({ data: posts, error: null }))
      };
      return chain;
    })
  };
  return { client: client as unknown as SupabaseClient, froms };
}

describe("fetchFriendStandings", () => {
  it("asks nobody when you follow nobody", async () => {
    const { client, froms } = makeClient([], []);

    expect(await fetchFriendStandings(client, { viewerId: VIEWER, mediaId: MEDIA })).toEqual([]);
    // The posts query is skipped entirely — an empty `in` list is a query
    // that can only return nothing.
    expect(froms).toEqual(["follows"]);
  });

  it("orders by how far each person got, favourites first", async () => {
    const { client } = makeClient(["a", "b", "c", "d", "e"], [
      { author_id: "a", action: "saved", rating: null, hall_position: null, author: profile("ana") },
      { author_id: "b", action: "rated", rating: 5, hall_position: null, author: profile("ben") },
      { author_id: "c", action: "started", rating: null, hall_position: null, author: profile("cara") },
      { author_id: "d", action: "logged", rating: null, hall_position: null, author: profile("dee") },
      { author_id: "e", action: "rated", rating: 2, hall_position: 3, author: profile("eli") }
    ]);

    const standings = await fetchFriendStandings(client, { viewerId: VIEWER, mediaId: MEDIA });

    // eli is starred, so eli leads despite a low rating: putting a thing on
    // your profile is the strongest statement the product has.
    expect(standings.map((s) => s.username)).toEqual(["eli", "ben", "dee", "cara", "ana"]);
  });

  it("reads a starred row as in Favorites", async () => {
    const { client } = makeClient(["a"], [
      { author_id: "a", action: "rated", rating: 4, hall_position: 2, author: profile("ana") }
    ]);

    const [standing] = await fetchFriendStandings(client, { viewerId: VIEWER, mediaId: MEDIA });

    expect(standing.inFavorites).toBe(true);
    expect(standing.rating).toBe(4);
  });

  it("drops a row whose author did not come back", async () => {
    // A join that returns null rather than a profile means the row is
    // unusable — rendering it would be an avatar with no name.
    const { client } = makeClient(["a"], [
      { author_id: "a", action: "logged", rating: null, hall_position: null, author: null }
    ]);

    expect(await fetchFriendStandings(client, { viewerId: VIEWER, mediaId: MEDIA })).toEqual([]);
  });
});

describe("theirStanding", () => {
  it("leads with the rating when there is one", () => {
    expect(theirStanding("rated", 5, "movie")).toBe("rated it Don't Miss It");
    expect(theirStanding("rated", 4, "book")).toBe("rated it Worth It");
  });

  it("uses the verb that fits the thing", () => {
    expect(theirStanding("logged", null, "book")).toBe("read it");
    expect(theirStanding("logged", null, "album")).toBe("listened to it");
    expect(theirStanding("started", null, "show")).toBe("is watching it");
    expect(theirStanding("started", null, "album")).toBe("is listening to it");
  });

  it("names the shelf for something not started", () => {
    expect(theirStanding("saved", null, "movie")).toBe("has it in Up Next");
  });

  it("never needs a pronoun", () => {
    const every = (["movie", "show", "book", "album"] as const).flatMap((kind) =>
      (["saved", "started", "logged", "rated"] as const).map((action) =>
        theirStanding(action, action === "rated" ? 4 : null, kind)
      )
    );

    for (const phrase of every) {
      expect(phrase).not.toMatch(/\b(his|her|their|hers|theirs)\b/i);
    }
  });
});

describe("yourStanding", () => {
  it("speaks in the second person", () => {
    expect(yourStanding("rated", 5, "movie", false)).toBe("You rated this Don't Miss It");
    expect(yourStanding("logged", null, "book", false)).toBe("You read this");
    expect(yourStanding("started", null, "book", false)).toBe("You're reading this");
    expect(yourStanding("saved", null, "album", false)).toBe("This is in your Up Next");
  });

  it("adds Favorites to whatever else is true", () => {
    expect(yourStanding("rated", 5, "movie", true)).toBe(
      "You rated this Don't Miss It · in your Favorites"
    );
    expect(yourStanding("logged", null, "show", true)).toBe("You watched this · in your Favorites");
  });
});
