import { fireEvent, render, screen, waitFor } from "@testing-library/react";
import { beforeEach, describe, expect, it, vi } from "vitest";
import { AddToListDialog } from "@/components/AddToListDialog";
import type { UserList } from "@/lib/lists";

const fetchListsFor = vi.fn();
const fetchListItems = vi.fn();
const addToList = vi.fn();
const createList = vi.fn();

vi.mock("@/lib/lists", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@/lib/lists")>();
  return {
    ...actual,
    fetchListsFor: (...args: unknown[]) => fetchListsFor(...args),
    fetchListItems: (...args: unknown[]) => fetchListItems(...args),
    addToList: (...args: unknown[]) => addToList(...args),
    createList: (...args: unknown[]) => createList(...args)
  };
});

vi.mock("@/lib/supabase/client", () => ({ createClient: () => ({}) }));

function list(overrides: Partial<UserList> = {}): UserList {
  return {
    id: "list-1",
    ownerId: "viewer-1",
    title: "girls night",
    description: null,
    isPublic: true,
    createdAt: new Date("2026-12-01"),
    updatedAt: new Date("2026-12-01"),
    ...overrides
  };
}

function open(onClose = vi.fn()) {
  render(
    <AddToListDialog
      userId="viewer-1"
      mediaId="media-1"
      mediaTitle="Piranesi"
      onClose={onClose}
    />
  );
  return onClose;
}

describe("AddToListDialog", () => {
  beforeEach(() => {
    vi.clearAllMocks();
    fetchListsFor.mockResolvedValue([list()]);
    fetchListItems.mockResolvedValue([]);
    addToList.mockResolvedValue(undefined);
    createList.mockResolvedValue("list-new");
  });

  it("lists what you can file this under, and files it", async () => {
    open();

    const add = await screen.findByRole("button", { name: /girls night/ });
    fireEvent.click(add);

    await waitFor(() =>
      expect(addToList).toHaveBeenCalledWith(expect.anything(), "list-1", "media-1", 0)
    );
    // The list it landed in is on another screen, so the row is the only
    // thing that can confirm it.
    await waitFor(() => expect(screen.getByText("Added")).toBeDefined());
  });

  it("makes a list and files it there, for somebody with none", async () => {
    // The whole reason the control exists is the person who has never made
    // a list. Telling them they have none and stopping is a dead end.
    fetchListsFor.mockResolvedValue([]);
    open();

    await waitFor(() => expect(screen.getByText(/No lists yet/)).toBeDefined());
    fireEvent.change(screen.getByLabelText("New list name"), {
      target: { value: "for when life sucks" }
    });
    fireEvent.click(screen.getByRole("button", { name: "Create" }));

    await waitFor(() =>
      expect(createList).toHaveBeenCalledWith(
        expect.anything(),
        "viewer-1",
        "for when life sucks",
        null,
        true
      )
    );
    // Made *and* filed — a new empty list would be the wrong outcome of a
    // control whose whole job is to put this somewhere.
    await waitFor(() =>
      expect(addToList).toHaveBeenCalledWith(expect.anything(), "list-new", "media-1", 0)
    );
    await waitFor(() => expect(screen.getByText("for when life sucks")).toBeDefined());
  });

  it("refuses an empty name without asking the server", async () => {
    fetchListsFor.mockResolvedValue([]);
    open();

    await waitFor(() => expect(screen.getByText(/No lists yet/)).toBeDefined());
    fireEvent.change(screen.getByLabelText("New list name"), { target: { value: "   " } });
    fireEvent.keyDown(screen.getByLabelText("New list name"), { key: "Enter" });

    await waitFor(() => expect(screen.getByText("Give the list a name.")).toBeDefined());
    expect(createList).not.toHaveBeenCalled();
  });

  it("says so rather than pretending, when the write fails", async () => {
    addToList.mockRejectedValue(new Error("nope"));
    open();

    fireEvent.click(await screen.findByRole("button", { name: /girls night/ }));

    await waitFor(() =>
      expect(screen.getByText("Couldn't add it to that list.")).toBeDefined()
    );
    expect(screen.queryByText("Added")).toBeNull();
  });

  it("closes on Done", async () => {
    const onClose = open();
    fireEvent.click(await screen.findByRole("button", { name: "Done" }));
    expect(onClose).toHaveBeenCalledTimes(1);
  });
});
