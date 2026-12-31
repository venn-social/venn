"use client";

import Link from "next/link";
import { MediaCover } from "@/components/MediaCover";
import { MediaOverflowMenu, type OverflowAction } from "@/components/MediaOverflowMenu";
import type { LibraryItem } from "@/lib/library";

interface LibraryTileProps {
  item: LibraryItem;
  /** Options for this cover. Empty or absent on someone else's shelf. */
  actions?: OverflowAction[];
  /** An action on this item is in flight. */
  busy?: boolean;
  /** This is the cover currently picked up for reordering. */
  held?: boolean;
  /**
   * Set while *another* cover is held, and this one is therefore a place to
   * drop it rather than a link. Called with no arguments; the caller knows
   * where this tile sits.
   */
  onPlace?: () => void;
  /** The editor popover, when this item's is open. Positioned by the tile. */
  editor?: React.ReactNode;
}

/**
 * One cover in a library wall: the artwork, its overflow menu, and the slot
 * the editor opens into.
 *
 * Split out of `ProfileShelves` when the wall gained sections — a grid
 * cell with three interaction modes (open, reorder-target, held) and a
 * popover hanging off it is a component, not a loop body, and it was the
 * reason the shelf file had stopped being scannable (rule 16).
 *
 * Holds no state. Which mode it is in, and whether the editor is open, are
 * the shelf's business; this decides only what each mode looks like.
 */
export function LibraryTile({
  item,
  actions = [],
  busy = false,
  held = false,
  onPlace,
  editor
}: LibraryTileProps) {
  return (
    <li className={["group relative", held ? "opacity-40" : ""].join(" ")}>
      {onPlace ? (
        // While something is held, every other cover is a place to put it
        // rather than a link to open it.
        <button
          type="button"
          onClick={onPlace}
          aria-label={`Move here, before ${item.media.title}`}
          className="block w-full rounded-sm ring-2 ring-(--color-accent)/40 ring-offset-2 ring-offset-(--color-background) transition hover:ring-(--color-accent)"
        >
          <MediaCover media={item.media} />
        </button>
      ) : (
        <Link href={`/media/${item.media.id}`}>
          <MediaCover media={item.media} />
        </Link>
      )}

      {actions.length > 0 && (
        <MediaOverflowMenu
          label={`Options for ${item.media.title}`}
          busy={busy}
          actions={actions}
        />
      )}

      {editor}
    </li>
  );
}
