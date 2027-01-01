"use client";

import { useRouter } from "next/navigation";
import { useEffect, useRef, useState } from "react";
import { CoverUnreadableError, prepareCover } from "@/lib/coverImage";
import {
  COVER_MIME_TYPES,
  COVER_REPORT_ADOPTED,
  COVER_REPORT_HAS_COVER_NOTE,
  COVER_REPORT_NO_COVER_NOTE,
  COVER_REPORT_REASONS,
  COVER_REPORT_THANKS,
  COVER_REPORT_TITLE,
  type CoverReportReason,
  CoverWrongTypeError,
  isCoverCandidate,
  reportCover,
  uploadCoverReplacement
} from "@/lib/coverReports";
import { createClient } from "@/lib/supabase/client";

interface CoverReportProps {
  userId: string;
  mediaId: string;
  mediaTitle: string;
  /** Whether the title already has a picture. Changes what is asked. */
  hasCover: boolean;
}

/**
 * "This picture is wrong" — and, if you have a better one, here it is.
 *
 * A tester: "some books don't have a good picture or any picture, should add
 * a feature where we can report those and manually add one." Books are the
 * worst of it — OpenLibrary has no jacket for a great many editions — but
 * nothing about the problem is specific to books.
 *
 * It sits under the cover rather than in an overflow menu, because the
 * complaint is about the thing immediately above it and nowhere else on the
 * screen would say so.
 *
 * What it asks depends on what is there. With no picture there is nothing to
 * diagnose, so it goes straight to the upload; with one, it asks what is
 * wrong first, and the upload is optional — "that's the wrong cover" is
 * worth hearing from somebody who has no better picture to hand.
 *
 * Mirrors ios/Venn/Features/Media/CoverReportSheet.swift (rule 17).
 */
export function CoverReport({ userId, mediaId, mediaTitle, hasCover }: CoverReportProps) {
  const [open, setOpen] = useState(false);
  const [done, setDone] = useState<string | null>(null);

  // Nothing more to ask once it has been reported: the row is unique per
  // person per title, so a second pass would only overwrite the first.
  if (done) {
    return <p className="mt-2 text-center text-xs text-(--color-text-secondary)">{done}</p>;
  }

  return (
    <>
      <button
        type="button"
        onClick={() => setOpen(true)}
        className="mt-2 w-full text-center text-xs text-(--color-text-secondary) underline-offset-2 hover:underline"
      >
        {hasCover ? "Report picture" : "Add a picture"}
      </button>
      {open && (
        <CoverReportDialog
          userId={userId}
          mediaId={mediaId}
          mediaTitle={mediaTitle}
          hasCover={hasCover}
          onClose={() => setOpen(false)}
          onDone={(message) => {
            setOpen(false);
            setDone(message);
          }}
        />
      )}
    </>
  );
}

interface DialogProps extends CoverReportProps {
  onClose: () => void;
  onDone: (message: string) => void;
}

function CoverReportDialog({
  userId,
  mediaId,
  mediaTitle,
  hasCover,
  onClose,
  onDone
}: DialogProps) {
  const router = useRouter();
  const ref = useRef<HTMLDialogElement>(null);
  const fileRef = useRef<HTMLInputElement>(null);
  // With no picture there is nothing to diagnose; "missing" is the answer
  // before the question is asked.
  const [reason, setReason] = useState<CoverReportReason>(hasCover ? "wrong" : "missing");
  const [file, setFile] = useState<File | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    // jsdom and older engines have the element without the method.
    ref.current?.showModal?.();
  }, []);

  async function submit() {
    setBusy(true);
    setError(null);
    try {
      const client = createClient();
      let path: string | null = null;
      if (file) {
        if (!isCoverCandidate(file)) throw new CoverWrongTypeError();
        // Re-encoded before it leaves the browser: it is how the picture
        // loses the GPS coordinates of wherever it was taken, and this
        // bucket is public-read. See lib/coverImage.ts.
        const image = await prepareCover(file);
        path = await uploadCoverReplacement(client, userId, mediaId, image);
      }
      const { adopted } = await reportCover(client, mediaId, reason, path);
      if (adopted) {
        // The row changed under a server-rendered page, so the cover above
        // is now stale. Refresh rather than patch it in: this component does
        // not own the cover, and a local copy of it would be a second place
        // for the same fact to live.
        router.refresh();
      }
      onDone(adopted ? COVER_REPORT_ADOPTED : COVER_REPORT_THANKS);
    } catch (caught) {
      // Every refusal worth reading arrives with a message of its own — the
      // rate limit, both ownership checks, and the two this side raises.
      setError(
        caught instanceof CoverUnreadableError || caught instanceof Error
          ? caught.message
          : "That didn't go through. Try again."
      );
      setBusy(false);
    }
  }

  return (
    <dialog
      ref={ref}
      aria-label={`${COVER_REPORT_TITLE}: ${mediaTitle}`}
      onClose={onClose}
      onClick={(event) => {
        // The backdrop is the dialog's own box outside its content, so a
        // click that lands on the element itself landed on the backdrop.
        if (event.target === ref.current) onClose();
      }}
      className="m-auto w-[min(22rem,calc(100vw-2rem))] rounded-md bg-(--color-surface) p-4 text-(--color-text-primary) backdrop:bg-black/50"
    >
      <div className="flex flex-col gap-3">
        <div className="flex items-baseline justify-between gap-3">
          <h2 className="text-sm font-semibold">{COVER_REPORT_TITLE}</h2>
          <button
            type="button"
            onClick={onClose}
            className="text-sm text-(--color-text-secondary)"
          >
            Cancel
          </button>
        </div>
        <p className="truncate text-sm text-(--color-text-secondary)">{mediaTitle}</p>

        {hasCover && (
          <div className="flex flex-col gap-1">
            {COVER_REPORT_REASONS.filter((option) => option.reason !== "missing").map((option) => (
              <label
                key={option.reason}
                className="flex items-center gap-2 text-sm text-(--color-text-primary)"
              >
                <input
                  type="radio"
                  name="cover-report-reason"
                  value={option.reason}
                  checked={reason === option.reason}
                  onChange={() => setReason(option.reason)}
                />
                {option.label}
              </label>
            ))}
          </div>
        )}

        <input
          ref={fileRef}
          type="file"
          accept={COVER_MIME_TYPES.join(",")}
          aria-label="Choose a picture"
          onChange={(event) => setFile(event.target.files?.[0] ?? null)}
          className="text-sm text-(--color-text-secondary) file:mr-2 file:rounded-pill file:border-0 file:bg-(--color-surface-strong) file:px-3 file:py-1 file:text-(--color-text-primary)"
        />

        <p className="text-xs text-(--color-text-secondary)">
          {hasCover ? COVER_REPORT_HAS_COVER_NOTE : COVER_REPORT_NO_COVER_NOTE}
        </p>

        {error && <p className="text-xs text-red-500">{error}</p>}

        <button
          type="button"
          disabled={busy || (!hasCover && !file)}
          onClick={() => void submit()}
          className="rounded-pill bg-(--color-accent) px-4 py-2 text-sm font-semibold text-white disabled:opacity-50"
        >
          {busy ? "Sending…" : "Send"}
        </button>
      </div>
    </dialog>
  );
}
