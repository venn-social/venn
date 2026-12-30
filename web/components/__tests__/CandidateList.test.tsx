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

    fireEvent.click(screen.getByRole("button", { name: /Piranesi/ }));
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
