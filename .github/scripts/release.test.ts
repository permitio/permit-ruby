import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test, type TestContext } from 'node:test';
import { parse } from 'yaml';

const HERE = 'a'.repeat(40);
const MERGED = 'merge-base --is-ancestor aaaa origin/main'.replace('aaaa', HERE);
const REPOSITORY = 'repos/example/ruby';

const digest = (content: string) => createHash('sha256').update(content).digest('hex');

/** What the stand-ins for `gh` and `curl` answer: the end of a request, and the reply to it. */
type Answers = Record<string, unknown>;

const fileOf = (request: string) => request.replaceAll(/[^a-z0-9]/gu, '_');

/** Answers each request from a file, and fails for one without a file, as the servers do. */
const SERVER = `#!/usr/bin/env bash
set -euo pipefail
echo "$(basename "$0") $*" >>"$FOLDER/commands"
if [[ "$1 \${2-}" == 'attestation verify' ]]; then exit "\${UNSIGNED-0}"; fi
if [[ $1 == api ]]; then request=$2; else request=\${@: -1}; fi
number=$(grep -cF -- "$request" "$FOLDER/commands")
for ((; number > 0; number--)); do
  answer=$FOLDER/answers/\${request//[^a-z0-9]/_}.$number
  if [[ -e $answer ]]; then exec cat "$answer"; fi
done
echo 'Not Found' >&2
exit 22
`;

/** A checkout with version 1.2.0 on main, whose commands answer with \`answers\`. */
function project(context: TestContext, answers: Answers = {}, version = '1.2.0') {
  const folder = mkdtempSync(join(tmpdir(), 'gem-release-'));
  context.after(() => rmSync(folder, { recursive: true }));
  for (const name of ['answers', 'bin', 'dist', 'lib/permit']) {
    mkdirSync(join(folder, name), { recursive: true });
  }
  const stub = (name: string, body: string) => {
    writeFileSync(join(folder, 'bin', name), body, { mode: 0o700 });
  };
  stub('gh', SERVER);
  stub('curl', SERVER);
  stub('sleep', '#!/usr/bin/env bash\necho "sleep $1" >>"$FOLDER/commands"\n');
  stub('git', `#!/usr/bin/env bash\n[[ "$*" == "\${MERGED-${MERGED}}" ]]\n`);
  stub('gem', '#!/usr/bin/env bash\necho "gem $*" >>"$FOLDER/commands"\n');
  for (const [request, answer] of Object.entries(answers)) {
    const list = Array.isArray(answer) ? answer : [answer];
    for (const [index, reply] of list.entries()) {
      const text = typeof reply === 'string' ? reply : JSON.stringify(reply);
      writeFileSync(join(folder, 'answers', `${fileOf(request)}.${index + 1}`), text);
    }
  }
  const ruby = `# frozen_string_literal: true\n\nmodule Permit\n  VERSION = '${version}'\nend\n`;
  writeFileSync(join(folder, 'lib/permit/version.rb'), ruby);
  const changes = '# Changelog\n\n## 1.2.0\n\n- New.\n\n## 1.1.0\n\n- Old.\n\n## 1.0.0\n';
  writeFileSync(join(folder, 'CHANGELOG.md'), changes);
  const read = (name: string) => {
    const file = join(folder, name);
    return existsSync(file) ? readFileSync(file, 'utf8') : '';
  };
  const run = (script: string, env: Record<string, string> = {}, ...args: string[]) =>
    spawnSync('bash', [join(import.meta.dirname, script), ...args], {
      cwd: folder,
      encoding: 'utf8',
      env: {
        PATH: `${join(folder, 'bin')}:${process.env['PATH']}`,
        FOLDER: folder,
        GITHUB_EVENT_NAME: 'release',
        GITHUB_OUTPUT: join(folder, 'output'),
        GITHUB_REF: `refs/tags/${version}`,
        GITHUB_REPOSITORY: 'example/ruby',
        GITHUB_SHA: HERE,
        RELEASE_PRERELEASE: String(version.includes('rc')),
        RELEASE_TAG: version,
        RUNNER_TEMP: folder,
        VERSION: version,
        ...env,
      },
    });
  return { folder, read, run };
}

const INDEX = 'https://index.rubygems.org/info/permit-sdk';
const CHECKS = `${REPOSITORY}/commits/${HERE}/check-runs?check_name=CI&filter=latest`;
const checks = (...conclusions: (string | null)[]) => ({
  check_runs: conclusions.map((conclusion) => ({ app: { slug: 'github-actions' }, conclusion })),
});
/** The index of RubyGems with these versions, as Bundler reads it. */
const index = (versions: Record<string, string>) => {
  const lines = Object.entries(versions).map(
    ([version, sha]) => `${version} json:< 4&>= 2.21.2|checksum:${sha},ruby:>= 3.3\n`,
  );
  return `---\n${lines.join('')}`;
};
const GOOD: Answers = { [CHECKS]: checks('success'), [INDEX]: index({ '1.1.0': digest('old') }) };

test('a merged commit with passed checks can be released, and rehearsed without a tag', (context) => {
  for (const version of ['1.2.0', '1.2.0.rc1']) {
    for (const env of [
      {},
      {
        GITHUB_EVENT_NAME: 'workflow_dispatch',
        GITHUB_REF: 'refs/heads/main',
        RELEASE_TAG: '',
        RELEASE_PRERELEASE: '',
      },
    ] as Record<string, string>[]) {
      const { read, run } = project(context, GOOD, version);
      const done = run('check-release.sh', env);
      assert.equal(done.status, 0, done.stdout + done.stderr);
      assert.equal(read('output'), `version=${version}\n`);
    }
  }
});

test('every other commit, tag and version is refused, with the reason', (context) => {
  const cases: [string, RegExp, Answers, Record<string, string>, string?][] = [
    ['another tag', /The tag is 1\.2\.1/u, {}, { RELEASE_TAG: '1.2.1' }],
    ['a tag with a v', /The tag is v1\.2\.0/u, {}, { RELEASE_TAG: 'v1.2.0' }],
    ['another ref', /The tag is/u, {}, { GITHUB_REF: 'refs/heads/main' }],
    ['a final version with the mark', /pre-release/u, {}, { RELEASE_PRERELEASE: 'true' }],
    ['a candidate without it', /pre-release/u, {}, { RELEASE_PRERELEASE: 'false' }, '1.2.0.rc1'],
    ['two numbers', /needs a version such as/u, {}, {}, '1.2'],
    ['a leading zero', /needs a version such as/u, {}, {}, '1.02.0'],
    ['a beta', /needs a version such as/u, {}, {}, '1.2.0.beta1'],
    ['the form of npm', /needs a version such as/u, {}, {}, '1.2.0-rc.1'],
    ['another event', /cannot start from a push/u, {}, { GITHUB_EVENT_NAME: 'push' }],
    ['a commit outside of main', /is not on main/u, {}, { MERGED: 'no' }],
    ['a version without notes', /needs notes under the heading '## 1\.3\.0'/u, {}, {}, '1.3.0'],
    ['a heading without notes', /needs notes under the heading '## 1\.0\.0'/u, {}, {}, '1.0.0'],
    ['a used version', /has 1\.2\.0 already/u, { [INDEX]: index({ '1.2.0': digest('') }) }, {}],
    ['an index without a hash', /no checksum/u, { [INDEX]: '---\n1.2.0 |ruby:>= 3.3\n' }, {}],
    ['a failed check', /has not passed/u, { [CHECKS]: checks('failure') }, {}],
    ['a running check', /has not passed/u, { [CHECKS]: checks('success', null) }, {}],
    ['no check', /has not passed/u, { [CHECKS]: checks() }, {}],
    [
      'a check of another app',
      /has not passed/u,
      { [CHECKS]: { check_runs: [{ app: { slug: 'other' }, conclusion: 'success' }] } },
      {},
    ],
  ];
  for (const [name, reason, answers, env, version] of cases) {
    const { read, run } = project(context, { ...GOOD, ...answers }, version);
    const refused = run('check-release.sh', env);
    assert.notEqual(refused.status, 0, name);
    assert.match(refused.stdout + refused.stderr, reason, name);
    assert.equal(read('output'), '', name);
  }
});

test('the notes of a release come from the changelog', (context) => {
  const { run } = project(context);
  for (const version of ['1.2.0', '1.2.0.rc1']) {
    assert.equal(run('release-notes.sh', {}, version).stdout, '- New.\n');
  }
});

test('the notes of this version also work on the page of the release', () => {
  const [, version = ''] =
    /VERSION = '(.*)'/u.exec(readFileSync('lib/permit/version.rb', 'utf8')) ?? [];
  const script = join(import.meta.dirname, 'release-notes.sh');
  const { status, stdout } = spawnSync('bash', [script, version], { encoding: 'utf8' });
  assert.equal(status, 0);
  // Only a whole address leads somewhere from there.
  assert.doesNotMatch(stdout, /\]\[|\]\((?!https:\/\/)/u);
});

test('nothing is released while RubyGems or GitHub gives no answer', (context) => {
  for (const missing of [INDEX, CHECKS]) {
    const { [missing]: left, ...answers } = GOOD;
    assert.ok(left);
    assert.notEqual(project(context, answers).run('check-release.sh').status, 0, missing);
  }
});

const environment = {
  name: 'release',
  can_admins_bypass: false,
  deployment_branch_policy: { protected_branches: false, custom_branch_policies: true },
  protection_rules: [{ type: 'required_reviewers', reviewers: [{ type: 'Team' }] }],
};

test('the environment has to ask a person', (context) => {
  const run = (answer: object) =>
    project(context, { [`${REPOSITORY}/environments/release`]: answer }).run(
      'check-environment.sh',
    );
  assert.equal(run(environment).status, 0);
  assert.match(
    project(context).run('check-environment.sh').stdout,
    /administrator has to create it/u,
  );
  for (const own of [
    { can_admins_bypass: true },
    { deployment_branch_policy: null },
    { protection_rules: [] },
    { protection_rules: [{ type: 'required_reviewers', reviewers: [] }] },
    { protection_rules: [{ type: 'wait_timer', wait_timer: 5 }] },
  ]) {
    const refused = run({ ...environment, ...own });
    assert.equal(refused.status, 1, JSON.stringify(own));
    assert.match(refused.stdout, /needs required reviewers/u);
  }
});

/** A project with the files of a build. */
function build(context: TestContext, answers: Answers = {}) {
  const made = project(context, answers);
  const candidate = join(made.folder, 'candidate');
  mkdirSync(join(candidate, 'dist'), { recursive: true });
  const files = ['dist/permit-sdk-1.2.0.gem', 'sbom.cdx.json'];
  for (const file of files) writeFileSync(join(candidate, file), 'tested');
  const manifest = files.map((file) => `${digest('tested')}  ${file}\n`).join('');
  writeFileSync(join(candidate, 'SHA256SUMS'), manifest);
  return { ...made, candidate, manifest: digest(manifest) };
}

test('only the files of the tested build pass, and all of them', (context) => {
  const gem = 'dist/permit-sdk-1.2.0.gem';
  const changes: [string, (candidate: string) => void][] = [
    ['another gem', (folder) => writeFileSync(join(folder, gem), 'other')],
    ['a second gem', (folder) => writeFileSync(join(folder, 'dist/extra.gem'), 'extra')],
    ['a missing file', (folder) => rmSync(join(folder, 'sbom.cdx.json'))],
    ['another manifest', (folder) => writeFileSync(join(folder, 'SHA256SUMS'), '')],
  ];
  const good = build(context);
  const done = good.run('check-files.sh', {}, good.candidate, good.manifest);
  assert.equal(done.status, 0, done.stderr);
  for (const [name, change] of changes) {
    const { candidate, manifest, run } = build(context);
    change(candidate);
    assert.notEqual(run('check-files.sh', {}, candidate, manifest).status, 0, name);
  }
});

const push = (answers: Answers, context: TestContext) => {
  const { read, run } = build(context, answers);
  const { status, stdout } = run('push-gem.sh', { SIGNATURE: '/signature.json' });
  const pushes = read('commands')
    .split('\n')
    .filter((line) => line.startsWith('gem '));
  return { status, stdout, pushes };
};

test('the tested gem goes to RubyGems with its signature', (context) => {
  assert.deepEqual(push(GOOD, context), {
    status: 0,
    stdout: '',
    pushes: [
      'gem push --host https://rubygems.org --attestation /signature.json ' +
        'candidate/dist/permit-sdk-1.2.0.gem',
    ],
  });
});

test('a second run finds the gem, and never uploads over another one', (context) => {
  const same = push({ [INDEX]: index({ '1.2.0': digest('tested') }) }, context);
  assert.deepEqual([same.status, same.pushes], [0, []]);
  assert.match(same.stdout, /has this gem already/u);
  const other = push({ [INDEX]: index({ '1.2.0': digest('other') }) }, context);
  assert.deepEqual([other.status, other.pushes], [1, []]);
  assert.match(other.stdout, /has another gem/u);
  const unknown = push({}, context);
  assert.notEqual(unknown.status, 0);
  assert.deepEqual(unknown.pushes, []);
});

const DOWNLOAD = 'https://rubygems.org/downloads/permit-sdk-1.2.0.gem';
const SIGNATURES = 'https://rubygems.org/api/v1/attestations/permit-sdk-1.2.0.json';
const PUBLISHED: Answers = {
  [INDEX]: index({ '1.2.0': digest('tested') }),
  [DOWNLOAD]: 'tested',
  [SIGNATURES]: [[{ mediaType: 'application/vnd.dev.sigstore.bundle.v0.3+json' }]],
};

function verify(context: TestContext, answers: Answers, env: Record<string, string> = {}) {
  const { manifest, read, run } = build(context, { ...PUBLISHED, ...answers });
  const { status, stdout, stderr } = run('verify-package.sh', { DIGEST: manifest, ...env });
  return { status, output: stdout + stderr, commands: read('commands') };
}

test('the published gem is the tested one, and GitHub and RubyGems have its signature', (context) => {
  const { status, output, commands } = verify(context, {});
  assert.equal(status, 0, output);
  const signed = commands.split('\n').filter((line) => line.startsWith('gh attestation'));
  assert.equal(signed.length, 2);
  for (const line of signed) {
    assert.match(line, new RegExp(`--source-digest ${HERE}`, 'u'));
    assert.match(line, /--signer-workflow example\/ruby\/\.github\/workflows\/release\.yaml/u);
  }
  assert.doesNotMatch(commands, /sleep/u);
});

test('the check waits until the index has the version', (context) => {
  const old = index({ '1.1.0': digest('old') });
  const late = verify(context, { [INDEX]: [old, old, index({ '1.2.0': digest('tested') })] });
  assert.equal(late.status, 0, late.output);
  assert.equal(late.commands.match(/sleep 15/gu)?.length, 2);
  const never = verify(context, { [INDEX]: old });
  assert.equal(never.status, 1);
  assert.match(never.output, /does not list 1\.2\.0 yet/u);
});

test('another gem or a missing signature fails the check', (context) => {
  const cases: [string, RegExp, Answers, Record<string, string>?][] = [
    ['another gem', /another gem/u, { [INDEX]: index({ '1.2.0': digest('other') }) }],
    ['another download', /another gem/u, { [DOWNLOAD]: 'other' }],
    ['no signature on RubyGems', /no signature/u, { [SIGNATURES]: '[]' }],
    ['no signature on GitHub', /^/u, {}, { UNSIGNED: '1' }],
    ['another build', /^/u, {}, { DIGEST: digest('other') }],
  ];
  for (const [name, reason, answers, env] of cases) {
    const { status, output } = verify(context, answers, env);
    assert.notEqual(status, 0, name);
    assert.match(output, reason, name);
  }
});

interface Job {
  needs?: string | string[];
  if?: string;
  uses?: string;
  environment?: { name: string };
  permissions?: Record<string, string>;
  steps?: { id?: string; uses?: string; run?: string; env?: object; with?: object }[];
}

const { on, permissions, jobs } = parse(readFileSync('.github/workflows/release.yaml', 'utf8')) as {
  on: object;
  permissions: object;
  jobs: Record<string, Job>;
};

/** The jobs that `name` waits for, directly or not. */
const before = (name: string): string[] =>
  [jobs[name]?.needs ?? []].flat().flatMap((need) => [need, ...before(need)]);

test('a published release starts it, and a manual run stops before the upload', () => {
  assert.deepEqual(on, { release: { types: ['published'] }, workflow_dispatch: null });
  assert.deepEqual(permissions, {});
  const rehearsed = ['candidate', 'check'];
  assert.deepEqual([...new Set(before('publish'))].toSorted(), rehearsed);
  assert.equal(jobs['publish']?.if, "github.event_name == 'release'");
  for (const [name, job] of Object.entries(jobs)) {
    if (rehearsed.includes(name) || name === 'publish') continue;
    if (name === 'notify') {
      assert.match(job.if ?? '', /always\(\) && github\.event_name == 'release'/u);
      continue;
    }
    // Without always() or a like function, a job is skipped with the one that it needs.
    assert.ok(before(name).includes('publish'), name);
    assert.doesNotMatch(job.if ?? '', /always|cancelled|failure/u, name);
  }
});

test('only the approved job can publish, and it checks the approval and the files first', () => {
  for (const [name, job] of Object.entries(jobs)) {
    assert.equal(job.environment?.name, name === 'publish' ? 'release' : undefined, name);
    const signs = job.permissions?.['id-token'] === 'write';
    assert.equal(signs, ['publish', 'reference'].includes(name), name);
  }
  const { steps = [] } = jobs['publish'] ?? {};
  const place = (text: string) => {
    const found = steps.findIndex(({ uses = '', run = '' }) => `${uses}${run}`.includes(text));
    assert.notEqual(found, -1, text);
    return found;
  };
  const order = [
    'check-environment.sh',
    'actions/download-artifact@',
    'check-files.sh',
    'actions/attest@',
    'rubygems/configure-rubygems-credentials@',
    'push-gem.sh',
  ].map((text) => place(text));
  assert.deepEqual(
    order,
    order.toSorted((a, b) => a - b),
  );
  // Code from the internet never runs next to the credentials.
  for (const { run = 'bash .github/scripts/none.sh' } of steps) {
    assert.match(run, /^bash \.github\/scripts\/[a-z-]+\.sh/u);
  }
  assert.doesNotMatch(JSON.stringify(jobs['publish']), /secrets\./u);
});

test('RubyGems gets the signature that GitHub stores', () => {
  const { steps = [] } = jobs['publish'] ?? {};
  const signed = steps.find(({ id }) => id === 'sign');
  assert.match(signed?.uses ?? '', /^actions\/attest@/u);
  assert.ok(!Object.hasOwn(signed?.with ?? {}, 'sbom-path'));
  const pushed = steps.find(({ run }) => run?.includes('push-gem.sh'));
  assert.deepEqual(pushed?.env, {
    SIGNATURE: '${{ steps.sign.outputs.bundle-path }}',
    VERSION: '${{ needs.check.outputs.version }}',
  });
});
