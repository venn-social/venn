"use client";

import { useState } from "react";
import { ChevronLeftIcon } from "@/components/Icon";
import { RecommendationMark } from "@/components/RecommendationMark";
import {
  ANSWER_PHRASE,
  answerOf,
  followUps,
  INTENSITY_QUESTION,
  RECOMMENDATION_PHRASE,
  RECOMMENDATION_QUESTION,
  type Recommendation,
  type RecommendationAnswer
} from "@/lib/recommendation";

interface RecommendationPickerProps {
  value: Recommendation | null;
  onChange: (next: Recommendation | null) => void;
  /** Tighter type and padding, for the editor popover. */
  compact?: boolean;
}

/**
 * "Would you recommend it?", in two taps.
 *
 * One tap for the answer, one for how strongly — except *Maybe*, which is
 * already the whole answer and ends there. Nobody picks from five at once,
 * because choosing one of five is a ranking problem and people stall on it
 * the same way they stall on 3½ stars versus 4.
 *
 * The second tap doubles the thumb you just saw. That is not decoration: the
 * mark this picker produces is assembled by the taps that produce it, so
 * making the choice is also how you learn to read the mark afterwards.
 *
 * Opens on the second step when there is already an answer, so changing
 * *Worth It* to *Don't Miss It* is one tap rather than a journey. Tapping
 * the answer you already gave clears it — the same gesture the three chips
 * used, which is why skipping the rating needs no separate control.
 *
 * Ports ios/Venn/Features/Composer/RecommendationPicker.swift.
 */
export function RecommendationPicker({
  value,
  onChange,
  compact = false
}: RecommendationPickerProps) {
  // Null means "show the three answers". Seeded from the current value so an
  // editor opens where the choice already is.
  const [answer, setAnswer] = useState<RecommendationAnswer | null>(
    value ? answerOf(value) : null
  );

  /**
   * Follow a value that arrives from outside.
   *
   * Seeding at mount is not enough: the composer prefills the rating of a
   * title you logged before, and that read lands a moment *after* the
   * picker has mounted on null. Without this the tier was set and the
   * picker still showed step one, so the stored answer was invisible and
   * one tap would replace it.
   *
   * Adjusted during render rather than in an effect — the React-documented
   * shape for this — so there is no frame on the wrong step. The parent's
   * own `onChange` also lands here, where it is a no-op: the answer it
   * implies is the step you are already on.
   */
  const [lastValue, setLastValue] = useState(value);
  if (value !== lastValue) {
    setLastValue(value);
    setAnswer(value ? answerOf(value) : null);
  }

  const pending = answer === null ? null : followUps(answer);
  const question = pending && pending.length > 0 ? INTENSITY_QUESTION : RECOMMENDATION_QUESTION;

  const tile = (selected: boolean) =>
    [
      "flex flex-1 flex-col items-center justify-center gap-1 rounded-md border transition-colors",
      compact ? "gap-0.5 px-1 py-1.5 text-[10px] leading-tight" : "px-2 py-3 text-xs",
      selected
        ? "border-transparent bg-(--color-accent) text-(--color-on-accent)"
        : "border-(--color-separator) text-(--color-text-secondary) hover:text-(--color-text-primary)"
    ].join(" ");

  return (
    <div className="flex flex-col gap-1.5">
      <div className="flex items-center gap-1">
        {pending && pending.length > 0 && (
          <button
            type="button"
            onClick={() => setAnswer(null)}
            aria-label="Back to the three answers"
            className="-ml-1 rounded-pill p-1 text-(--color-text-secondary) hover:text-(--color-text-primary)"
          >
            <ChevronLeftIcon size={compact ? 14 : 16} />
          </button>
        )}
        <p
          className={`${compact ? "text-[11px]" : "text-sm"} font-semibold text-(--color-text-primary)`}
        >
          {question}
        </p>
      </div>

      {pending && pending.length > 0 ? (
        <div className="flex gap-1.5">
          {pending.map((tier) => {
            const selected = value === tier;
            return (
              <button
                key={tier}
                type="button"
                aria-pressed={selected}
                // Re-picking what is already chosen clears the rating back
                // to an unrated log, and drops to the answers so the next
                // choice starts from the top.
                onClick={() => {
                  if (selected) {
                    onChange(null);
                    setAnswer(null);
                  } else {
                    onChange(tier);
                  }
                }}
                className={tile(selected)}
              >
                <RecommendationMark choice={tier} size={compact ? 16 : 22} decorative />
                <span>{RECOMMENDATION_PHRASE[tier]}</span>
              </button>
            );
          })}
        </div>
      ) : (
        <div className="flex gap-1.5">
          {(["yes", "maybe", "no"] as RecommendationAnswer[]).map((option) => {
            // Only Maybe is a tier in its own right; Yes and No lead to the
            // pair that follows, so neither is ever "pressed".
            const selected = option === "maybe" && value === "maybe";
            return (
              <button
                key={option}
                type="button"
                {...(option === "maybe" ? { "aria-pressed": selected } : {})}
                onClick={() => {
                  if (option === "maybe") {
                    onChange(selected ? null : "maybe");
                  } else {
                    setAnswer(option);
                  }
                }}
                className={tile(selected)}
              >
                <RecommendationMark
                  choice={option === "yes" ? "worthIt" : option === "maybe" ? "maybe" : "notForMe"}
                  size={compact ? 16 : 22}
                  decorative
                />
                <span>{ANSWER_PHRASE[option]}</span>
              </button>
            );
          })}
        </div>
      )}
    </div>
  );
}
