import { render, screen } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { FeedRow } from "@/components/FeedRow";
import type { FeedPost } from "@/lib/feed";

function post(overrides: Partial<FeedPost> = {}): FeedPost {
  return {
    id: "p1",
    action: "logged",
    rating: null,
    caption: null,
    createdAt: new Date(Date.now() - 2 * 60 * 60 * 1000),
    media: {
      id: "m1",
      kind: "movie",
      title: "Past Lives",
      year: 2023,
      primaryCreator: "Celine Song",
      coverUrl: "https://example.test/cover.jpg",
      coverPath: null,
      externalSource: "tmdb" as const,
      externalId: "1"
    },
    author: {
      id: "u1",
      username: "ada",
      displayName: "Ada",
      avatarUrl: null,
      bio: null,
      isPrivate: false,
      language: "en" as const,
      createdAt: "2026-01-01T00:00:00Z"
    },
    ...overrides
  };
}

describe("FeedRow", () => {
  it("shows who did what, and when", () => {
    render(<FeedRow post={post()} />);
    // Name and verb are separate elements now: only the name is a link, so
    // only the name carries the accent colour that says so.
    expect(screen.getByText("Ada")).toBeDefined();
    expect(screen.getByText("logged")).toBeDefined();
    expect(screen.getByText("2h")).toBeDefined();
  });

  it("links the author's name to their profile", () => {
    render(<FeedRow post={post()} />);
    expect(screen.getByRole("link", { name: /Ada/ }).getAttribute("href")).toBe("/ada");
  });

  it("falls back to the username when there is no display name", () => {
    render(<FeedRow post={post({ author: { ...post().author, displayName: null } })} />);
    expect(screen.getByText("ada")).toBeDefined();
  });

  it("joins year and creator for the metadata line", () => {
    render(<FeedRow post={post()} />);
    expect(screen.getByText("2023 · Celine Song")).toBeDefined();
  });

  it("omits the separator when only the year is known", () => {
    const sparse = post();
    sparse.media.primaryCreator = null;
    render(<FeedRow post={sparse} />);
    expect(screen.getByText("2023")).toBeDefined();
  });

  it("shows the answer in the words it was given in, not as a score", () => {
    // The display used to be `★ 4.5`. A star out of five reads as a score,
    // and venn's rating is a five-tier answer — so "Worth It" came back
    // looking like a mediocre review of something the person enjoyed.
    render(<FeedRow post={post({ rating: 4 })} />);
    expect(screen.getByText("Worth It")).toBeDefined();
    expect(screen.queryByText("4.5")).toBeNull();
  });

  it("marks an unmissable post differently from a merely worthwhile one", () => {
    render(<FeedRow post={post({ rating: 5 })} />);
    expect(screen.getByText("Don't Miss It")).toBeDefined();
  });

  it("marks a post nobody should bother with", () => {
    render(<FeedRow post={post({ rating: 1 })} />);
    expect(screen.getByText("Don't Bother")).toBeDefined();
  });

  it("shows no answer when the post was logged without one", () => {
    render(<FeedRow post={post()} />);
    for (const label of ["Don't Miss It", "Worth It", "Maybe", "Not For Me", "Don't Bother"]) {
      expect(screen.queryByText(label)).toBeNull();
    }
  });

  it("shows the caption only when there is one", () => {
    render(<FeedRow post={post({ caption: "Devastating." })} />);
    expect(screen.getByText("Devastating.")).toBeDefined();
  });

  it("links the author to their profile", () => {
    render(<FeedRow post={post()} />);
    expect(screen.getByRole("link", { name: /Ada/ }).getAttribute("href")).toBe("/ada");
  });

  it("prints the title, the creator and the answer on the artwork", () => {
    const { container } = render(<FeedRow post={post({ rating: 4 })} />);
    const cover = container.querySelector("img")?.closest(".relative");
    for (const text of ["Past Lives", "2023 · Celine Song", "Worth It"]) {
      expect(cover?.contains(screen.getByText(text))).toBe(true);
    }
  });

  it("names the cover link with the title, which is no longer a link itself", () => {
    render(<FeedRow post={post()} />);
    // One link to the detail page, not two. The title used to be the
    // second, and dropping it without naming this one would have left a
    // link a screen reader could only announce as "link".
    const links = screen.getAllByRole("link", { name: "Past Lives" });
    expect(links).toHaveLength(1);
    expect(links[0].getAttribute("href")).toBe("/media/m1");
  });

  // The two social slots are in different parents on purpose. Asserting
  // where each lands is the only thing standing between the layout and a
  // future refactor quietly dropping a comment thread on top of the art.
  it("lays the overlay over the artwork, not under the post", () => {
    const { container } = render(<FeedRow post={post()} overlay={<span>controls</span>} />);
    const cover = container.querySelector("img")?.closest(".relative");
    expect(cover?.contains(screen.getByText("controls"))).toBe(true);
  });

  it("puts the foot slot below the caption, outside the artwork", () => {
    const { container } = render(
      <FeedRow post={post({ caption: "Devastating." })} actions={<span>thread</span>} />
    );
    const cover = container.querySelector("img")?.closest(".relative");
    const thread = screen.getByText("thread");
    expect(cover?.contains(thread)).toBe(false);
    // After the caption, so an open thread reads as the end of the post.
    expect(
      screen.getByText("Devastating.").compareDocumentPosition(thread) &
        Node.DOCUMENT_POSITION_FOLLOWING
    ).toBeTruthy();
  });

  it("falls back to the title when the media has no cover", () => {
    const noCover = post();
    noCover.media.coverUrl = null;
    const { container } = render(<FeedRow post={noCover} />);
    expect(container.querySelector("img")).toBeNull();
    expect(screen.getAllByText("Past Lives").length).toBeGreaterThan(0);
  });
});
