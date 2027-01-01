import type { SupabaseClient } from "@supabase/supabase-js";
import { describe, expect, it, vi } from "vitest";
import { logFromFeed, saveToWatchlist } from "@/lib/library";

const AUTHOR = "11111111-1111-1111-1111-111111111111";
const MEDIA = "22222222-2222-2222-2222-222222222222";

interface Recorded {
  upsert: { values: Record<string, unknown>; options: Record<string, unknown> }[];
  update: { values: Record<string, unknown>; filters: [string, unknown][] }[];
}

function makeClient(): { client: SupabaseClient; recorded: Recorded } {
  const recorded: Recorded = { upsert: [], update: [] };

  const client = {
    from: vi.fn(() => ({
      upsert: vi.fn(async (values: Record<string, unknown>, options: Record<string, unknown>) => {
        recorded.upsert.push({ values, options });
        return { error: null };
      }),
      update: vi.fn((values: Record<string, unknown>) => {
        const filters: [string, unknown][] = [];
        const chain = {
          eq: vi.fn((column: string, value: unknown) => {
            filters.push([column, value]);
            return chain;
          }),
          // Recorded the same way as `eq`: what matters to these tests is
          // which column is narrowed to what, not the operator it took.
          in: vi.fn((column: string, values_: unknown) => {
            filters.push([column, values_]);
            return chain;
          }),
          then: (resolve: (r: { error: null }) => unknown) => {
            recorded.update.push({ values, filters });
            return Promise.resolve(resolve({ error: null }));
          }
        };
        return chain;
      })
    }))
  };

  return { client: client as unknown as SupabaseClient, recorded };
}

describe("logFromFeed", () => {
  it("never overwrites a row it did not insert", async () => {
    // The bug this replaces: a plain upsert wrote rating: null and
    // caption: null over an existing row, so tapping the tick on a film you
    // had rated "Love" with a caption threw both away.
    const { client, recorded } = makeClient();
    await logFromFeed(client, { authorId: AUTHOR, mediaId: MEDIA });

    expect(recorded.upsert).toHaveLength(1);
    expect(recorded.upsert[0].options.ignoreDuplicates).toBe(true);
  });

  it("promotes only an unfinished row", async () => {
    // The action filter is the whole guard: without it the update would
    // demote anything already rated back to a bare log.
    //
    // Both unfinished states, since `started` shipped: something you are
    // half-way through is exactly what you are most likely to log from the
    // feed, and leaving it out would have left it stuck on the Now shelf
    // with the feed reporting success.
    const { client, recorded } = makeClient();
    await logFromFeed(client, { authorId: AUTHOR, mediaId: MEDIA });

    expect(recorded.update).toHaveLength(1);
    expect(recorded.update[0].values).toEqual({ action: "logged" });
    expect(recorded.update[0].filters).toEqual([
      ["author_id", AUTHOR],
      ["media_id", MEDIA],
      ["action", ["saved", "started"]]
    ]);
  });

  it("inserts the item as logged when nothing is there yet", async () => {
    const { client, recorded } = makeClient();
    await logFromFeed(client, { authorId: AUTHOR, mediaId: MEDIA });

    expect(recorded.upsert[0].values).toMatchObject({
      author_id: AUTHOR,
      media_id: MEDIA,
      action: "logged"
    });
  });
});

describe("saveToWatchlist", () => {
  it("still refuses to touch an existing row", async () => {
    // Unchanged behaviour, asserted so the two paths stay symmetrical.
    const { client, recorded } = makeClient();
    await saveToWatchlist(client, { authorId: AUTHOR, mediaId: MEDIA });

    expect(recorded.upsert[0].options.ignoreDuplicates).toBe(true);
    expect(recorded.update).toHaveLength(0);
  });
});
