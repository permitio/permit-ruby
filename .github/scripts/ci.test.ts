import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';
import { parse } from 'yaml';

interface Step {
  uses?: string;
  run?: string;
  with?: Record<string, unknown>;
}

interface Job {
  name?: string;
  uses?: string;
  if?: string;
  needs: string | string[];
  container?: string;
  'continue-on-error'?: string;
  permissions?: Record<string, string>;
  strategy?: { 'fail-fast'?: boolean; matrix: { ruby?: string[]; resolution?: string[] } };
  'runs-on': string;
  'timeout-minutes': number;
  steps: Step[];
}

interface Workflow {
  on: { pull_request: null; push: { branches: string[] } };
  jobs: Record<string, Job> & {
    test: Job;
    gate: Job & { needs: string[] };
    alert: Job;
  };
}

function workflow(name: string): Workflow {
  return parse(readFileSync(`.github/workflows/${name}`, 'utf8')) as Workflow;
}

const ci = workflow('ci.yml');

test('CI runs on all PRs and checks every job that can run on them', () => {
  assert.equal(ci.on.pull_request, null);
  assert.deepEqual(ci.on.push.branches, ['main']);
  const { gate, alert, ...others } = ci.jobs;
  const jobs = Object.keys(others).filter((name) => !name.startsWith('stop-after-'));
  assert.equal(gate.name, 'CI');
  assert.equal(gate.if, 'always()');
  assert.equal(alert.needs, 'gate');
  assert.deepEqual(gate.needs.toSorted(), jobs.toSorted());
});

test('the first failure of a long job stops the whole run', () => {
  const stops = Object.entries(ci.jobs).filter(([name]) => name.startsWith('stop-after-'));
  for (const [name, { needs, if: condition, permissions, steps }] of stops) {
    assert.equal(name, `stop-after-${String(needs)}`);
    // It runs only after a failure, so that it never cancels a good run.
    assert.match(condition ?? '', /^failure\(\) && /u);
    assert.deepEqual(permissions, { actions: 'write' });
    // Nothing else runs next to this permission.
    assert.equal(steps.length, 1);
    assert.match(steps[0]?.run ?? '', /^gh run cancel "\$GITHUB_RUN_ID" [^\n]*$/u);
  }
  assert.deepEqual(
    stops.map(([, { needs }]) => needs),
    ['check', 'test', 'debian', 'types', 'build'],
  );
  for (const [name, { strategy }] of Object.entries(ci.jobs)) {
    assert.equal(strategy?.['fail-fast'], undefined, name);
  }
  const runs = Object.values(ci.jobs).flatMap(({ steps = [] }) => steps.map(({ run = '' }) => run));
  const commands = runs.join('\n').match(/^.*(?:-S rspec|-m unittest) .*$/gmu) ?? [];
  assert.equal(commands.length, 2);
  for (const command of commands) assert.match(command, / --fail-?fast /u);
});

test('no other workflow can stop a run, so that nothing cuts a release in half', () => {
  for (const file of readdirSync('.github/workflows').filter((name) => name !== 'ci.yml')) {
    for (const [name, { permissions, steps = [] }] of Object.entries(workflow(file).jobs)) {
      assert.notEqual(permissions?.['actions'], 'write', `${file} ${name}`);
      for (const { run = '' } of steps) assert.doesNotMatch(run, /gh run cancel/u, file);
    }
  }
});

test('CI rejects failures, cancellations and unexpected skips', () => {
  const { gate } = ci.jobs;
  const script = gate.steps[0]?.run;
  assert.ok(script);
  for (const event of ['push', 'pull_request']) {
    const results = Object.fromEntries(
      gate.needs.map((key) => [
        key,
        { result: key === 'dependency-review' && event === 'push' ? 'skipped' : 'success' },
      ]),
    );
    const check = (overrides: Record<string, { result: string }>): number | null =>
      spawnSync('bash', ['-euo', 'pipefail', '-c', script], {
        env: {
          PATH: process.env['PATH'],
          JOBS: JSON.stringify({ ...results, ...overrides }),
          GITHUB_EVENT_NAME: event,
        },
      }).status;
    assert.equal(check({}), 0);
    for (const key of gate.needs) {
      for (const result of ['skipped', 'cancelled', 'failure']) {
        if (result !== results[key]?.result) {
          assert.equal(check({ [key]: { result } }), 1, `${key} ${result} on ${event}`);
        }
      }
    }
  }
});

test('every job has a time limit, pinned actions and no credentials in its checkout', () => {
  const files = readdirSync('.github/workflows');
  const local = files.map((file) => `./.github/workflows/${file}`);
  for (const [name, job] of files.flatMap((file) => Object.entries(workflow(file).jobs))) {
    if (job.uses) {
      assert.ok(local.includes(job.uses), name);
      continue;
    }
    assert.equal(job['runs-on'], 'ubuntu-24.04', name);
    assert.ok(job['timeout-minutes'] > 0, name);
    if (job.container) assert.match(job.container, /@sha256:[0-9a-f]{64}$/u);
    for (const { uses, with: inputs } of job.steps) {
      if (uses) assert.match(uses, /@[0-9a-f]{40}$/u);
      if (uses?.startsWith('actions/checkout@')) {
        assert.equal(inputs?.['persist-credentials'], false, name);
      }
    }
  }
});

test('the specs run on each supported Ruby', () => {
  const [, oldest] =
    /required_ruby_version = '>= (\d+\.\d+)'/u.exec(readFileSync('permit-sdk.gemspec', 'utf8')) ??
    [];
  const { ruby = [], resolution } = ci.jobs.test.strategy?.matrix ?? {};
  assert.ok(oldest && ruby[0]?.startsWith(`${oldest}.`));
  assert.ok(ruby.includes(readFileSync('.ruby-version', 'utf8').trim()));
  assert.deepEqual(resolution, ['locked', 'lowest-direct', 'highest']);
  // Only a Ruby that has no release yet may fail.
  assert.equal(ci.jobs.test['continue-on-error'], "${{ matrix.ruby == '4.1' }}");
  assert.ok(!ruby.includes('4.1'));
});

test('Trivy distinguishes findings and incomplete scans from clean runs', (context) => {
  const directory = mkdtempSync(join(tmpdir(), 'audit-test-'));
  context.after(() => rmSync(directory, { recursive: true }));
  for (const name of ['bundle', 'trivy']) {
    writeFileSync(join(directory, name), '#!/bin/sh\nset -eu\nexit "$STATUS"\n', { mode: 0o700 });
  }
  const report = join(directory, 'trivy.json');
  const env = {
    PATH: `${directory}:${process.env['PATH']}`,
    RUNNER_TEMP: directory,
  };
  const trees = [
    {
      Type: 'bundler',
      Target: 'Gemfile.lock',
      Packages: [{ Name: 'rubocop' }, { Name: 'json' }],
    },
    { Type: 'pnpm', Target: 'pnpm-lock.yaml', Packages: [{ Name: 'typescript' }] },
    ...['highest', 'lowest-direct'].map((name) => ({
      Type: 'bundler',
      Target: `${name}/Gemfile.lock`,
      Packages: [{ Name: 'json' }],
    })),
  ];
  const run = (results: unknown[], status = '0') => {
    writeFileSync(report, JSON.stringify({ SchemaVersion: 2, Results: results }));
    return spawnSync('bash', ['.github/scripts/trivy.sh', report], {
      env: { ...env, STATUS: status },
    }).status;
  };
  assert.equal(run(trees), 0);
  assert.equal(run(trees, '2'), 2);
  assert.equal(run([]), 2);
  assert.equal(run(trees.slice(1)), 2);
  assert.equal(run([...trees.slice(1), trees[1]]), 2);
  const withFinding = (severity: string, fixed: string) => [
    ...trees.slice(1),
    { ...trees[0], Vulnerabilities: [{ Severity: severity, FixedVersion: fixed }] },
  ];
  assert.equal(run(withFinding('CRITICAL', '2')), 1);
  assert.equal(run(withFinding('HIGH', '2')), 1);
  assert.equal(run(withFinding('HIGH', '')), 0);
  assert.equal(run(withFinding('MEDIUM', '2')), 0);
});

test('Dependabot tracks the private tooling package outside the workflow directory', () => {
  const config = parse(readFileSync('.github/dependabot.yml', 'utf8')) as {
    updates: {
      'package-ecosystem': string;
      directory: string;
      ignore?: { 'dependency-name': string; 'update-types': string[] }[];
    }[];
  };
  const npm = config.updates.find((entry) => entry['package-ecosystem'] === 'npm');
  assert.equal(npm?.directory, '/');
  assert.deepEqual(
    npm.ignore?.find((entry) => entry['dependency-name'] === '@types/node')?.['update-types'],
    ['version-update:semver-major'],
  );
  const pkg = JSON.parse(readFileSync('package.json', 'utf8')) as {
    private: boolean;
    engines: { node: string };
    devDependencies: { '@types/node': string };
  };
  assert.equal(pkg.private, true);
  assert.equal(pkg.devDependencies['@types/node'].split('.')[0], pkg.engines.node.split('.')[0]);
});
