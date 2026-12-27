const assert = require("node:assert/strict");
const test = require("node:test");

const reporter = require("./perf-report.cjs");

function sampleWindowsReport(overrides = {}) {
  const baseMetrics = [
    { id: "win-bloodsnap-bytes", group: "sizes", label: "bloodsnap.exe size", unit: "bytes", observed: 668160, ceiling: 800000, kind: "deterministic" },
    { id: "win-bsnap-bytes", group: "sizes", label: "bsnap.exe size", unit: "bytes", observed: 512000, ceiling: 800000, kind: "deterministic" },
    { id: "win-setup-bytes", group: "sizes", label: "Windows installer size", unit: "bytes", observed: 2820000, ceiling: 3500000, kind: "deterministic" },
    { id: "win-zip-bytes", group: "sizes", label: "Windows zip size", unit: "bytes", observed: 644000, ceiling: 800000, kind: "deterministic" },
    { id: "edit-pointer-move-paints", group: "counters", label: "Edit pointer-move repaints (24 moves)", unit: "count", observed: 0, ceiling: 0, kind: "deterministic" },
    { id: "x11-paused-snapshots", group: "counters", label: "Paused X11 snapshots (20 ticks)", unit: "count", observed: 0, ceiling: 0, kind: "deterministic" },
    { id: "win-idle-ram-kb", group: "runtime", label: "Windows idle RAM (7s working set)", unit: "kb", observed: 940, ceiling: 2048, kind: "timed" },
    { id: "win-bsnap-shot-full-ms", group: "runtime", label: "bsnap shot full screen (Windows)", unit: "ms", observed: 42, ceiling: 500, kind: "timed" },
    { id: "win-bsnap-shot-region-ms", group: "runtime", label: "bsnap shot 400x300 region (Windows)", unit: "ms", observed: 35, ceiling: 500, kind: "timed" },
  ];
  for (const m of baseMetrics) {
    if (overrides[m.id] !== undefined) m.observed = overrides[m.id];
  }
  return { schemaVersion: 1, platform: "windows", metrics: baseMetrics };
}

function sampleLinuxReport(overrides = {}) {
  const baseMetrics = [
    { id: "linux-bloodsnap-bytes", group: "sizes", label: "Linux bloodsnap binary size", unit: "bytes", observed: 720000, ceiling: 900000, kind: "deterministic" },
    { id: "linux-bsnap-bytes", group: "sizes", label: "Linux bsnap binary size", unit: "bytes", observed: 550000, ceiling: 900000, kind: "deterministic" },
    { id: "linux-deb-bytes", group: "sizes", label: "Linux .deb package size", unit: "bytes", observed: 700000, ceiling: 1200000, kind: "deterministic" },
    { id: "edit-pointer-move-paints", group: "counters", label: "Edit pointer-move repaints (24 moves)", unit: "count", observed: 0, ceiling: 0, kind: "deterministic" },
    { id: "x11-paused-snapshots", group: "counters", label: "Paused X11 snapshots (20 ticks)", unit: "count", observed: 0, ceiling: 0, kind: "deterministic" },
    { id: "trim-backdrop-draws", group: "counters", label: "Trim frame image draws (Linux)", unit: "count", observed: 1, ceiling: 1, kind: "deterministic" },
    { id: "edit-opaque-image-draws", group: "counters", label: "Edit opaque image draws (Linux)", unit: "count", observed: 1, ceiling: 1, kind: "deterministic" },
    { id: "edit-opaque-dim-pixels", group: "counters", label: "Edit 4K dim pixels (half-screen shot)", unit: "count", observed: 6220800, ceiling: 6220800, kind: "deterministic" },
    { id: "mp4-crop-decode-bytes", group: "counters", label: "MP4 640x360 crop decode bytes/frame", unit: "bytes", observed: 921600, ceiling: 1000000, kind: "deterministic" },
    { id: "linux-edit-4k-paint-us", group: "runtime", label: "Linux 4K Edit paint (Cairo median)", unit: "us", observed: 4900, ceiling: 50000, kind: "timed" },
    { id: "linux-trim-4k-paint-us", group: "runtime", label: "Linux 4K to 1080p Trim paint (Cairo median)", unit: "us", observed: 3400, ceiling: 50000, kind: "timed" },
    { id: "linux-mp4-crop-export-ms", group: "runtime", label: "Linux 30f 1080p to 640x360 MP4 export", unit: "ms", observed: 410, ceiling: 5000, kind: "timed" },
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

test("evaluateMetric distinguishes deterministic regressions from timed noise", () => {
  const byteBase = { observed: 650000, ceiling: 800000, kind: "deterministic", unit: "bytes" };
  assert.equal(reporter.evaluateMetric({ ...byteBase, observed: 651000 }, byteBase).text, "OK");
  assert.equal(reporter.evaluateMetric({ ...byteBase, observed: 670000 }, byteBase).text, "REGRESSION");
  assert.equal(reporter.evaluateMetric({ ...byteBase, observed: 850000 }, byteBase).text, "OVER BUDGET");

  const timedBase = { observed: 40, ceiling: 500, kind: "timed", unit: "ms" };
  assert.equal(reporter.evaluateMetric({ ...timedBase, observed: 44 }, timedBase).text, "OK");
  assert.equal(reporter.evaluateMetric({ ...timedBase, observed: 60 }, timedBase).text, "SLOWER");
  assert.equal(reporter.evaluateMetric({ ...timedBase, observed: 28 }, timedBase).text, "FASTER");
});

test("renderReport formats combined Windows and Linux tables and preserves coverage markers", () => {
  const sha = "1234567890abcdef";
  const body = reporter.renderReport({
    prSha: sha,
    suites: {
      windows: { pr: sampleWindowsReport({ "win-bloodsnap-bytes": 700000 }), baseline: sampleWindowsReport(), baselineSha: "aaaaaaa1111111", matchesBase: true },
      linux: { pr: sampleLinuxReport({ "linux-edit-4k-paint-us": 3200 }), baseline: sampleLinuxReport(), baselineSha: "bbbbbbb2222222", matchesBase: false },
    },
  });

  assert.match(body, /Regression detected \(1 over budget or deterministic regression\)/);
  assert.match(body, /Windows \(vs base `aaaaaaa`\)/);
  assert.match(body, /Linux \(vs latest master `bbbbbbb`/);
  assert.match(body, /\| `bloodsnap.exe size` \| 652\.5 KB \| 683\.6 KB \| \+31\.1 KB \(\+4\.8%\) \| 781\.3 KB \| REGRESSION \|/);
  assert.match(body, /\| `Linux 4K Edit paint \(Cairo median\)` \| 4\.90 ms \| 3\.20 ms \| -1\.70 ms \(-34\.7%\) \| 50\.00 ms \| FASTER \|/);

  const parsed = reporter.parseCoverage(body, sha);
  assert.deepEqual(parsed, { windows: true, linux: true });
  assert.equal(reporter.shouldPreserveExisting({ windows: true, linux: false }, parsed, "success"), true);
  assert.equal(reporter.shouldPreserveExisting({ windows: true, linux: true }, parsed, "success"), false);
});

test("committed v1.1.0 seed baselines validate and render improvements", () => {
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

  assert.match(body, /Windows \(vs `v1\.1\.0` seed baseline\)/);
  assert.match(body, /\| `Edit pointer-move repaints \(24 moves\)` \| 24 \| 0 \| -24 \(-100\.0%\) \| 0 \| IMPROVED \|/);
  assert.match(body, /\| `MP4 640x360 crop decode bytes\/frame` \| 7\.91 MB \| 900\.0 KB \| -7\.03 MB \(-88\.9%\) \| 976\.6 KB \| IMPROVED \|/);
});
