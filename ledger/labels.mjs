export function feedbackLabels({ colorAnchors, labels }) {
  const positions = colorAnchors === "corners"
    ? ["Upper left", "Upper right", "Lower right", "Lower left"]
    : ["Up", "Right", "Down", "Left"];
  return ["up", "right", "down", "left"].map((direction, i) =>
    [positions[i], labels[colorAnchors][direction]]);
}
