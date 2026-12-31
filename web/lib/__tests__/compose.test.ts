import { describe, expect, it } from "vitest";
import { isRateLimited } from "@/lib/compose";

describe("isRateLimited", () => {
  it("recognises the P0429 the posts trigger raises", () => {
    expect(isRateLimited({ code: "P0429" })).toBe(true);
  });

  it("does not treat other Postgres errors as rate limiting", () => {
    expect(isRateLimited({ code: "23505" })).toBe(false);
    expect(isRateLimited(new Error("network"))).toBe(false);
    expect(isRateLimited(null)).toBe(false);
  });
});
