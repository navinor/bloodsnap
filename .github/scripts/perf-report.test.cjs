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
    { id: "win-warm-capture-us", group: "runtime", label: "Windows warm capture (D3D frame grab)", unit: "us", observed: 5989, ceiling: 50000, kind: "timed" },
    { id: "win-bsnap-shot-full-ms", group: "runtime", label: "bsnap shot full screen (Windows)", unit: "ms", observed: 92, ceiling: 500, kind: "timed" },
    { id: "win-bsnap-shot-region-ms", group: "runtime", label: "bsnap shot 400x300 region (Windows)", unit: "ms", observed: 71, ceiling: 500, kind: "timed" },
    { id: "win-idle-cpu-pct10", group: "runtime", label: "Windows idle CPU (5s average)", unit: "pct10", observed: 0, ceiling: 20, kind: "timed" },
    { id: "win-capture-peak-ram-kb", group: "runtime", label: "bsnap shot peak RAM (Windows)", unit: "kb", observed: 48200, ceiling: 262144, kind: "timed" },
    { id: "win-edit-paint-us", group: "runtime", label: "Windows 1080p edit frame (median)", unit: "us", observed: 21400, ceiling: 100000, kind: "timed" },
    { id: "win-edit-paint-p95-us", group: "runtime", label: "Windows 1080p edit frame (p95)", unit: "us", observed: 26800, ceiling: 200000, kind: "timed" },
    { id: "win-edit-ram-peak-kb", group: "runtime", label: "Windows edit peak RAM", unit: "kb", observed: 96400, ceiling: 262144, kind: "timed" },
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
    { id: "linux-idle-ram-kb", group: "runtime", label: "Linux idle RAM (3s VmRSS)", unit: "kb", observed: 12400, ceiling: 65536, kind: "timed" },
    { id: "linux-warm-capture-us", group: "runtime", label: "Linux warm capture (X11 frame grab)", unit: "us", observed: 2100, ceiling: 50000, kind: "timed" },
    { id: "linux-bsnap-shot-full-ms", group: "runtime", label: "bsnap shot full screen (Linux)", unit: "ms", observed: 48, ceiling: 500, kind: "timed" },
    { id: "linux-bsnap-shot-region-ms", group: "runtime", label: "bsnap shot 400x300 region (Linux)", unit: "ms", observed: 24, ceiling: 500, kind: "timed" },
    { id: "linux-idle-cpu-pct10", group: "runtime", label: "Linux idle CPU (3s average)", unit: "pct10", observed: 3, ceiling: 20, kind: "timed" },
    { id: "linux-capture-peak-ram-kb", group: "runtime", label: "bsnap shot peak RAM (Linux)", unit: "kb", observed: 41200, ceiling: 262144, kind: "timed" },
    { id: "linux-record-cpu-pct10", group: "runtime", label: "bsnap record CPU with ffmpeg (Linux 3s)", unit: "pct10", observed: 864, ceiling: 4000, kind: "timed" },
    { id: "linux-record-peak-ram-kb", group: "runtime", label: "bsnap record peak RAM with ffmpeg (Linux)", unit: "kb", observed: 312000, ceiling: 1048576, kind: "timed" },
    { id: "linux-edit-4k-paint-p95-us", group: "runtime", label: "Linux 4K edit frame (Cairo p95)", unit: "us", observed: 12100, ceiling: 200000, kind: "timed" },
    { id: "linux-edit-ram-peak-kb", group: "runtime", label: "Linux 4K edit peak RAM", unit: "kb", observed: 101400, ceiling: 262144, kind: "timed" },
    { id: "linux-edit-4k-paint-us", group: "runtime", label: "Linux 4K edit frame (Cairo median)", unit: "us", observed: 9800, ceiling: 100000, kind: "timed" },
    { id: "linux-trim-4k-paint-us", group: "runtime", label: "Linux 4K to 1080p Trim paint (Cairo median)", unit: "us", observed: 2374, ceiling: 50000, kind: "timed" },
    { id: "linux-mp4-crop-export-ms", group: "runtime", label: "Linux 30f 1080p to 640x360 MP4 export", unit: "ms", observed: 271, ceiling: 5000, kind: "timed" },
  ];
  for (const m of baseMetrics) {
    if (overrides[m.id] !== undefined) m.observed = overrides[m.id];
  }
  return { schemaVersion: 1, platform: "linux", metrics: baseMetrics };
}

function sampleMacosReport(overrides = {}) {
  const baseMetrics = [
    { id: "macos-bloodsnap-bytes", group: "sizes", label: "macOS bloodsnap binary size", unit: "bytes", observed: 717984, ceiling: 950000, kind: "deterministic" },
    { id: "macos-bsnap-bytes", group: "sizes", label: "macOS bsnap binary size", unit: "bytes", observed: 580160, ceiling: 800000, kind: "deterministic" },
    { id: "macos-zip-bytes", group: "sizes", label: "macOS zip size", unit: "bytes", observed: 704040, ceiling: 950000, kind: "deterministic" },
    { id: "edit-pointer-move-paints", group: "counters", label: "Edit pointer-move repaints (24 moves)", unit: "count", observed: 0, ceiling: 0, kind: "deterministic" },
    { id: "x11-paused-snapshots", group: "counters", label: "Paused X11 snapshots (20 ticks)", unit: "count", observed: 0, ceiling: 0, kind: "deterministic" },
    { id: "macos-idle-ram-kb", group: "runtime", label: "macOS idle RAM (3s footprint)", unit: "kb", observed: 18432, ceiling: 65536, kind: "timed" },
    { id: "macos-warm-capture-us", group: "runtime", label: "macOS warm capture (ScreenCaptureKit)", unit: "us", observed: 14200, ceiling: 100000, kind: "timed" },
    { id: "macos-bsnap-shot-full-ms", group: "runtime", label: "bsnap shot full screen (macOS)", unit: "ms", observed: 140, ceiling: 1000, kind: "timed" },
    { id: "macos-bsnap-shot-region-ms", group: "runtime", label: "bsnap shot 400x300 region (macOS)", unit: "ms", observed: 120, ceiling: 1000, kind: "timed" },
    { id: "macos-idle-cpu-pct10", group: "runtime", label: "macOS idle CPU (3s average)", unit: "pct10", observed: 3, ceiling: 20, kind: "timed" },
    { id: "macos-capture-peak-ram-kb", group: "runtime", label: "bsnap shot peak RAM (macOS)", unit: "kb", observed: 52300, ceiling: 262144, kind: "timed" },
    { id: "macos-record-cpu-pct10", group: "runtime", label: "bsnap record CPU (macOS 3s)", unit: "pct10", observed: 182, ceiling: 3000, kind: "timed" },
    { id: "macos-record-peak-ram-kb", group: "runtime", label: "bsnap record peak RAM (macOS)", unit: "kb", observed: 88400, ceiling: 524288, kind: "timed" },
    { id: "macos-edit-paint-us", group: "runtime", label: "macOS 1080p edit frame (median)", unit: "us", observed: 11200, ceiling: 100000, kind: "timed" },
    { id: "macos-edit-paint-p95-us", group: "runtime", label: "macOS 1080p edit frame (p95)", unit: "us", observed: 14900, ceiling: 200000, kind: "timed" },
    { id: "macos-edit-ram-peak-kb", group: "runtime", label: "macOS edit peak RAM", unit: "kb", observed: 92100, ceiling: 262144, kind: "timed" },
  ];
  for (const m of baseMetrics) {
    if (overrides[m.id] !== undefined) m.observed = overrides[m.id];
  }
  return { schemaVersion: 1, platform: "macos", metrics: baseMetrics };
}

test("validateReport accepts canonical Windows, Linux, and macOS reports", () => {
  assert.doesNotThrow(() => reporter.validateReport(sampleWindowsReport(), "windows"));
  assert.doesNotThrow(() => reporter.validateReport(sampleLinuxReport(), "linux"));
  assert.doesNotThrow(() => reporter.validateReport(sampleMacosReport(), "macos"));
});

test("validateReport rejects missing required metrics and unsafe labels", () => {
  const missing = sampleMacosReport();
  missing.metrics.pop();
  assert.throws(() => reporter.validateReport(missing, "macos"), /Missing required macos metric/);

  const injected = sampleWindowsReport();
  injected.metrics[0].label = "@everyone [click](https://evil.example)";
  assert.throws(() => reporter.validateReport(injected, "windows"), /label is invalid/);
});

test("evaluateMetric returns ✅ / 〜 / ⚠️ / ❌ icons", () => {
  const sizeBase = { group: "sizes", observed: 650000, ceiling: 800000, kind: "deterministic", unit: "bytes" };
  assert.equal(reporter.evaluateMetric({ ...sizeBase, observed: 655000 }, sizeBase).icon, "〜");
  assert.equal(reporter.evaluateMetric({ ...sizeBase, observed: 740000 }, sizeBase).icon, "〜");
  assert.equal(reporter.evaluateMetric({ ...sizeBase, observed: 760000 }, sizeBase).icon, "❌");
  assert.equal(reporter.evaluateMetric({ ...sizeBase, observed: 630000 }, sizeBase).icon, "✅");
  const smallBase = { ...sizeBase, observed: 200000 };
  assert.equal(reporter.evaluateMetric({ ...smallBase, observed: 260000 }, smallBase).icon, "〜");
  assert.equal(reporter.evaluateMetric({ ...sizeBase, observed: 850000 }, sizeBase).reason, "over budget");

  const timedBase = { group: "runtime", observed: 40, ceiling: 500, kind: "timed", unit: "ms" };
  assert.equal(reporter.evaluateMetric({ ...timedBase, observed: 44 }, timedBase).icon, "〜");
  assert.equal(reporter.evaluateMetric({ ...timedBase, observed: 60 }, timedBase).icon, "〜");
  assert.equal(reporter.evaluateMetric({ ...timedBase, observed: 80 }, timedBase).icon, "⚠️");
  assert.equal(reporter.evaluateMetric({ ...timedBase, observed: 20 }, timedBase).icon, "✅");
  assert.equal(reporter.evaluateMetric({ ...timedBase, observed: 28 }, timedBase).icon, "〜");
  assert.equal(reporter.evaluateMetric({ ...timedBase, observed: 501 }, timedBase).reason, "over budget");

  const idleRamBase = { group: "runtime", observed: 152, ceiling: 2048, kind: "timed", unit: "kb" };
  assert.equal(reporter.evaluateMetric({ ...idleRamBase, observed: 332 }, idleRamBase).icon, "〜");
  assert.equal(reporter.evaluateMetric({ ...idleRamBase, observed: 2049 }, idleRamBase).reason, "over budget");

  const peakRamBase = { group: "runtime", observed: 50000, ceiling: 262144, kind: "timed", unit: "kb" };
  assert.equal(reporter.evaluateMetric({ ...peakRamBase, observed: 54000 }, peakRamBase).icon, "〜");
  assert.equal(reporter.evaluateMetric({ ...peakRamBase, observed: 55500 }, peakRamBase).icon, "❌");
  assert.equal(reporter.evaluateMetric({ ...peakRamBase, observed: 44500 }, peakRamBase).icon, "✅");
});

test("CPU metrics show percent, points and a one point noise floor", () => {
  const idle = { group: "runtime", observed: 0, ceiling: 20, kind: "timed", unit: "pct10" };
  assert.equal(reporter.formatValue(12, "pct10"), "1.2%");
  assert.equal(reporter.formatDelta(12, 8, "pct10"), "+0.4 pts (+50.0%)");
  assert.equal(reporter.formatDelta(12, 0, "pct10"), "+1.2 pts");
  assert.equal(reporter.evaluateMetric({ ...idle, observed: 9 }, idle).icon, "〜");
  assert.equal(reporter.evaluateMetric({ ...idle, observed: 10 }, idle).icon, "⚠️");
  assert.equal(reporter.evaluateMetric({ ...idle, observed: 21 }, idle).reason, "over budget");
});

test("timings that double stay advisory, promote out of details, and keep a 〜 headline", () => {
  const body = reporter.renderReport({
    prSha: "abcdef1234567890",
    suites: {
      macos: {
        pr: sampleMacosReport({ "macos-warm-capture-us": 30000, "macos-bsnap-shot-region-ms": 250 }),
        baseline: sampleMacosReport(),
        baselineSha: "aaaaaaa1111111",
        matchesBase: true,
      },
    },
  });
  const top = body.slice(0, body.indexOf("<details>"));
  assert.match(top, /### 〜 Performance Report/);
  assert.match(top, /no regressions · ⚠️ 2 timings doubled, rerun to confirm · no data yet: Windows, Linux/);
  assert.match(top, /\| macOS warm capture \| 14\.20 ms \| 30\.00 ms \| \+15\.80 ms \(\+111\.3%\) \| ⚠️ \|/);
  assert.match(top, /\| \*\*Other timings \(advisory\)\*\* \|/);
  assert.match(top, /\| macOS bsnap region \| 120 ms \| 250 ms \| \+130 ms \(\+108\.3%\) \| ⚠️ \|/);
});

test("findBaselineRun prefers a failed exact-SHA run with an artifact and falls back when missing", async () => {
  const makeGithub = (withArtifact) => ({
    rest: {
      actions: {
        listRepoWorkflows: async () => ({ data: { workflows: [{ id: 9, name: "macOS" }] } }),
        listWorkflowRuns: async () => ({
          data: {
            workflow_runs: [
              { id: 200, head_sha: "newer000", conclusion: "success" },
              { id: 100, head_sha: "exact111", conclusion: "failure" },
            ],
          },
        }),
        listWorkflowRunArtifacts: async ({ run_id }) => ({
          data: { artifacts: withArtifact.includes(run_id) ? [{ name: "perf-macos", expired: false }] : [] },
        }),
      },
    },
  });
  assert.deepEqual(
    await reporter.findBaselineRun(makeGithub([100, 200]), "o", "r", "macOS", "master", "exact111", "perf-macos"),
    { runId: 100, sha: "exact111", matchesBase: true }
  );
  assert.deepEqual(
    await reporter.findBaselineRun(makeGithub([200]), "o", "r", "macOS", "master", "exact111", "perf-macos"),
    { runId: 200, sha: "newer000", matchesBase: false }
  );
});

test("a baseline from before a metric existed is accepted and shows a dash", () => {
  const old = sampleLinuxReport();
  old.metrics = old.metrics.filter((m) => !/cpu|peak|p95/.test(m.id));
  assert.throws(() => reporter.validateReport(old, "linux"), /Missing required linux metric/);
  assert.doesNotThrow(() => reporter.validateReport(old, "linux", { isBaseline: true }));

  const body = reporter.renderReport({
    prSha: "abcdef1234567890",
    suites: { linux: { pr: sampleLinuxReport(), baseline: old, baselineSha: "aaaaaaa1111111", matchesBase: true } },
  });
  assert.match(body, /\| Linux recording CPU \| - \| 86\.4% \| - \| 〜 \|/);
  assert.match(body, /\| Linux 4K edit frame \(p95 spike\) \| - \| 12\.10 ms \| - \| 〜 \|/);
  assert.match(body, /no regressions/);
});

test("a macOS report without recording metrics is valid", () => {
  const report = sampleMacosReport();
  report.metrics = report.metrics.filter((m) => !m.id.startsWith("macos-record-"));
  assert.doesNotThrow(() => reporter.validateReport(report, "macos"));
});

test("renderReport groups metrics across Windows, Linux, and macOS and promotes regressions", () => {
  const sha = "1234567890abcdef";
  const body = reporter.renderReport({
    prSha: sha,
    suites: {
      windows: { pr: sampleWindowsReport({ "win-warm-capture-us": 4000 }), baseline: sampleWindowsReport(), baselineSha: "aaaaaaa1111111", matchesBase: true },
      linux: { pr: sampleLinuxReport({ "trim-backdrop-draws": 2 }), baseline: sampleLinuxReport(), baselineSha: "aaaaaaa1111111", matchesBase: true },
      macos: { pr: sampleMacosReport(), baseline: sampleMacosReport(), baselineSha: "aaaaaaa1111111", matchesBase: true },
    },
  });

  const detailsIdx = body.indexOf("<details>");
  assert.ok(detailsIdx > 0);
  const top = body.slice(0, detailsIdx);
  const collapsed = body.slice(detailsIdx);

  const order = ["Capture latency", "Idle CPU & RAM", "Capture & recording CPU / peak RAM", "Editing processing & spikes", "Other regressions"].map((t) => top.indexOf(`| **${t}** |`));
  assert.ok(order[0] > 0 && order.every((at, i) => i === 0 || at > order[i - 1]), order.join());

  // Warm capture groups Windows -> Linux -> macOS in order.
  const winIdx = top.indexOf("Windows warm capture");
  const linIdx = top.indexOf("Linux warm capture");
  const macIdx = top.indexOf("macOS warm capture");
  assert.ok(winIdx > 0 && linIdx > winIdx && macIdx > linIdx);
  assert.match(top, /\| Windows warm capture \| 5\.99 ms \| 4\.00 ms \| -1\.99 ms \(-33\.2%\) \| 〜 \|/);
  assert.match(top, /\| Trim backdrop draws \| 1 \| 2 \| \+1 \(\+100\.0%\) \| ❌ over budget \|/);
  assert.match(top, /Linux 4K edit frame \(p95 spike\)/);
  assert.match(top, /Edit pointer repaints/);
  assert.doesNotMatch(top, /bloodsnap\.exe|installer|zip|\.deb/);
  assert.match(collapsed, /Windows bloodsnap\.exe/);

  const parsed = reporter.parseCoverage(body, sha);
  assert.deepEqual(parsed, { windows: true, linux: true, macos: true });
  assert.equal(reporter.shouldPreserveExisting({ windows: true, linux: true, macos: false }, parsed, "success"), true);
});

test("committed v1.1.0 seed baselines validate across all three platforms", () => {
  const winSeed = reporter.readSeedBaseline("windows");
  const linuxSeed = reporter.readSeedBaseline("linux");
  const macosSeed = reporter.readSeedBaseline("macos");
  assert.ok(winSeed && linuxSeed && macosSeed);

  const body = reporter.renderReport({
    prSha: "abcdef1234567890",
    suites: {
      windows: { pr: sampleWindowsReport(), baseline: winSeed, baselineLabel: "v1.1.0", matchesBase: false },
      linux: { pr: sampleLinuxReport(), baseline: linuxSeed, baselineLabel: "v1.1.0", matchesBase: false },
      macos: { pr: sampleMacosReport(), baseline: macosSeed, baselineLabel: "v1.1.0", matchesBase: false },
    },
  });

  assert.match(body, /### ✅ Performance Report \(vs `v1\.1\.0`\)/);
  assert.match(body, /\| macOS bloodsnap \| 701\.2 KB \| 701\.2 KB \| 0 \| 927\.7 KB \| 〜 \|/);
  assert.match(body, /shared, software-rendered GitHub CI VMs/);
});

test("Other metrics & budgets groups metrics by type across OSes and keeps unknown metrics under Other", () => {
  const winPr = sampleWindowsReport({ "win-bloodsnap-bytes": 900000 });
  const linPr = sampleLinuxReport();
  const macPr = sampleMacosReport({ "macos-bloodsnap-bytes": 960000 });
  macPr.metrics.push({
    id: "macos-custom-metric",
    group: "runtime",
    label: "macOS custom probe",
    unit: "ms",
    observed: 12,
    ceiling: 100,
    kind: "timed",
  });

  const body = reporter.renderReport({
    prSha: "1234567890abcdef",
    suites: {
      windows: { pr: winPr, baseline: sampleWindowsReport(), baselineSha: "aaaaaaa1111111", matchesBase: true },
      linux: { pr: linPr, baseline: sampleLinuxReport(), baselineSha: "aaaaaaa1111111", matchesBase: true },
      macos: { pr: macPr, baseline: sampleMacosReport(), baselineSha: "aaaaaaa1111111", matchesBase: true },
    },
  });

  const detailsIdx = body.indexOf("<details>");
  const top = body.slice(0, detailsIdx);
  const collapsed = body.slice(detailsIdx);

  // Promoted regressions follow the same type order (Windows then macOS bloodsnap).
  const winReg = top.indexOf("Windows bloodsnap.exe");
  const macReg = top.indexOf("macOS bloodsnap");
  assert.ok(winReg > 0 && macReg > winReg);

  // Collapsed table groups by section, and groups OS variants within each type.
  const sections = ["Binary & package sizes", "Region capture & export timings", "Work counters", "Other"].map((t) =>
    collapsed.indexOf(`| **${t}** | | | | | |`)
  );
  assert.ok(sections[0] > 0 && sections.every((at, i) => i === 0 || at > sections[i - 1]), sections.join());

  const sizeOrder = [
    "Linux bloodsnap",
    "Windows bsnap.exe",
    "Linux bsnap",
    "macOS bsnap",
    "Windows zip",
    "macOS zip",
    "Linux .deb",
    "Windows installer",
  ].map((name) => collapsed.indexOf(`| ${name} |`));
  assert.ok(sizeOrder[0] > sections[0] && sizeOrder.every((at, i) => i === 0 || at > sizeOrder[i - 1]), sizeOrder.join());

  const regionOrder = ["Windows bsnap region", "Linux bsnap region", "macOS bsnap region", "Linux Trim paint", "Linux cropped MP4 export"].map(
    (name) => collapsed.indexOf(`| ${name} |`)
  );
  assert.ok(regionOrder[0] > sections[1] && regionOrder.every((at, i) => i === 0 || at > regionOrder[i - 1]), regionOrder.join());

  assert.ok(collapsed.indexOf("| macOS custom probe |") > sections[3]);
});


test("a second measurement turns a doubled timing into a check or a cross", () => {
  const pr = sampleMacosReport({ "macos-warm-capture-us": 30000, "macos-bsnap-shot-region-ms": 250 });
  const again = sampleMacosReport({ "macos-warm-capture-us": 15000, "macos-bsnap-shot-region-ms": 260 });
  again.metrics = again.metrics.filter((m) => ["macos-warm-capture-us", "macos-bsnap-shot-region-ms"].includes(m.id));
  assert.deepEqual(reporter.doubled(pr, sampleMacosReport()), ["macos-warm-capture-us", "macos-bsnap-shot-region-ms"]);
  const body = reporter.renderReport({
    prSha: "abcdef1234567890",
    suites: { macos: { pr, again, baseline: sampleMacosReport(), baselineSha: "aaaaaaa1111111", matchesBase: true } },
  });
  assert.match(body, /### ❌ Performance Report/);
  assert.match(body, /· ❌ 1 regression · no data yet/);
  assert.match(body, /\| macOS warm capture \| 14\.20 ms \| 15\.00 ms \| .* \| ✅ on rerun \|/);
  assert.match(body, /\| macOS bsnap region \| 120 ms \| 260 ms \| .* \| ❌ twice \|/);
});
