"use client";

import { RecommendationPicker } from "@/components/RecommendationPicker";
import type { LibraryItem } from "@/lib/library";
import { ratingToRecommendation, type Recommendation } from "@/lib/recommendation";
import { loggedOnLabel } from "@/lib/relativeTime";

interface LogEditorProps {
  item: LibraryItem;
  /** The note being typed, held by the shelf so it survives a re-render. */
  captionDraft: string;
  onCaptionChange: (value: string) => void;
  /** Why the last save did not land. Empty when there is nothing to say. */
  captionError: string;
  busy: boolean;
  onRate: (choice: Recommendation | null) => void;
  onSaveCaption: () => void;
  onClose: () => void;
}

/**
 * Edit one thing you have already logged: its rating, its note, and
 * nothing else.
 *
 * Opens as a popover under the cover it belongs to rather than as a modal.
 * Editing a log is a small correction — a typo in a note, a rating you have
 * changed your mind about — and a full-screen sheet for it loses the wall
 * you were looking at.
 *
 * Ports ios/Venn/Features/Profile/LogEditSheet.swift, which is a sheet
 * because that is what a phone does with the same job.
 */
export function LogEditor({
  item,
  captionDraft,
  onCaptionChange,
  captionError,
  busy,
  onRate,
  onSaveCaption,
  onClose
}: LogEditorProps) {
  return (
    <div className="absolute inset-x-0 top-full z-20 mt-1 flex w-[220px] flex-col gap-2 rounded-md border border-(--color-separator) bg-(--color-background) p-2 shadow-lg">
      <RecommendationPicker value={ratingToRecommendation(item.rating)} onChange={onRate} compact />
      {/* When you logged it. Deliberately here rather than on the tile: the
          grid is a wall of artwork and a date under every cover would be
          the first thing to wreck it, but this is the one place you are
          already looking at a single item. */}
      <p className="text-xs text-(--color-text-secondary)">
        Logged {loggedOnLabel(item.createdAt)}
      </p>
      <textarea
        value={captionDraft}
        onChange={(event) => onCaptionChange(event.target.value)}
        placeholder="Add a note"
        rows={2}
        aria-label={`Note on ${item.media.title}`}
        className="resize-none border-b border-(--color-separator) bg-transparent py-1 text-sm text-(--color-text-primary) outline-none placeholder:text-(--color-text-secondary) focus:border-(--color-text-secondary)"
      />
      {captionError && <p className="text-xs text-red-500">{captionError}</p>}
      <div className="flex items-center gap-2">
        <button
          type="button"
          disabled={busy}
          onClick={onSaveCaption}
          className="text-sm font-semibold text-(--color-text-primary) disabled:opacity-50"
        >
          Save
        </button>
        <button
          type="button"
          onClick={onClose}
          className="text-sm text-(--color-text-secondary) hover:text-(--color-text-primary)"
        >
          Done
        </button>
      </div>
    </div>
  );
}
