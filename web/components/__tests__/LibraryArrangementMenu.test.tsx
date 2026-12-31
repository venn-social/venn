import { fireEvent, render, screen } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import { LibraryArrangementMenu } from "@/components/LibraryArrangementMenu";

describe("LibraryArrangementMenu", () => {
  it("hides itself when there is nothing to choose between", () => {
    const { container } = render(
      <LibraryArrangementMenu selected="recent" onSelect={vi.fn()} available={["recent"]} />
    );
    // Same rule as MediaKindFilter: a control that cannot change anything
    // is noise, not a disabled affordance.
    expect(container.firstChild).toBeNull();
  });

  it("names the current arrangement so a lone glyph is still readable", () => {
    render(
      <LibraryArrangementMenu
        selected="rating"
        onSelect={vi.fn()}
        available={["recent", "rating"]}
      />
    );
    expect(screen.getByRole("button", { name: /arranged by rating/i })).toBeDefined();
  });

  it("offers only the arrangements it was given", () => {
    render(
      <LibraryArrangementMenu
        selected="recent"
        onSelect={vi.fn()}
        available={["recent", "logged", "title"]}
      />
    );
    fireEvent.click(screen.getByRole("button", { name: /arranged by/i }));

    expect(screen.getAllByRole("menuitemradio").map((node) => node.textContent)).toEqual([
      "Recent",
      "Date logged",
      "Title"
    ]);
  });

  it("marks the current one as checked", () => {
    render(
      <LibraryArrangementMenu
        selected="logged"
        onSelect={vi.fn()}
        available={["recent", "logged"]}
      />
    );
    fireEvent.click(screen.getByRole("button", { name: /arranged by/i }));

    expect(
      screen.getByRole("menuitemradio", { name: "Date logged" }).getAttribute("aria-checked")
    ).toBe("true");
    expect(
      screen.getByRole("menuitemradio", { name: "Recent" }).getAttribute("aria-checked")
    ).toBe("false");
  });

  it("reports the choice and closes", () => {
    const onSelect = vi.fn();
    render(
      <LibraryArrangementMenu
        selected="recent"
        onSelect={onSelect}
        available={["recent", "logged"]}
      />
    );
    fireEvent.click(screen.getByRole("button", { name: /arranged by/i }));
    fireEvent.click(screen.getByRole("menuitemradio", { name: "Date logged" }));

    expect(onSelect).toHaveBeenCalledWith("logged");
    expect(screen.queryByRole("menu")).toBeNull();
  });

  it("closes on Escape without choosing anything", () => {
    const onSelect = vi.fn();
    render(
      <LibraryArrangementMenu
        selected="recent"
        onSelect={onSelect}
        available={["recent", "logged"]}
      />
    );
    fireEvent.click(screen.getByRole("button", { name: /arranged by/i }));
    fireEvent.keyDown(window, { key: "Escape" });

    expect(screen.queryByRole("menu")).toBeNull();
    expect(onSelect).not.toHaveBeenCalled();
  });
});
