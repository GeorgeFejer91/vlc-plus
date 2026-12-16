// Run after prepare.py. Supply the Ledger and Runner checkouts to compare
// independent readers against the same freshly exported synthetic master.
import assert from "node:assert/strict";
import { mkdir, mkdtemp, readFile, writeFile } from "node:fs/promises";
import { dirname, resolve } from "node:path";
import { createHash } from "node:crypto";
import { pathToFileURL } from "node:url";
import { spawnSync } from "node:child_process";

const here = resolve(import.meta.dirname, "../build/ledger/source");
const [planner, runner, native] = process.argv.slice(2);
if (!planner || !runner || new Set([resolve(planner), resolve(runner), here]).size !== 3)
  throw new Error("Provide separate Ledger and Experiment Runner checkouts.");
const load = (base, name) => import(pathToFileURL(resolve(base, name)));
const owner = "experiment-planner/web/src/research/";
const read = "experiment-runner/src/recipe.js";
const { compilePlannerAssetDocument } = await load(planner, owner + "planner-recipe-assets.js");
const { canonicalSha256 } = await load(planner, owner + "canonical.js");
const { parseSupportedPlannerRecipe } = await load(planner, owner + "planner-recipe.js");
const { plannerRecipeTransportText } = await load(planner, owner + "planner-recipe-transport.js");
const other = await load(runner, read);
const vlc = await load(here, read);
const { assertMasterPlanParity } = await load(here, "experiment-runner/src/master-presentation.js");
const old = await readFile(resolve(planner, "test/fixtures/planner-recipe-v4-surveyjs.canonical.json"));
const { integrity, ...core } = structuredClone((await parseSupportedPlannerRecipe(old)).recipe);
const ffmpeg = process.env.VLC_LEDGER_FFMPEG;
const project = ffmpeg && await mkdtemp(resolve(here, "../study-"));
if (project) {
  const { createVariantDesign, variantDesignToDraft } = await load(planner, owner + "variant-design.js");
  const { createLocationVariantLibraryV3 } = await load(planner, owner + "variant-library.js");
  const catalogue = core.segments.P1.videoCatalogue;
  const clips = new Map();
  for (const entry of catalogue.entries) {
    const { displayWidthPx: w, displayHeightPx: h } = entry.geometry;
    const path = resolve(project, entry.packageRelativePath);
    await mkdir(dirname(path), { recursive: true });
    if (!clips.has(w)) {
      const input = "color=c=" + (w > h ? "red" : "blue") + ":size=" + w + "x" + h + ":rate=25";
      const result = spawnSync(ffmpeg, ["-v", "error", "-f", "lavfi", "-i", input, "-t", "2",
        "-threads", "1", "-c:v", "libx264", "-preset", "ultrafast", "-pix_fmt", "yuv420p", path],
      { windowsHide: true });
      assert.equal(result.status, 0, String(result.stderr));
      clips.set(w, await readFile(path));
    } else await writeFile(path, clips.get(w), { flag: "wx" });
    entry.byteLength = clips.get(w).length;
    entry.durationMs = 2000;
    entry.sha256 = createHash("sha256").update(clips.get(w)).digest("hex");
    entry.assetId = "asset-" + entry.sha256;
  }
  const { integritySha256, ...body } = catalogue;
  catalogue.integritySha256 = await canonicalSha256(body);
  const library = await createLocationVariantLibraryV3(catalogue);
  core.segments.P3 = await createVariantDesign(variantDesignToDraft(core.segments.P3), library);
  const first = catalogue.entries.slice().sort((a,b) => a.assetId.localeCompare(b.assetId))[0];
  core.segments.P4.reference.source = { ...core.segments.P4.reference.source,
    assetId: first.assetId, displayWidthPx: first.geometry.displayWidthPx, displayHeightPx: first.geometry.displayHeightPx };
}
core.version = 6;
core.policy = { ...core.policy, version: 2, acquisitionWindow: "fullAttempt", samplingFrequencyHz: 137 };
core.segments.P5 = { ...core.segments.P5, version: 4, gridColor: "#edfafa",
  mappingEnabled: { oscillationFrequency: true, edgeSmoothness: false, projectionAmplitude: false,
    pulseSynchrony: true, waveSizeVariation: true, saturation: false, color: false },
  fixedMappingValues: { oscillationFrequency: 1, edgeSmoothness: 0.3, projectionAmplitude: 0.7,
    pulseSynchrony: 0.2, waveSizeVariation: 0.5, saturation: 0.4 } };
const saved = await compilePlannerAssetDocument(core);
const bytes = Buffer.from(saved.canonicalSourceText);
const forms = saved.questionnaireAssets;
if (project) {
  for (const { relativePath, sourceText } of forms) {
    const path = resolve(project, relativePath);
    await mkdir(dirname(path), { recursive: true });
    await writeFile(path, sourceText, { flag: "wx" });
  }
  await writeFile(resolve(project, "ledger.json"), bytes, { flag: "wx" });
  console.log("Synthetic project", project);
}
const reopened = await parseSupportedPlannerRecipe(bytes, forms);
const receipt = await vlc.readRunnerRecipe(bytes, forms);
const reference = await other.readRunnerRecipe(bytes, forms);
assert.deepEqual(receipt.recipe, reopened.recipe);
assert.deepEqual(reference.recipe, reopened.recipe);
assert.equal(reference.canonicalSourceByteSha256, reopened.canonicalSourceByteSha256);
assert.equal(receipt.canonicalSourceByteSha256, reopened.canonicalSourceByteSha256);
for (const language of ["en", "de"]) {
  for (const { variantId } of core.segments.P3.variants) {
    const selection = ["P001", ["both", language], variantId];
    const plan = await vlc.resolveRunnerSelection(receipt, ...selection);
    assert.deepEqual(plan, await other.resolveRunnerSelection(reference, ...selection));
    assert.deepEqual(plan.selected.feedback, core.segments.P5);
    assert.deepEqual(plan.selected.policy, core.policy);
    assert.deepEqual(plan.steps.filter(s => s.kind !== "questionnaire").map(s => s.entryId),
      core.segments.P3.variants.find(v => v.variantId === variantId).entries.map(e => e.entryId));
    if (native) {
      const result = spawnSync(native, [], { encoding: "utf8", windowsHide: true,
        input: JSON.stringify({ participantId: "P001", selector: plan.selector, sourceText: plannerRecipeTransportText(receipt) }) });
      assert.equal(result.status, 0, result.stderr);
      assertMasterPlanParity(plan, JSON.parse(result.stdout));
    }
    console.log(language, variantId, plan.steps.map(s => s.kind).join(" "));
  }
}
const state = vlc.runnerMasterFeedbackState(receipt.recipe.segments.P5, 0.8, -0.5);
assert.equal(state.gridColor, "#edfafa");
assert.equal(state.colorMappingEnabled, false);
assert.equal(state.amplitude, 0.7);
assert.equal(state.saturation, 0.4);
assert.equal(state.edgeSmoothness, 0.3);
assert.equal(state.tileCount, 31);
assert.equal(state.tileRows, 15);
const bad = JSON.parse(bytes);
bad.policy.samplingFrequencyHz++;
const future = JSON.parse(bytes);
future.policy.unrecognizedRequirement = true;
future.integrity.definitionSha256 = await canonicalSha256(future, { omitRootKeys: ["integrity"] });
for (const [reader, parsed] of [[vlc, receipt], [other, reference]]) {
  await assert.rejects(reader.readRunnerRecipe(Buffer.from(JSON.stringify(bad)), forms));
  await assert.rejects(reader.readRunnerRecipe(Buffer.from(JSON.stringify(future)), forms));
  await assert.rejects(reader.readRunnerRecipe(bytes, forms.slice(1)));
  await assert.rejects(reader.resolveRunnerSelection(parsed, "P001", ["both"], "variant-3"));
  await assert.rejects(reader.resolveRunnerSelection(parsed, "P001", ["both", "en"], "absent"));
}
assert.deepEqual((await other.readRunnerRecipe(old)).recipe, (await vlc.readRunnerRecipe(old)).recipe);
console.log("Verified Ledger recipe", receipt.canonicalSourceByteSha256);
