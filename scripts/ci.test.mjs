import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';

const selector = fileURLToPath(new URL('../.github/scripts/ipad-changes.sh', import.meta.url));

test('native CI selection covers bundled resources and falls back for unknown inputs', (t) => {
  const directory = mkdtempSync(join(tmpdir(), 'tapplet-ci-'));
  t.after(() => rmSync(directory, { recursive: true, force: true }));
  function git(...args) {
    const result = spawnSync('git', args, { cwd: directory, encoding: 'utf8' });
    assert.equal(result.status, 0, result.stderr);
    return result.stdout.trim();
  }
  git('init');
  git('config', 'user.name', 'CI test');
  git('config', 'user.email', 'ci@example.invalid');
  git('commit', '--allow-empty', '-m', 'base');
  function select(base, event = 'pull_request') {
    const output = join(directory, 'output');
    writeFileSync(output, '');
    const result = spawnSync('bash', [selector], {
      cwd: directory, encoding: 'utf8',
      env: { ...process.env, EVENT: event, BASE: base, GITHUB_OUTPUT: output },
    });
    assert.equal(result.status, 0, result.stderr);
    return readFileSync(output, 'utf8').trim();
  }
  for (const [path, expected] of [
    ['docs/CI.md', false],
    ['services/api/src/routes.ts', false],
    ['apps/website/index.html', false],
    ['evals/browser/run.ts', false],
    ['apps/ipad/Sources/Example.swift', true],
    ['services/api/src/briefLimits.json', true],
    ['future-shared-input.json', true],
    ['.github/actions/future-setup/action.yml', true],
    ['apps/ipad/Resources/name\nwith-newline.txt', true],
  ]) {
    const base = git('rev-parse', 'HEAD');
    mkdirSync(dirname(join(directory, path)), { recursive: true });
    writeFileSync(join(directory, path), path);
    git('add', '--', path);
    git('commit', '-m', path);
    assert.equal(select(base), `ipad=${expected}`, path);
    assert.equal(select(base, 'push'), `ipad=${expected}`, `push: ${path}`);
  }
  const base = git('rev-parse', 'HEAD');
  git('mv', 'services/api/src/briefLimits.json', 'docs/old-limits.json');
  git('commit', '-m', 'move bundled input out of native scope');
  assert.equal(select(base), 'ipad=true', 'renames must include the old path');
  assert.equal(select('0'.repeat(40)), 'ipad=true', 'unavailable diff must run all native tests');
  assert.equal(select('HEAD', 'schedule'), 'ipad=true');
  assert.equal(select('HEAD', 'workflow_dispatch'), 'ipad=true');
  git('symbolic-ref', 'HEAD', 'refs/heads/unborn');
  assert.equal(select(base), 'ipad=true', 'a failed diff must not be mistaken for an empty diff');
});

test('failure diagnostics retain host evidence when simulator logs are unavailable', (t) => {
  const directory = mkdtempSync(join(tmpdir(), 'tapplet-diagnostics-'));
  t.after(() => rmSync(directory, { recursive: true, force: true }));
  const evidence = join(directory, 'tapplet-test-evidence');
  mkdirSync(evidence);
  // The platform boundary is simulated on Linux; assertions concern the
  // retained evidence, not command order. A Mac qualification is still needed.
  writeFileSync(join(directory, 'xcrun'), `#!/bin/bash
if [[ "$*" == 'simctl list devices -j' ]]; then
  printf '{"devices":{"runtime":[{"udid":"device-id","state":"%s"}]}}' "$SIMULATOR_STATE"
elif [[ "$SIMULATOR_STATE" == Booted ]]; then
  echo 'simulator log evidence'
  exit "$LOG_EXIT"
else
  echo 'device is not booted' >&2
  exit 149
fi
`, { mode: 0o755 });
  writeFileSync(join(directory, 'log'), '#!/bin/bash\necho "host log evidence"\n', { mode: 0o755 });
  writeFileSync(join(directory, 'vm_stat'), '#!/bin/bash\necho "memory evidence"\n', { mode: 0o755 });
  for (const [state, exit] of [['Shutdown', '0'], ['Booted', '0'], ['Booted', '44']]) {
    const result = spawnSync('bash', [fileURLToPath(new URL('../.github/scripts/ipad-diagnostics.sh', import.meta.url))], {
      encoding: 'utf8',
      env: { ...process.env, PATH: `${directory}:${process.env.PATH}`, RUNNER_TEMP: directory,
        TAPPLET_TEST_DEVICE: 'device-id', SIMULATOR_STATE: state, LOG_EXIT: exit },
    });
    assert.equal(result.status, 0, `${state}: ${result.stderr}`);
    assert.match(readFileSync(join(evidence, 'host-simulator.log'), 'utf8'), /host log evidence/);
    assert.match(readFileSync(join(evidence, 'simulator-launch.log'), 'utf8'),
      state === 'Shutdown' ? /Shutdown/ : /simulator log evidence/);
    assert.equal(JSON.parse(readFileSync(join(evidence, 'devices-after.json'), 'utf8')).devices.runtime[0].state, state);
    if (exit !== '0') assert.match(result.stdout, /warning.*44/);
  }
});
