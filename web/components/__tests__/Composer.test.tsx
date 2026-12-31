import { fireEvent, render, screen, waitFor } from "@testing-library/react";
import { beforeEach, describe, expect, it, vi } from "vitest";
import { Composer } from "@/components/Composer";

vi.mock("@/lib/supabase/client", () => ({ createClient: () => ({}) }));
vi.mock("next/navigation", () => ({
  useRouter: () => ({ push: vi.fn(), refresh: vi.fn() })
}));

const { addToHall } = vi.hoisted(() => ({ addToHall: vi.fn() }));

vi.mock("@/lib/hallOfFame", async () => {
  const actual = await vi.importActual<typeof import("@/lib/hallOfFame")>("@/lib/hallOfFame");
  return { ...actual, addToHall };
});

const { upsertMedia, createPost, fetchExistingLog } = vi.hoisted(() => ({
  upsertMedia: vi.fn(),
  createPost: vi.fn(),
  fetchExistingLog: vi.fn()
}));

vi.mock("@/lib/compose", async () => {
  const actual = await vi.importActual<typeof import("@/lib/compose")>("@/lib/compose");
  return { ...actual, upsertMedia, createPost, fetchExistingLog };
});

const { saveToWatchlist, saveCandidate } = vi.hoisted(() => ({
  saveToWatchlist: vi.fn(),
  saveCandidate: vi.fn()
}));

vi.mock("@/lib/library", async () => {
  const actual = await vi.importActual<typeof import("@/lib/library")>("@/lib/library");
  return { ...actual, saveToWatchlist, saveCandidate };
});

const candidate = {
  id: "tmdb:1",
  title: "Past Lives",
  primaryCreator: "Celine Song",
  year: 2023,
  coverUrl: null,
  overview: null,
  externalId: "1",
  externalSource: "tmdb" as const,
  kind: "movie" as const
};

beforeEach(() => {
  upsertMedia.mockReset().mockResolvedValue("media-1");
  createPost.mockReset().mockResolvedValue(undefined);
  // Nothing logged before, unless a test says otherwise.
  fetchExistingLog.mockReset().mockResolvedValue(null);
  saveToWatchlist.mockReset().mockResolvedValue(undefined);
  saveCandidate.mockReset().mockResolvedValue(undefined);
  vi.stubGlobal(
    "fetch",
    vi.fn(async () => ({ ok: true, json: async () => ({ candidates: [candidate] }) }))
  );
});

async function pickTheMovie() {
  fireEvent.change(screen.getByPlaceholderText("Search for anything"), { target: { value: "past lives" } });
  fireEvent.click(await screen.findByRole("button", { name: /^Past Lives/ }));
}

describe("Composer", () => {
  it("shows results for a query and lets one be picked", async () => {
    render(<Composer userId="u1" />);
    await pickTheMovie();
    expect(await screen.findByRole("button", { name: "Log" })).toBeDefined();
  });

  it("logs a rated post, in the two taps the picker asks for", async () => {
    render(<Composer userId="u1" />);
    await pickTheMovie();

    fireEvent.click(screen.getByRole("button", { name: "Yes" }));
    fireEvent.click(screen.getByRole("button", { name: "Don't Miss It" }));
    fireEvent.click(screen.getByRole("button", { name: "Log" }));

    await waitFor(() => expect(createPost).toHaveBeenCalled());
    expect(createPost.mock.calls[0][1]).toMatchObject({ action: "rated", rating: 5 });
  });

  it("settles Maybe on one tap", async () => {
    render(<Composer userId="u1" />);
    await pickTheMovie();

    fireEvent.click(screen.getByRole("button", { name: "Maybe" }));
    fireEvent.click(screen.getByRole("button", { name: "Log" }));

    await waitFor(() => expect(createPost).toHaveBeenCalled());
    expect(createPost.mock.calls[0][1]).toMatchObject({ action: "rated", rating: 3 });
  });

  it("logs a plain post when the question goes unanswered", async () => {
    render(<Composer userId="u1" />);
    await pickTheMovie();

    fireEvent.click(screen.getByRole("button", { name: "Log" }));

    await waitFor(() => expect(createPost).toHaveBeenCalled());
    expect(createPost.mock.calls[0][1]).toMatchObject({ action: "logged", rating: null });
  });

  it("saves without ever overwriting a row it did not insert", async () => {
    // `createPost` upserts and overwrites on conflict, so routing a save
    // through it demoted anything already rated and threw the rating and
    // the note away. The guarded path is insert-if-absent.
    render(<Composer userId="u1" />);
    await pickTheMovie();

    fireEvent.click(screen.getByRole("button", { name: "Want to watch" }));

    await waitFor(() => expect(saveToWatchlist).toHaveBeenCalled());
    expect(saveToWatchlist.mock.calls[0][1]).toMatchObject({
      authorId: "u1",
      mediaId: "media-1"
    });
    expect(createPost).not.toHaveBeenCalled();
  });

  it("starts from the kind and query it was given", async () => {
    render(<Composer userId="u1" initialKind="book" initialQuery="piranesi" />);

    expect(screen.getByDisplayValue("piranesi")).toBeDefined();
    expect(screen.getByRole("tab", { name: "Books" }).getAttribute("aria-selected")).toBe("true");
    // The prefilled query searches immediately, without retyping.
    expect(await screen.findByRole("button", { name: /^Past Lives/ })).toBeDefined();
  });

  it("surfaces the rate-limit message distinctly from a generic failure", async () => {
    // The posts trigger raises P0429; waiting actually helps, so the copy
    // should say so rather than "try again".
    createPost.mockRejectedValue({ code: "P0429" });
    render(<Composer userId="u1" />);
    await pickTheMovie();

    fireEvent.click(screen.getByRole("button", { name: "Log" }));

    expect(await screen.findByText(/logging very fast/)).toBeDefined();
  });
  it("stays on the page after logging and offers a list", async () => {
    // Bouncing to the feed made you navigate back to finish the thought;
    // logging and listing are the same intent.
    render(<Composer userId="u1" />);
    await pickTheMovie();

    fireEvent.click(screen.getByRole("button", { name: "Log" }));

    expect(await screen.findByText("Logged")).toBeDefined();
    // The sentence went; the heading carries it now.
    expect(screen.getByRole("heading", { name: "Logged" })).toBeDefined();
    expect(screen.getByRole("button", { name: "Also add to a list" })).toBeDefined();
  });

  it("says saved, not logged, for a watchlist item", async () => {
    render(<Composer userId="u1" />);
    await pickTheMovie();

    fireEvent.click(screen.getByRole("button", { name: "Want to watch" }));

    expect(await screen.findByText("Saved")).toBeDefined();
    expect(screen.getByRole("heading", { name: "Saved" })).toBeDefined();
  });
});

describe("favouriting on the way in", () => {
  beforeEach(() => {
    addToHall.mockReset().mockResolvedValue({ added: true, full: false });
  });

  async function pickSomething() {
    render(<Composer userId="u1" />);
    fireEvent.change(screen.getByPlaceholderText("Search for anything"), {
      target: { value: "past lives" }
    });
    fireEvent.click(await screen.findByRole("button", { name: /^Past Lives/ }));
  }

  it("does not star unless asked", async () => {
    await pickSomething();
    fireEvent.click(screen.getByRole("button", { name: "Log" }));
    await waitFor(() => expect(createPost).toHaveBeenCalled());
    expect(addToHall).not.toHaveBeenCalled();
  });

  it("stars what you logged when the star is on", async () => {
    await pickSomething();
    fireEvent.click(screen.getByRole("button", { name: "Add to Favorites" }));
    fireEvent.click(screen.getByRole("button", { name: "Log" }));
    await waitFor(() => expect(addToHall).toHaveBeenCalled());
  });

  it("leaves the watchlist alone, which cannot hold a starred thing", async () => {
    // The database refuses to keep something you have not got to yet in a
    // hall of things you loved, so the star simply does not apply here.
    await pickSomething();
    fireEvent.click(screen.getByRole("button", { name: "Add to Favorites" }));
    fireEvent.click(screen.getByRole("button", { name: "Want to watch" }));
    await waitFor(() => expect(saveToWatchlist).toHaveBeenCalled());
    expect(addToHall).not.toHaveBeenCalled();
  });

  it("says so when Favorites is already full, without losing the log", async () => {
    addToHall.mockResolvedValue({ added: false, full: true });
    await pickSomething();
    fireEvent.click(screen.getByRole("button", { name: "Add to Favorites" }));
    fireEvent.click(screen.getByRole("button", { name: "Log" }));

    expect(await screen.findByText(/Favorites is full/i)).toBeDefined();
  });
});

describe("the Favorites prompt the top tier earns", () => {
  beforeEach(() => {
    addToHall.mockResolvedValue({ added: true, full: false });
  });

  it("asks only after the strongest answer", async () => {
    render(<Composer userId="u1" />);
    await pickTheMovie();

    fireEvent.click(screen.getByRole("button", { name: "Yes" }));
    fireEvent.click(screen.getByRole("button", { name: "Worth It" }));
    // Worth It is not a claim about who you are, so it earns no question.
    expect(screen.queryByText("One of your Favorites?")).toBeNull();

    fireEvent.click(screen.getByRole("button", { name: "Don't Miss It" }));
    expect(screen.getByText("One of your Favorites?")).toBeDefined();
  });

  it("stars it when the prompt is accepted, and writes that on log", async () => {
    render(<Composer userId="u1" />);
    await pickTheMovie();

    fireEvent.click(screen.getByRole("button", { name: "Yes" }));
    fireEvent.click(screen.getByRole("button", { name: "Don't Miss It" }));
    // Two controls say this; the prompt's is the one inside the prompt.
    fireEvent.click(screen.getAllByRole("button", { name: "Add to Favorites" })[0]);

    // Answering it puts the question away and lights the standing control.
    expect(screen.queryByText("One of your Favorites?")).toBeNull();
    expect(screen.getByRole("button", { name: "In Favorites" })).toBeDefined();

    fireEvent.click(screen.getByRole("button", { name: "Log" }));
    await waitFor(() => expect(addToHall).toHaveBeenCalled());
  });

  it("writes nothing when the prompt is declined", async () => {
    render(<Composer userId="u1" />);
    await pickTheMovie();

    fireEvent.click(screen.getByRole("button", { name: "Yes" }));
    fireEvent.click(screen.getByRole("button", { name: "Don't Miss It" }));
    fireEvent.click(screen.getByRole("button", { name: "Not this one" }));

    expect(screen.queryByText("One of your Favorites?")).toBeNull();
    // Declining is not the same as being asked again on the next render, and
    // it is not the same as starring. The control below stays available.
    expect(screen.getByRole("button", { name: "Add to Favorites" })).toBeDefined();

    fireEvent.click(screen.getByRole("button", { name: "Log" }));
    await waitFor(() => expect(createPost).toHaveBeenCalled());
    expect(addToHall).not.toHaveBeenCalled();
  });

  it("does not ask again once the thing is already a favourite", async () => {
    render(<Composer userId="u1" />);
    await pickTheMovie();

    // Starred first, rated second — the prompt would be redundant.
    fireEvent.click(screen.getByRole("button", { name: "Add to Favorites" }));
    fireEvent.click(screen.getByRole("button", { name: "Yes" }));
    fireEvent.click(screen.getByRole("button", { name: "Don't Miss It" }));

    expect(screen.queryByText("One of your Favorites?")).toBeNull();
  });
});

describe("logging something you logged before", () => {
  const priorLog = {
    postId: "p1",
    action: "rated" as const,
    rating: 4,
    caption: "Lovely, quiet film.",
    loggedAt: new Date("2026-03-03T10:00:00Z"),
    hallPosition: null
  };

  it("says when you logged it, and what saving will do", async () => {
    fetchExistingLog.mockResolvedValue(priorLog);
    render(<Composer userId="u1" />);
    await pickTheMovie();

    expect(await screen.findByText(/You logged this on/)).toBeDefined();
    expect(screen.getByText(/Saving replaces them/)).toBeDefined();
  });

  it("opens on the rating and the note that are already stored", async () => {
    // The whole point: a second log is an upsert, so arriving with an empty
    // form and saving would overwrite a considered rating with nothing.
    fetchExistingLog.mockResolvedValue(priorLog);
    render(<Composer userId="u1" />);
    await pickTheMovie();

    await waitFor(() =>
      expect(screen.getByRole("button", { name: "Worth It" }).getAttribute("aria-pressed")).toBe(
        "true"
      )
    );
    // A textarea holds its text as a property, not an attribute.
    const note = screen.getByPlaceholderText("Add a note") as HTMLTextAreaElement;
    expect(note.value).toBe("Lovely, quiet film.");
  });

  it("keeps the note when you save without touching it", async () => {
    fetchExistingLog.mockResolvedValue(priorLog);
    render(<Composer userId="u1" />);
    await pickTheMovie();

    fireEvent.click(await screen.findByRole("button", { name: "Update" }));

    await waitFor(() => expect(createPost).toHaveBeenCalled());
    expect(createPost.mock.calls[0][1]).toMatchObject({
      action: "rated",
      rating: 4,
      caption: "Lovely, quiet film."
    });
  });

  it("calls the button Update rather than Log", async () => {
    fetchExistingLog.mockResolvedValue(priorLog);
    render(<Composer userId="u1" />);
    await pickTheMovie();

    expect(await screen.findByRole("button", { name: "Update" })).toBeDefined();
    expect(screen.queryByRole("button", { name: "Log" })).toBeNull();
  });

  it("shows the star as already on when it is a favourite", async () => {
    fetchExistingLog.mockResolvedValue({ ...priorLog, hallPosition: 3 });
    render(<Composer userId="u1" />);
    await pickTheMovie();

    expect(await screen.findByRole("button", { name: /In Favorites/ })).toBeDefined();
  });

  it("says nothing for a title that is new to you", async () => {
    render(<Composer userId="u1" />);
    await pickTheMovie();

    expect(screen.queryByText(/You logged this on/)).toBeNull();
    expect(await screen.findByRole("button", { name: "Log" })).toBeDefined();
  });

  it("still lets you log when the lookup fails", async () => {
    // Not knowing about a previous log costs the old rating. Blocking the
    // log would cost the new one too.
    fetchExistingLog.mockRejectedValue(new Error("offline"));
    render(<Composer userId="u1" />);
    await pickTheMovie();

    fireEvent.click(await screen.findByRole("button", { name: "Log" }));
    await waitFor(() => expect(createPost).toHaveBeenCalled());
  });
});

describe("reading about something before logging it", () => {
  it("offers About on every search result", async () => {
    // The composer's row goes straight to the form, so "what is this" —
    // the question that comes before "how was it" — had no answer here.
    render(<Composer userId="u1" />);
    fireEvent.change(screen.getByPlaceholderText("Search for anything"), {
      target: { value: "past lives" }
    });

    expect(await screen.findByRole("button", { name: "About Past Lives" })).toBeDefined();
  });

  it("marks each result with its kind", async () => {
    render(<Composer userId="u1" />);
    fireEvent.change(screen.getByPlaceholderText("Search for anything"), {
      target: { value: "past lives" }
    });
    await screen.findByRole("button", { name: /^Past Lives/ });

    expect(document.querySelectorAll("li svg").length).toBeGreaterThan(0);
  });
});
