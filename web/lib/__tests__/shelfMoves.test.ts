import type { SupabaseClient } from "@supabase/supabase-js";
import { describe, expect, it, vi } from "vitest";
import { finishItem, PROGRESS_ACTIONS, startItem, UNFINISHED_ACTIONS } from "@/lib/library";

const POST = "33333333-3333-3333-3333-333333333333";

interface Recorded {
  values: Record<string, unknown>;
  filters: [string, unknown][];
}

function makeClient(): { client: SupabaseClient; recorded: Recorded[] } {
  const recorded: Recorded[] = [];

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

describe("moving an item along the library", () => {
  it("starting is guarded on the row still being merely saved", async () => {
    // The guard is the whole point. A shelf rendered a minute ago may be
    // describing a row another tab has since finished, and a write by id
    // alone would quietly demote it back to in-progress.
    const { client, recorded } = makeClient();
    await startItem(client, POST);

    expect(recorded).toHaveLength(1);
    expect(recorded[0].values).toEqual({ action: "started" });
    expect(recorded[0].filters).toEqual([
      ["id", POST],
      ["action", "saved"]
    ]);
  });

  it("finishing is guarded on the row still being in progress", async () => {
    const { client, recorded } = makeClient();
    await finishItem(client, POST);

    expect(recorded[0].values).toEqual({ action: "logged" });
    expect(recorded[0].filters).toEqual([
      ["id", POST],
      ["action", "started"]
    ]);
  });

  it("finishing leaves the rating alone", async () => {
    // Somebody may have rated a thing while they were part-way through it.
    // Getting to the end is not a reason to forget what they said.
    const { client, recorded } = makeClient();
    await finishItem(client, POST);

    expect(Object.keys(recorded[0].values)).toEqual(["action"]);
  });

  it("surfaces a refused write rather than reporting success", async () => {
    const client = {
      from: vi.fn(() => ({
        update: vi.fn(() => {
          const chain = {
            eq: vi.fn(() => chain),
            then: (resolve: (r: { error: Error }) => unknown) =>
              Promise.resolve(resolve({ error: new Error("rls") }))
          };
          return chain;
        })
      }))
    } as unknown as SupabaseClient;

    await expect(startItem(client, POST)).rejects.toThrow("rls");
  });
});

describe("the action sets", () => {
  it("keep the shelves disjoint", () => {
    // Three shelves selecting on one column only works while no action is
    // on two of them. Asserted because it is the assumption every shelf
    // query makes and none of them states.
    expect(PROGRESS_ACTIONS).toEqual(["started"]);
    expect(UNFINISHED_ACTIONS).toEqual(["saved", "started"]);
  });
});
