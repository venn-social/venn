import { describe, expect, it } from "vitest";
import { RELOG_EXPLANATION, RELOG_SUBMIT, relogHeading } from "@/lib/relog";

describe("the re-log notice", () => {
  it("names the day, not how long ago", () => {
    // A shelf holds years of things, so "68w" is not an answer to "when did
    // I log this".
    const heading = relogHeading(new Date("2026-03-03T10:00:00Z"), "en-GB");
    expect(heading).toBe("You logged this on 3 Mar 2026");
  });

  it("says what saving will do", () => {
    // Only safe to promise because the form is prefilled. Without that this
    // sentence would be a threat rather than a description.
    expect(RELOG_EXPLANATION).toContain("below");
    expect(RELOG_EXPLANATION).toContain("replaces");
  });

  it("calls the action Update, not Log", () => {
    expect(RELOG_SUBMIT).toBe("Update");
  });

  it("never claims nothing will change", () => {
    // The point is that a second log does replace the first. Softening that
    // into "adds" or "keeps" would be the original bug told as copy.
    const copy = `${relogHeading(new Date(), "en-GB")} ${RELOG_EXPLANATION}`.toLowerCase();
    for (const lie of ["adds", "keeps both", "won't change", "will not change"]) {
      expect(copy).not.toContain(lie);
    }
  });
});
