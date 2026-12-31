"use client";

import { useCallback, useEffect, useState } from "react";
import { validateListTitle } from "@/lib/listTitle";
import {
  addToList,
  createList,
  fetchListItems,
  fetchListsFor,
  nextPosition,
  type UserList
} from "@/lib/lists";
import { createClient } from "@/lib/supabase/client";

interface Options {
  userId: string;
  /** Must already exist in public.media — the caller upserts it first. */
  mediaId: string;
  /**
   * Whether to fetch yet. Both surfaces start closed, and most sessions
   * never open either, so the query waits for the opening.
   */
  active: boolean;
}

/**
 * Everything "add this to a list" needs, minus the chrome.
 *
 * Two surfaces ask the same four questions — which lists are there, which
 * of them has it already, which one is being written to, and what went
 * wrong — and they differ only in whether they are a panel under the
 * composer or a dialog over the feed. The logic lived in the panel until
 * the feed needed it too.
 */
export function useAddToList({ userId, mediaId, active }: Options) {
  const [lists, setLists] = useState<UserList[] | null>(null);
  const [added, setAdded] = useState<Record<string, boolean>>({});
  const [busyId, setBusyId] = useState<string | null>(null);
  const [creating, setCreating] = useState(false);
  const [error, setError] = useState("");

  useEffect(() => {
    if (!active || lists !== null) return;

    let cancelled = false;
    fetchListsFor(createClient(), userId)
      .then((loaded) => {
        if (!cancelled) setLists(loaded);
      })
      .catch(() => {
        if (!cancelled) {
          setLists([]);
          setError("Couldn't load your lists.");
        }
      });

    return () => {
      cancelled = true;
    };
  }, [active, lists, userId]);

  const add = useCallback(
    async (list: UserList) => {
      setBusyId(list.id);
      setError("");
      try {
        const supabase = createClient();
        // Position is read fresh rather than tracked, so two tabs adding to
        // the same list don't both claim the same slot.
        const items = await fetchListItems(supabase, list.id);
        await addToList(supabase, list.id, mediaId, nextPosition(items));
        setAdded((current) => ({ ...current, [list.id]: true }));
      } catch {
        setError("Couldn't add it to that list.");
      } finally {
        setBusyId(null);
      }
    },
    [mediaId]
  );

  /**
   * Make a list and put this in it, in one go.
   *
   * Without this the empty state was a dead end: someone who had never
   * made a list was told they had none and left there, which is exactly
   * the person the control was added for.
   */
  const create = useCallback(
    async (rawTitle: string) => {
      const checked = validateListTitle(rawTitle);
      if (!checked.ok) {
        setError(checked.error);
        return false;
      }

      setCreating(true);
      setError("");
      try {
        const supabase = createClient();
        const id = await createList(supabase, userId, checked.title, null, true);
        await addToList(supabase, id, mediaId, 0);
        const now = new Date();
        const made: UserList = {
          id,
          ownerId: userId,
          title: checked.title,
          description: null,
          isPublic: true,
          createdAt: now,
          updatedAt: now
        };
        setLists((current) => [made, ...(current ?? [])]);
        setAdded((current) => ({ ...current, [id]: true }));
        return true;
      } catch {
        setError("Couldn't make that list.");
        return false;
      } finally {
        setCreating(false);
      }
    },
    [mediaId, userId]
  );

  return { lists, added, busyId, creating, error, add, create };
}
