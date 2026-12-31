import { readFileSync } from "node:fs";
import { join, relative } from "node:path";
import { glob } from "node:fs/promises";
import { describe, expect, it } from "vitest";

/**
 * Every centred `<main>` must also be told to be full width.
 *
 * `app/layout.tsx` wraps everything in `<body class="min-h-full flex flex-col">`,
 * so each page's `<main>` is a flex item. A flex item stretches across the
 * cross axis by default — but an `auto` margin on that axis overrides
 * `align-items: stretch` and makes the item shrink-wrap its content instead.
 *
 * `mx-auto` sets exactly those margins. So every page that used `mx-auto` to
 * centre itself was silently sized to its widest child and then capped by a
 * `max-w-*` it had never reached: Explorer computed `max-width: 1152px` in a
 * 1280px window and rendered at **451px**. It looked like a layout somebody
 * had chosen, which is why it survived long enough to be reported as "only
 * the All and Movie tabs are laptop-sized".
 *
 * `w-full mx-auto max-w-*` is the combination that works: full width, capped,
 * centred. This asserts it at the source level rather than in a browser,
 * because the failure is invisible in jsdom — there is no layout engine to
 * shrink anything — and a screenshot test would only catch the pages somebody
 * remembered to screenshot.
 */

const APP_DIR = join(import.meta.dirname, "..");

/** `<main className="…">`, capturing the class list. */
const MAIN_CLASS = /<main className="((?:(?!")[^"])*)"/g;

async function pageFiles(): Promise<string[]> {
  const found: string[] = [];
  for await (const entry of glob("**/*.tsx", { cwd: APP_DIR })) {
    found.push(join(APP_DIR, entry));
  }
  return found.sort();
}

describe("page width", () => {
  it("never centres a <main> without also making it full width", async () => {
    const offenders: string[] = [];

    for (const file of await pageFiles()) {
      const source = readFileSync(file, "utf8");
      for (const match of source.matchAll(MAIN_CLASS)) {
        const classes = match[1];
        if (classes.includes("mx-auto") && !classes.includes("w-full")) {
          offenders.push(`${relative(APP_DIR, file)}: ${classes}`);
        }
      }
    }

    expect(offenders).toEqual([]);
  });

  it("finds the <main> elements at all, so the check cannot pass vacuously", async () => {
    // A regex that stops matching — because the markup moved to a component,
    // or the attribute order changed — would make the test above green
    // forever while the bug came straight back.
    let mains = 0;
    for (const file of await pageFiles()) {
      mains += [...readFileSync(file, "utf8").matchAll(MAIN_CLASS)].length;
    }
    expect(mains).toBeGreaterThan(15);
  });
});
