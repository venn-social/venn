import { render, screen } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { MediaFriends } from "@/components/MediaFriends";
import type { FriendStanding } from "@/lib/mediaSocial";

function standing(overrides: Partial<FriendStanding> = {}): FriendStanding {
  return {
    userId: "u1",
    username: "ana",
    displayName: "Ana Ruiz",
    avatarUrl: null,
    action: "rated",
    rating: 5,
    inFavorites: false,
    ...overrides
  };
}

describe("MediaFriends", () => {
  it("says what each person did, under their name", () => {
    render(
      <MediaFriends
        standings={[
          standing(),
          standing({ userId: "u2", username: "ben", displayName: "Ben", action: "started", rating: null })
        ]}
        kind="book"
      />
    );

    expect(screen.getByText("Ana Ruiz")).toBeDefined();
    expect(screen.getByText("rated it Don't Miss It")).toBeDefined();
    expect(screen.getByText("is reading it")).toBeDefined();
  });

  it("links each person to their profile", () => {
    render(<MediaFriends standings={[standing()]} kind="movie" />);

    expect(screen.getByRole("link", { name: /Ana Ruiz/ }).getAttribute("href")).toBe("/ana");
  });

  it("marks the ones who put it on their profile", () => {
    render(<MediaFriends standings={[standing({ inFavorites: true })]} kind="movie" />);

    expect(screen.getByText("In their Favorites")).toBeDefined();
  });

  it("renders nothing when nobody you follow has it", () => {
    // Not an empty state: a heading over a blank space reads as broken
    // rather than as "no answer yet".
    const { container } = render(<MediaFriends standings={[]} kind="movie" />);

    expect(container.innerHTML).toBe("");
  });
});
