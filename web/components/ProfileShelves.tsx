"use client";

import { useRouter } from "next/navigation";
import { useEffect, useMemo, useState } from "react";
import { LibraryArrangementMenu } from "@/components/LibraryArrangementMenu";
import { LibraryStats } from "@/components/LibraryStats";
import { LibraryTile } from "@/components/LibraryTile";
import { LogEditor } from "@/components/LogEditor";
import { MediaKindFilter, type KindFilter } from "@/components/MediaKindFilter";
import { recommendationToPost, type Recommendation } from "@/lib/recommendation";
import {
  arrangeLibrary,
  availableArrangements,
  type LibraryArrangement
} from "@/lib/libraryArrangement";
import { FAVORITES } from "@/lib/favoritesShelf";
import {
  FINISH_LABEL,
  PROGRESS_EMPTY,
  PROGRESS_SHELF,
  startLabel
} from "@/lib/progressShelf";
import { removeFromHall, reorderHall } from "@/lib/hallOfFame";
import {
  CaptionTooLongError,
  finishItem,
  movedLibraryOrder,
  removeFromLibrary,
  reorderLibrary,
  startItem,
  updatePostCaption,
  updatePostRating,
  type LibraryItem
} from "@/lib/library";
import type { MediaKind } from "@/lib/media";
import { SAVED_SHELF } from "@/lib/savedShelf";
import { createClient } from "@/lib/supabase/client";

type Shelf = "hall" | "progress" | "collection" | "watchlist";

interface ProfileShelvesProps {
  /**
   * The starred handful. Its tab only exists when it has something in it,
   * and when it does it is where the profile opens — a profile should lead
   * with what someone likes, and fall back to what they have seen only
   * when they have not said.
   */
  hall?: LibraryItem[];
  /**
   * What is on the go. Like the starred handful, its tab only exists when
   * it has something in it — nothing is put there from this screen, so an
   * empty tab would be a dead end ahead of Collection.
   */
  progress?: LibraryItem[];
  collection: LibraryItem[];
  watchlist: LibraryItem[];
  /**
   * Empty-state copy differs between your own profile and someone else's —
   * iOS says "Nothing in your collection yet." on ProfileView but
   * "Nothing logged yet." on PublicProfileView.
   */
  emptyCollection: string;
  emptyWatchlist: string;
  /** Only your own shelves get the remove control. */
  canEdit?: boolean;
  /**
   * Whose shelves these are. Only needed to take something out of
   * Favorites, which is a column on a post rather than a shelf of its own
   * and so is cleared by (author, media) rather than deleted by id.
   */
  ownerId?: string;
}

const COLLECTION_TABS: { shelf: Shelf; label: string }[] = [
  { shelf: "collection", label: "Collection" },
  { shelf: "watchlist", label: SAVED_SHELF }
];

/**
 * Collection / Watchlist tabs above a three-column cover grid, porting
 * ShelfTabs.swift + ProfileShelfGallery.swift. Collection is everything
 * logged or rated; Watchlist is everything saved.
 *
 * The kind filter runs client-side: both shelves are already fetched in
 * full by the server component, so re-querying to narrow them would be a
 * round trip to discard rows we are holding.
 */
export function ProfileShelves({
  hall = [],
  progress = [],
  collection,
  watchlist,
  emptyCollection,
  emptyWatchlist,
  canEdit = false,
  ownerId
}: ProfileShelvesProps) {
  const router = useRouter();
  // In the order a thing moves through them, backwards: what you chose,
  // what you are doing, what you have done, what you mean to do. The two
  // that can be absent are the two nothing on this screen fills.
  const tabs: { shelf: Shelf; label: string }[] = [
    ...(hall.length > 0 ? [{ shelf: "hall" as Shelf, label: FAVORITES }] : []),
    ...(progress.length > 0
      ? [{ shelf: "progress" as Shelf, label: PROGRESS_SHELF }]
      : []),
    ...COLLECTION_TABS
  ];
  // Starts on the hall when there is one. Read once rather than synced: if
  // the last star is removed while you are looking at it, falling back is
  // handled below rather than by resetting state from an effect, which
  // React 19's set-state-in-effect rule rejects.
  const [chosen, setChosen] = useState<Shelf | null>(null);
  const shelf: Shelf =
    chosen && tabs.some((tab) => tab.shelf === chosen)
      ? chosen
      : hall.length > 0
        ? "hall"
        : "collection";
  const setShelf = setChosen;
  const [kind, setKind] = useState<KindFilter>(null);
  /**
   * How the wall is cut. Read through `arrangement` below rather than used
   * directly: narrowing to one kind can take the chosen arrangement away
   * (a shelf of one decade has nothing to arrange by release date), and
   * deriving the fallback beats resetting state from an effect.
   */
  const [chosenArrangement, setChosenArrangement] = useState<LibraryArrangement>("recent");
  const [busyId, setBusyId] = useState<string | null>(null);
  /** The item whose rating is being edited, if any. */
  const [editingId, setEditingId] = useState<string | null>(null);
  const [captionDraft, setCaptionDraft] = useState("");
  const [captionError, setCaptionError] = useState("");
  /**
   * The cover picked up for reordering, if any. Chosen from its own ⋯
   * menu rather than by dragging: a drag is invisible until you try it,
   * and on a grid of covers it competes with the tap that opens one.
   */
  const [movingId, setMovingId] = useState<string | null>(null);

  // Looked up rather than chained. A two-way `shelf === "collection" ? … : …`
  // is what sent Favorites to Up Next's covers the moment a third shelf
  // existed, and a fourth makes that worse — the lookup cannot be wrong
  // about one shelf while being right about the others.
  const items: LibraryItem[] = { hall, progress, collection, watchlist }[shelf];
  // Favorites and Now have no empty state: their tabs only exist when they
  // have items, so there is no way to arrive at an empty one.
  const emptyMessage: string = {
    hall: emptyCollection,
    progress: PROGRESS_EMPTY,
    collection: emptyCollection,
    watchlist: emptyWatchlist
  }[shelf];

  useEffect(() => {
    if (!movingId) return;
    function onKey(event: KeyboardEvent) {
      if (event.key === "Escape") setMovingId(null);
    }
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [movingId]);

  const available = useMemo(
    () => new Set<MediaKind>(items.map((item) => item.media.kind)),
    [items]
  );
  const visible = useMemo(
    () => (kind ? items.filter((item) => item.media.kind === kind) : items),
    [items, kind]
  );

  const arrangements = useMemo(() => availableArrangements(visible), [visible]);
  const arrangement = arrangements.includes(chosenArrangement) ? chosenArrangement : "recent";
  const sections = useMemo(
    () => arrangeLibrary(visible, arrangement),
    [visible, arrangement]
  );

  // Reordering is only coherent over the whole shelf in its own order:
  // moving something inside a filtered view would write positions that
  // ignore the hidden items, and moving it inside a view sorted by year or
  // rating would write positions nothing on screen reflects.
  const reorderable = canEdit && kind === null && arrangement === "recent";
  const ordered = useMemo(() => sections.flatMap((section) => section.items), [sections]);
  /**
   * Where each cover sits in the wall as a whole, so a tile inside a
   * section can name a position `movedLibraryOrder` understands. Only
   * `recent` is reorderable and it is a single section, so these are the
   * shelf's real positions rather than ones invented by a grouping.
   */
  const indexOf = useMemo(
    () => new Map(ordered.map((item, index) => [item.id, index] as const)),
    [ordered]
  );

  /** Put the held cover where `toIndex` is, and write the new order. */
  function placeAt(toIndex: number) {
    if (!movingId) return;
    const order = movedLibraryOrder(ordered, movingId, toIndex);
    setMovingId(null);
    void handleReorder(order);
  }

  async function handleReorder(order: string[]) {
    try {
      // The hall is sorted by its own column, so it reorders through its
      // own function. Sending a hall order to reorderLibrary writes the
      // shelves' column instead, which reads as the drag being rejected.
      await (shelf === "hall" ? reorderHall : reorderLibrary)(createClient(), order);
      router.refresh();
    } catch {
      // The grid keeps the arrangement on screen; a refresh would snap it
      // back and look like the drag was rejected rather than unsaved.
    }
  }

  /**
   * Take something off the shelf you are looking at.
   *
   * On Favorites that means clearing the star and leaving the log alone.
   * Deleting the post would also take the title out of your collection,
   * which is not what unstarring means — and it is unrecoverable, because
   * the rating and the note go with it.
   */
  async function handleRemove(item: LibraryItem) {
    setBusyId(item.id);
    try {
      const client = createClient();
      if (shelf === "hall" && ownerId) {
        await removeFromHall(client, { authorId: ownerId, mediaId: item.media.id });
      } else {
        await removeFromLibrary(client, item.id);
      }
      router.refresh();
    } catch {
      // The cover stays put. RLS refuses a delete that isn't the author's,
      // and a transient failure shouldn't look like the item vanished.
      setBusyId(null);
    }
  }

  /**
   * Move an item one step along: Up Next → Now → Collection.
   *
   * One handler rather than two, because the difference is a single call
   * and the failure behaviour is identical. Both writes are guarded on the
   * action they move *from*, so a shelf rendered a minute ago cannot demote
   * a row another tab has since finished.
   */
  async function handleMove(item: LibraryItem, to: "started" | "logged") {
    setBusyId(item.id);
    try {
      const client = createClient();
      if (to === "started") await startItem(client, item.id);
      else await finishItem(client, item.id);
      router.refresh();
    } catch {
      // The cover stays put, on the shelf it is actually on.
      setBusyId(null);
    }
  }

  /**
   * Save the note. Separate from the rating on purpose: the rating writes
   * the moment a chip is tapped, but a note is being typed, so it saves
   * when you say so.
   */
  async function handleSaveCaption(item: LibraryItem) {
    setBusyId(item.id);
    setCaptionError("");
    try {
      await updatePostCaption(createClient(), item.id, captionDraft);
      setEditingId(null);
      router.refresh();
    } catch (caught) {
      setCaptionError(
        caught instanceof CaptionTooLongError
          ? "Notes max out at 500 characters."
          : "Could not save that note."
      );
    } finally {
      setBusyId(null);
    }
  }

  /** Open the editor on what is actually stored, note included. */
  function startEditing(item: LibraryItem) {
    setCaptionDraft(item.caption ?? "");
    setCaptionError("");
    setEditingId(item.id);
  }

  async function handleRate(item: LibraryItem, choice: Recommendation | null) {
    setBusyId(item.id);
    setEditingId(null);
    try {
      await updatePostRating(createClient(), item.id, recommendationToPost(choice));
      router.refresh();
    } finally {
      setBusyId(null);
    }
  }


  return (
    <section className="flex flex-col gap-3">
      <div role="tablist" className="flex gap-4 border-b border-(--color-separator)">
        {tabs.map((tab) => {
          const selected = shelf === tab.shelf;
          return (
            <button
              key={tab.shelf}
              type="button"
              role="tab"
              aria-selected={selected}
              onClick={() => {
                setShelf(tab.shelf);
                // A kind that exists on one shelf may not on the other, and
                // silently showing an empty grid reads as data loss.
                setKind(null);
              }}
              className={
                selected
                  ? "-mb-px border-b-2 border-(--color-accent) pb-2 font-semibold text-(--color-text-primary)"
                  : "-mb-px border-b-2 border-transparent pb-2 text-(--color-text-secondary)"
              }
            >
              {tab.label}
            </button>
          );
        })}
      </div>

      {/* One row: what is shown on the left, how it is laid out on the
          right. The kind filter hides itself when a shelf holds a single
          kind, so the arrangement glyph keeps its own box to stay put. */}
      <div className="flex items-center gap-4">
        <div className="min-w-0 flex-1">
          <MediaKindFilter selected={kind} onSelect={setKind} available={available} />
        </div>
        <LibraryArrangementMenu
          selected={arrangement}
          onSelect={setChosenArrangement}
          available={arrangements}
        />
      </div>

      {/* Under the filter rather than over it: the filter is what decides
          whether this is here at all, so it has to be the thing you reach
          first. Narrowed to one kind it hides itself — see the component. */}
      {kind === null && <LibraryStats items={items} />}

      {movingId && (
        // The mode has to announce itself. Picking "Reorder" out of a menu
        // and then finding every cover behaves differently is otherwise a
        // surprise with no explanation on screen.
        <div className="flex items-center gap-3 text-sm">
          <span className="text-(--color-text-primary)">Tap where it should go</span>
          <button
            type="button"
            onClick={() => setMovingId(null)}
            className="text-(--color-text-secondary) hover:text-(--color-text-primary)"
          >
            Cancel
          </button>
        </div>
      )}

      {visible.length === 0 ? (
        <p className="pt-1 text-(--color-text-secondary)">
          {items.length === 0 ? emptyMessage : "Nothing of that type here yet."}
        </p>
      ) : (
        <div className="flex flex-col gap-5">
          {sections.map((section) => (
            <div key={section.key} className="flex flex-col gap-2">
              {/* Sticky, so you always know which run of the wall you are
                  looking at while scrolling a long one. Absent for
                  "Recent", whose single section needs no heading. */}
              {section.title && (
                <h3 className="sticky top-0 z-10 bg-(--color-background)/90 py-1 text-xs font-semibold tracking-wide text-(--color-text-secondary) uppercase backdrop-blur-sm">
                  {section.title}
                </h3>
              )}
              <ul className="grid grid-cols-3 gap-2 sm:grid-cols-4 lg:grid-cols-6 xl:grid-cols-8">
                {section.items.map((item) => (
                  <LibraryTile
                    key={item.id}
                    item={item}
                    busy={busyId === item.id}
                    held={movingId === item.id}
                    onPlace={
                      movingId && movingId !== item.id
                        ? () => placeAt(indexOf.get(item.id) ?? 0)
                        : undefined
                    }
                    actions={
                      canEdit
                        ? [
                            { label: "Edit", onSelect: () => startEditing(item) },
                            // The one step this shelf can take. Offered
                            // where it means something and absent where it
                            // does not, rather than shown disabled.
                            ...(shelf === "watchlist"
                              ? [
                                  {
                                    label: startLabel(item.media.kind),
                                    onSelect: () => void handleMove(item, "started")
                                  }
                                ]
                              : []),
                            ...(shelf === "progress"
                              ? [
                                  {
                                    label: FINISH_LABEL,
                                    onSelect: () => void handleMove(item, "logged")
                                  }
                                ]
                              : []),
                            ...(reorderable && ordered.length > 1
                              ? [{ label: "Reorder", onSelect: () => setMovingId(item.id) }]
                              : []),
                            {
                              label: "Remove",
                              destructive: true,
                              onSelect: () => void handleRemove(item)
                            }
                          ]
                        : []
                    }
                    editor={
                      editingId === item.id ? (
                        <LogEditor
                          item={item}
                          captionDraft={captionDraft}
                          onCaptionChange={setCaptionDraft}
                          captionError={captionError}
                          busy={busyId === item.id}
                          onRate={(choice) => void handleRate(item, choice)}
                          onSaveCaption={() => void handleSaveCaption(item)}
                          onClose={() => setEditingId(null)}
                        />
                      ) : undefined
                    }
                  />
                ))}
              </ul>
            </div>
          ))}
        </div>
      )}
    </section>
  );
}
