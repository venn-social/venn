import { afterEach, describe, expect, it, vi } from "vitest";
import { CatalogError, catalogFetch } from "@/lib/catalog/http";

afterEach(() => {
  vi.unstubAllGlobals();
});

function respond(status: number, body: unknown = {}) {
  return {
    ok: status >= 200 && status < 300,
    status,
    json: async () => body
  } as Response;
}

describe("catalogFetch", () => {
  it("returns parsed JSON on success", async () => {
    vi.stubGlobal(
      "fetch",
      vi.fn(async () => respond(200, { docs: [1, 2] }))
    );
    await expect(catalogFetch("https://x.test", { provider: "P" })).resolves.toEqual({
      docs: [1, 2]
    });
  });

  it("retries once on a 5xx and succeeds", async () => {
    // Open Library answers a slow query with a 500 often enough to measure.
    // A transient provider fault should not be a failed search.
    const fetchMock = vi
      .fn()
      .mockResolvedValueOnce(respond(500))
      .mockResolvedValueOnce(respond(200, { ok: true }));
    vi.stubGlobal("fetch", fetchMock);

    await expect(catalogFetch("https://x.test", { provider: "P" })).resolves.toEqual({
      ok: true
    });
    expect(fetchMock).toHaveBeenCalledTimes(2);
  });

  it("gives up after two 5xx attempts, not more", async () => {
    const fetchMock = vi.fn(async () => respond(503));
    vi.stubGlobal("fetch", fetchMock);

    await expect(catalogFetch("https://x.test", { provider: "P" })).rejects.toBeInstanceOf(
      CatalogError
    );
    expect(fetchMock).toHaveBeenCalledTimes(2);
  });

  it("does not retry a 4xx", async () => {
    // Asking the same bad question again cannot give a better answer.
    const fetchMock = vi.fn(async () => respond(404));
    vi.stubGlobal("fetch", fetchMock);

    await expect(catalogFetch("https://x.test", { provider: "P" })).rejects.toMatchObject({
      failure: "invalid"
    });
    expect(fetchMock).toHaveBeenCalledTimes(1);
  });

  it("maps statuses to something the UI can act on", async () => {
    const cases: [number, string][] = [
      [401, "unauthorized"],
      [403, "unauthorized"],
      [429, "rateLimited"],
      [503, "rateLimited"],
      [500, "unavailable"],
      [400, "invalid"]
    ];

    for (const [status, failure] of cases) {
      vi.stubGlobal(
        "fetch",
        vi.fn(async () => respond(status))
      );
      await expect(catalogFetch("https://x.test", { provider: "P" })).rejects.toMatchObject({
        failure
      });
    }
  });

  it("treats a transport failure as unavailable and retries it", async () => {
    // A socket or DNS blip fails in milliseconds, so asking again is cheap.
    const fetchMock = vi
      .fn()
      .mockRejectedValueOnce(new Error("aborted"))
      .mockResolvedValueOnce(respond(200, { ok: true }));
    vi.stubGlobal("fetch", fetchMock);

    await expect(catalogFetch("https://x.test", { provider: "P" })).resolves.toEqual({
      ok: true
    });
    expect(fetchMock).toHaveBeenCalledTimes(2);
  });

  it("does not retry a request that already spent its whole deadline", async () => {
    // Unlike a 500, which comes back fast, retrying a timeout costs
    // another full TIMEOUT_MS. The caller fans out over four providers and
    // the slowest one sets the speed of the search, so this retry was the
    // difference between a 7-second search and a 14-second one.
    const timeout = new Error("The operation was aborted due to timeout");
    timeout.name = "TimeoutError";
    const fetchMock = vi.fn().mockRejectedValue(timeout);
    vi.stubGlobal("fetch", fetchMock);

    await expect(catalogFetch("https://x.test", { provider: "P" })).rejects.toMatchObject({
      failure: "unavailable"
    });
    expect(fetchMock).toHaveBeenCalledTimes(1);
  });

  it("sends a deadline with every request", async () => {
    // Without it the route handler waits the full platform limit and the
    // user reads a hung search as "nothing came up".
    // Typed as fetch so `mock.calls` carries the init argument; inferred
    // from a zero-arg closure it would be an empty tuple.
    const fetchMock = vi.fn<typeof fetch>(async () => respond(200));
    vi.stubGlobal("fetch", fetchMock);

    await catalogFetch("https://x.test", { provider: "P" });
    expect(fetchMock.mock.calls[0][1]).toMatchObject({ signal: expect.any(AbortSignal) });
  });

  it("keeps the provider and status in the detail, for the log only", async () => {
    vi.stubGlobal(
      "fetch",
      vi.fn(async () => respond(404))
    );
    await expect(catalogFetch("https://x.test", { provider: "OpenLibrary" })).rejects.toMatchObject(
      { detail: "OpenLibrary answered 404" }
    );
  });
});
