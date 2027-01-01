"use client";

import { useRouter } from "next/navigation";
import { useEffect, useRef } from "react";
import { CrossIcon } from "@/components/Icon";

interface DetailDialogProps {
  /** Named for the screen reader, since the title is inside the content. */
  label: string;
  children: React.ReactNode;
}

/**
 * The frame an intercepted route arrives in: a modal over the page you
 * were reading, which closes back onto it.
 *
 * A tester asked for this on the feed — "it should take you to a pop up of
 * the description/details as opposed to a brand new page, so there isnt as
 * much back and forth". The back-and-forth was real: opening a title threw
 * the feed away, and coming back re-fetched it and landed you at the top,
 * which is a high price for reading one synopsis.
 *
 * Closing is `router.back()` rather than local state, because the URL is
 * the open/closed state. That is what makes the dialog shareable, survive a
 * reload as the full page, close on the browser's Back and reopen on its
 * Forward — four behaviours a `useState` modal gets wrong.
 *
 * A real `<dialog>` rather than a div with a high z-index: the backdrop,
 * the focus trap, Escape to dismiss and inertness of the page behind are
 * all the element's, and all four would otherwise be hand-built and
 * half-right.
 */
export function DetailDialog({ label, children }: DetailDialogProps) {
  const router = useRouter();
  const ref = useRef<HTMLDialogElement>(null);

  useEffect(() => {
    // jsdom and older engines have the element without the method.
    ref.current?.showModal?.();
  }, []);

  function close() {
    // `onClose` fires for Escape as well as for `close()`, so both paths
    // arrive at one place and neither can forget to navigate.
    ref.current?.close?.();
  }

  return (
    <dialog
      ref={ref}
      aria-label={label}
      aria-modal="true"
      onClose={() => router.back()}
      onClick={(event) => {
        // The backdrop is the dialog's own box outside its content, so a
        // click that lands on the element itself landed on the backdrop.
        if (event.target === ref.current) close();
      }}
      className="m-auto max-h-[85vh] w-[min(36rem,calc(100vw-2rem))] overflow-y-auto rounded-md
        bg-(--color-surface) px-4 pb-4 text-(--color-text-primary) backdrop:bg-black/60"
    >
      {/* Sticky rather than pinned to the top of the content: a synopsis
          and a cast list scroll past, and a dismiss you have to scroll
          back up to find is the back-and-forth this replaced. */}
      <div className="sticky top-0 z-10 -mx-4 flex justify-end bg-(--color-surface) px-4 py-3">
        <button
          type="button"
          onClick={close}
          aria-label="Close"
          className="rounded-pill bg-(--color-surface-strong) p-1.5 text-(--color-text-secondary)"
        >
          <CrossIcon size={14} />
        </button>
      </div>
      <div className="flex flex-col gap-6">{children}</div>
    </dialog>
  );
}
