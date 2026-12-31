import { fireEvent, render, screen } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import { RecommendationPicker } from "@/components/RecommendationPicker";

describe("RecommendationPicker", () => {
  it("opens on the question and the three answers", () => {
    render(<RecommendationPicker value={null} onChange={() => {}} />);

    expect(screen.getByText("Would you recommend it?")).toBeDefined();
    expect(screen.getByRole("button", { name: "Yes" })).toBeDefined();
    expect(screen.getByRole("button", { name: "Maybe" })).toBeDefined();
    expect(screen.getByRole("button", { name: "No" })).toBeDefined();
    // The five tiers are never all on screen at once — that is the whole
    // reason it is two taps.
    expect(screen.queryByRole("button", { name: "Don't Miss It" })).toBeNull();
  });

  it("asks how strongly after yes, and reports the tier picked", () => {
    const onChange = vi.fn();
    render(<RecommendationPicker value={null} onChange={onChange} />);

    fireEvent.click(screen.getByRole("button", { name: "Yes" }));

    expect(screen.getByText("How strongly?")).toBeDefined();
    // Answering is not itself an answer: nothing is written until the second
    // tap, so backing out of "yes" leaves the log unrated.
    expect(onChange).not.toHaveBeenCalled();

    fireEvent.click(screen.getByRole("button", { name: "Don't Miss It" }));
    expect(onChange).toHaveBeenCalledWith("dontMiss");
  });

  it("offers the two negatives after no", () => {
    const onChange = vi.fn();
    render(<RecommendationPicker value={null} onChange={onChange} />);

    fireEvent.click(screen.getByRole("button", { name: "No" }));
    expect(screen.getByRole("button", { name: "Not For Me" })).toBeDefined();

    fireEvent.click(screen.getByRole("button", { name: "Don't Bother" }));
    expect(onChange).toHaveBeenCalledWith("dontBother");
  });

  it("settles maybe on the first tap", () => {
    const onChange = vi.fn();
    render(<RecommendationPicker value={null} onChange={onChange} />);

    fireEvent.click(screen.getByRole("button", { name: "Maybe" }));

    expect(onChange).toHaveBeenCalledWith("maybe");
    // No second question: "how strongly do you feel nothing" is not a
    // question, so the flow ends here.
    expect(screen.queryByText("How strongly?")).toBeNull();
  });

  it("goes back to the answers", () => {
    render(<RecommendationPicker value={null} onChange={() => {}} />);

    fireEvent.click(screen.getByRole("button", { name: "No" }));
    fireEvent.click(screen.getByRole("button", { name: "Back to the three answers" }));

    expect(screen.getByRole("button", { name: "Yes" })).toBeDefined();
  });

  it("opens on the follow-ups when there is already an answer", () => {
    render(<RecommendationPicker value="worthIt" onChange={() => {}} />);

    // Changing Worth It to Don't Miss It is one tap, not a journey back
    // through "yes".
    expect(screen.getByRole("button", { name: "Don't Miss It" })).toBeDefined();
    expect(
      screen.getByRole("button", { name: "Worth It" }).getAttribute("aria-pressed")
    ).toBe("true");
  });

  it("clears the rating when the chosen tier is tapped again", () => {
    const onChange = vi.fn();
    render(<RecommendationPicker value="dontMiss" onChange={onChange} />);

    fireEvent.click(screen.getByRole("button", { name: "Don't Miss It" }));

    expect(onChange).toHaveBeenCalledWith(null);
    // And it drops back to the answers, so the next choice starts at the top
    // rather than inside the family you just left.
    expect(screen.getByRole("button", { name: "Yes" })).toBeDefined();
  });

  it("clears maybe the same way", () => {
    const onChange = vi.fn();
    render(<RecommendationPicker value="maybe" onChange={onChange} />);

    fireEvent.click(screen.getByRole("button", { name: "Maybe" }));
    expect(onChange).toHaveBeenCalledWith(null);
  });

  it("does not announce a tier name on the Yes tile", () => {
    // The Yes tile previews what Worth It will look like. If the mark
    // carried its name, a screen reader would read out "Worth It" on a
    // button whose answer is "Yes".
    render(<RecommendationPicker value={null} onChange={() => {}} />);
    expect(screen.queryByRole("button", { name: /Worth It/ })).toBeNull();
  });
});
