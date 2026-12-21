import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';

test('enforce 80% coverage of changed statements and flag changed SDK methods', (context) => {
  const directory = mkdtempSync(join(tmpdir(), 'coverage-'));
  context.after(() => rmSync(directory, { recursive: true }));
  writeFileSync(
    join(directory, 'git'),
    `#!/usr/bin/env bash
set -euo pipefail
[[ $1 == diff ]]
printf '%s\\n' '+++ lib/example.rb' '@@ -1 +2,5 @@' '-  def old' '+  def replacement'
`,
    { mode: 0o700 },
  );
  const check = (files: Record<string, (number | null)[]>) => {
    writeFileSync(join(directory, 'coverage.json'), JSON.stringify(files));
    return spawnSync('ruby', ['.github/scripts/check_coverage.rb'], {
      encoding: 'utf8',
      env: { PATH: `${directory}:${process.env['PATH']}`, RUNNER_TEMP: directory },
    });
  };
  const file = 'lib/example.rb';
  const result = check({ [file]: [0, 1, 2, 3, 4, 0] });
  assert.equal(result.status, 0, result.stderr);
  assert.match(result.stdout, /New declarations: .*replacement/u);
  assert.match(result.stdout, /breaking changes to declarations: .*old/u);
  assert.match(result.stdout, /covered: 4 of 5/u);
  const failed = check({ [file]: [1, 1, 1, 1, 0, 0] });
  assert.equal(failed.status, 1);
  assert.match(failed.stderr, /must be at least 80%/u);
  assert.match(check({ other: [] }).stderr, /No coverage recorded/u);
  assert.match(check({}).stderr, /No coverage data/u);
  assert.equal(check({ [file]: [0, 1, null, 1, 1, 1] }).status, 0);
});
