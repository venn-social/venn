import type { SupabaseClient } from "@supabase/supabase-js";
import { describe, expect, it, vi } from "vitest";
import { saveCandidate } from "@/lib/library";
import type { MediaCandidate } from "@/lib/catalog/types";

const AUTHOR = "11111111-1111-1111-1111-111111111111";
const MEDIA = "22222222-2222-2222-2222-222222222222";

const candidate: MediaCandidate = {
  id: "openlibrary:book:OL123W",
  title: "Piranesi",
  primaryCreator: "Susanna Clarke",
  year: 2020,
  coverUrl: null,
  overview: null,
  externalId: "OL123W",
  externalSource: "openlibrary",
  kind: "book"
};

function makeClient() {
  const upserts: { table: string; options: Record<string, unknown> }[] = [];
  let table = "";

  const client = {
    from: vi.fn((name: string) => {
      table = name;
      return {
        // upsertMedia reads an existing row first.
        select: vi.fn(() => ({
          eq: vi.fn(function self() {
            return { eq: self, limit: vi.fn(async () => ({ data: [{ id: MEDIA }], error: null })) };
          })
        })),
        upsert: vi.fn(async (_values: unknown, options: Record<string, unknown>) => {
          upserts.push({ table, options });
          return { error: null };
        })
      };
    })
  };
  return { client: client as unknown as SupabaseClient, upserts };
}

describe("saveCandidate", () => {
  it("never demotes something already in your collection", async () => {
    // A search result you have already rated must survive being bookmarked
    // by accident, so the post write is insert-if-absent.
    const { client, upserts } = makeClient();
    await saveCandidate(client, { authorId: AUTHOR, candidate });

    const postWrite = upserts.find((write) => write.table === "posts");
    expect(postWrite?.options.ignoreDuplicates).toBe(true);
  });
});
