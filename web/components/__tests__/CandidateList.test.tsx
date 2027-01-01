import { fireEvent, render, screen } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import { CandidateList } from "@/components/CandidateList";
import type { MediaCandidate } from "@/lib/catalog/types";

function candidate(overrides: Partial<MediaCandidate> = {}): MediaCandidate {
  return {
    id: "openlibrary:book:OL123W",
    title: "Piranesi",
    primaryCreator: "Susanna Clarke",
    year: 2020,
    coverUrl: null,
    overview: null,
    externalId: "OL123W",
    externalSource: "openlibrary",
    kind: "book",
    ...overrides
  };
}

describe("CandidateList", () => {
  it("names the save control with the verb that fits the kind", () => {
    // The whole reason the control exists: a reader saving a novel should
    // not be offered "Add to Watchlist".
    render(<CandidateList candidates={[candidate()]} onPick={vi.fn()} onSave={vi.fn()} />);
    expect(screen.getByRole("button", { name: "Want to read" })).toBeDefined();
  });

  it("says watch for a film and listen for an album", () => {
    render(
      <CandidateList
        candidates={[
          candidate({ id: "a", kind: "movie" }),
          candidate({ id: "b", kind: "album" })
        ]}
        onPick={vi.fn()}
        onSave={vi.fn()}
      />
    );
    expect(screen.getByRole("button", { name: "Want to watch" })).toBeDefined();
    expect(screen.getByRole("button", { name: "Want to listen" })).toBeDefined();
  });

  it("saves without opening the composer", () => {
    const onSave = vi.fn();
    const onPick = vi.fn();
    render(<CandidateList candidates={[candidate()]} onPick={onPick} onSave={onSave} />);

    fireEvent.click(screen.getByRole("button", { name: "Want to read" }));
    expect(onSave).toHaveBeenCalledTimes(1);
    // Picking is what opens the composer, and saving is not picking.
    expect(onPick).not.toHaveBeenCalled();
  });

  it("still opens the composer when the row itself is tapped", () => {
    const onSave = vi.fn();
    const onPick = vi.fn();
    render(<CandidateList candidates={[candidate()]} onPick={onPick} onSave={onSave} />);

    fireEvent.click(screen.getByRole("button", { name: /^Piranesi/ }));
    expect(onPick).toHaveBeenCalledTimes(1);
    expect(onSave).not.toHaveBeenCalled();
  });

  it("reports what is already saved and refuses to save it twice", () => {
    const onSave = vi.fn();
    render(
      <CandidateList
        candidates={[candidate()]}
        onPick={vi.fn()}
        onSave={onSave}
        savedIds={new Set(["openlibrary:book:OL123W"])}
      />
    );

    const control = screen.getByRole("button", { name: "In Up Next" });
    expect(control.hasAttribute("disabled")).toBe(true);
    fireEvent.click(control);
    expect(onSave).not.toHaveBeenCalled();
  });

  it("shows no save control when there is nobody to save it for", () => {
    render(<CandidateList candidates={[candidate()]} onPick={vi.fn()} />);
    expect(screen.queryByRole("button", { name: /Want to/ })).toBeNull();
  });
});

describe("telling the four kinds apart", () => {
  it("marks each result with its own kind", () => {
    // An "All" search mixes four kinds and the covers do not say which is
    // which — a film poster and a book jacket are both a portrait rectangle
    // with a title on it.
    render(
      <CandidateList
        candidates={[
          candidate({ id: "a", kind: "movie", title: "Dune" }),
          candidate({ id: "b", kind: "book", title: "Dune" }),
          candidate({ id: "c", kind: "album", title: "Dune" }),
          candidate({ id: "d", kind: "show", title: "Dune" })
        ]}
        onPick={vi.fn()}
      />
    );

    // One glyph per row, and four different ones.
    const glyphs = document.querySelectorAll("li svg");
    expect(glyphs).toHaveLength(4);
    const shapes = new Set(Array.from(glyphs, (svg) => svg.innerHTML));
    expect(shapes.size).toBe(4);
  });

  it("falls back to the kind when there is no year or creator", () => {
    // The metadata line is where the glyph sits, so an empty one would
    // leave the glyph hanging on its own with nothing to read.
    render(
      <CandidateList
        candidates={[candidate({ year: null, primaryCreator: null, kind: "album" })]}
        onPick={vi.fn()}
      />
    );
    expect(screen.getByText("album")).toBeDefined();
  });
});

describe("reaching both actions from one row", () => {
  it("offers About where the row itself opens the log form", () => {
    const onDetails = vi.fn();
    render(
      <CandidateList candidates={[candidate()]} onPick={vi.fn()} onDetails={onDetails} />
    );

    fireEvent.click(screen.getByRole("button", { name: "About Piranesi" }));
    expect(onDetails).toHaveBeenCalledTimes(1);
    expect(onDetails.mock.calls[0][0].title).toBe("Piranesi");
  });

  it("offers Log where the row itself opens the page", () => {
    const onLog = vi.fn();
    render(<CandidateList candidates={[candidate()]} onPick={vi.fn()} onLog={onLog} />);

    fireEvent.click(screen.getByRole("button", { name: "Log Piranesi" }));
    expect(onLog).toHaveBeenCalledTimes(1);
  });

  it("does not fire the row's own action when a control is used", () => {
    // A button inside a button is not valid HTML and the nested one never
    // receives the click, which is why these are siblings — and why it is
    // worth asserting they stayed siblings.
    const onPick = vi.fn();
    render(
      <CandidateList
        candidates={[candidate()]}
        onPick={onPick}
        onDetails={vi.fn()}
        onLog={vi.fn()}
        onSave={vi.fn()}
      />
    );

    fireEvent.click(screen.getByRole("button", { name: "About Piranesi" }));
    fireEvent.click(screen.getByRole("button", { name: "Log Piranesi" }));
    fireEvent.click(screen.getByRole("button", { name: "Want to read" }));
    expect(onPick).not.toHaveBeenCalled();
  });

  it("shows neither control when the host passes neither", () => {
    render(<CandidateList candidates={[candidate()]} onPick={vi.fn()} />);
    expect(screen.queryByRole("button", { name: "About Piranesi" })).toBeNull();
    expect(screen.queryByRole("button", { name: "Log Piranesi" })).toBeNull();
  });

  it("says the row is working, and takes no second tap while it is", () => {
    // Explorer writes a catalog row before it has a page to go to. The row
    // gave no sign of that round trip, so it read as dead and invited a
    // second tap — which would have started the write again.
    const onPick = vi.fn();
    render(
      <CandidateList candidates={[candidate()]} onPick={onPick} openingId={candidate().id} />
    );

    const row = screen.getByRole("button", { name: /^Piranesi/ });
    expect(row.getAttribute("aria-busy")).toBe("true");
    fireEvent.click(row);
    expect(onPick).not.toHaveBeenCalled();
  });
});
