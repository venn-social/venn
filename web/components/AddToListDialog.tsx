"use client";

import { useEffect, useRef } from "react";
import { AddToListBody } from "@/components/AddToListBody";
import { useAddToList } from "@/lib/useAddToList";

interface AddToListDialogProps {
  userId: string;
  mediaId: string;
  mediaTitle: string;
  onClose: () => void;
}

/**
 * Add something to a list from a surface that has no room for a panel.
 *
 * The feed's artwork is a tile with a scrim on it; the composer can afford
 * to grow a section underneath itself and the feed cannot, so the same
 * body arrives over the page instead of inside it.
 *
 * A real `<dialog>` rather than a div with a high z-index: the modal
 * backdrop, the focus trap, Escape to dismiss and inertness of the page
 * behind are all the element's, and all four would otherwise be hand-built
 * and half-right.
 */
export function AddToListDialog({
  userId,
  mediaId,
  mediaTitle,
  onClose
}: AddToListDialogProps) {
  const ref = useRef<HTMLDialogElement>(null);
  const picker = useAddToList({ userId, mediaId, active: true });

  useEffect(() => {
    // jsdom and older engines have the element without the method.
    ref.current?.showModal?.();
  }, []);

  return (
    <dialog
      ref={ref}
      aria-label={`Add ${mediaTitle} to a list`}
      onClose={onClose}
      onClick={(event) => {
        // The backdrop is the dialog's own box outside its content, so a
        // click that lands on the element itself landed on the backdrop.
        if (event.target === ref.current) onClose();
      }}
      className="m-auto w-[min(22rem,calc(100vw-2rem))] rounded-md bg-(--color-surface) p-4 text-(--color-text-primary) backdrop:bg-black/50"
    >
      <div className="flex flex-col gap-2">
        <div className="flex items-baseline justify-between gap-3">
          <h2 className="text-sm font-semibold">Add to a list</h2>
          <button
            type="button"
            onClick={onClose}
            className="text-sm text-(--color-text-secondary)"
          >
            Done
          </button>
        </div>
        <p className="truncate text-sm text-(--color-text-secondary)">{mediaTitle}</p>

        <AddToListBody
          lists={picker.lists}
          added={picker.added}
          busyId={picker.busyId}
          creating={picker.creating}
          error={picker.error}
          onAdd={(list) => void picker.add(list)}
          onCreate={(title) => void picker.create(title)}
        />
      </div>
    </dialog>
  );
}
