import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';
import { InputError } from '#ci/input-error.ts';
import { reduceReport } from '#ci/ruby-audit.ts';

const clean = { version: '0.9.3', created_at: '2026-03-01 11:22:33 UTC', results: [] };
const gem = { name: 'example', version: '0.0.1' };
const patched = { id: 'CVE-2026-1111', patched_versions: ['~> 0.0.2, >= 0.0.2.1', '>= 0.1.0'] };
const advisory = { ...patched, description: 'omitted from report' };

test('an empty scan needs valid metadata and a successful exit code', () => {
  assert.deepEqual(reduceReport(clean, 0), clean);
  for (const report of [null, {}, { ...clean, error: 'offline' }, { ...clean, results: null }]) {
    assert.throws(() => reduceReport(report, 0), InputError);
  }
  assert.throws(() => reduceReport(clean, 1), InputError);
});

for (const [criticality, level] of [
  [null, 'unknown'],
  ['none', 'none'],
  ['low', 'low'],
  ['medium', 'medium'],
  ['high', 'high'],
  ['critical', 'critical'],
] as const) {
  test(`preserves ${level} findings and their fix without archiving the full advisory`, () => {
    const result = { type: 'unpatched_gem', gem, advisory: { ...advisory, criticality } };
    const raw = { ...clean, results: [result] };
    assert.deepEqual(reduceReport(raw, 1), {
      ...clean,
      results: [{ type: 'unpatched_gem', gem, advisory: { ...patched, criticality: level } }],
    });
    assert.throws(() => reduceReport(raw, 0), InputError);
  });
}

test('preserves a finding that no version fixes', () => {
  const unfixed = { ...patched, criticality: 'low', patched_versions: [] };
  const report = { ...clean, results: [{ type: 'unpatched_gem', gem, advisory: unfixed }] };
  assert.deepEqual(reduceReport(report, 1), report);
});

test('an insecure source is flagged without exposing the source URL', () => {
  const raw = {
    ...clean,
    results: [{ type: 'insecure_source', source: 'http://private.example.invalid' }],
  };
  assert.deepEqual(reduceReport(raw, 1), { ...clean, results: [{ type: 'insecure_source' }] });
});

test('rejects unknown results and partial gem findings', () => {
  const complete = { type: 'unpatched_gem', gem, advisory: { ...advisory, criticality: 'low' } };
  const results: unknown[] = [
    null,
    { type: 'other' },
    { ...complete, advisory },
    { ...complete, gem: {} },
    { ...complete, gem: { name: 'example' } },
  ];
  for (const change of [
    { criticality: 'unexpected' },
    { id: undefined },
    { patched_versions: undefined },
    { patched_versions: [null] },
  ]) {
    results.push({ ...complete, advisory: { ...complete.advisory, ...change } });
  }
  assert.doesNotThrow(() => reduceReport({ ...clean, results: [complete] }, 1));
  for (const result of results) {
    assert.throws(() => reduceReport({ ...clean, results: [result] }, 1), InputError);
  }
});

test('the audit script separates advisories from scanner failures and hides raw sources', (ctx) => {
  const directory = mkdtempSync(join(tmpdir(), 'gem-scan-'));
  ctx.after(() => rmSync(directory, { recursive: true }));
  writeFileSync(
    join(directory, 'bundle'),
    `#!/usr/bin/env bash
set -euo pipefail
[[ "$*" == "exec bundle-audit check --update --quiet --format json --output "* ]]
printf '%s' "$REPORT" > "$9"
exit "$STATUS"
`,
    { mode: 0o700 },
  );
  const insecure = {
    ...clean,
    results: [{ type: 'insecure_source', source: 'http://private.example.invalid' }],
  };
  for (const [input, status, expected] of [
    [clean, '0', 0],
    [insecure, '1', 1],
    [insecure, '0', 2],
    [null, '1', 2],
    [clean, '1', 2],
  ] as const) {
    const path = join(directory, `report-${expected}.json`);
    const result = spawnSync('bash', ['.github/scripts/audit.sh', path], {
      encoding: 'utf8',
      env: {
        PATH: `${directory}:${process.env['PATH']}`,
        REPORT: JSON.stringify(input),
        STATUS: status,
      },
    });
    assert.equal(result.status, expected, result.stderr);
    assert.doesNotMatch(result.stdout + result.stderr, /private/u);
    if (expected !== 2) assert.doesNotMatch(readFileSync(path, 'utf8'), /private/u);
  }
});
