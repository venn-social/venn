import { fireEvent, render, screen } from "@testing-library/react";
import { beforeEach, describe, expect, it, vi } from "vitest";
import { DetailDialog } from "@/components/DetailDialog";

const { back } = vi.hoisted(() => ({ back: vi.fn() }));

vi.mock("next/navigation", () => ({
  useRouter: () => ({ back })
}));

/**
 * The frame, not the content. What the interception does is proved end to
 * end in `e2e/authenticated/detailDialog.spec.ts`; what is checked here is
 * that every way of dismissing it goes back rather than merely hiding —
 * because a dialog that hides without navigating leaves the URL claiming
 * something is open, and the next Back takes you somewhere you never were.
 */
describe("DetailDialog", () => {
  beforeEach(() => {
    back.mockClear();
  });

  it("opens as a modal", () => {
    render(
      <DetailDialog label="Past Lives">
        <p>Two friends, twenty years.</p>
      </DetailDialog>
    );

    const dialog = screen.getByRole("dialog", { name: "Past Lives" });
    expect((dialog as HTMLDialogElement).open).toBe(true);
    expect(screen.getByText("Two friends, twenty years.")).toBeDefined();
  });

  it("goes back when the close button is pressed", () => {
    render(
      <DetailDialog label="Past Lives">
        <p>Body</p>
      </DetailDialog>
    );

    fireEvent.click(screen.getByRole("button", { name: "Close" }));

    expect(back).toHaveBeenCalledTimes(1);
  });

  it("goes back when the backdrop is clicked", () => {
    render(
      <DetailDialog label="Past Lives">
        <p>Body</p>
      </DetailDialog>
    );

    // A click that lands on the element itself landed outside its content.
    fireEvent.click(screen.getByRole("dialog", { name: "Past Lives" }));

    expect(back).toHaveBeenCalledTimes(1);
  });

  it("goes back when the element closes on its own, which is what Escape does", () => {
    render(
      <DetailDialog label="Past Lives">
        <p>Body</p>
      </DetailDialog>
    );

    // Escape is the browser's, not ours: it closes the element and fires
    // `close`. Driving the same event is what the key press reduces to,
    // and it is the path no click test covers.
    const dialog = screen.getByRole("dialog", { name: "Past Lives" }) as HTMLDialogElement;
    dialog.close();

    expect(back).toHaveBeenCalledTimes(1);
  });

  it("does not go back from a click inside the content", () => {
    render(
      <DetailDialog label="Past Lives">
        <button type="button">Log it</button>
      </DetailDialog>
    );

    fireEvent.click(screen.getByRole("button", { name: "Log it" }));

    expect(back).not.toHaveBeenCalled();
  });
});
