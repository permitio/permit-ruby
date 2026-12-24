import { readFileSync, writeFileSync } from 'node:fs';
import { InputError } from '#ci/input-error.ts';

const levels = new Set(['critical', 'high', 'medium', 'low', 'none', 'unknown']);

function object(value: unknown): Record<string, unknown> {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) {
    throw new InputError('Invalid bundler-audit report structure.');
  }
  return value as Record<string, unknown>;
}

function text(value: unknown): string {
  if (typeof value !== 'string' || !value.trim()) {
    throw new InputError('Missing field in the bundler-audit report.');
  }
  return value;
}

function reducedResult(value: unknown) {
  const entry = object(value);
  if (entry['type'] === 'insecure_source') return { type: 'insecure_source' } as const;
  if (entry['type'] !== 'unpatched_gem') {
    throw new InputError('Unexpected bundler-audit result type.');
  }
  const { id, criticality } = object(entry['advisory']);
  const level = criticality === null ? 'unknown' : text(criticality);
  if (!levels.has(level)) throw new InputError('Unknown gem advisory criticality.');
  return {
    type: 'unpatched_gem',
    gem: { name: text(object(entry['gem'])['name']) },
    advisory: { id: text(id), criticality: level },
  } as const;
}

/** Omit raw advisory descriptions and source URIs before archiving a report. */
export function reduceReport(value: unknown, status: number) {
  const report = object(value);
  const { version, created_at: created, results } = report;
  if ('error' in report || !Array.isArray(results)) {
    throw new InputError('Missing results from bundler-audit.');
  }
  if (status !== (results.length === 0 ? 0 : 1)) {
    throw new InputError('The bundler-audit exit code disagrees with the report.');
  }
  return {
    version: text(version),
    created_at: text(created),
    results: results.map((result) => reducedResult(result)),
  };
}

if (import.meta.main) {
  try {
    const [path, status, output] = process.argv.slice(2);
    if (!path || !status || !output) throw new InputError('Provide the report, status and output.');
    const report = reduceReport(JSON.parse(readFileSync(path, 'utf8')), Number(status));
    writeFileSync(output, JSON.stringify(report));
    if (report.results.length > 0) {
      console.error('Found gem advisories. Run bundle exec bundle-audit check --update locally.');
      process.exitCode = 1;
    } else {
      console.log('No gem advisories found.');
    }
  } catch (error) {
    console.error(error instanceof InputError ? error.message : 'Cannot process the gem audit.');
    process.exitCode = 2;
  }
}
