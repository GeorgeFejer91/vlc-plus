import test from "node:test";
import assert from "node:assert/strict";
import { createVlcPlayer } from "./video.mjs";
import { feedbackLabels } from "./labels.mjs";

test("the selected label set follows the saved color anchors, including the corner order", () => {
  const labels = {
    axes: { up: "Alert", right: "Happy", down: "Still", left: "Sad" },
    corners: { up: "A", right: "B", down: "C", left: "D" },
  };
  assert.deepEqual(feedbackLabels({ colorAnchors: "corners", labels }),
    [["Upper left", "A"], ["Upper right", "B"], ["Lower right", "C"], ["Lower left", "D"]]);
  assert.deepEqual(feedbackLabels({ colorAnchors: "axes", labels }),
    [["Up", "Alert"], ["Right", "Happy"], ["Down", "Still"], ["Left", "Sad"]]);
});

const request = {
  workspaceId: "workspace", participantId: "P003", sourceText: "original\r\n",
  selector: { variantId: "reverse" },
  step: { kind: "video", position: 4, payload: { asset: { sha256: "a".repeat(64), byteLength: 42 } } },
};

function harness() {
  const calls = [], events = [], timers = new Map();
  const host = { dataset: {}, getBoundingClientRect: () => ({ left: 21, top: 10, width: 400, height: 300 }) };
  let state = "opening", clock = 0, grant = 0;
  const player = createVlcPlayer(host, {
    windowObject: {
      devicePixelRatio: 1.5, performance: { now: () => clock },
      setTimeout: fn => timers.set(fn, fn) && fn, clearTimeout: fn => timers.delete(fn),
    },
    invoke: async (name, args) => {
      calls.push([name, args]);
      if (name === "research_runner_master_html_video_url") {
        return { mediaGrantId: String(++grant), byteLength: 42 };
      }
      assert.equal(name, "vlc_playback");
      return { state, mediaTimeMs: clock };
    },
    onStarted: e => events.push(["start", e.occurrenceId, e.mediaTimeMs]),
    onEnded: e => events.push(["end", e.occurrenceId, e.mediaTimeMs]),
    onFailed: e => events.push(["failed", e.occurrenceId]),
  });
  return { player, calls, events, host, async tick(next, ms) {
    state = next;
    clock = ms;
    for (const fn of [...timers.keys()]) { timers.delete(fn); await fn(); }
  } };
}

test("plays the selected grant in the authored rectangle and advances only on observed end", async () => {
  const { player, calls, events, tick } = harness();
  await player.playStep({ ...request, occurrenceId: "A" });
  assert.deepEqual(calls[0][1].request, { workspaceId: "workspace", participantId: "P003",
    sourceText: "original\r\n", selector: { variantId: "reverse" }, protocolStepPosition: 4 });
  assert.deepEqual(calls[1][1].request, { action: "open", grant: "1", workspaceId: "workspace",
    sha256: "a".repeat(64), bytes: 42, rect: { x: 32, y: 15, width: 600, height: 450 } });
  assert.deepEqual(events, []);
  await tick("playing", 25);
  await player.pause();
  await tick("paused", 25);
  await player.resume();
  await tick("playing", 50);
  await tick("ended", 310);
  await tick("ended", 311);
  assert.deepEqual(events, [["start", "A", 25], ["end", "A", 310]]);
  assert.ok(calls.some(([, a]) => a.request.action === "pause"));
  assert.ok(calls.some(([, a]) => a.request.action === "resume"));
});

test("replaced, stopped and failed occurrences cannot advance the plan", async () => {
  const { player, calls, events, tick } = harness();
  const first = player.playStep({ ...request, occurrenceId: "old" });
  await player.playStep({ ...request, occurrenceId: "new" });
  await first;
  assert.equal(calls.filter(([, a]) => a.request.action === "open").length, 1);
  await tick("ended", 1);
  await player.playStep({ ...request, occurrenceId: "timeout" });
  await tick("opening", 16000);
  await player.playStep({ ...request, occurrenceId: "error" });
  await tick("playing", 16001);
  await tick("error", 16002);
  await player.playStep({ ...request, occurrenceId: "cancelled" });
  await player.stop();
  await tick("ended", 17000);
  assert.deepEqual(events, [["failed", "new"], ["failed", "timeout"], ["start", "error", 16001], ["failed", "error"]]);
});
