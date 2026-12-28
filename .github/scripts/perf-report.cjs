const fs = require("node:fs");
const path = require("node:path");

const COMMENT_MARKER = "<!-- bloodsnap-perf-report -->";
const MAX_COMMENT_CHARS = 60_000;
const MAX_METRIC_VALUE = 1_000_000_000;
const SEED_BASELINE_DIR = path.join(__dirname, "baseline-v1.1.0");
const SEED_BASELINE_LABEL = "v1.1.0";
const PLATFORMS = ["windows", "linux", "macos"];

const ICON = {
  improved: "✅",
  same: "〜",
  timing: "⚠️",
  regression: "❌",
};

const SUITES = {
  windows: {
    workflowName: "CI",
    artifactName: "perf-windows",
    fileName: "perf-windows.json",
    title: "Windows",
    requiredIds: [
      "win-bloodsnap-bytes",
      "win-bsnap-bytes",
      "win-setup-bytes",
      "win-zip-bytes",
      "edit-pointer-move-paints",
      "x11-paused-snapshots",
      "win-idle-cpu-pct10",
      "win-idle-ram-kb",
      "win-warm-capture-us",
      "win-bsnap-shot-full-ms",
      "win-bsnap-shot-region-ms",
      "win-capture-peak-ram-kb",
      "win-edit-paint-us",
      "win-edit-paint-p95-us",
      "win-edit-ram-peak-kb",
    ],
  },
  linux: {
    workflowName: "Linux",
    artifactName: "perf-linux",
    fileName: "perf-linux.json",
    title: "Linux",
    requiredIds: [
      "linux-bloodsnap-bytes",
      "linux-bsnap-bytes",
      "linux-deb-bytes",
      "edit-pointer-move-paints",
      "x11-paused-snapshots",
      "trim-backdrop-draws",
      "edit-opaque-image-draws",
      "edit-opaque-dim-pixels",
      "mp4-crop-decode-bytes",
      "linux-idle-cpu-pct10",
      "linux-idle-ram-kb",
      "linux-warm-capture-us",
      "linux-bsnap-shot-full-ms",
      "linux-bsnap-shot-region-ms",
      "linux-capture-peak-ram-kb",
      "linux-record-cpu-pct10",
      "linux-record-peak-ram-kb",
      "linux-edit-4k-paint-us",
      "linux-edit-4k-paint-p95-us",
      "linux-edit-ram-peak-kb",
      "linux-trim-4k-paint-us",
      "linux-mp4-crop-export-ms",
    ],
  },
  macos: {
    workflowName: "macOS",
    artifactName: "perf-macos",
    fileName: "perf-macos.json",
    title: "macOS",
    requiredIds: [
      "macos-bloodsnap-bytes",
      "macos-bsnap-bytes",
      "macos-zip-bytes",
      "edit-pointer-move-paints",
      "x11-paused-snapshots",
      "macos-idle-cpu-pct10",
      "macos-idle-ram-kb",
      "macos-warm-capture-us",
      "macos-bsnap-shot-full-ms",
      "macos-bsnap-shot-region-ms",
      "macos-capture-peak-ram-kb",
      "macos-edit-paint-us",
      "macos-edit-paint-p95-us",
      "macos-edit-ram-peak-kb",
    ],
  },
};

const KEY_SECTIONS = [
  {
    title: "Capture latency",
    ids: [
      "win-warm-capture-us", "linux-warm-capture-us", "macos-warm-capture-us",
      "win-bsnap-shot-full-ms", "linux-bsnap-shot-full-ms", "macos-bsnap-shot-full-ms",
    ],
  },
  {
    title: "Idle CPU & RAM",
    ids: [
      "win-idle-cpu-pct10", "linux-idle-cpu-pct10", "macos-idle-cpu-pct10",
      "win-idle-ram-kb", "linux-idle-ram-kb", "macos-idle-ram-kb",
    ],
  },
  {
    title: "Capture & recording CPU / peak RAM",
    ids: [
      "win-capture-peak-ram-kb", "linux-capture-peak-ram-kb", "macos-capture-peak-ram-kb",
      "linux-record-cpu-pct10", "macos-record-cpu-pct10",
      "linux-record-peak-ram-kb", "macos-record-peak-ram-kb",
    ],
  },
  {
    title: "Editing processing & spikes",
    ids: [
      "win-edit-paint-us", "linux-edit-4k-paint-us", "macos-edit-paint-us",
      "win-edit-paint-p95-us", "linux-edit-4k-paint-p95-us", "macos-edit-paint-p95-us",
      "win-edit-ram-peak-kb", "linux-edit-ram-peak-kb", "macos-edit-ram-peak-kb",
      "edit-pointer-move-paints",
    ],
  },
];

const OTHER_SECTIONS = [
  {
    title: "Binary & package sizes",
    ids: [
      "win-bloodsnap-bytes", "linux-bloodsnap-bytes", "macos-bloodsnap-bytes",
      "win-bsnap-bytes", "linux-bsnap-bytes", "macos-bsnap-bytes",
      "win-zip-bytes", "macos-zip-bytes", "linux-deb-bytes", "win-setup-bytes",
    ],
  },
  {
    title: "Region capture & export timings",
    ids: [
      "win-bsnap-shot-region-ms", "linux-bsnap-shot-region-ms", "macos-bsnap-shot-region-ms",
      "linux-trim-4k-paint-us", "linux-mp4-crop-export-ms",
    ],
  },
  {
    title: "Work counters",
    ids: [
      "x11-paused-snapshots",
      "trim-backdrop-draws",
      "edit-opaque-image-draws",
      "edit-opaque-dim-pixels",
      "mp4-crop-decode-bytes",
    ],
  },
];

const SHORT_LABELS = {
  "win-warm-capture-us": "Windows warm capture",
  "linux-warm-capture-us": "Linux warm capture",
  "macos-warm-capture-us": "macOS warm capture",
  "win-bsnap-shot-full-ms": "Windows bsnap shot",
  "linux-bsnap-shot-full-ms": "Linux bsnap shot",
  "macos-bsnap-shot-full-ms": "macOS bsnap shot",
  "win-bsnap-shot-region-ms": "Windows bsnap region",
  "linux-bsnap-shot-region-ms": "Linux bsnap region",
  "macos-bsnap-shot-region-ms": "macOS bsnap region",
  "win-idle-ram-kb": "Windows idle RAM",
  "linux-idle-ram-kb": "Linux idle RAM",
  "macos-idle-ram-kb": "macOS idle RAM",
  "win-idle-cpu-pct10": "Windows idle CPU",
  "linux-idle-cpu-pct10": "Linux idle CPU",
  "macos-idle-cpu-pct10": "macOS idle CPU",
  "win-capture-peak-ram-kb": "Windows capture peak RAM",
  "linux-capture-peak-ram-kb": "Linux capture peak RAM",
  "macos-capture-peak-ram-kb": "macOS capture peak RAM",
  "linux-record-cpu-pct10": "Linux recording CPU",
  "macos-record-cpu-pct10": "macOS recording CPU",
  "linux-record-peak-ram-kb": "Linux recording peak RAM",
  "macos-record-peak-ram-kb": "macOS recording peak RAM",
  "win-edit-paint-us": "Windows edit frame (median)",
  "linux-edit-4k-paint-us": "Linux 4K edit frame (median)",
  "macos-edit-paint-us": "macOS edit frame (median)",
  "win-edit-paint-p95-us": "Windows edit frame (p95 spike)",
  "linux-edit-4k-paint-p95-us": "Linux 4K edit frame (p95 spike)",
  "macos-edit-paint-p95-us": "macOS edit frame (p95 spike)",
  "win-edit-ram-peak-kb": "Windows edit peak RAM",
  "linux-edit-ram-peak-kb": "Linux 4K edit peak RAM",
  "macos-edit-ram-peak-kb": "macOS edit peak RAM",
  "win-bloodsnap-bytes": "Windows bloodsnap.exe",
  "linux-bloodsnap-bytes": "Linux bloodsnap",
  "macos-bloodsnap-bytes": "macOS bloodsnap",
  "win-bsnap-bytes": "Windows bsnap.exe",
  "linux-bsnap-bytes": "Linux bsnap",
  "macos-bsnap-bytes": "macOS bsnap",
  "win-setup-bytes": "Windows installer",
  "win-zip-bytes": "Windows zip",
  "linux-deb-bytes": "Linux .deb",
  "macos-zip-bytes": "macOS zip",
  "linux-trim-4k-paint-us": "Linux Trim paint",
  "linux-mp4-crop-export-ms": "Linux cropped MP4 export",
  "edit-pointer-move-paints": "Edit pointer repaints",
  "x11-paused-snapshots": "Paused X11 snapshots",
  "trim-backdrop-draws": "Trim backdrop draws",
  "edit-opaque-image-draws": "Edit image draws",
  "edit-opaque-dim-pixels": "Edit 4K dim pixels",
  "mp4-crop-decode-bytes": "MP4 crop decode/frame",
};

const ID_RE = /^[a-z0-9][a-z0-9-]{0,63}$/;
const LABEL_RE = /^[A-Za-z0-9][A-Za-z0-9 .,/()_-]{0,79}$/;
const VALID_GROUPS = new Set(["sizes", "counters", "runtime"]);
const VALID_UNITS = new Set(["bytes", "kb", "count", "us", "ms", "pct10"]);
const VALID_KINDS = new Set(["deterministic", "timed"]);

function coverageMarker(sha, coverage) {
  return `<!-- bloodsnap-perf-coverage:${sha}:${coverage.windows ? 1 : 0}${coverage.linux ? 1 : 0}${coverage.macos ? 1 : 0} -->`;
}

function parseCoverage(body, sha) {
  if (!body || !sha) return null;
  const escaped = sha.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  const match3 = new RegExp(`<!-- bloodsnap-perf-coverage:${escaped}:([01])([01])([01]) -->`).exec(body);
  if (match3) {
    return { windows: match3[1] === "1", linux: match3[2] === "1", macos: match3[3] === "1" };
  }
  const match2 = new RegExp(`<!-- bloodsnap-perf-coverage:${escaped}:([01])([01]) -->`).exec(body);
  if (match2) {
    return { windows: match2[1] === "1", linux: match2[2] === "1", macos: false };
  }
  return null;
}

function shouldPreserveExisting(incoming, existing, conclusion) {
  if (!existing) return false;
  const incomingCount = Number(incoming.windows) + Number(incoming.linux) + Number(incoming.macos);
  const existingCount = Number(existing.windows) + Number(existing.linux) + Number(existing.macos);
  if (incomingCount < existingCount) return true;
  const drops =
    (existing.windows && !incoming.windows) ||
    (existing.linux && !incoming.linux) ||
    (existing.macos && !incoming.macos);
  return drops && conclusion !== "success";
}

function assertExactKeys(obj, expected, label) {
  if (obj === null || typeof obj !== "object" || Array.isArray(obj)) {
    throw new Error(`${label} must be an object`);
  }
  const actual = Object.keys(obj).sort();
  const wanted = [...expected].sort();
  if (actual.length !== wanted.length || actual.some((k, i) => k !== wanted[i])) {
    throw new Error(`${label} has unexpected keys: ${actual.join(", ")}`);
  }
}

function assertSafeMetricInt(val, label) {
  if (!Number.isSafeInteger(val) || val < 0 || val > MAX_METRIC_VALUE) {
    throw new Error(`${label} must be an integer in 0..${MAX_METRIC_VALUE}`);
  }
}

function validateReport(raw, expectedPlatform, { isBaseline = false, isPartial = false } = {}) {
  assertExactKeys(raw, ["schemaVersion", "platform", "metrics"], "report");
  if (raw.schemaVersion !== 1) {
    throw new Error(`Unsupported schemaVersion: ${raw.schemaVersion}`);
  }
  if (raw.platform !== expectedPlatform) {
    throw new Error(`Expected platform ${expectedPlatform}, got ${raw.platform}`);
  }
  if (!Array.isArray(raw.metrics) || raw.metrics.length === 0 || raw.metrics.length > 50) {
    throw new Error("report.metrics must be a non-empty array of at most 50 entries");
  }

  const seen = new Set();
  const byId = new Map();
  for (let i = 0; i < raw.metrics.length; i++) {
    const m = raw.metrics[i];
    const tag = `metrics[${i}]`;
    assertExactKeys(m, ["id", "group", "label", "unit", "observed", "ceiling", "kind"], tag);
    if (typeof m.id !== "string" || !ID_RE.test(m.id)) {
      throw new Error(`${tag}.id is invalid`);
    }
    if (seen.has(m.id)) {
      throw new Error(`Duplicate metric id: ${m.id}`);
    }
    seen.add(m.id);
    if (!VALID_GROUPS.has(m.group)) throw new Error(`${tag}.group is invalid`);
    if (typeof m.label !== "string" || !LABEL_RE.test(m.label)) {
      throw new Error(`${tag}.label is invalid`);
    }
    if (!VALID_UNITS.has(m.unit)) throw new Error(`${tag}.unit is invalid`);
    if (!VALID_KINDS.has(m.kind)) throw new Error(`${tag}.kind is invalid`);
    if (!(isBaseline && m.observed === null)) {
      assertSafeMetricInt(m.observed, `${tag}.observed`);
    }
    if (m.ceiling !== null) {
      assertSafeMetricInt(m.ceiling, `${tag}.ceiling`);
    }
    byId.set(m.id, m);
  }

  for (const requiredId of SUITES[expectedPlatform].requiredIds) {
    if (!isBaseline && !isPartial && !byId.has(requiredId)) {
      throw new Error(`Missing required ${expectedPlatform} metric: ${requiredId}`);
    }
  }
  return raw;
}

function readReportFile(dir, platform, options = {}) {
  if (!dir) return null;
  const fullPath = path.join(dir, options.isPartial ? `again-${SUITES[platform].fileName}` : SUITES[platform].fileName);
  if (!fs.existsSync(fullPath)) return null;
  const parsed = JSON.parse(fs.readFileSync(fullPath, "utf8"));
  return validateReport(parsed, platform, options);
}

function readSeedBaseline(platform) {
  return readReportFile(SEED_BASELINE_DIR, platform, { isBaseline: true });
}

function formatValue(val, unit) {
  if (val === null || val === undefined) return "-";
  if (unit === "bytes") {
    if (val >= 1_048_576) return `${(val / 1_048_576).toFixed(2)} MB`;
    if (val >= 1024) return `${(val / 1024).toFixed(1)} KB`;
    return `${val} B`;
  }
  if (unit === "kb") {
    if (val >= 1024) return `${(val / 1024).toFixed(2)} MB`;
    return `${val} KB`;
  }
  if (unit === "us") {
    if (val >= 1000) return `${(val / 1000).toFixed(2)} ms`;
    return `${val} us`;
  }
  if (unit === "ms") return `${val} ms`;
  if (unit === "pct10") return `${(val / 10).toFixed(1)}%`;
  return val.toLocaleString("en-US");
}

function formatDelta(observed, baseline, unit) {
  if (baseline === null || baseline === undefined) return "-";
  const diff = observed - baseline;
  if (diff === 0) return "0";
  const sign = diff > 0 ? "+" : "-";
  const absFormatted = unit === "pct10" ? `${(Math.abs(diff) / 10).toFixed(1)} pts` : formatValue(Math.abs(diff), unit);
  if (baseline === 0) return `${sign}${absFormatted}`;
  const pct = (diff / baseline) * 100;
  const pctSign = pct > 0 ? "+" : "";
  return `${sign}${absFormatted} (${pctSign}${pct.toFixed(1)}%)`;
}

function evaluateMetric(prMetric, baseMetric) {
  const { observed, ceiling, kind, unit, group } = prMetric;
  if (ceiling !== null && observed > ceiling) {
    return { level: "regression", icon: ICON.regression, reason: "over budget" };
  }
  if (!baseMetric || baseMetric.observed === null || baseMetric.observed === undefined) {
    return { level: "same", icon: ICON.same, reason: "" };
  }
  const diff = observed - baseMetric.observed;
  const ratio = baseMetric.observed > 0 ? diff / baseMetric.observed : diff > 0 ? 1 : 0;

  if (kind === "deterministic") {
    if (unit === "count" && diff > 0) {
      return { level: "regression", icon: ICON.regression, reason: "" };
    }
    if (unit === "bytes") {
      const isSize = group === "sizes";
      if (diff > (isSize ? 65_536 : 4096) && ratio > (isSize ? 0.15 : 0.01)) {
        return { level: "regression", icon: ICON.regression, reason: "" };
      }
      if (diff < -(isSize ? 8192 : 4096) && ratio <= -(isSize ? 0.02 : 0.01)) {
        return { level: "improved", icon: ICON.improved, reason: "" };
      }
      return { level: "same", icon: ICON.same, reason: "" };
    }
    if (diff < 0) {
      return { level: "improved", icon: ICON.improved, reason: "" };
    }
    return { level: "same", icon: ICON.same, reason: "" };
  }

  if (unit === "kb") {
    if (diff >= 1024 && ratio > 0.1) {
      return { level: "regression", icon: ICON.regression, reason: "" };
    }
    if (diff <= -1024 && ratio < -0.1) {
      return { level: "improved", icon: ICON.improved, reason: "" };
    }
    return { level: "same", icon: ICON.same, reason: "" };
  }

  const base = baseMetric.observed;
  const minNoise = unit === "ms" ? 5 : unit === "us" ? 500 : 10;
  if (diff >= minNoise && observed >= 2 * base) {
    return { level: "timing", icon: ICON.timing, reason: "" };
  }
  if (diff <= -minNoise && observed * 2 <= base) {
    return { level: "improved", icon: ICON.improved, reason: "" };
  }
  return { level: "same", icon: ICON.same, reason: "" };
}

function doubled(pr, baseline) {
  const baseById = new Map(baseline.metrics.map((m) => [m.id, m]));
  return pr.metrics.filter((m) => evaluateMetric(m, baseById.get(m.id) || null).level === "timing").map((m) => m.id);
}

function judgeAgain(status) {
  return status.level === "timing" || status.level === "regression"
    ? { level: "regression", icon: ICON.regression, reason: "twice" }
    : { level: "cleared", icon: ICON.improved, reason: "on rerun" };
}

function shortSha(sha) {
  return sha ? sha.slice(0, 7) : "none";
}

function collectUnifiedRows(suites) {
  const byId = new Map();
  for (const platform of PLATFORMS) {
    const entry = suites[platform];
    if (!entry || !entry.pr) continue;
    const baseById = new Map((entry.baseline ? entry.baseline.metrics : []).map((m) => [m.id, m]));
    const againById = new Map((entry.again ? entry.again.metrics : []).map((m) => [m.id, m]));
    for (const first of entry.pr.metrics) {
      const base = baseById.get(first.id) || null;
      const baseObserved = base ? base.observed : null;
      let m = first;
      let status = evaluateMetric(m, base);
      if (status.level === "timing" && againById.has(m.id)) {
        m = againById.get(m.id);
        status = judgeAgain(evaluateMetric(m, base));
      }
      const prev = byId.get(m.id);
      if (!prev || (prev.status.level !== "regression" && status.level === "regression")) {
        byId.set(m.id, { metric: m, baseObserved, status, platform });
      }
    }
  }
  return byId;
}

function formatStatusCell(status) {
  return status.reason ? `${status.icon} ${status.reason}` : status.icon;
}

function describeBaseline(suites) {
  const parts = [];
  for (const platform of PLATFORMS) {
    const entry = suites[platform];
    if (!entry || !entry.pr) continue;
    if (!entry.baseline) {
      parts.push(`${SUITES[platform].title}: none`);
    } else if (entry.baselineLabel) {
      parts.push(`${SUITES[platform].title}: \`${entry.baselineLabel}\``);
    } else if (entry.matchesBase) {
      parts.push(`${SUITES[platform].title}: \`${shortSha(entry.baselineSha)}\``);
    } else {
      parts.push(`${SUITES[platform].title}: master \`${shortSha(entry.baselineSha)}\``);
    }
  }
  const uniqueTags = new Set(
    PLATFORMS
      .filter((p) => suites[p] && suites[p].pr && suites[p].baseline)
      .map((p) => suites[p].baselineLabel || shortSha(suites[p].baselineSha))
  );
  if (uniqueTags.size === 1) {
    const only = [...uniqueTags][0];
    const col = only.startsWith("v") ? only : "Master";
    return { col, summary: `vs \`${only}\`` };
  }
  return { col: "Base", summary: `vs ${parts.join(", ")}` };
}

function renderReport({ prSha, suites }) {
  const coverage = {
    windows: Boolean(suites.windows && suites.windows.pr),
    linux: Boolean(suites.linux && suites.linux.pr),
    macos: Boolean(suites.macos && suites.macos.pr),
  };
  const byId = collectUnifiedRows(suites);
  const { col: baseCol, summary: baseSummary } = describeBaseline(suites);

  const keyIds = new Set(KEY_SECTIONS.flatMap((s) => s.ids));
  const promotedRegressions = [];
  const promotedTimings = [];
  const otherRows = [];
  for (const [id, row] of byId.entries()) {
    if (keyIds.has(id)) continue;
    if (row.status.level === "regression") {
      promotedRegressions.push(row);
    } else if (row.status.level === "timing") {
      promotedTimings.push(row);
    } else {
      otherRows.push(row);
    }
  }

  let regCount = 0;
  let impCount = 0;
  let timingCount = 0;
  for (const row of byId.values()) {
    if (row.status.level === "regression") regCount++;
    else if (row.status.level === "improved") impCount++;
    else if (row.status.level === "timing") timingCount++;
  }

  const headIcon = regCount > 0 ? ICON.regression : impCount > 0 ? ICON.improved : ICON.same;
  const counts = [];
  if (impCount > 0) counts.push(`${ICON.improved} ${impCount} improved`);
  if (regCount > 0) counts.push(`${ICON.regression} ${regCount} regression${regCount === 1 ? "" : "s"}`);
  const summaryParts = [counts.length > 0 ? counts.join(" · ") : `${ICON.same} no regressions`];
  if (timingCount > 0) {
    summaryParts.push(`${ICON.timing} ${timingCount} timing${timingCount === 1 ? "" : "s"} doubled, rerun to confirm`);
  }
  const summaryBits = summaryParts.join(" · ");

  const missing = PLATFORMS.filter((p) => !coverage[p]).map((p) => SUITES[p].title);
  const missingNote = missing.length > 0 ? ` · no data yet: ${missing.join(", ")}` : "";

  const lines = [
    COMMENT_MARKER,
    coverageMarker(prSha, coverage),
    `### ${headIcon} Performance Report (${baseSummary})`,
    "",
    `Commit \`${shortSha(prSha)}\` · ${summaryBits}${missingNote}`,
    "",
    `| Metric | ${baseCol} | PR | Change | Status |`,
    "|---|---:|---:|---:|:---:|",
  ];

  for (const section of KEY_SECTIONS) {
    const present = section.ids.filter((id) => byId.has(id)).map((id) => byId.get(id));
    if (present.length === 0) continue;
    lines.push(`| **${section.title}** | | | | |`);
    for (const { metric: m, baseObserved, status } of present) {
      const name = SHORT_LABELS[m.id] || m.label;
      lines.push(
        `| ${name} | ${formatValue(baseObserved, m.unit)} | ${formatValue(m.observed, m.unit)} | ${formatDelta(m.observed, baseObserved, m.unit)} | ${formatStatusCell(status)} |`
      );
    }
  }

  const otherOrder = new Map(OTHER_SECTIONS.flatMap((s) => s.ids).map((id, i) => [id, i]));
  const byOtherOrder = (a, b) => (otherOrder.get(a.metric.id) ?? Infinity) - (otherOrder.get(b.metric.id) ?? Infinity);
  promotedRegressions.sort(byOtherOrder);
  promotedTimings.sort(byOtherOrder);

  if (promotedRegressions.length > 0) {
    lines.push("| **Other regressions** | | | | |");
    for (const { metric: m, baseObserved, status } of promotedRegressions) {
      const name = SHORT_LABELS[m.id] || m.label;
      lines.push(
        `| ${name} | ${formatValue(baseObserved, m.unit)} | ${formatValue(m.observed, m.unit)} | ${formatDelta(m.observed, baseObserved, m.unit)} | ${formatStatusCell(status)} |`
      );
    }
  }

  if (promotedTimings.length > 0) {
    lines.push("| **Other timings (advisory)** | | | | |");
    for (const { metric: m, baseObserved, status } of promotedTimings) {
      const name = SHORT_LABELS[m.id] || m.label;
      lines.push(
        `| ${name} | ${formatValue(baseObserved, m.unit)} | ${formatValue(m.observed, m.unit)} | ${formatDelta(m.observed, baseObserved, m.unit)} | ${formatStatusCell(status)} |`
      );
    }
  }

  if (otherRows.length > 0) {
    lines.push("");
    lines.push("<details>");
    lines.push(`<summary>Other metrics & budgets (${otherRows.length} more)</summary>`);
    lines.push("");
    lines.push(`| Metric | ${baseCol} | PR | Change | Budget | Status |`);
    lines.push("|---|---:|---:|---:|---:|:---:|");
    const otherById = new Map(otherRows.map((row) => [row.metric.id, row]));
    const emitOtherRow = ({ metric: m, baseObserved, status }) => {
      const name = SHORT_LABELS[m.id] || m.label;
      const budget = m.ceiling !== null ? formatValue(m.ceiling, m.unit) : "-";
      lines.push(
        `| ${name} | ${formatValue(baseObserved, m.unit)} | ${formatValue(m.observed, m.unit)} | ${formatDelta(m.observed, baseObserved, m.unit)} | ${budget} | ${formatStatusCell(status)} |`
      );
    };
    for (const section of OTHER_SECTIONS) {
      const present = section.ids.filter((id) => otherById.has(id)).map((id) => {
        const row = otherById.get(id);
        otherById.delete(id);
        return row;
      });
      if (present.length === 0) continue;
      lines.push(`| **${section.title}** | | | | | |`);
      for (const row of present) emitOtherRow(row);
    }
    if (otherById.size > 0) {
      lines.push("| **Other** | | | | | |");
      for (const row of otherById.values()) emitOtherRow(row);
    }
    lines.push("");
    lines.push("</details>");
  }

  lines.push("");
  lines.push(`_${ICON.improved} improved · ${ICON.same} around the same · ${ICON.timing} timing/CPU doubled, advisory until it is measured again on another machine · ${ICON.regression} regression or over budget_`);
  lines.push("");
  lines.push("_CPU is a share of one core. Windows CI can't encode video, so recording is measured on Linux and macOS only._");
  lines.push("");
  lines.push("_Note: Timings run on shared, software-rendered GitHub CI VMs, so absolute numbers are inflated relative to real hardware; use them for regression tracking rather than real-world benchmarks._");

  const body = lines.join("\n");
  if (body.length > MAX_COMMENT_CHARS) {
    return body.slice(0, MAX_COMMENT_CHARS - 24) + "\n\n_(truncated)_";
  }
  return body;
}

async function runHasArtifact(github, owner, repo, runId, artifactName) {
  const { data } = await github.rest.actions.listWorkflowRunArtifacts({
    owner,
    repo,
    run_id: runId,
    per_page: 50,
  });
  return data.artifacts.some((a) => a.name === artifactName && !a.expired);
}

async function findWorkflowId(github, owner, repo, workflowName) {
  const { data } = await github.rest.actions.listRepoWorkflows({ owner, repo, per_page: 50 });
  const wf = data.workflows.find((w) => w.name === workflowName);
  return wf ? wf.id : null;
}

async function findPrRunWithArtifact(github, owner, repo, workflowName, headSha, artifactName, triggeringRun) {
  if (triggeringRun.name === workflowName) {
    const has = await runHasArtifact(github, owner, repo, triggeringRun.id, artifactName);
    return has ? triggeringRun.id : null;
  }
  const wfId = await findWorkflowId(github, owner, repo, workflowName);
  if (!wfId) return null;
  const { data } = await github.rest.actions.listWorkflowRuns({
    owner,
    repo,
    workflow_id: wfId,
    event: "pull_request",
    head_sha: headSha,
    status: "completed",
    per_page: 10,
  });
  for (const run of data.workflow_runs) {
    if (await runHasArtifact(github, owner, repo, run.id, artifactName)) {
      return run.id;
    }
  }
  return null;
}

async function findBaselineRun(github, owner, repo, workflowName, defaultBranch, baseSha, artifactName) {
  const wfId = await findWorkflowId(github, owner, repo, workflowName);
  if (!wfId) return null;
  const { data } = await github.rest.actions.listWorkflowRuns({
    owner,
    repo,
    workflow_id: wfId,
    branch: defaultBranch,
    event: "push",
    status: "completed",
    per_page: 25,
  });
  const candidates = data.workflow_runs;
  const exact = candidates.find((r) => r.head_sha === baseSha);
  if (exact && (await runHasArtifact(github, owner, repo, exact.id, artifactName))) {
    return { runId: exact.id, sha: exact.head_sha, matchesBase: true };
  }
  for (const run of candidates) {
    if (await runHasArtifact(github, owner, repo, run.id, artifactName)) {
      return { runId: run.id, sha: run.head_sha, matchesBase: run.head_sha === baseSha };
    }
  }
  return null;
}

async function resolvePullRequest(github, owner, repo, workflowRun) {
  const linked = workflowRun.pull_requests && workflowRun.pull_requests[0];
  if (linked) {
    const { data } = await github.rest.pulls.get({ owner, repo, pull_number: linked.number });
    return data;
  }
  const prs = await github.paginate(github.rest.pulls.list, {
    owner,
    repo,
    state: "open",
    per_page: 100,
  });
  return prs.find((p) => p.head && p.head.sha === workflowRun.head_sha) || null;
}

async function resolve({ github, context, core }) {
  const { owner, repo } = context.repo;
  const wfRun = context.payload.workflow_run;
  const defaultBranch = context.payload.repository.default_branch;

  const pr = await resolvePullRequest(github, owner, repo, wfRun);
  if (!pr) {
    core.info(`No open PR found for head SHA ${wfRun.head_sha}; skipping.`);
    core.setOutput("publish", "false");
    return;
  }
  if (pr.head.sha !== wfRun.head_sha) {
    core.info(`PR #${pr.number} moved to ${pr.head.sha} (run was ${wfRun.head_sha}); skipping stale run.`);
    core.setOutput("publish", "false");
    return;
  }

  const winPrRunId = await findPrRunWithArtifact(github, owner, repo, SUITES.windows.workflowName, pr.head.sha, SUITES.windows.artifactName, wfRun);
  const linuxPrRunId = await findPrRunWithArtifact(github, owner, repo, SUITES.linux.workflowName, pr.head.sha, SUITES.linux.artifactName, wfRun);
  const macosPrRunId = await findPrRunWithArtifact(github, owner, repo, SUITES.macos.workflowName, pr.head.sha, SUITES.macos.artifactName, wfRun);

  if (!winPrRunId && !linuxPrRunId && !macosPrRunId) {
    core.info("No perf artifacts found for this PR SHA; skipping.");
    core.setOutput("publish", "false");
    return;
  }

  const winBase = winPrRunId
    ? await findBaselineRun(github, owner, repo, SUITES.windows.workflowName, defaultBranch, pr.base.sha, SUITES.windows.artifactName)
    : null;
  const linuxBase = linuxPrRunId
    ? await findBaselineRun(github, owner, repo, SUITES.linux.workflowName, defaultBranch, pr.base.sha, SUITES.linux.artifactName)
    : null;
  const macosBase = macosPrRunId
    ? await findBaselineRun(github, owner, repo, SUITES.macos.workflowName, defaultBranch, pr.base.sha, SUITES.macos.artifactName)
    : null;

  core.setOutput("publish", "true");
  core.setOutput("pull_number", String(pr.number));
  core.setOutput("pr_sha", pr.head.sha);
  core.setOutput("pr_conclusion", wfRun.conclusion || "");

  core.setOutput("win_pr_run_id", winPrRunId ? String(winPrRunId) : "");
  core.setOutput("win_base_run_id", winBase ? String(winBase.runId) : "");
  core.setOutput("win_base_sha", winBase ? winBase.sha : "");
  core.setOutput("win_base_matches", winBase && winBase.matchesBase ? "true" : "false");

  core.setOutput("linux_pr_run_id", linuxPrRunId ? String(linuxPrRunId) : "");
  core.setOutput("linux_base_run_id", linuxBase ? String(linuxBase.runId) : "");
  core.setOutput("linux_base_sha", linuxBase ? linuxBase.sha : "");
  core.setOutput("linux_base_matches", linuxBase && linuxBase.matchesBase ? "true" : "false");

  core.setOutput("macos_pr_run_id", macosPrRunId ? String(macosPrRunId) : "");
  core.setOutput("macos_base_run_id", macosBase ? String(macosBase.runId) : "");
  core.setOutput("macos_base_sha", macosBase ? macosBase.sha : "");
  core.setOutput("macos_base_matches", macosBase && macosBase.matchesBase ? "true" : "false");
}

function buildSuiteEntry(pr, again, baseArtifact, seed, baseSha, matchesBase) {
  if (!pr) return null;
  return {
    pr,
    again,
    baseline: baseArtifact || seed,
    baselineSha: baseArtifact ? baseSha : "",
    baselineLabel: baseArtifact ? "" : SEED_BASELINE_LABEL,
    matchesBase: baseArtifact ? matchesBase : false,
  };
}

async function publish({ github, context, core }) {
  const { owner, repo } = context.repo;
  const prNumber = Number(process.env.PR_NUMBER);
  const prSha = process.env.PR_SHA || "";
  const prConclusion = process.env.PR_CONCLUSION || "";

  const winPr = readReportFile(process.env.WIN_PR_DIR, "windows");
  const winAgain = readReportFile(process.env.WIN_PR_DIR, "windows", { isPartial: true });
  const winBase = readReportFile(process.env.WIN_BASE_DIR, "windows", { isBaseline: true });
  const linuxPr = readReportFile(process.env.LINUX_PR_DIR, "linux");
  const linuxAgain = readReportFile(process.env.LINUX_PR_DIR, "linux", { isPartial: true });
  const linuxBase = readReportFile(process.env.LINUX_BASE_DIR, "linux", { isBaseline: true });
  const macosPr = readReportFile(process.env.MACOS_PR_DIR, "macos");
  const macosAgain = readReportFile(process.env.MACOS_PR_DIR, "macos", { isPartial: true });
  const macosBase = readReportFile(process.env.MACOS_BASE_DIR, "macos", { isBaseline: true });

  if (!winPr && !linuxPr && !macosPr) {
    core.info("No validated perf reports on disk; skipping comment update.");
    return;
  }

  const incomingCoverage = { windows: Boolean(winPr), linux: Boolean(linuxPr), macos: Boolean(macosPr) };
  const comments = await github.paginate(github.rest.issues.listComments, {
    owner,
    repo,
    issue_number: prNumber,
    per_page: 100,
  });
  const existing = comments.find((c) => c.body && c.body.includes(COMMENT_MARKER));
  if (existing) {
    const prevCoverage = parseCoverage(existing.body, prSha);
    if (shouldPreserveExisting(incomingCoverage, prevCoverage, prConclusion)) {
      core.info("Existing comment for this SHA has broader coverage; preserving it.");
      return;
    }
  }

  const body = renderReport({
    prSha,
    suites: {
      windows: buildSuiteEntry(winPr, winAgain, winBase, winBase ? null : readSeedBaseline("windows"), process.env.WIN_BASE_SHA || "", process.env.WIN_BASE_MATCHES === "true"),
      linux: buildSuiteEntry(linuxPr, linuxAgain, linuxBase, linuxBase ? null : readSeedBaseline("linux"), process.env.LINUX_BASE_SHA || "", process.env.LINUX_BASE_MATCHES === "true"),
      macos: buildSuiteEntry(macosPr, macosAgain, macosBase, macosBase ? null : readSeedBaseline("macos"), process.env.MACOS_BASE_SHA || "", process.env.MACOS_BASE_MATCHES === "true"),
    },
  });

  if (existing) {
    await github.rest.issues.updateComment({ owner, repo, comment_id: existing.id, body });
    core.info(`Updated perf report comment ${existing.id} on PR #${prNumber}`);
  } else {
    const { data } = await github.rest.issues.createComment({ owner, repo, issue_number: prNumber, body });
    core.info(`Created perf report comment ${data.id} on PR #${prNumber}`);
  }
}

/** Lists the timings that doubled, for a second measurement on another machine. */
async function findDoubled({ github, context, core, platform, prDir, baseDir }) {
  const pr = readReportFile(prDir, platform);
  const baseline = readReportFile(baseDir, platform, { isBaseline: true }) || readSeedBaseline(platform);
  core.setOutput("ids", doubled(pr, baseline).join(" "));
}

module.exports = {
  COMMENT_MARKER,
  ICON,
  PLATFORMS,
  SUITES,
  coverageMarker,
  doubled,
  evaluateMetric,
  findBaselineRun,
  findDoubled,
  formatDelta,
  formatValue,
  parseCoverage,
  publish,
  readSeedBaseline,
  renderReport,
  resolve,
  shouldPreserveExisting,
  validateReport,
};
