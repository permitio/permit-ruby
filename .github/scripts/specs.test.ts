import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, readFileSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { test, type TestContext } from 'node:test';

interface Example {
  file_path: string;
  status: string;
  pending_message: string | null;
}

const passed = (file: string): Example => ({
  file_path: `./${file}`,
  status: 'passed',
  pending_message: null,
});
const WIRE = 'spec/conformance_spec.rb';
const URL = 'spec/unit/url_spec.rb';
/** The report of a complete run: two spec files, and one example for each of the three cases. */
const COMPLETE = [passed(URL), passed(WIRE), passed(WIRE), passed(WIRE)];

interface Run {
  examples?: Example[];
  warnings?: string;
  code?: number;
  env?: Record<string, string>;
}

/** Runs specs.sh in a project whose RSpec leaves this report and these warnings. */
function run(context: TestContext, { examples = COMPLETE, warnings = '', code = 0, env }: Run) {
  // Ruby names a file by its real path, and the folder can be behind a link.
  const temporary = realpathSync(tmpdir());
  const folder = mkdtempSync(join(temporary, 'ruby-specs-'));
  context.after(() => rmSync(folder, { recursive: true }));
  const files = {
    [WIRE]: '',
    'spec/unit/url_spec.rb': '',
    'spec/support/helper.rb': '',
    'api-specs/conformance/roles.json': JSON.stringify({ cases: [{}, {}] }),
    'api-specs/conformance/users.json': JSON.stringify({ cases: [{}] }),
    report: JSON.stringify({ examples }),
    warnings: warnings.replaceAll('HERE', folder),
  };
  for (const [name, text] of Object.entries(files)) {
    mkdirSync(dirname(join(folder, name)), { recursive: true });
    writeFileSync(join(folder, name), text);
  }
  const bundle = `#!/usr/bin/env bash
echo "$RUBYOPT $*" >"$RUNNER_TEMP/command"
cat warnings >&2
cp report "\${@: -1}"
exit ${code}
`;
  writeFileSync(join(folder, 'bundle'), bundle, { mode: 0o700 });
  const { status, stdout, stderr } = spawnSync('bash', [join(import.meta.dirname, 'specs.sh')], {
    cwd: folder,
    encoding: 'utf8',
    env: { PATH: `${folder}:${process.env['PATH']}`, RUNNER_TEMP: folder, ...env },
  });
  const command = readFileSync(join(folder, 'command'), 'utf8');
  return { status, output: stdout + stderr, command };
}

test('a complete run passes, with the warnings of Ruby on and an end at the first failure', (context) => {
  const warnings = 'HERE/vendor/bundle/gems/other/lib/other.rb:3: warning: not ours\n';
  const { status, output, command } = run(context, { warnings });
  assert.equal(status, 0, output);
  assert.match(output, /not ours/u);
  assert.match(command, /^-w exec rspec --fail-fast .* --format json --out \S+specs\.json$/mu);
});

test('a failed run fails with its own status', (context) => {
  assert.equal(run(context, { code: 3 }).status, 3);
});

test('a warning about our own files fails', (context) => {
  for (const file of ['lib/permit/client.rb', 'spec/unit/url_spec.rb']) {
    const { status, output } = run(context, { warnings: `HERE/${file}:3: warning: unused\n` });
    assert.equal(status, 1, file);
    assert.match(output, /Ruby warns about these files/u);
  }
});

test('a spec that did not run fails', (context) => {
  const pending = (file: string, reason: string | null): Example[] => [
    ...COMPLETE.filter((example) => example.file_path !== `./${file}`),
    ...COMPLETE.filter((example) => example.file_path === `./${file}`).map((example) => ({
      ...example,
      status: 'pending',
      pending_message: reason,
    })),
  ];
  const cases: [string, RegExp, Example[]][] = [
    ['no example', /url_spec\.rb ran no example/u, []],
    ['a file without one', /url_spec\.rb ran no example/u, COMPLETE.slice(1)],
    ['a wire case without one', /2 of 3 wire cases/u, COMPLETE.slice(0, 3)],
    ['a pending example', /url_spec\.rb left out .*: Later/u, pending(URL, 'Later')],
    ['a pending wire case', /conformance_spec\.rb left out/u, pending(WIRE, 'null_left_out: No')],
    ['no reason', /left out .*: no reason/u, pending(URL, null)],
  ];
  for (const [name, reason, examples] of cases) {
    const { status, output } = run(context, { examples });
    assert.equal(status, 1, name);
    assert.match(output, reason, name);
  }
});

test('a run that should measure the coverage has to leave a result', (context) => {
  const { status, output } = run(context, { env: { COVERAGE: '1' } });
  assert.equal(status, 1);
  assert.match(output, /coverage was not measured/iu);
});
