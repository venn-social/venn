import type { SupabaseClient } from "@supabase/supabase-js";
import { describe, expect, it, vi } from "vitest";
import { CaptionTooLongError, updatePostCaption } from "@/lib/library";
import { loggedOnLabel } from "@/lib/relativeTime";

const POST = "55555555-5555-5555-5555-555555555555";

function makeClient() {
  const recorded: { values: Record<string, unknown>; filters: [string, unknown][] }[] = [];
  const client = {
    from: vi.fn(() => ({
      update: vi.fn((values: Record<string, unknown>) => {
        const filters: [string, unknown][] = [];
        const chain = {
          eq: vi.fn((column: string, value: unknown) => {
            filters.push([column, value]);
            return chain;
          }),
          then: (resolve: (r: { error: null }) => unknown) => {
            recorded.push({ values, filters });
            return Promise.resolve(resolve({ error: null }));
          }
        };
        return chain;
      })
    }))
  };
  return { client: client as unknown as SupabaseClient, recorded };
}

describe("updatePostCaption", () => {
  it("writes the sanitised note against the post", async () => {
    const { client, recorded } = makeClient();
    await updatePostCaption(client, POST, "  Devastating.  ");

    expect(recorded).toHaveLength(1);
    expect(recorded[0].values).toEqual({ caption: "Devastating." });
    expect(recorded[0].filters).toEqual([["id", POST]]);
  });

  it("clears the note when the field is emptied, rather than failing", async () => {
    // posts_caption_length allows null, and removing a note you no longer
    // want is an edit, not an error.
    const { client, recorded } = makeClient();
    await updatePostCaption(client, POST, "   ");
    expect(recorded[0].values).toEqual({ caption: null });
  });

  it("refuses a note past the 500 the column allows", async () => {
    const { client, recorded } = makeClient();
    await expect(updatePostCaption(client, POST, "x".repeat(501))).rejects.toBeInstanceOf(
      CaptionTooLongError
    );
    // Nothing written — the constraint would have rejected it anyway, and
    // failing before the round trip is the point of sanitising.
    expect(recorded).toHaveLength(0);
  });

  it("never touches the rating or the action", async () => {
    // Keeping them apart is what stops a typo fix from moving created_at:
    // posts_touch_on_state_change fires on action and rating only.
    const { client, recorded } = makeClient();
    await updatePostCaption(client, POST, "A note.");
    expect(Object.keys(recorded[0].values)).toEqual(["caption"]);
  });
});

describe("loggedOnLabel", () => {
  it("gives a day rather than an elapsed span", () => {
    // A shelf holds years of things, so "68w" is not an answer to "when did
    // I log this".
    const label = loggedOnLabel(new Date("2026-08-12T10:00:00Z"), "en-GB");
    expect(label).toContain("2026");
    expect(label).toMatch(/Aug/);
    expect(label).not.toMatch(/\d+w/);
  });

  it("leaves out the time of day", () => {
    const label = loggedOnLabel(new Date("2026-08-12T22:45:00Z"), "en-GB");
    expect(label).not.toContain(":");
  });
});
