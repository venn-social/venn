import { describe, expect, it } from "vitest";
import { LIST_TITLE_LIMIT, validateListTitle } from "@/lib/listTitle";

describe("validateListTitle", () => {
  it("cleans the name it accepts", () => {
    const checked = validateListTitle("  girls   night  ");
    expect(checked).toEqual({ ok: true, title: "girls night" });
  });

  it("refuses a name that is only whitespace", () => {
    // The database would refuse it too — lists_title_length counts the
    // trimmed length — so the only question is whether the refusal
    // arrives as a sentence or as a 400.
    expect(validateListTitle("   ")).toEqual({ ok: false, error: "Give the list a name." });
  });

  it("refuses a name past the column's limit", () => {
    const checked = validateListTitle("x".repeat(LIST_TITLE_LIMIT + 1));
    expect(checked).toEqual({
      ok: false,
      error: `Names max out at ${LIST_TITLE_LIMIT} characters.`
    });
  });

  it("accepts a name exactly at the limit", () => {
    const name = "x".repeat(LIST_TITLE_LIMIT);
    expect(validateListTitle(name)).toEqual({ ok: true, title: name });
  });

  it("counts the cleaned name, not what was typed", () => {
    // Collapsing runs of spaces brings this back under the limit, and the
    // limit belongs to the column, which stores the cleaned name.
    const typed = `${"x".repeat(LIST_TITLE_LIMIT - 5)}${" ".repeat(10)}y`;
    expect(typed.length).toBeGreaterThan(LIST_TITLE_LIMIT);
    expect(validateListTitle(typed)).toEqual({
      ok: true,
      title: `${"x".repeat(LIST_TITLE_LIMIT - 5)} y`
    });
  });
});
