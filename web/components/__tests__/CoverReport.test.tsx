import { fireEvent, render, screen } from "@testing-library/react";
import { beforeEach, describe, expect, it, vi } from "vitest";
import { CoverReport } from "@/components/CoverReport";

const rpc = vi.fn();
const upload = vi.fn();

vi.mock("@/lib/supabase/client", () => ({
  createClient: () => ({
    rpc,
    storage: { from: () => ({ upload }) }
  })
}));

// jsdom has neither createImageBitmap nor a canvas, so the re-encode is
// stubbed here and tested on its own in lib/__tests__/coverImage.test.ts.
const prepared = new Blob([new Uint8Array(8)], { type: "image/jpeg" });
const prepareCover = vi.fn();
vi.mock("@/lib/coverImage", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@/lib/coverImage")>()),
  prepareCover: (file: File) => prepareCover(file)
}));

const refresh = vi.fn();
vi.mock("next/navigation", () => ({
  useRouter: () => ({ refresh })
}));

function open(hasCover: boolean) {
  render(
    <CoverReport userId="u1" mediaId="m1" mediaTitle="Piranesi" hasCover={hasCover} />
  );
  fireEvent.click(screen.getByRole("button", { name: hasCover ? "Report picture" : "Add a picture" }));
}

beforeEach(() => {
  rpc.mockReset().mockResolvedValue({ data: { adopted: false }, error: null });
  upload.mockReset().mockResolvedValue({ error: null });
  prepareCover.mockReset().mockResolvedValue(prepared);
  refresh.mockReset();
});

describe("CoverReport", () => {
  it("offers to add a picture when there isn't one", () => {
    render(<CoverReport userId="u1" mediaId="m1" mediaTitle="Piranesi" hasCover={false} />);
    expect(screen.getByText("Add a picture")).toBeDefined();
  });

  it("offers to report one when there is", () => {
    render(<CoverReport userId="u1" mediaId="m1" mediaTitle="Piranesi" hasCover />);
    expect(screen.getByText("Report picture")).toBeDefined();
  });

  it("does not ask what is wrong with a picture that isn't there", () => {
    open(false);
    expect(screen.queryByText("Wrong picture")).toBeNull();
    expect(screen.queryByText("Poor quality")).toBeNull();
  });

  it("asks what is wrong when there is a picture to diagnose", () => {
    open(true);
    expect(screen.getByText("Wrong picture")).toBeDefined();
    expect(screen.getByText("Poor quality")).toBeDefined();
  });

  it("says the upload becomes the cover when there is nothing to lose", () => {
    open(false);
    expect(screen.getByText("There's no picture yet, so yours becomes the cover.")).toBeDefined();
  });

  it("says it won't replace one that already works", () => {
    // The honest version of "thanks, we'll look into it". Promising a swap
    // that report_cover will not perform is the one thing this must not do.
    open(true);
    expect(
      screen.getByText(
        "This title already has a picture, so yours won't replace it straight away — we'll look at it."
      )
    ).toBeDefined();
  });

  it("will not send an empty add — there would be nothing to add", () => {
    open(false);
    const send = screen.getByRole("button", { name: "Send" });
    expect(send.getAttribute("disabled")).not.toBeNull();
  });

  it("sends a bare report with no picture attached", async () => {
    open(true);
    fireEvent.click(screen.getByRole("button", { name: "Send" }));
    await screen.findByText("Thanks — that's been reported.");

    expect(upload).not.toHaveBeenCalled();
    expect(rpc.mock.calls[0][1]).toEqual({
      _media_id: "m1",
      _reason: "wrong",
      _replacement_path: null
    });
  });

  it("sends the chosen reason, not the default", async () => {
    open(true);
    fireEvent.click(screen.getByText("Poor quality"));
    fireEvent.click(screen.getByRole("button", { name: "Send" }));
    await screen.findByText("Thanks — that's been reported.");

    expect(rpc.mock.calls[0][1]._reason).toBe("poor");
  });

  it("uploads first and hands the RPC the path", async () => {
    open(false);
    const file = new File([new Uint8Array(8)], "cover.jpg", { type: "image/jpeg" });
    fireEvent.change(screen.getByLabelText("Choose a picture"), { target: { files: [file] } });
    fireEvent.click(screen.getByRole("button", { name: "Send" }));
    // Filed, not adopted: this case is only about what was sent.
    await screen.findByText("Thanks — that's been reported.");

    // Re-encoded first: an upload that skipped it would carry the GPS of
    // wherever the picture was taken into a public bucket.
    expect(prepareCover).toHaveBeenCalled();
    expect(upload.mock.calls[0][1]).toBe(prepared);
    const path = upload.mock.calls[0][0];
    expect(path.startsWith("u1/")).toBe(true);
    expect(rpc.mock.calls[0][1]._replacement_path).toBe(path);
    expect(rpc.mock.calls[0][1]._reason).toBe("missing");
  });

  it("refreshes the page when the picture became the cover", async () => {
    // The cover above is server-rendered, so it is stale the moment the row
    // changes. Without this the person sees the grey placeholder they just
    // fixed.
    rpc.mockResolvedValue({ data: { adopted: true }, error: null });
    open(false);
    const file = new File([new Uint8Array(8)], "cover.jpg", { type: "image/jpeg" });
    fireEvent.change(screen.getByLabelText("Choose a picture"), { target: { files: [file] } });
    fireEvent.click(screen.getByRole("button", { name: "Send" }));
    await screen.findByText("Thanks — that's the cover now.");

    expect(refresh).toHaveBeenCalled();
  });

  it("leaves the page alone when it was only filed", async () => {
    open(true);
    fireEvent.click(screen.getByRole("button", { name: "Send" }));
    await screen.findByText("Thanks — that's been reported.");

    expect(refresh).not.toHaveBeenCalled();
  });

  it("shows the database's own message when it refuses", async () => {
    // The rate limit and both ownership checks arrive this way, and all of
    // them say something a person can act on.
    rpc.mockResolvedValue({ data: null, error: new Error("Too many cover reports.") });
    open(true);
    fireEvent.click(screen.getByRole("button", { name: "Send" }));

    expect(await screen.findByText("Too many cover reports.")).toBeDefined();
  });

  it("says so when the picture cannot be read, and uploads nothing", async () => {
    // Also the real check that a file is a picture: a content type can claim
    // anything, and a decode cannot.
    const { CoverUnreadableError } = await import("@/lib/coverImage");
    prepareCover.mockRejectedValue(new CoverUnreadableError());
    open(false);
    const file = new File([new Uint8Array(8)], "cover.jpg", { type: "image/jpeg" });
    fireEvent.change(screen.getByLabelText("Choose a picture"), { target: { files: [file] } });
    fireEvent.click(screen.getByRole("button", { name: "Send" }));

    expect(await screen.findByText("That picture couldn't be read. Try a different one.")).toBeDefined();
    expect(upload).not.toHaveBeenCalled();
    expect(rpc).not.toHaveBeenCalled();
  });

  it("will not send a file that is not claiming to be a picture", async () => {
    open(false);
    const file = new File([new Uint8Array(8)], "notes.pdf", { type: "application/pdf" });
    fireEvent.change(screen.getByLabelText("Choose a picture"), { target: { files: [file] } });
    fireEvent.click(screen.getByRole("button", { name: "Send" }));

    expect(await screen.findByText("That file isn't a picture.")).toBeDefined();
    expect(prepareCover).not.toHaveBeenCalled();
    expect(upload).not.toHaveBeenCalled();
  });

  it("stops asking once it has been reported", async () => {
    open(true);
    fireEvent.click(screen.getByRole("button", { name: "Send" }));
    await screen.findByText("Thanks — that's been reported.");

    // One row per person per title: a second pass would overwrite the first.
    expect(screen.queryByRole("button", { name: "Report picture" })).toBeNull();
  });
});
