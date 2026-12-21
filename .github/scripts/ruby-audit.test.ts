import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';
import { parseRuby, reduceReport } from '#ci/ruby-audit.ts';
import { InputError } from '#ci/slack.ts';

const clean = { version: '0.9.3', created_at: '2026-03-01 11:22:33 UTC', results: [] };
const gem = { name: 'example', version: '0.0.1' };
const advisory = { id: 'CVE-2026-1111', description: 'omitted from report' };

test('an empty scan needs valid metadata and a successful exit code', () => {
  assert.deepEqual(parseRuby(clean, 0), []);
  for (const report of [null, {}, { ...clean, error: 'offline' }, { ...clean, results: null }]) {
    assert.throws(() => parseRuby(report), InputError);
  }
  assert.throws(() => parseRuby(clean, 1), InputError);
});

for (const [criticality, severity] of [
  [null, 'unknown'],
  ['none', 'info'],
  ['low', 'low'],
  ['medium', 'moderate'],
  ['high', 'high'],
  ['critical', 'critical'],
] as const) {
  test(`preserves ${severity} findings without archiving the full advisory`, () => {
    const result = { type: 'unpatched_gem', gem, advisory: { ...advisory, criticality } };
    const raw = { ...clean, results: [result] };
    const reduced = reduceReport(raw, 1);
    assert.doesNotMatch(JSON.stringify(reduced), /omitted/u);
    assert.deepEqual(parseRuby(reduced), [{ name: 'example', id: advisory.id, severity }]);
    assert.throws(() => parseRuby(raw, 0), InputError);
  });
}

test('an insecure source is flagged without exposing the source URL', () => {
  const raw = {
    ...clean,
    results: [{ type: 'insecure_source', source: 'http://private.example.invalid' }],
  };
  const report = reduceReport(raw, 1);
  assert.doesNotMatch(JSON.stringify(report), /private/u);
  assert.deepEqual(parseRuby(report), [
    { name: 'Gemfile.lock', id: 'insecure_source', severity: 'high' },
  ]);
});

test('rejects unknown results and partial gem findings', () => {
  const partial = { type: 'unpatched_gem', gem, advisory };
  for (const result of [
    null,
    { type: 'other' },
    partial,
    { ...partial, advisory: { ...advisory, criticality: 'unexpected' } },
    { ...partial, advisory: { criticality: 'low' } },
    { ...partial, advisory: { ...advisory, criticality: 'low' }, gem: {} },
  ]) {
    assert.throws(() => parseRuby({ ...clean, results: [result] }), InputError);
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
