import assert from 'node:assert/strict';
import { test } from 'node:test';
import { InputError } from '#ci/slack.ts';
import { parseTrivy } from '#ci/trivy-report.ts';

const ruby = {
  Target: 'Gemfile.lock',
  Type: 'bundler',
  Packages: [{ Name: 'typhoeus' }, { Name: 'rubocop' }],
};
const consumers = ['highest', 'lowest-direct'].map((resolution) => ({
  ...ruby,
  Target: `${resolution}/Gemfile.lock`,
  Packages: [{ Name: 'typhoeus' }],
}));
const tools = {
  Target: '.github/scripts/pnpm-lock.yaml',
  Type: 'pnpm',
  Packages: [{ Name: 'typescript' }],
};
const finding = { PkgName: 'example', VulnerabilityID: 'CVE-2026-1111', Severity: 'MEDIUM' };

test('Trivy reports the lockfile severity even without an available fix', () => {
  assert.deepEqual(
    parseTrivy({
      SchemaVersion: 2,
      Results: [...consumers, tools, { ...ruby, Vulnerabilities: [finding] }],
    }),
    [{ name: 'example', severity: 'moderate', id: 'CVE-2026-1111' }],
  );
});

test('partial and unreadable reports cannot count as clean', () => {
  assert.throws(() => parseTrivy({ SchemaVersion: 2, Results: [tools] }), InputError);
  for (const results of [
    null,
    [ruby],
    [tools, tools],
    [tools, null],
    [tools, { ...ruby, Packages: [] }],
    [tools, { ...ruby, Packages: [{ Name: 'typhoeus' }] }],
    [tools, { ...ruby, Packages: [{ Name: 'rubocop' }] }],
    [ruby, { ...tools, Packages: [{ Name: 'unexpected' }] }],
    [tools, { ...ruby, Vulnerabilities: 'invalid' }],
    [tools, { ...ruby, Vulnerabilities: [{ ...finding, Severity: 'urgent' }] }],
    [tools, { ...ruby, Vulnerabilities: [{ ...finding, VulnerabilityID: ' ' }] }],
  ]) {
    assert.throws(
      () => parseTrivy({ SchemaVersion: 2, Results: results && [...consumers, ...results] }),
      InputError,
    );
  }
});
