"use client";

import { useEffect, useState } from "react";
import { CandidateList } from "@/components/CandidateList";
import { browseKindFor, searchKindsFor, type ExploreCategory } from "@/components/CategoryChips";
import { ProfileRow } from "@/components/ProfileRow";
import { SearchPanel } from "@/components/SearchPanel";
import type { MediaCandidate } from "@/lib/catalog/types";
import { searchCatalog } from "@/lib/catalogSearch";
import { isRateLimited } from "@/lib/compose";
import { saveCandidate } from "@/lib/library";
import { searchProfiles } from "@/lib/people";
import type { UserProfile } from "@/lib/profile";
import { RecommendationShelves } from "@/components/RecommendationShelves";
import { shelvesForKind, type Shelf } from "@/lib/recommendations";
import { createClient } from "@/lib/supabase/client";
import { useOpenCandidate } from "@/lib/useOpenCandidate";

const SEARCH_DEBOUNCE_MS = 350;

interface ExplorerProps {
  /** Recommendation shelves, fetched on the server. Empty renders nothing. */
  shelves?: Shelf[];
  /**
   * The signed-in viewer, so a result can be saved without a round trip to
   * find out who is asking. The page already has it; Explorer is behind a
   * redirect, so there is never a case where it is absent.
   */
  userId: string;
}

/** Ports ExplorerView.swift: category chips over a search field. */
export function Explorer({ shelves = [], userId }: ExplorerProps) {
  const { open: openCandidate, log: logCandidate, openingId } = useOpenCandidate();
  const [category, setCategory] = useState<ExploreCategory>("all");
  const [query, setQuery] = useState("");
  const [people, setPeople] = useState<UserProfile[]>([]);
  const [candidates, setCandidates] = useState<MediaCandidate[]>([]);
  const [searching, setSearching] = useState(false);
  const [error, setError] = useState("");
  const [savedIds, setSavedIds] = useState<ReadonlySet<string>>(new Set());
  const [savingId, setSavingId] = useState<string | null>(null);

  /**
   * Save a result where it sits.
   *
   * The composer gained this in #254 and Explorer did not, which left the
   * two search surfaces disagreeing: the same row offered the bookmark in
   * one and not the other, and iOS's Explorer had it in both. Explorer is
   * also the search people actually use, so it was the half that mattered.
   *
   * No rating, no caption, no composer — saying you have not got to
   * something yet is not a thing that needs a form.
   */
  async function save(candidate: MediaCandidate) {
    setSavingId(candidate.id);
    setError("");
    try {
      await saveCandidate(createClient(), { authorId: userId, candidate });
      // The shelf this landed on is on another screen, so the row itself
      // has to be what says it worked.
      setSavedIds((was) => new Set(was).add(candidate.id));
    } catch (caught) {
      setError(
        isRateLimited(caught)
          ? "You're doing that a lot — give it a moment."
          : "Could not save that. Try again."
      );
    } finally {
      setSavingId(null);
    }
  }

  const trimmed = query.trim();
  // Derived: an empty query means "show nothing" whatever the last search
  // returned. Clearing it inside the effect would be a synchronous setState
  // in an effect body, which React 19's set-state-in-effect rule rejects.
  const visiblePeople = trimmed.length === 0 ? [] : people;
  const visibleCandidates = trimmed.length === 0 ? [] : candidates;
  const browseKind = browseKindFor(category);
  // Derived, not fetched: the shelves are already here, just narrower.
  const kindShelves = browseKind ? shelvesForKind(shelves, browseKind) : [];

  // Search. The effect owns only the debounced fetch.
  useEffect(() => {
    const term = query.trim();
    if (term.length === 0) return;

    // Aborted by the cleanup, so a slow fan-out for an earlier term cannot
    // land on top of a newer one. `clearTimeout` alone only cancels a
    // search that has not started yet.
    const controller = new AbortController();

    const timer = setTimeout(async () => {
      setSearching(true);
      setError("");
      try {
        if (category === "people") {
          const found = await searchProfiles(createClient(), term);
          if (controller.signal.aborted) return;
          setPeople(found);
          setCandidates([]);
          setSearching(false);
        } else {
          setPeople([]);
          // Ranked across the kinds that have answered so far, and
          // re-ranked as the rest arrive — see `searchCatalog`. Waiting
          // for all four made the slowest catalog the speed of the search.
          await searchCatalog(
            term,
            searchKindsFor(category),
            (update) => {
              setCandidates(update.candidates);
              setSearching(update.searching);
              setError(update.error ?? "");
            },
            { signal: controller.signal }
          );
        }
      } catch {
        if (controller.signal.aborted) return;
        setError("Search failed.");
        setPeople([]);
        setCandidates([]);
        setSearching(false);
      }
    }, SEARCH_DEBOUNCE_MS);

    return () => {
      clearTimeout(timer);
      controller.abort();
    };
  }, [query, category]);

  return (
    <div className="flex flex-col gap-4">
      <SearchPanel
        category={category}
        onCategoryChange={setCategory}
        query={query}
        onQueryChange={setQuery}
        placeholder="Search for anything"
      />

      {error && <p className="text-sm text-red-500">{error}</p>}
      {searching && <p className="text-(--color-text-secondary)">Searching…</p>}

      {trimmed.length === 0 && category === "people" && (
        <Prompt
          title="Find your people"
          message="Search by name or username to see what they're into."
        />
      )}

      {/* Only with an empty query: shelves are for browsing, and leaving
          them above live results would push what the user just typed off
          the screen. */}
      {trimmed.length === 0 && category === "all" && <RecommendationShelves shelves={shelves} />}

      {trimmed.length === 0 && category === "all" && shelves.length === 0 && (
        <Prompt
          title="Search everything"
          message="Type in the search bar to find movies, TV shows, music, and books all at once."
        />
      )}

      {/* Per-kind tabs answer the same question the All tab does. They used
          to list the newest rows in the catalog, which is what other people
          happened to log — the profile page's job, not Explorer's. */}
      {trimmed.length === 0 && browseKind && (
        <>
          <RecommendationShelves shelves={kindShelves} />
          {kindShelves.length === 0 && (
            <Prompt
              title="No recommendations yet"
              message="Log a few things you liked and they'll show up here."
            />
          )}
        </>
      )}

      {category === "people" && trimmed.length > 0 && !searching && (
        <>
          {visiblePeople.length === 0 ? (
            <Prompt title="No one found" message="Try a different name or username." />
          ) : (
            <ul className="flex flex-col divide-y divide-(--color-separator)">
              {visiblePeople.map((profile) => (
                <li key={profile.id}>
                  <ProfileRow profile={profile} />
                </li>
              ))}
            </ul>
          )}
        </>
      )}

      {category !== "people" && (
        <CandidateList
          candidates={visibleCandidates}
          onPick={(c) => void openCandidate(c)}
          // The row opens the page, so logging needs its own control —
          // reading about something and saying you have seen it are
          // different intentions and Explorer only offered the first.
          onLog={logCandidate}
          openingId={openingId}
          onSave={(c) => void save(c)}
          savedIds={savedIds}
          savingId={savingId}
        />
      )}
    </div>
  );
}

function Prompt({ title, message }: { title: string; message: string }) {
  return (
    <div className="flex flex-col gap-1 py-6 text-center">
      <p className="font-semibold text-(--color-text-primary)">{title}</p>
      <p className="text-(--color-text-secondary)">{message}</p>
    </div>
  );
}
