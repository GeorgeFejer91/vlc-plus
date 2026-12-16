// The native protocol owns the schedule. Only VLC's observations can start or
// finish this occurrence. The opaque grant is also the native generation fence.
export function createVlcPlayer(host, { invoke, windowObject, onStarted, onEnded, onFailed }) {
  let current = null;
  let queue = Promise.resolve();
  const send = request => {
    const reply = queue.then(() => invoke("vlc_playback", { request }));
    queue = reply.catch(() => {});
    return reply;
  };
  const rect = () => {
    const { left, top, width, height } = host.getBoundingClientRect();
    const px = n => Math.round(n * windowObject.devicePixelRatio);
    return { x: px(left), y: px(top), width: px(width), height: px(height) };
  };
  const stop = () => {
    const old = current;
    current = null;
    host.hidden = true;
    if (!old) return;
    windowObject.clearTimeout(old.timer);
    if (old.grant) return send({ action: "stop", grant: old.grant });
  };
  const fail = (owner, error) => {
    if (current !== owner) return;
    stop();
    onFailed({ occurrenceId: owner.id, error });
  };
  const observe = async owner => {
    if (current !== owner) return;
    try {
      const { state, mediaTimeMs } = await send({ action: "observe", grant: owner.grant, rect: rect(),
        covered: !!host.ownerDocument?.querySelector("dialog[open]") });
      if (current !== owner) return;
      const event = { occurrenceId: owner.id, mediaTimeMs };
      if (state === "playing" && !owner.started) {
        owner.started = true;
        onStarted(event);
      } else if (state === "ended" && owner.started) {
        stop();
        onEnded(event);
        return;
      } else if (!["opening", "playing", "paused"].includes(state)) {
        throw new Error("VLC could not complete this video.");
      }
      if (!owner.started && windowObject.performance.now() - owner.start > 15000)
        throw new Error("VLC did not display a decoded frame within 15 seconds.");
      if (current === owner) owner.timer = windowObject.setTimeout(() => observe(owner), 16);
    } catch (error) { fail(owner, error); }
  };
  const control = async action => {
    const owner = current;
    if (!owner?.grant || owner.paused === (action === "pause")) return;
    owner.paused = action === "pause";
    try { await send({ action, grant: owner.grant }); }
    catch (error) { fail(owner, error); }
  };
  async function playStep({ workspaceId, sourceText, participantId, selector, step, occurrenceId }) {
    stop();
    const owner = current = { id: occurrenceId, paused: false };
    const asset = step.payload.asset;
    try {
      const receipt = await invoke("research_runner_master_html_video_url", { request: {
        workspaceId, sourceText, participantId, selector, protocolStepPosition: step.position,
      } });
      if (current !== owner) return null;
      if (!receipt.mediaGrantId || receipt.byteLength !== asset.byteLength)
        throw new Error("This VLC media grant does not match the selected video.");
      owner.grant = receipt.mediaGrantId;
      host.hidden = false;
      await send({ action: "open", workspaceId, grant: owner.grant, sha256: asset.sha256,
        bytes: asset.byteLength, rect: rect() });
      if (current !== owner) return null;
      owner.start = windowObject.performance.now();
      owner.timer = windowObject.setTimeout(() => observe(owner), 0);
      return { occurrenceId, receipt };
    } catch (error) {
      if (current !== owner) return null;
      fail(owner, error);
      return null;
    }
  }
  return { playStep, pause: () => control("pause"), resume: () => control("resume"), stop, destroy: stop };
}
