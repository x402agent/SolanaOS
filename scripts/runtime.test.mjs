import assert from 'node:assert/strict';
import { mkdtempSync, mkdirSync, readFileSync, writeFileSync, lstatSync, existsSync, rmSync, copyFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import test from 'node:test';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');

function fixture(context) {
  const directory = mkdtempSync(path.join(tmpdir(), 'solanaos-runtime-'));
  context.after(() => rmSync(directory, { recursive: true, force: true }));
  const home = path.join(directory, 'home');
  const source = path.join(directory, 'source');
  mkdirSync(home);
  mkdirSync(source);
  copyFileSync(path.join(root, 'install.sh'), path.join(source, 'install.sh'));
  writeFileSync(path.join(source, 'go.mod'), 'module fixture\n');
  writeFileSync(path.join(source, 'main.go'), 'package main\n');
  const go = path.join(directory, 'go');
  writeFileSync(go, `#!/bin/bash
if [ "$1" = version ]; then echo 'go version go1.26.2 test'; exit 0; fi
while [ "$#" -gt 0 ]; do
  if [ "$1" = -o ]; then output="$2"; break; fi
  shift
done
if [ "\${FAIL_WALLET:-}" = true ] && [[ "$output" = *agent-wallet ]]; then exit 1; fi
printf '#!/bin/bash\\nprintf started >> "$HOME/started"\\n' > "$output"
chmod +x "$output"
`, { mode: 0o755 });
  const env = { ...process.env, HOME: home, REAL_HOME: home, GO_BIN: go,
    GOCACHE: path.join(directory, 'cache'), GOTMPDIR: directory,
    GOMODCACHE: path.join(directory, 'modules'), SOLANAOS_HOME: path.join(home, '.solanaos') };
  return { directory, home, source, env };
}

test('installer preserves executable binaries and never starts signing services', context => {
  const state = fixture(context);
  const result = spawnSync('bash', ['install.sh'], { cwd: state.source, env: state.env, encoding: 'utf8' });
  assert.equal(result.status, 0, result.stdout + result.stderr);
  for (const binary of ['solanaos', 'agent-wallet', 'solanaos-gateway']) {
    const installed = path.join(state.env.SOLANAOS_HOME, 'bin', binary);
    assert.ok(lstatSync(installed).isFile(), `${binary} must not become a self-referencing symlink`);
  }
  assert.equal(existsSync(path.join(state.home, 'started')), false);
});

test('installer fails when a required wallet build fails', context => {
  const state = fixture(context);
  const result = spawnSync('bash', ['install.sh'], {
    cwd: state.source, env: { ...state.env, FAIL_WALLET: 'true' }, encoding: 'utf8',
  });
  assert.notEqual(result.status, 0);
  assert.match(result.stdout, /Building Agent Wallet/);
  assert.doesNotMatch(result.stdout, /installed successfully/);
});

test('Fly startup rejects missing authentication before creating state', context => {
  const state = fixture(context);
  const env = { ...state.env, GATEWAY_AUTH_MODE: 'token', GATEWAY_AUTH_TOKEN: '' };
  const result = spawnSync('bash', [path.join(root, 'scripts/fly-start.sh')], { env, encoding: 'utf8' });
  assert.notEqual(result.status, 0);
  assert.match(result.stderr, /GATEWAY_AUTH_TOKEN/);
  assert.equal(existsSync(env.SOLANAOS_HOME), false);
});

test('Fly startup creates private config without onboarding and reports child failure', context => {
  const state = fixture(context);
  const web = path.join(state.directory, 'web');
  writeFileSync(web, '#!/bin/bash\nexit 7\n', { mode: 0o755 });
  const env = { ...state.env, GATEWAY_AUTH_MODE: 'token', GATEWAY_AUTH_TOKEN: 'test-secret',
    SOLANAOS_CONFIG: path.join(state.env.SOLANAOS_HOME, 'config.json'),
    SOLANAOS_WEB_BIN: web, SOLANAOS_FLY_START_DAEMON: 'false', SOLANAOS_FLY_START_GATEWAY: 'false' };
  for (let attempt = 0; attempt < 2; attempt += 1) {
    const result = spawnSync('bash', [path.join(root, 'scripts/fly-start.sh')], { env, encoding: 'utf8', timeout: 5000 });
    assert.equal(result.status, 7, result.stdout + result.stderr);
    assert.equal(lstatSync(env.SOLANAOS_CONFIG).mode & 0o777, 0o600);
    assert.equal(existsSync(path.join(state.home, 'started')), false);
    const config = JSON.parse(readFileSync(env.SOLANAOS_CONFIG, 'utf8'));
    assert.equal(config.ooda.mode, attempt === 0 ? 'simulated' : 'custom');
    writeFileSync(env.SOLANAOS_CONFIG, '{"ooda":{"mode":"custom"}}');
  }
});

test('Fly supervisor terminates sibling services when the console fails', context => {
  const state = fixture(context);
  const daemon = path.join(state.directory, 'daemon');
  const web = path.join(state.directory, 'web');
  const stopped = path.join(state.directory, 'stopped');
  writeFileSync(daemon, '#!/bin/bash\ntrap \'printf stopped > "$STOPPED"; exit 0\' TERM\nwhile true; do sleep 1; done\n', { mode: 0o755 });
  writeFileSync(web, '#!/bin/bash\nsleep 1\nexit 7\n', { mode: 0o755 });
  const env = { ...state.env, GATEWAY_AUTH_MODE: 'token', GATEWAY_AUTH_TOKEN: 'test-secret',
    SOLANAOS_CONFIG: path.join(state.env.SOLANAOS_HOME, 'config.json'),
    SOLANAOS_BIN: daemon, SOLANAOS_WEB_BIN: web, STOPPED: stopped,
    SOLANAOS_FLY_START_DAEMON: 'true', SOLANAOS_FLY_START_GATEWAY: 'false' };
  const result = spawnSync('bash', [path.join(root, 'scripts/fly-start.sh')], { env, encoding: 'utf8', timeout: 8000 });
  assert.equal(result.status, 7, result.stdout + result.stderr);
  assert.equal(readFileSync(stopped, 'utf8'), 'stopped');
});

test('installer help and unknown flags have no install side effects', context => {
  const state = fixture(context);
  for (const [argument, status] of [['--help', 0], ['--unknown', 1]]) {
    const result = spawnSync('bash', ['install.sh', argument], {
      cwd: state.source, env: state.env, encoding: 'utf8',
    });
    assert.equal(result.status, status, result.stdout + result.stderr);
    assert.equal(existsSync(path.join(state.source, 'build')), false);
  }
});
