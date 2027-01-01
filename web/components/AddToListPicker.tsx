"use client";

import { useState } from "react";
import { AddToListBody } from "@/components/AddToListBody";
import { useAddToList } from "@/lib/useAddToList";

interface AddToListPickerProps {
  userId: string;
  /** Must already exist in public.media — the caller upserts it first. */
  mediaId: string;
}

/**
 * "Also add to a list" — shown after something is logged, so the catalog
 * row already exists and this is a pure append.
 *
 * Collapsed until tapped, and the lists load on first open rather than on
 * mount: most logging sessions never touch a list, and fetching them every
 * time would be a query nobody asked for.
 *
 * The feed's version of the same thing is `AddToListDialog`; both render
 * `AddToListBody` over `useAddToList`.
 */
export function AddToListPicker({ userId, mediaId }: AddToListPickerProps) {
  const [open, setOpen] = useState(false);
  const picker = useAddToList({ userId, mediaId, active: open });

  if (!open) {
    return (
      <button
        type="button"
        onClick={() => setOpen(true)}
        className="self-start text-sm font-semibold text-(--color-accent)"
      >
        Also add to a list
      </button>
    );
  }

  return (
    <section className="flex flex-col gap-2 rounded-md bg-(--color-surface) p-3">
      <h3 className="text-sm font-semibold text-(--color-text-primary)">Add to a list</h3>
      <AddToListBody
        lists={picker.lists}
        added={picker.added}
        busyId={picker.busyId}
        creating={picker.creating}
        error={picker.error}
        onAdd={(list) => void picker.add(list)}
        onCreate={(title) => void picker.create(title)}
      />
    </section>
  );
}
