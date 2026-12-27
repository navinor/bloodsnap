const assert = require("node:assert/strict");
const test = require("node:test");

const reporter = require("./perf-report.cjs");

function sampleWindowsReport(overrides = {}) {
  const baseMetrics = [
    { id: "win-bloodsnap-bytes", group: "sizes", label: "bloodsnap.exe size", unit: "bytes", observed: 668160, ceiling: 800000, kind: "deterministic" },
    { id: "win-bsnap-bytes", group: "sizes", label: "bsnap.exe size", unit: "bytes", observed: 457216, ceiling: 600000, kind: "deterministic" },
    { id: "win-setup-bytes", group: "sizes", label: "Windows installer size", unit: "bytes", observed: 2689556, ceiling: 3500000, kind: "deterministic" },
    { id: "win-zip-bytes", group: "sizes", label: "Windows zip size", unit: "bytes", observed: 628773, ceiling: 800000, kind: "deterministic" },
    { id: "edit-pointer-move-paints", group: "counters", label: "Edit pointer-move repaints (24 moves)", unit: "count", observed: 0, ceiling: 0, kind: "deterministic" },
    { id: "x11-paused-snapshots", group: "counters", label: "Paused X11 snapshots (20 ticks)", unit: "count", observed: 0, ceiling: 0, kind: "deterministic" },
    { id: "win-idle-ram-kb", group: "runtime", label: "Windows idle RAM (7s working set)", unit: "kb", observed: 140, ceiling: 2048, kind: "timed" },
    { id: "win-bsnap-shot-full-ms", group: "runtime", label: "bsnap shot full screen (Windows)", unit: "ms", observed: 92, ceiling: 500, kind: "timed" },
    { id: "win-bsnap-shot-region-ms", group: "runtime", label: "bsnap shot 400x300 region (Windows)", unit: "ms", observed: 71, ceiling: 500, kind: "timed" },
  ];
  for (const m of baseMetrics) {
    if (overrides[m.id] !== undefined) m.observed = overrides[m.id];
  }
  return { schemaVersion: 1, platform: "windows", metrics: baseMetrics };
}

function sampleLinuxReport(overrides = {}) {
  const baseMetrics = [
    { id: "linux-bloodsnap-bytes", group: "sizes", label: "Linux bloodsnap binary size", unit: "bytes", observed: 1164976, ceiling: 1400000, kind: "deterministic" },
    { id: "linux-bsnap-bytes", group: "sizes", label: "Linux bsnap binary size", unit: "bytes", observed: 985992, ceiling: 1200000, kind: "deterministic" },
    { id: "linux-deb-bytes", group: "sizes", label: "Linux .deb package size", unit: "bytes", observed: 683414, ceiling: 1000000, kind: "deterministic" },
    { id: "edit-pointer-move-paints", group: "counters", label: "Edit pointer-move repaints (24 moves)", unit: "count", observed: 0, ceiling: 0, kind: "deterministic" },
    { id: "x11-paused-snapshots", group: "counters", label: "Paused X11 snapshots (20 ticks)", unit: "count", observed: 0, ceiling: 0, kind: "deterministic" },
    { id: "trim-backdrop-draws", group: "counters", label: "Trim frame image draws (Linux)", unit: "count", observed: 1, ceiling: 1, kind: "deterministic" },
    { id: "edit-opaque-image-draws", group: "counters", label: "Edit opaque image draws (Linux)", unit: "count", observed: 1, ceiling: 1, kind: "deterministic" },
    { id: "edit-opaque-dim-pixels", group: "counters", label: "Edit 4K dim pixels (half-screen shot)", unit: "count", observed: 6220800, ceiling: 6220800, kind: "deterministic" },
    { id: "mp4-crop-decode-bytes", group: "counters", label: "MP4 640x360 crop decode bytes/frame", unit: "bytes", observed: 921600, ceiling: 1000000, kind: "deterministic" },
    { id: "linux-edit-4k-paint-us", group: "runtime", label: "Linux 4K Edit paint (Cairo median)", unit: "us", observed: 3191, ceiling: 50000, kind: "timed" },
    { id: "linux-trim-4k-paint-us", group: "runtime", label: "Linux 4K to 1080p Trim paint (Cairo median)", unit: "us", observed: 2374, ceiling: 50000, kind: "timed" },
    { id: "linux-mp4-crop-export-ms", group: "runtime", label: "Linux 30f 1080p to 640x360 MP4 export", unit: "ms", observed: 271, ceiling: 5000, kind: "timed" },
  ];
  for (const m of baseMetrics) {
    if (overrides[m.id] !== undefined) m.observed = overrides[m.id];
  }
  return { schemaVersion: 1, platform: "linux", metrics: baseMetrics };
}

test("validateReport accepts canonical Windows and Linux reports", () => {
  assert.doesNotThrow(() => reporter.validateReport(sampleWindowsReport(), "windows"));
  assert.doesNotThrow(() => reporter.validateReport(sampleLinuxReport(), "linux"));
});

test("validateReport rejects missing required metrics and unsafe labels", () => {
  const missing = sampleWindowsReport();
  missing.metrics.pop();
  assert.throws(() => reporter.validateReport(missing, "windows"), /Missing required windows metric/);

  const injected = sampleWindowsReport();
  injected.metrics[0].label = "@everyone [click](https://evil.example)";
  assert.throws(() => reporter.validateReport(injected, "windows"), /label is invalid/);

  const wrongPlatform = sampleWindowsReport();
  assert.throws(() => reporter.validateReport(wrongPlatform, "linux"), /Expected platform linux/);
});

test("evaluateMetric returns ✅ / 〜 / ❌ icons", () => {
  const sizeBase = { group: "sizes", observed: 650000, ceiling: 800000, kind: "deterministic", unit: "bytes" };
  assert.equal(reporter.evaluateMetric({ ...sizeBase, observed: 655000 }, sizeBase).icon, "〜");
  assert.equal(reporter.evaluateMetric({ ...sizeBase, observed: 680000 }, sizeBase).icon, "❌");
  assert.equal(reporter.evaluateMetric({ ...sizeBase, observed: 850000 }, sizeBase).reason, "over budget");

  const timedBase = { group: "runtime", observed: 40, ceiling: 500, kind: "timed", unit: "ms" };
  assert.equal(reporter.evaluateMetric({ ...timedBase, observed: 44 }, timedBase).icon, "〜");
  assert.equal(reporter.evaluateMetric({ ...timedBase, observed: 60 }, timedBase).icon, "❌");
  assert.equal(reporter.evaluateMetric({ ...timedBase, observed: 28 }, timedBase).icon, "✅");
});

test("renderReport puts key metrics and regressions up front and collapses secondary metrics", () => {
  const sha = "1234567890abcdef";
  const body = reporter.renderReport({
    prSha: sha,
    suites: {
      windows: { pr: sampleWindowsReport({ "win-bloodsnap-bytes": 700000 }), baseline: sampleWindowsReport(), baselineSha: "aaaaaaa1111111", matchesBase: true },
      linux: { pr: sampleLinuxReport({ "linux-edit-4k-paint-us": 2000, "trim-backdrop-draws": 2 }), baseline: sampleLinuxReport(), baselineSha: "aaaaaaa1111111", matchesBase: true },
    },
  });

  const detailsIdx = body.indexOf("<details>");
  assert.ok(detailsIdx > 0);
  const top = body.slice(0, detailsIdx);
  const collapsed = body.slice(detailsIdx);

  assert.match(top, /### ❌ Performance Report \(vs `aaaaaaa`\)/);
  assert.match(top, /\| Windows bloodsnap\.exe \| 652\.5 KB \| 683\.6 KB \| \+31\.1 KB \(\+4\.8%\) \| ❌ \|/);
  assert.match(top, /\| Linux 4K Edit paint \| 3\.19 ms \| 2\.00 ms \| -1\.19 ms \(-37\.3%\) \| ✅ \|/);
  // Regressed secondary metric is promoted above <details>.
  assert.match(top, /\| Trim backdrop draws \| 1 \| 2 \| \+1 \(\+100\.0%\) \| ❌ over budget \|/);
  assert.match(collapsed, /Windows installer/);

  const parsed = reporter.parseCoverage(body, sha);
  assert.deepEqual(parsed, { windows: true, linux: true });
  assert.equal(reporter.shouldPreserveExisting({ windows: true, linux: false }, parsed, "success"), true);
});

test("committed v1.1.0 seed baselines render concise improvements cleanly", () => {
  const winSeed = reporter.readSeedBaseline("windows");
  const linuxSeed = reporter.readSeedBaseline("linux");
  assert.ok(winSeed && linuxSeed);

  const body = reporter.renderReport({
    prSha: "abcdef1234567890",
    suites: {
      windows: { pr: sampleWindowsReport(), baseline: winSeed, baselineLabel: "v1.1.0", matchesBase: false },
      linux: { pr: sampleLinuxReport(), baseline: linuxSeed, baselineLabel: "v1.1.0", matchesBase: false },
    },
  });

  assert.match(body, /### ✅ Performance Report \(vs `v1\.1\.0`\)/);
  assert.match(body, /\| Edit pointer repaints \| 24 \| 0 \| -24 \(-100\.0%\) \| ✅ \|/);
  assert.match(body, /\| MP4 crop decode\/frame \| 7\.91 MB \| 900\.0 KB \| -7\.03 MB \(-88\.9%\) \| ✅ \|/);
  assert.match(body, /<details>/);
});
