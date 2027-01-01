import { configure } from "@testing-library/react";

/**
 * Browser APIs jsdom does not implement, stubbed once for every suite.
 *
 * jsdom does no layout, so the observers that watch for it are simply
 * absent. Components are entitled to use them; without these, any test that
 * renders such a component dies on `ReferenceError` in a place that has
 * nothing to do with what it was testing.
 *
 * These are inert on purpose. A stub that fired callbacks would invent
 * layout events that jsdom cannot actually produce, which is worse than a
 * component that simply never learns its size — the state it already
 * handles, because it is the state before the first measurement.
 */

class InertObserver {
  observe() {}
  unobserve() {}
  disconnect() {}
  takeRecords() {
    return [];
  }
}

if (!("ResizeObserver" in globalThis)) {
  globalThis.ResizeObserver = InertObserver as unknown as typeof ResizeObserver;
}

/**
 * `<dialog>`'s own methods, which jsdom declares but does not implement.
 *
 * Unlike the observers above these are not inert: `showModal` is what puts
 * the `open` attribute on the element, and without it the dialog stays
 * `display: none` and nothing inside it is in the accessibility tree — so
 * every query for its contents fails for a reason that has nothing to do
 * with the component. Top-layer stacking and the focus trap are still the
 * real browser's; those belong to the E2E suite.
 */
for (const name of ["showModal", "show"] as const) {
  if (typeof HTMLDialogElement.prototype[name] !== "function") {
    HTMLDialogElement.prototype[name] = function open(this: HTMLDialogElement) {
      this.setAttribute("open", "");
    };
  }
}

if (typeof HTMLDialogElement.prototype.close !== "function") {
  HTMLDialogElement.prototype.close = function close(this: HTMLDialogElement) {
    this.removeAttribute("open");
    this.dispatchEvent(new Event("close"));
  };
}

/**
 * How long `findBy*` and `waitFor` keep trying.
 *
 * Testing Library's default is one second, which is plenty for a component
 * that settles on its own but not for the composer, whose search is debounced
 * by 300 ms of *real* time. Under a loaded machine — ninety-odd suites, each
 * building its own jsdom — that margin is thin enough that the same test
 * passes twice and fails once, which is the worst kind of test: the suite
 * teaches people to re-run rather than to read.
 *
 * Five seconds is still a ceiling, not a delay: a passing assertion returns
 * the moment it is true. Only a real failure waits the full time.
 */
configure({ asyncUtilTimeout: 5000 });
