import { fireEvent, render, screen, waitFor } from "@testing-library/react";
import { beforeEach, describe, expect, it, vi } from "vitest";
import { FeedItemMenu } from "@/components/FeedItemMenu";

vi.mock("next/navigation", () => ({ useRouter: () => ({ refresh: vi.fn(), push: vi.fn() }) }));
vi.mock("@/lib/supabase/client", () => ({ createClient: () => ({}) }));

const logFromFeed = vi.fn();
const saveToWatchlist = vi.fn();
vi.mock("@/lib/library", () => ({
  logFromFeed: (...args: unknown[]) => logFromFeed(...args),
  saveToWatchlist: (...args: unknown[]) => saveToWatchlist(...args)
}));

const fetchListsFor = vi.fn();
vi.mock("@/lib/lists", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@/lib/lists")>();
  return { ...actual, fetchListsFor: (...args: unknown[]) => fetchListsFor(...args) };
});

function openMenu() {
  render(
    <FeedItemMenu
      mediaId="media-1"
      mediaTitle="Piranesi"
      mediaKind="book"
      viewerId="viewer-1"
    />
  );
  fireEvent.click(screen.getByRole("button", { name: "Options for Piranesi" }));
}

describe("FeedItemMenu", () => {
  beforeEach(() => {
    vi.clearAllMocks();
    fetchListsFor.mockResolvedValue([]);
    logFromFeed.mockResolvedValue(undefined);
    saveToWatchlist.mockResolvedValue(undefined);
  });

  it("offers filing it in a list, beside logging and saving it", () => {
    // The tester's words: there should always be a button on each post to
    // add it to your lists.
    openMenu();

    expect(screen.getByRole("menuitem", { name: "Log" })).toBeDefined();
    expect(screen.getByRole("menuitem", { name: "Want to read" })).toBeDefined();
    expect(screen.getByRole("menuitem", { name: "Add to a list" })).toBeDefined();
  });

  it("opens the picker rather than writing, because which list is a question", async () => {
    openMenu();
    fireEvent.click(screen.getByRole("menuitem", { name: "Add to a list" }));

    await waitFor(() =>
      expect(screen.getByRole("dialog", { name: "Add Piranesi to a list" })).toBeDefined()
    );
    // Opening is not filing: nothing has been written to anything yet.
    expect(logFromFeed).not.toHaveBeenCalled();
    expect(saveToWatchlist).not.toHaveBeenCalled();
  });

  it("still logs straight from the menu", async () => {
    openMenu();
    fireEvent.click(screen.getByRole("menuitem", { name: "Log" }));

    await waitFor(() =>
      expect(logFromFeed).toHaveBeenCalledWith(expect.anything(), {
        authorId: "viewer-1",
        mediaId: "media-1"
      })
    );
  });
});
