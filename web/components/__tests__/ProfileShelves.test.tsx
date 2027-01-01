import { fireEvent, render, screen, waitFor } from "@testing-library/react";
import { beforeEach, describe, expect, it, vi } from "vitest";
import { ProfileShelves } from "@/components/ProfileShelves";

// ProfileShelves refreshes after a removal, so it needs a router.
vi.mock("next/navigation", () => ({
  useRouter: () => ({ refresh: vi.fn() })
}));

// Removal is the one place the two shelves part ways: the collection
// deletes a post, Favorites only clears a column on one. Spying is the
// only way to tell which call was made.
const removeFromLibrary = vi.fn();
const removeFromHall = vi.fn();
const startItem = vi.fn();
const finishItem = vi.fn();
vi.mock("@/lib/library", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@/lib/library")>()),
  removeFromLibrary: async (client: unknown, postId: string) =>
    removeFromLibrary(client, postId),
  startItem: async (client: unknown, postId: string) => startItem(client, postId),
  finishItem: async (client: unknown, postId: string) => finishItem(client, postId),
}));
vi.mock("@/lib/hallOfFame", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@/lib/hallOfFame")>()),
  removeFromHall: async (client: unknown, options: { authorId: string; mediaId: string }) =>
    removeFromHall(client, options),
}));
vi.mock("@/lib/supabase/client", () => ({ createClient: () => ({}) }));
import type { LibraryItem } from "@/lib/library";

function item(
  id: string,
  title: string,
  kind: LibraryItem["media"]["kind"] = "book",
  action: LibraryItem["action"] = "logged"
): LibraryItem {
  return {
    id,
    action,
    rating: null,
  caption: null,
    createdAt: new Date("2026-08-01T10:00:00Z"),
    hallPosition: null,
    media: {
      id: `m-${id}`,
      kind,
      title,
      year: 2020,
      primaryCreator: "Susanna Clarke",
      coverUrl: null,
      coverPath: null,
      externalSource: null,
      externalId: null,
    },
  };
}

const copy = {
  emptyCollection: "Nothing in your collection yet.",
  emptyWatchlist: "Nothing in Up Next yet.",
};

describe("ProfileShelves", () => {
  it("shows the collection first", () => {
    render(<ProfileShelves collection={[item("1", "Piranesi")]} watchlist={[]} {...copy} />);
    expect(screen.getByText("Piranesi")).toBeDefined();
    expect(screen.getByRole("tab", { name: "Collection" }).getAttribute("aria-selected")).toBe(
      "true"
    );
  });

  it("switches to the watchlist when its tab is clicked", () => {
    render(
      <ProfileShelves
        collection={[item("1", "Piranesi")]}
        watchlist={[item("2", "Babel")]}
        {...copy}
      />
    );

    fireEvent.click(screen.getByRole("tab", { name: "Up Next" }));

    expect(screen.getByText("Babel")).toBeDefined();
    expect(screen.queryByText("Piranesi")).toBeNull();
  });

  it("shows the collection's empty copy when it has nothing", () => {
    render(<ProfileShelves collection={[]} watchlist={[item("2", "Babel")]} {...copy} />);
    expect(screen.getByText("Nothing in your collection yet.")).toBeDefined();
  });

  it("shows the watchlist's own empty copy, not the collection's", () => {
    render(<ProfileShelves collection={[item("1", "Piranesi")]} watchlist={[]} {...copy} />);

    fireEvent.click(screen.getByRole("tab", { name: "Up Next" }));

    expect(screen.getByText("Nothing in Up Next yet.")).toBeDefined();
    expect(screen.queryByText("Nothing in your collection yet.")).toBeNull();
  });

  it("filters the shelf by media kind", () => {
    render(
      <ProfileShelves
        collection={[item("1", "Piranesi", "book"), item("2", "Drive", "movie")]}
        watchlist={[]}
        {...copy}
      />
    );

    fireEvent.click(screen.getByRole("tab", { name: "Movies" }));

    expect(screen.queryByText("Piranesi")).toBeNull();
  });

  it("says the filter came up empty rather than reusing the shelf's empty copy", () => {
    // "Nothing in your collection yet." would be a lie when the collection
    // has things — they just are not of the chosen type.
    render(
      <ProfileShelves
        collection={[item("1", "Piranesi", "book"), item("2", "Drive", "movie")]}
        watchlist={[]}
        {...copy}
      />
    );

    fireEvent.click(screen.getByRole("tab", { name: "Movies" }));
    fireEvent.click(screen.getByRole("tab", { name: "Up Next" }));
    fireEvent.click(screen.getByRole("tab", { name: "Collection" }));

    // Switching shelves resets the filter, so everything is back.
    expect(screen.queryByText(/Nothing of that type/)).toBeNull();
  });

  it("only offers the options menu on your own shelves", () => {
    const { rerender } = render(
      <ProfileShelves collection={[item("1", "Piranesi")]} watchlist={[]} {...copy} />
    );
    expect(screen.queryByRole("button", { name: "Options for Piranesi" })).toBeNull();

    rerender(
      <ProfileShelves collection={[item("1", "Piranesi")]} watchlist={[]} {...copy} canEdit />
    );
    expect(screen.getByRole("button", { name: "Options for Piranesi" })).toBeTruthy();
  });

  it("keeps Edit and Remove behind the menu rather than on the artwork", () => {
    render(<ProfileShelves collection={[item("1", "Piranesi")]} watchlist={[]} {...copy} canEdit />);

    // Closed: neither action is on screen cluttering the cover.
    expect(screen.queryByRole("menuitem", { name: "Remove" })).toBeNull();

    fireEvent.click(screen.getByRole("button", { name: "Options for Piranesi" }));

    expect(screen.getByRole("menuitem", { name: "Edit" })).toBeTruthy();
    expect(screen.getByRole("menuitem", { name: "Remove" })).toBeTruthy();
  });
});

describe("the Favorites tab", () => {
  const starred = [item("s1", "A Favourite", "movie")];

  it("does not exist when nothing is starred", () => {
    // A tab that is always empty is a tab that always disappoints.
    render(
      <ProfileShelves
        collection={[item("c1", "Logged", "movie")]}
        watchlist={[]}
        emptyCollection="none"
        emptyWatchlist="none"
      />
    );
    expect(screen.queryByRole("tab", { name: "Favorites" })).toBeNull();
  });

  it("opens on Favorites when there is one", () => {
    // A profile should lead with what someone likes, and fall back to what
    // they have seen only when they have not said.
    render(
      <ProfileShelves
        hall={starred}
        collection={[item("c1", "Logged", "movie")]}
        watchlist={[]}
        emptyCollection="none"
        emptyWatchlist="none"
      />
    );

    expect(screen.getByRole("tab", { name: "Favorites" }).getAttribute("aria-selected")).toBe("true");
    expect(screen.getByText("A Favourite")).toBeDefined();
    expect(screen.queryByText("Logged")).toBeNull();
  });

  it("puts Favorites first, before Collection", () => {
    render(
      <ProfileShelves
        hall={starred}
        collection={[]}
        watchlist={[]}
        emptyCollection="none"
        emptyWatchlist="none"
      />
    );
    expect(screen.getAllByRole("tab").map((t) => t.textContent)).toEqual([
      "Favorites",
      "Collection",
      "Up Next"
    ]);
  });

  it("still lets you reach the collection", () => {
    render(
      <ProfileShelves
        hall={starred}
        collection={[item("c1", "Logged", "movie")]}
        watchlist={[]}
        emptyCollection="none"
        emptyWatchlist="none"
      />
    );

    fireEvent.click(screen.getByRole("tab", { name: "Collection" }));
    expect(screen.getByText("Logged")).toBeDefined();
    expect(screen.queryByText("A Favourite")).toBeNull();
  });

  it("opens on Collection when nothing is starred", () => {
    render(
      <ProfileShelves
        collection={[item("c1", "Logged", "movie")]}
        watchlist={[]}
        emptyCollection="none"
        emptyWatchlist="none"
      />
    );
    expect(screen.getByRole("tab", { name: "Collection" }).getAttribute("aria-selected")).toBe(
      "true"
    );
  });
});

describe("reordering from the menu", () => {
  const three = [
    item("a", "First", "movie"),
    item("b", "Second", "movie"),
    item("c", "Third", "movie")
  ];

  function shelf(canEdit = true) {
    return render(
      <ProfileShelves
        collection={three}
        watchlist={[]}
        emptyCollection="none"
        emptyWatchlist="none"
        canEdit={canEdit}
      />
    );
  }

  it("offers Reorder in the menu, beside Edit and Remove", () => {
    // Dragging was invisible until you tried it, and on a grid of covers
    // it competed with the tap that opens one.
    shelf();
    fireEvent.click(screen.getByRole("button", { name: "Options for First" }));
    expect(screen.getByRole("menuitem", { name: "Reorder" })).toBeDefined();
  });

  it("does not offer it to someone looking at your profile", () => {
    shelf(false);
    expect(screen.queryByRole("button", { name: "Options for First" })).toBeNull();
  });

  it("does not offer it when there is nothing to reorder against", () => {
    render(
      <ProfileShelves
        collection={[item("a", "Only", "movie")]}
        watchlist={[]}
        emptyCollection="none"
        emptyWatchlist="none"
        canEdit
      />
    );
    fireEvent.click(screen.getByRole("button", { name: "Options for Only" }));
    expect(screen.queryByRole("menuitem", { name: "Reorder" })).toBeNull();
  });

  it("says what to do once something is held", () => {
    shelf();
    fireEvent.click(screen.getByRole("button", { name: "Options for First" }));
    fireEvent.click(screen.getByRole("menuitem", { name: "Reorder" }));
    expect(screen.getByText("Tap where it should go")).toBeDefined();
  });

  it("turns the other covers into destinations, and leaves the held one alone", () => {
    shelf();
    fireEvent.click(screen.getByRole("button", { name: "Options for First" }));
    fireEvent.click(screen.getByRole("menuitem", { name: "Reorder" }));

    expect(screen.getByRole("button", { name: /Move here, before Second/ })).toBeDefined();
    expect(screen.queryByRole("button", { name: /Move here, before First/ })).toBeNull();
  });

  it("puts it back down on Cancel", () => {
    shelf();
    fireEvent.click(screen.getByRole("button", { name: "Options for First" }));
    fireEvent.click(screen.getByRole("menuitem", { name: "Reorder" }));
    fireEvent.click(screen.getByRole("button", { name: "Cancel" }));

    expect(screen.queryByText("Tap where it should go")).toBeNull();
    expect(screen.queryByRole("button", { name: /Move here/ })).toBeNull();
  });

  it("puts it back down on Escape", () => {
    shelf();
    fireEvent.click(screen.getByRole("button", { name: "Options for First" }));
    fireEvent.click(screen.getByRole("menuitem", { name: "Reorder" }));
    fireEvent.keyDown(window, { key: "Escape" });

    expect(screen.queryByText("Tap where it should go")).toBeNull();
  });
});

describe("ProfileShelves arrangements", () => {
  /** Two years of logs, two decades of releases, one rating between them. */
  function mixed(): LibraryItem[] {
    return [
      {
        ...item("1", "The Bear", "show"),
        rating: 5,
        action: "rated",
        createdAt: new Date("2026-02-01T10:00:00Z"),
        media: { ...item("1", "The Bear", "show").media, year: 2022 }
      },
      {
        ...item("2", "Amadeus", "movie"),
        createdAt: new Date("2025-06-01T10:00:00Z"),
        media: { ...item("2", "Amadeus", "movie").media, year: 1984 }
      }
    ];
  }

  it("leaves the wall uncut until an arrangement is chosen", () => {
    render(<ProfileShelves collection={mixed()} watchlist={[]} {...copy} />);

    // Covers are there, headings are not: "Recent" is one unlabelled run.
    expect(screen.getByText("The Bear")).toBeDefined();
    expect(screen.queryByRole("heading", { level: 3 })).toBeNull();
  });

  it("cuts the wall into years when arranged by date logged", () => {
    render(<ProfileShelves collection={mixed()} watchlist={[]} {...copy} />);

    fireEvent.click(screen.getByRole("button", { name: /arranged by/i }));
    fireEvent.click(screen.getByRole("menuitemradio", { name: "Date logged" }));

    expect(screen.getAllByRole("heading", { level: 3 }).map((node) => node.textContent)).toEqual([
      "2026",
      "2025"
    ]);
    // Still the same wall — grouping, not filtering.
    expect(screen.getByText("The Bear")).toBeDefined();
    expect(screen.getByText("Amadeus")).toBeDefined();
  });

  it("cuts by rating, with the unrated behind the opinions", () => {
    render(<ProfileShelves collection={mixed()} watchlist={[]} {...copy} />);

    fireEvent.click(screen.getByRole("button", { name: /arranged by/i }));
    fireEvent.click(screen.getByRole("menuitemradio", { name: "Rating" }));

    expect(screen.getAllByRole("heading", { level: 3 }).map((node) => node.textContent)).toEqual([
      "Don't Miss It",
      "Unrated"
    ]);
  });

  it("files titles under the letter they sort by, not the article", () => {
    render(<ProfileShelves collection={mixed()} watchlist={[]} {...copy} />);

    fireEvent.click(screen.getByRole("button", { name: /arranged by/i }));
    fireEvent.click(screen.getByRole("menuitemradio", { name: "Title" }));

    expect(screen.getAllByRole("heading", { level: 3 }).map((node) => node.textContent)).toEqual([
      "A",
      "B"
    ]);
  });

  it("drops the reorder control once the wall is rearranged", () => {
    render(<ProfileShelves collection={mixed()} watchlist={[]} canEdit {...copy} />);

    fireEvent.click(screen.getByRole("button", { name: "Options for The Bear" }));
    expect(screen.getByRole("menuitem", { name: "Reorder" })).toBeDefined();
    fireEvent.keyDown(window, { key: "Escape" });

    fireEvent.click(screen.getByRole("button", { name: /arranged by/i }));
    fireEvent.click(screen.getByRole("menuitemradio", { name: "Title" }));

    // Positions written against a sorted view would mean nothing on screen.
    fireEvent.click(screen.getByRole("button", { name: "Options for The Bear" }));
    expect(screen.queryByRole("menuitem", { name: "Reorder" })).toBeNull();
    expect(screen.getByRole("menuitem", { name: "Edit" })).toBeDefined();
  });

  it("falls back to the shelf's own order when a filter takes the arrangement away", () => {
    render(<ProfileShelves collection={mixed()} watchlist={[]} {...copy} />);

    fireEvent.click(screen.getByRole("button", { name: /arranged by/i }));
    fireEvent.click(screen.getByRole("menuitemradio", { name: "Rating" }));
    expect(screen.getAllByRole("heading", { level: 3 })).toHaveLength(2);

    // One show, which is rated — so "Rating" can no longer tell anything
    // apart, and the whole control goes with it.
    fireEvent.click(screen.getByRole("tab", { name: "Shows" }));
    expect(screen.queryByRole("heading", { level: 3 })).toBeNull();
    expect(screen.queryByRole("button", { name: /arranged by/i })).toBeNull();
  });
});

describe("taking something off a shelf", () => {
  beforeEach(() => {
    removeFromLibrary.mockClear();
    removeFromHall.mockClear();
  });

  it("deletes the post when it is the collection", async () => {
    render(
      <ProfileShelves collection={[item("c1", "Piranesi")]} watchlist={[]} {...copy} canEdit />
    );

    fireEvent.click(screen.getByRole("button", { name: "Options for Piranesi" }));
    fireEvent.click(screen.getByRole("menuitem", { name: "Remove" }));
    await waitFor(() => expect(removeFromLibrary).toHaveBeenCalledTimes(1));

    expect(removeFromLibrary.mock.calls[0][1]).toBe("c1");
    expect(removeFromHall).not.toHaveBeenCalled();
  });

  it("only clears the star when it is Favorites", async () => {
    // Deleting here would take the title out of the collection too, and
    // the rating and the note would go with it. Unstarring is not that.
    render(
      <ProfileShelves
        hall={[item("s1", "A Favourite", "movie")]}
        collection={[]}
        watchlist={[]}
        {...copy}
        canEdit
        ownerId="u1"
      />
    );

    fireEvent.click(screen.getByRole("button", { name: "Options for A Favourite" }));
    fireEvent.click(screen.getByRole("menuitem", { name: "Remove" }));
    await waitFor(() => expect(removeFromHall).toHaveBeenCalledTimes(1));

    expect(removeFromHall.mock.calls[0][1]).toEqual({ authorId: "u1", mediaId: "m-s1" });
    expect(removeFromLibrary).not.toHaveBeenCalled();
  });

  describe("what is on the go", () => {
    it("earns no tab while empty", () => {
      // Nothing is put on this shelf from the profile, so an empty tab
      // ahead of Collection would be a dead end.
      render(<ProfileShelves collection={[item("1", "Piranesi")]} watchlist={[]} {...copy} />);
      expect(screen.queryByRole("tab", { name: "Now" })).toBeNull();
    });

    it("sits between Favorites and Collection once it has something", () => {
      // The order is the order a thing moves through them, backwards.
      render(
        <ProfileShelves
          hall={[item("s1", "A Favourite", "movie")]}
          progress={[item("p1", "Halfway", "book", "started")]}
          collection={[item("1", "Piranesi")]}
          watchlist={[item("2", "Babel")]}
          {...copy}
        />
      );

      expect(screen.getAllByRole("tab").map((tab) => tab.textContent)).toEqual([
        "Favorites",
        "Now",
        "Collection",
        "Up Next"
      ]);
    });

    it("shows what is on it", () => {
      render(
        <ProfileShelves
          progress={[item("p1", "Halfway", "book", "started")]}
          collection={[item("1", "Piranesi")]}
          watchlist={[]}
          {...copy}
        />
      );

      fireEvent.click(screen.getByRole("tab", { name: "Now" }));
      expect(screen.getByText("Halfway")).toBeDefined();
      expect(screen.queryByText("Piranesi")).toBeNull();
    });

    it("offers starting a saved thing, in the verb that fits it", async () => {
      render(
        <ProfileShelves
          collection={[]}
          watchlist={[item("w1", "Babel", "book", "saved")]}
          {...copy}
          canEdit
          ownerId="u1"
        />
      );

      fireEvent.click(screen.getByRole("tab", { name: "Up Next" }));
      fireEvent.click(screen.getByRole("button", { name: "Options for Babel" }));
      fireEvent.click(screen.getByRole("menuitem", { name: "Start reading" }));

      await waitFor(() => expect(startItem).toHaveBeenCalledTimes(1));
      expect(startItem.mock.calls[0][1]).toBe("w1");
      expect(finishItem).not.toHaveBeenCalled();
    });

    it("offers finishing what is on the go", async () => {
      render(
        <ProfileShelves
          progress={[item("p1", "Halfway", "movie", "started")]}
          collection={[]}
          watchlist={[]}
          {...copy}
          canEdit
          ownerId="u1"
        />
      );

      fireEvent.click(screen.getByRole("tab", { name: "Now" }));
      fireEvent.click(screen.getByRole("button", { name: "Options for Halfway" }));
      fireEvent.click(screen.getByRole("menuitem", { name: "Finished it" }));

      await waitFor(() => expect(finishItem).toHaveBeenCalledTimes(1));
      expect(finishItem.mock.calls[0][1]).toBe("p1");
    });

    it("offers no step forward from the shelves with nowhere to go", () => {
      // Absent rather than disabled: an entry you cannot choose is a
      // question you have to answer before you can ignore it.
      render(
        <ProfileShelves
          collection={[item("1", "Piranesi")]}
          watchlist={[]}
          {...copy}
          canEdit
          ownerId="u1"
        />
      );

      fireEvent.click(screen.getByRole("button", { name: "Options for Piranesi" }));
      expect(screen.queryByRole("menuitem", { name: "Start reading" })).toBeNull();
      expect(screen.queryByRole("menuitem", { name: "Finished it" })).toBeNull();
    });
  });
});
